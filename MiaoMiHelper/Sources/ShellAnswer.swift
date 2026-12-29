import Foundation

/// ,,SH 的結果：一行指令與一行中文說明
struct ShellAnswer: Equatable {
    let command: String
    let note: String

    /// 有 `<pod>` 這種要自己填的地方
    var hasBlanks: Bool { command.range(of: ShellRisk.blank, options: .regularExpression) != nil }
    var risky: Bool { ShellRisk.isRisky(command) }

    /// 流程以文字保存結果：第一行指令、第二行說明
    var text: String { command + "\n" + note }
    init(text: String) {
        let parts = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        command = parts[0]
        note = parts.count > 1 ? parts[1] : ""
    }

    /// 整理 AI 的回覆。指令不只一行時不猜，直接回報失敗：貼上半截指令比沒有結果更危險
    static func clean(_ raw: String) -> Result<String, AIError> {
        var fenced = false, inside: [String] = [], outside: [String] = [], hadFence = false
        let joined = raw.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: #"\\\n\s*"#, with: " ", options: .regularExpression)
        for line in joined.split(separator: "\n").map({ visible(String($0)) }) where !line.isEmpty {
            if line.hasPrefix("```") { fenced.toggle(); hadFence = true; continue }
            if fenced { inside.append(line) } else { outside.append(line) }
        }
        if hadFence, inside.count != 1 { return .failure(inside.isEmpty ? .empty : .noCommand("AI 給的不只一行，請換個說法")) }
        var command = hadFence ? inside[0] : outside.isEmpty ? "" : outside.removeFirst()
        let note = outside.joined(separator: " ")
        if command.hasPrefix("?") || command.hasPrefix("？") {
            let reason = (String(command.dropFirst()) + " " + note).trimmingCharacters(in: .whitespaces)
            return .failure(.noCommand(reason.isEmpty ? "想不出一行指令，請說得更清楚" : reason))
        }
        if command.hasPrefix("$ ") { command = String(command.dropFirst(2)) }
        if command.count > 2, command.hasPrefix("`"), command.hasSuffix("`"), command.filter({ $0 == "`" }).count == 2 {
            command = String(command.dropFirst().dropLast())
        }
        return command.isEmpty ? .failure(.empty) : .success(ShellAnswer(text: command + "\n" + note).text)
    }

    /// 去掉換行與看不見的字元，貼上的內容要和畫面上看到的一樣
    private static func visible(_ line: String) -> String {
        String(String.UnicodeScalarView(line.replacingOccurrences(of: "\t", with: " ").unicodeScalars.filter {
            !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0)
        })).trimmingCharacters(in: .whitespaces)
    }
}

/// 判斷指令會不會改動或刪除東西。只用來提醒，寧可多標；冷門指令仍可能漏掉。
enum ShellRisk {
    static let blank = #"<[^<>|;&$()"'`\s]([^<>|;&$()"'`]{0,40}[^<>|;&$()"'`\s])?>"#

