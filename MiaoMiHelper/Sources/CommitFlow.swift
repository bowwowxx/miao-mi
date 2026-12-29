import Foundation

/// ,,CM：用中文說改了什麼 → AI 寫成一行英文 commit message → 貼上（不執行）。只在主執行緒使用。
/// ,,SH 與 ,,RE 走同一套流程，只換指令名稱、送出的內容與整理結果的方式（`ShellAnswer`、`ReplyDraft`）。
final class CommitFlow: ObservableObject {
    enum State: Equatable { case idle, opening, editing, working, result(String), failed(AIError) }

    @Published private(set) var state: State = .idle
    @Published private(set) var config = AIConfig()
    @Published var input = ""

    var onOpen: () -> Void = {}
    var onClose: () -> Void = {}
    var onNotice: (String) -> Void = { _ in }
    var onNeedsPermission: () -> Void = {}

    private let configPath: String
    private let text: TextAccess
    private let command: String
    private let clean: (String) -> Result<String, AIError>
    /// 由輸入框的文字組成要送的內容，nil＝不送
    private let compose: (String) -> String?
    private let ask: RewriteFlow.Rewrite
    private var pid: pid_t?
    private var job: AIJob?
    /// 取消、修改或重寫後，晚到的結果以此辨識並丟棄
    private var round = 0

    init(text: TextAccess, configPath: String, command: String = ",,CM",
         clean: @escaping (String) -> Result<String, AIError> = CommitFlow.cleanMessage,
         compose: @escaping (String) -> String? = { $0.isEmpty ? nil : $0 }, ask: @escaping RewriteFlow.Rewrite) {
        self.text = text
        self.configPath = configPath
        self.command = command
        self.clean = clean
        self.compose = compose
        self.ask = ask
    }

    /// 只留一行可見文字：貼到終端機時，換行會直接執行
    static func clean(_ raw: String) -> String {
        let lines = raw.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" }).map { $0.trimmingCharacters(in: .whitespaces) }
        guard var line = lines.first(where: { !$0.isEmpty && !$0.hasPrefix("```") }) else { return "" }
        line = String(String.UnicodeScalarView(line.replacingOccurrences(of: "\t", with: " ").unicodeScalars.filter {
            !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0)
        }))
        for quote in ["\"", "'", "`"] where line.count > 2 && line.hasPrefix(quote) && line.hasSuffix(quote) {
            line = String(line.dropFirst().dropLast())
        }
        return line
    }

    static func cleanMessage(_ raw: String) -> Result<String, AIError> {
        let message = clean(raw)
        return message.isEmpty ? .failure(.empty) : .success(message)
    }

    /// 單引號內 shell 不解讀任何字元；`'` 本身要先結束引號再補上
    static func command(_ message: String) -> String {
        "git commit -am '" + message.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    func begin() {
        guard state == .idle else { return }
        state = .opening
        text.target { [self] result in
            guard state == .opening else { return }
            switch result {
            case .success(let found):
                pid = found
                loadConfig()
                state = .editing
                onOpen()
            case .failure(let error):
                state = .idle
                if error == .noPermission { onNeedsPermission() } else { onNotice("這裡不能使用 \(command)") }
            }
        }
    }

    @discardableResult
    private func loadConfig() -> Bool {
        guard let loaded = try? AIConfig.load(path: configPath) else { return false }
        config = loaded
        return true
    }

    func submit() {
        guard pid != nil, let said = compose(input.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
        stop()
        guard loadConfig() else { state = .failed(.failed("設定檔 ai.json 格式錯誤")); return }
        state = .working
        let current = round
        job = ask(said, config) { [self] result in
            guard current == round else { return }
            switch result.flatMap(clean) {
            case .success(let message): state = .result(message)
            case .failure(let error):   state = .failed(error)
            }
        }
    }

    func edit() {
        guard pid != nil else { return }
        stop()
        state = .editing
    }

    /// 換來源；已經送出過就重寫
    func use(_ source: AISource) {
        guard var c = try? AIConfig.load(path: configPath) else { return }
        c.source = source
        try? c.save(path: configPath)
        config = c
        resubmit()
    }

    /// 換了來源或語氣；還沒送出過就不動
    func resubmit() {
        if state != .editing { submit() }
    }

    func cancel() {
        let open = pid != nil
        reset()
        if open { onClose() }
    }

    func accept(wholeCommand: Bool) { accept { wholeCommand ? Self.command($0) : $0 } }

    func accept(_ pick: (String) -> String) {
        guard case .result(let message) = state, let target = pid else { return }
        let output = pick(message)
        reset()
        onClose()
        text.target { [self] now in
            if case .success(let found) = now, found == target {
                text.paste(output)
            } else {
                text.copyToClipboard(output)
                onNotice("已經換到別的 app，結果放在剪貼簿")
            }
        }
    }

    private func stop() {
        round += 1
        job?.cancel()
        job = nil
    }

    private func reset() {
        stop()
        pid = nil
        input = ""
        state = .idle
    }
}
