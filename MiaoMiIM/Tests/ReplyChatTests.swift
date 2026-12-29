import AppKit

func testReplyDraft() {
    let pb = NSPasteboard(name: .init("miaomi-test-" + UUID().uuidString)), d = ReplyDraft()
    defer { pb.releaseGlobally() }
    pb.clearContents()
    check(!d.load(from: pb) && d.compose("好") == nil, "剪貼簿是空的")
    pb.setString("  \n", forType: .string)
    check(!d.load(from: pb), "只有空白")
    pb.clearContents(); pb.setString("明天能交嗎？\n", forType: .string)
    check(d.load(from: pb), "讀到訊息")
    checkEqual(d.message, "明天能交嗎？", "去掉頭尾空白")
    d.tone = .formal
    let sent = d.compose("延到週五") ?? ""
    check(sent.contains("正式") && sent.contains("延到週五") && sent.hasSuffix("明天能交嗎？"), "對方的訊息放最後")
    check(d.compose("")?.contains("不要替我答應") == true, "重點留空時不替使用者答應")
    d.clear(); checkEqual(d.message, "", "清掉")
    let secret = NSPasteboardItem()
    secret.setString("密碼", forType: .string); secret.setString("", forType: .init("org.nspasteboard.ConcealedType"))
    pb.clearContents(); pb.writeObjects([secret])
    check(!d.load(from: pb) && d.message.isEmpty, "標記為機密的不讀")
    checkEqual(PlainText.clean("```\n好的\r\n👨‍👩‍👧\u{1b}\n```\n"), "好的\n👨‍👩‍👧", "去掉程式碼區塊與控制字元，保留換行與表情")
}

func testReplyFlow() {
    let text = FakeText(), path = makeTestDir() + "/ai.json", d = ReplyDraft()
    try! AIConfig().save(path: path)
    let pb = NSPasteboard(name: .init("miaomi-test-" + UUID().uuidString)); defer { pb.releaseGlobally() }
    pb.clearContents(); pb.setString("明天能交嗎？", forType: .string)
    var sent: [String] = [], reply: ((Result<String, AIError>) -> Void)?
    let flow = CommitFlow(text: text, configPath: path, command: ",,RE", clean: ReplyDraft.clean, compose: { d.compose($0) }) { s, _, done in
        sent.append(s); reply = done; return nil
    }
    flow.onClose = { d.clear() }
    flow.begin(); flow.submit()
    check(sent.isEmpty, "沒有訊息就不送")
    check(d.load(from: pb) && sent.isEmpty, "讀到訊息時還不送出")
    flow.resubmit(); check(sent.isEmpty, "還沒送出過，換語氣不會送出")
    flow.submit(); checkEqual(sent.count, 1, "重點留空也能送")
    reply?(.success("好的，\n明天給您。\n"))
    checkEqual(flow.state, .result("好的，\n明天給您。"), "保留多行")
    d.tone = .casual; flow.resubmit()
    check(sent.count == 2 && sent[1].contains("輕鬆"), "換語氣就重寫")
    reply?(.success("好喔"))
    flow.accept { $0 }
    checkEqual(text.pasted, ["好喔"], "貼上")
    checkEqual(d.message, "", "關閉後不留訊息")
}

/// 只有聊天能上網查，而且只開搜尋這一項
func testChatSearch() {
    let dir = makeTestDir(), fake = dir + "/fake", path = dir + "/args"
    try! "#!/bin/bash\nprintf '%s\\n' \"$@\" > '\(path)'\necho ok\n".write(toFile: fake, atomically: true, encoding: .utf8)
    try! FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake)
    func args(_ task: AITask, _ source: AISource) -> String {
        var done = false
        let job = AIRewriter.run(task, "x", config: AIConfig(source: source, claudePath: fake, codexPath: fake)) { _ in done = true }
        let end = Date() + 5
        while !done && Date() < end { RunLoop.main.run(until: Date() + 0.01) }
        _ = job
        return (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
    }
    let claude = args(.chat, .claude), codex = args(.chat, .codex)
    check(claude.contains("--tools\nWebSearch\n") && claude.contains("--allowedTools\nWebSearch\n"), "Claude 只開搜尋")
    check(codex.contains("web_search=\"live\"") && codex.contains("features.shell_tool=false"), "Codex 開搜尋並關掉執行指令")
    for task in [AITask.rewrite, .commit, .shell, .reply] {
        check(args(task, .claude).contains("--tools\n\n"), "\(task) 不上網")
        check(!args(task, .codex).contains("web_search"), "\(task) 不上網")
    }
    let now = Date(timeIntervalSince1970: 1_798_560_000)
    check(AITask.chat.prompt(for: .claude, now: now).contains("2026年12月"), "告訴她今天日期")
    check(AITask.chat.prompt(for: .local).contains("你不能上網"), "自架模型不能查，要老實說")
    checkEqual(ChatFlow.clean("去**一燈**吃麵 ([官網](https://a.b/c))，或[老董](https://x.y)"), "去一燈吃麵，或老董", "去掉連結")
}

func testChatFlow() {
    let path = makeTestDir() + "/ai.json"
    try! AIConfig().save(path: path)
    var sent: [String] = [], reply: ((Result<String, AIError>) -> Void)?, opened = 0, closed = 0
    let flow = ChatFlow(configPath: path) { s, _, done in sent.append(s); reply = done; return nil }
    flow.onOpen = { opened += 1 }; flow.onClose = { closed += 1 }
    flow.begin(); flow.begin()
    check(opened == 1 && flow.state == .ready && flow.face == "idle", "開啟一次")
    flow.input = " "; flow.submit(); check(sent.isEmpty, "空白不送出")
    flow.input = "你好"; flow.submit(); flow.submit()
    check(sent == ["你好"] && flow.face == "typing", "回答中不重複送")
    reply?(.failure(.timeout))
    check(flow.state == .failed(.timeout) && flow.input == "你好", "失敗時保留打好的字")
    flow.submit(); reply?(.success("主人好\n"))
    check(flow.state == .answered("主人好") && flow.input.isEmpty && flow.question == "你好" && flow.face == "combo", "回答")
    flow.input = "再問"; flow.submit(); checkEqual(sent.last, "再問", "只送這一句，不帶之前的對話")
    flow.close(); reply?(.success("晚到"))
    check(flow.state == .closed && flow.question.isEmpty && flow.input.isEmpty && closed == 1, "關閉後清空，忽略晚到的回答")
}