    private static let always: Set<String> = [
        "rm", "rmdir", "unlink", "shred", "dd", "truncate", "diskutil", "sudo", "su", "kill", "killall", "pkill",
        "shutdown", "reboot", "halt", "chmod", "chown", "chgrp", "eval", "osascript", "source", ".", "patch",
    ]
    private static let prefixes: Set<String> = [
        "{", "!", "if", "then", "do", "else", "elif", "while", "until", "time", "env", "nohup", "command", "exec", "builtin", "nice", "noglob",
    ]
    /// 只列查詢用的子指令，其他一律當成會改動
    private static let clusterSafe: Set<String> = [
        "get", "describe", "logs", "status", "whoami", "project", "projects", "version", "explain", "events", "top", "diff", "wait",
        "api-resources", "api-versions", "cluster-info", "login", "logout", "port-forward", "config", "auth", "help", "completion", "options",
    ]
    private static let verbs: [String: Set<String>] = [
        "git": ["push", "reset", "clean", "checkout", "restore", "rebase", "rm", "filter-branch", "filter-repo", "drop", "clear", "-d", "-D", "--delete", "--amend"],
        "docker": ["rm", "rmi", "kill", "stop", "restart", "prune", "down", "pause", "remove", "delete", "update"],
        "helm": ["uninstall", "delete", "upgrade", "install", "rollback"],
        "terraform": ["apply", "destroy", "import", "taint", "rm", "mv", "push"],
        "argocd": ["sync", "delete", "set", "unset", "rollback", "terminate-op", "patch", "create", "add", "rm"],
        "systemctl": ["stop", "start", "restart", "reload", "disable", "enable", "mask", "kill", "isolate"],
        "launchctl": ["bootout", "bootstrap", "unload", "load", "remove", "kickstart", "disable", "enable", "kill", "stop", "start"],
        "brew": ["uninstall", "remove", "rm", "install", "upgrade", "cleanup", "autoremove"],
        "crontab": ["-r", "-"],
        "redis-cli": ["del", "flushall", "flushdb", "set", "expire", "unlink", "shutdown", "rename", "hset", "hdel"],
        "rsync": ["--delete", "--delete-after", "--remove-source-files"],
        "tee": [], "find": ["-delete"],
        "kafka-topics": ["--delete", "--alter", "--create"], "kafka-configs": ["--alter"],
        "kafka-consumer-groups": ["--reset-offsets", "--delete", "--delete-offsets"],
    ]
    private static let cloudVerbs: Set<String> = [
        "rm", "delete", "remove", "create", "update", "set", "resize", "reload", "reboot", "replace", "disable", "enable",
        "bind", "unbind", "add", "upgrade", "restart", "stop", "start", "apply", "patch", "put", "invite",
    ]
    private static let sqlClients: Set<String> = ["psql", "mysql", "mariadb", "sqlite3"]
    private static let shells: Set<String> = ["sh", "bash", "zsh", "ksh"]

    static func isRisky(_ command: String) -> Bool { isRisky(command, depth: 0) }

    private static func isRisky(_ command: String, depth: Int) -> Bool {
        guard depth < 4 else { return true }
        let filled = command.replacingOccurrences(of: blank, with: "BLANK", options: .regularExpression)
        let (segments, overwrites) = parse(filled)
        return overwrites || segments.contains { check($0, in: filled, depth: depth) }
    }

