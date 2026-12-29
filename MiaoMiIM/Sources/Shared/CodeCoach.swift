import Foundation

/// 拆碼教練：送字後，若同一字有更短的字碼就提示。所有 client 的引擎共用一份。
/// 提示過的字只留在記憶體，不寫入任何檔案（鐵律 R4）。
final class CodeCoach {
    /// 同一個字在這段時間內不重複提示
    static let repeatInterval: TimeInterval = 600

    /// 只有兩個總數，不含是哪些字
    struct Counts: Equatable {
        var hints = 0
        /// 提示後改用最短碼打出同一字的次數
        var adopted = 0
    }

    /// 送字後要告訴使用者的事
    enum Lesson: Equatable {
        case shorter(text: String, code: String)
        /// 提示後改用短碼打出來；改用的總次數剛好到里程碑時附上次數
        case learned(text: String, milestone: Int?)
    }

    static func milestone(_ n: Int) -> Int? { n == 10 || n == 50 || (n > 0 && n % 100 == 0) ? n : nil }

    private(set) var counts: Counts
    private var dirty = false
    private let save: (Counts) -> Void
    private let now: () -> Date
    private var lastHinted: [String: Date] = [:]
    /// 提示過、還沒改用短碼的字 → 提示的字碼
    private var pending: [String: String] = [:]

    init(counts: Counts = Counts(), save: @escaping (Counts) -> Void = { _ in }, now: @escaping () -> Date = Date.init) {
        self.counts = counts
        self.save = save
        self.now = now
    }

    /// 剛以 `typed` 送出 `text`。有更短的字碼就提示，剛學會就誇獎，都沒有回傳 nil。
    func lesson(for text: String, typed: String, in table: CINTable) -> Lesson? {
        var learned: Lesson?
        if let code = pending[text], code.count == typed.count, table.binLookup(typed).contains(text) {
            pending[text] = nil
            counts.adopted += 1
            dirty = true
            learned = .learned(text: text, milestone: Self.milestone(counts.adopted))
        }
        guard let shorter = table.shorterCode(for: text, typed: typed) else { return learned }
        let time = now()
        if let last = lastHinted[text], time.timeIntervalSince(last) < Self.repeatInterval { return nil }
        lastHinted[text] = time
        pending[text] = shorter
        counts.hints += 1
        dirty = true
        return .shorter(text: text, code: shorter)
    }

    /// 停用輸入法時呼叫；按鍵路徑只改記憶體
    func flush() {
        guard dirty else { return }
        dirty = false
        save(counts)
    }

    func reset() {
        counts = Counts()
        pending = [:]
        dirty = false
        save(counts)
    }
}
