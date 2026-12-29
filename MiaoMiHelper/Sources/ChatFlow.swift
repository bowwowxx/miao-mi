import Foundation

/// ,,MI：跟貓娘一問一答。不貼上任何東西，所以不需要權限；不記得上一句，也不留紀錄。只在主執行緒使用。
final class ChatFlow: ObservableObject {
    enum State: Equatable { case closed, ready, working, answered(String), failed(AIError) }

    @Published private(set) var state: State = .closed
    @Published private(set) var config = AIConfig()
    /// 正在回答或剛回答的那一句
    @Published private(set) var question = ""
    @Published var input = ""

    var onOpen: () -> Void = {}
    var onClose: () -> Void = {}

    private let configPath: String
    private let ask: RewriteFlow.Rewrite
    private var job: AIJob?
    /// 關閉或重問後，晚到的結果以此辨識並丟棄
    private var round = 0

    init(configPath: String, ask: @escaping RewriteFlow.Rewrite) {
        self.configPath = configPath
        self.ask = ask
    }

    /// 上網查過的回答可能夾帶 Markdown 連結，只留文字
    static func clean(_ raw: String) -> String {
        PlainText.clean(raw.replacingOccurrences(of: #"\s*\(\[[^\]]*\]\(https?://[^)\s]*\)\)"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\[([^\]]*)\]\(https?://[^)\s]*\)"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: "**", with: ""))
    }

    var canSearch: Bool { AITask.chat.canSearch(config.source) }

    /// `MiaoMiHelper.app` 裡的圖檔名
    var face: String {
        switch state {
        case .working:  return "typing"
        case .answered: return "combo"
        default:        return "idle"
        }
    }

    func begin() {
        guard state == .closed else { return }
        if let loaded = try? AIConfig.load(path: configPath) { config = loaded }
        state = .ready
        onOpen()
    }

    func submit() {
        let said = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard state != .closed, state != .working, !said.isEmpty else { return }
        guard let loaded = try? AIConfig.load(path: configPath) else { state = .failed(.failed("設定檔 ai.json 格式錯誤")); return }
        config = loaded
        question = said
        state = .working
        round += 1
        let current = round
        job = ask(said, config) { [self] result in
            guard current == round else { return }
            switch result.map(Self.clean) {
            case .success(let answer) where !answer.isEmpty:
                state = .answered(answer)
                input = ""
            case .success:            state = .failed(.empty)
            case .failure(let error): state = .failed(error)   // 保留打好的字，按 Enter 就能重試
            }
        }
    }

    func use(_ source: AISource) {
        guard state != .working, var c = try? AIConfig.load(path: configPath) else { return }
        c.source = source
        try? c.save(path: configPath)
        config = c
    }

    func close() {
        guard state != .closed else { return }
        round += 1
        job?.cancel()
        job = nil
        input = ""
        question = ""
        state = .closed
        onClose()
    }
}