    private static func check(_ words: [String], in whole: String, depth: Int) -> Bool {
        let words = Array(words.drop { prefixes.contains($0) || $0.range(of: #"^\w+="#, options: .regularExpression) != nil })
        guard let first = words.first else { return false }
        var name = (first as NSString).lastPathComponent.lowercased()
        if name.hasSuffix(".sh"), name.hasPrefix("kafka-") { name = String(name.dropLast(3)) }
        let args = Array(words.dropFirst())
        /// 參數裡包著另一個指令：xargs rm、find -exec、ssh 主機 '⋯'、oc exec -- ⋯
        func inner(_ args: [String]) -> Bool {
            args.indices.contains { i in
                // 單獨的「.」在這裡是目前資料夾，不是 source
                args[i] != "." && (args[i].contains(" ") ? isRisky(args[i], depth: depth + 1) : check(Array(args[i...]), in: whole, depth: depth))
            }
        }
        func flag(_ short: Character, _ long: String) -> Bool {
            args.contains { $0 == long || ($0.hasPrefix("-") && !$0.hasPrefix("--") && $0.contains(short)) }
        }

        if always.contains(name) || name.hasPrefix("mkfs") { return true }
        if shells.contains(name) {
            guard let c = args.firstIndex(where: { $0.hasPrefix("-") && !$0.hasPrefix("--") && $0.hasSuffix("c") }), c + 1 < args.count else { return true }
            return isRisky(args[c + 1], depth: depth + 1)
        }
        if sqlClients.contains(name) {
            return args.contains("-f") || whole.range(of: #"(?i)\b(drop|delete|update|insert|truncate|alter|create|grant|revoke|vacuum|reindex|pg_terminate_backend|pg_cancel_backend)\b"#, options: .regularExpression) != nil
        }
        switch name {
        case "mv", "cp":       return !flag("n", "--no-clobber")
        case "ln":             return flag("f", "--force")
        case "tee":            return !flag("a", "--append")
        case "sed", "perl":    return args.contains { $0.hasPrefix("-i") || $0.hasPrefix("--in-place") } || (name == "perl" && flag("i", "--"))
        case "python", "python3", "node", "ruby": return args.contains("-c") || args.contains("-e")
        case "curl":
            return args.enumerated().contains { i, a in
                ["-d", "-F", "-T"].contains { a.hasPrefix($0) } || a.hasPrefix("--data") || a == "--form" || a == "--upload-file" || a == "--json"
                    || (a.hasPrefix("-X") && a != "-X" && a != "-XGET" && a != "-XHEAD")
                    || ((a == "-X" || a == "--request") && !["GET", "HEAD"].contains(i + 1 < args.count ? args[i + 1].uppercased() : ""))
            }
        case "oc", "kubectl":
            if args.contains(where: { $0.hasPrefix("--dry-run") && $0 != "--dry-run=none" }) { return false }
            var rest = args[...]
            while let a = rest.first, a.hasPrefix("-") {
                rest = rest.dropFirst(["-n", "--namespace", "--context", "--kubeconfig", "--cluster", "-s", "--server", "--as", "--user"].contains(a) ? 2 : 1)
            }
            guard let sub = rest.first else { return false }
            let next = rest.dropFirst().first ?? ""
            if sub == "exec" || sub == "rsh" { return inner(Array(rest.dropFirst())) }
            if sub == "rollout" { return !["status", "history"].contains(next) }
            if sub == "adm" { return next != "top" }
            if sub == "config" { return ["set", "unset", "delete-context", "delete-cluster", "delete-user", "set-cluster", "set-credentials", "set-context"].contains(next) }
            return !clusterSafe.contains(sub)
        case "ibmcloud":
            return args.contains { !$0.hasPrefix("-") && !cloudVerbs.isDisjoint(with: $0.split(separator: "-").map(String.init)) }
        case "docker", "podman", "docker-compose":
            return !verbs["docker"]!.isDisjoint(with: args) || ((args.contains("exec") || args.contains("run")) && inner(args))
        case "xargs", "ssh", "timeout", "watch", "caffeinate", "parallel": return inner(args)
        case "find":           return args.contains("-delete") || (args.contains { $0.hasPrefix("-exec") || $0.hasPrefix("-ok") } && inner(args))
        default:
            let lower = name == "redis-cli" ? args.map { $0.lowercased() } : args
            return !(verbs[name] ?? []).isDisjoint(with: lower)
        }
    }

    /// 依 `|`、`;`、`&&`、`$( )` 等切成一段一段的指令；引號內的符號不算。第二個值：有沒有用 `>` 覆寫檔案
    private static func parse(_ command: String) -> ([[String]], Bool) {
        let c = Array(command)
        var segments: [[String]] = [[]], word = "", started = false, overwrites = false
        var quote: Character?, outer: [Character?] = [], tick: (open: Bool, quote: Character?) = (false, nil), i = 0
        func endWord() { if started { segments[segments.count - 1].append(word) }; word = ""; started = false }
        func endSegment() { endWord(); if !segments[segments.count - 1].isEmpty { segments.append([]) } }
        func next(_ n: Int = 1) -> Character? { i + n < c.count ? c[i + n] : nil }
        while i < c.count {
            let ch = c[i]
            if quote == "'" {
                if ch == "'" { quote = nil } else { word.append(ch) }
            } else if ch == "\\", let escaped = next() {
                word.append(escaped); started = true; i += 1
            } else if ch == "$", next() == "(" {
                endSegment(); outer.append(quote); quote = nil; i += 1
            } else if ch == "`" {
                endSegment()
                if tick.open { quote = tick.quote; tick = (false, nil) } else { tick = (true, quote); quote = nil }
            } else if quote == "\"" {
                if ch == "\"" { quote = nil } else { word.append(ch) }
            } else if ch == "'" || ch == "\"" {
                quote = ch; started = true
            } else if ch == " " {
                endWord()
            } else if ch == ")" {
                endSegment()
                if let q = outer.popLast() { quote = q; started = q != nil }
            } else if "(;|&\n".contains(ch) {
                endSegment()
            } else if ch == "<" {
                endWord()
            } else if ch == ">" {
                endWord()
                if next() == ">" { i += 1 }
                else if next() == "&" { i += 1; while next()?.isNumber == true { i += 1 } }
                else {
                    if next() == "|" { i += 1 }
                    while next() == " " { i += 1 }
                    if !String(c[min(i + 1, c.count)...]).hasPrefix("/dev/null") { overwrites = true }
                }
            } else {
                word.append(ch); started = true
            }
            i += 1
        }
        endWord()
        return (segments.filter { !$0.isEmpty }, overwrites)
    }
}
