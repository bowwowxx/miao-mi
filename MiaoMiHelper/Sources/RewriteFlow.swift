import Foundation

struct TextSelection: Equatable {
    let pid: pid_t
    let text: String
}

enum TextAccessError: Error, Equatable { case noPermission, noSelection, secureInput }

/// 讀取與替換目前 app 裡選取的文字
protocol TextAccess: AnyObject {
    func read(_ done: @escaping (Result<TextSelection, TextAccessError>) -> Void)
    /// 只確認目前的 app 可以貼上，不讀取內容
    func target(_ done: @escaping (Result<pid_t, TextAccessError>) -> Void)
    /// 貼到目前的選取範圍，之後還原剪貼簿
    func paste(_ text: String)
    func copyToClipboard(_ text: String)
}

/// 一次改寫的流程：讀取 → 送 AI → 預覽 → 確認 → 再確認目標沒變 → 替換。只在主執行緒使用。
final class RewriteFlow: ObservableObject {
    enum State: Equatable { case idle, reading, working, result(String), failed(AIError) }
    typealias Rewrite = (String, AIConfig, @escaping (Result<String, AIError>) -> Void) -> AIJob?

    @Published private(set) var state: State = .idle
    @Published private(set) var original = ""
    @Published private(set) var config = AIConfig()

    var onOpen: () -> Void = {}
    var onClose: () -> Void = {}
    var onNotice: (String) -> Void = { _ in }
    var onNeedsPermission: () -> Void = {}

    let configPath: String
    private let text: TextAccess
    private let rewrite: Rewrite
    private var selection: TextSelection?
    private var job: AIJob?
    /// 取消或重試後，晚到的結果以此辨識並丟棄
    private var round = 0

    init(text: TextAccess, configPath: String, rewrite: @escaping Rewrite) {
        self.text = text
        self.configPath = configPath
        self.rewrite = rewrite
    }

    func begin() {
        guard state == .idle else { return }
        state = .reading
        text.read { [self] result in
            guard state == .reading else { return }
            switch result {
            case .success(let s):
                selection = s
                original = s.text
                run()
                onOpen()
            case .failure(let error):
                state = .idle
                switch error {
                case .noPermission: onNeedsPermission()
                case .noSelection:  onNotice("沒有選取文字")
                case .secureInput:  onNotice("密碼輸入中，不能改寫")
                }
            }
        }
    }

    private func run() {
        round += 1
        let current = round
        job?.cancel()
        guard let loaded = try? AIConfig.load(path: configPath) else {
            state = .failed(.failed("設定檔 ai.json 格式錯誤"))
            return
        }
        config = loaded
        state = .working
        job = rewrite(original, loaded) { [self] result in
            guard current == round else { return }
            switch result {
            case .success(let s): state = .result(s)
            case .failure(let e): state = .failed(e)
            }
        }
    }

    func retry() { if selection != nil { run() } }

    /// 換來源並重試；設定檔壞掉時不覆蓋
    func use(_ source: AISource) {
        if var c = try? AIConfig.load(path: configPath) {
            c.source = source
            try? c.save(path: configPath)
        }
        retry()
    }

    func cancel() {
        let open = selection != nil
        reset()
        if open { onClose() }
    }

    func accept() {
        guard case .result(let result) = state, let target = selection else { return }
        reset()
        onClose()
        text.read { [self] now in
            if case .success(let s) = now, s == target {
                text.paste(result)
            } else {
                text.copyToClipboard(result)
                onNotice("選取的文字已改變，結果放在剪貼簿")
            }
        }
    }

    private func reset() {
        round += 1
        job?.cancel()
        job = nil
        selection = nil
        original = ""
        state = .idle
    }
}
