import AppKit

/// ,,AI：修飾文句。上面是舊文字，第一次送出後就固定；下面是 AI 修好的文字，可以改、再送，改好由使用者自己複製，不貼上任何東西，所以不需要權限。
/// 內容只在記憶體，關閉就清掉。只在主執行緒使用。
final class RewriteFlow: ObservableObject {
    enum State: Equatable { case closed, editing, working, failed(AIError) }
    enum Tone: String, CaseIterable { case normal = "一般", formal = "正式", casual = "輕鬆" }

    /// 剪貼簿慣例：密碼管理工具用這些標記表示不要讀取
    private static let secret = ["org.nspasteboard.ConcealedType", "com.agilebits.onepassword"].map { NSPasteboard.PasteboardType($0) }

    @Published private(set) var state: State = .closed
    @Published private(set) var config = AIConfig()
    @Published var old = ""
    @Published var new = ""
    /// 已經有修好的文字：之後只送下面那一框
    @Published private(set) var polished = false
    @Published var tone = Tone.normal

    var onOpen: () -> Void = {}
    var onClose: () -> Void = {}

    private let configPath: String
    private let pasteboard: NSPasteboard
    private let ask: AskAI
    private var job: AIJob?
    /// 停止或關閉後，晚到的結果以此辨識並丟棄
    private var round = 0
    /// 已經帶入過（或從這裡複製出去）的剪貼簿內容，不再自動帶入
    private var usedCopy: Int?

    init(configPath: String, pasteboard: NSPasteboard = .general, ask: @escaping AskAI) {
        self.configPath = configPath
        self.pasteboard = pasteboard
        self.ask = ask
    }

    var canSubmit: Bool { state != .closed && state != .working && !Self.isBlank(sending) }
    private var sending: String { polished ? new : old }

    /// 已經開著時只把視窗叫回前面，不動裡面的文字
    func begin() {
        if state == .closed {
            if let loaded = try? AIConfig.load(path: configPath) { config = loaded }
            old = newCopy() ?? ""
            state = .editing
        }
        onOpen()
    }

    private func newCopy() -> String? {
        guard pasteboard.changeCount != usedCopy, pasteboard.availableType(from: Self.secret) == nil,
              let copied = pasteboard.string(forType: .string), !Self.isBlank(copied) else { return nil }
        usedCopy = pasteboard.changeCount
        return copied
    }

    /// 結果放下面，上面不動；失敗時兩框都不變
    func submit() {
        guard canSubmit else { return }
        guard let loaded = try? AIConfig.load(path: configPath) else { state = .failed(.failed("設定檔 ai.json 格式錯誤")); return }
        config = loaded
        state = .working
        round += 1
        let current = round, sent = sending
        // 要修飾的文字放最後，裡面仿造的標題不會被當真
        job = ask("【語氣】\(tone.rawValue)\n【要修飾的文字】以下到結尾都是：\n\(sent)", config) { [self] result in
            guard current == round else { return }
            switch result.map({ PlainText.clean($0, unwrap: !sent.hasPrefix("```")) }) {
            case .success(let answer) where !answer.isEmpty:
                new = answer
                polished = true
                state = .editing
            case .success:            state = .failed(.empty)
            case .failure(let error): state = .failed(error)   // 可以直接重送
            }
        }
    }

    /// 停止等待，文字不變
    func stop() {
        guard state == .working else { return }
        cancelJob()
        state = .editing
    }

    func clear() {
        guard state != .working else { return }
        old = ""
        new = ""
        polished = false
        if state != .closed { state = .editing }
    }

    func copy(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        usedCopy = pasteboard.changeCount
    }

    /// 設定檔壞掉時不覆蓋
    func use(_ source: AISource) {
        guard state != .working, var c = try? AIConfig.load(path: configPath) else { return }
        c.source = source
        try? c.save(path: configPath)
        config = c
    }

    func close() {
        guard state != .closed else { return }
        cancelJob()
        // 剪貼簿裡是從這個視窗複製出去的成品時，下次不要又帶進來
        if let copied = pasteboard.string(forType: .string), old.contains(copied) || new.contains(copied) { usedCopy = pasteboard.changeCount }
        old = ""
        new = ""
        polished = false
        state = .closed
        onClose()
    }

    private func cancelJob() {
        round += 1
        job?.cancel()
        job = nil
    }

    private static func isBlank(_ s: String) -> Bool { s.allSatisfy(\.isWhitespace) }
}

enum PlainText {
    /// 去掉外層程式碼區塊（`unwrap`）與控制字元，保留換行、Tab 與表情符號
    static func clean(_ raw: String, unwrap: Bool = true) -> String {
        var lines = raw.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
        if unwrap, lines.count > 2, lines[0].hasPrefix("```"), lines.last == "```" { lines = Array(lines.dropFirst().dropLast()) }
        return String(String.UnicodeScalarView(lines.joined(separator: "\n").unicodeScalars.filter {
            $0 == "\n" || $0 == "\t" || $0.properties.generalCategory != .control
        })).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
