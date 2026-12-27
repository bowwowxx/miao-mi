import Foundation

/// 拆碼教練：送字後，若同一字有更短的字碼就提示。所有 client 的引擎共用一份。
/// 提示過的字只留在記憶體，不寫入任何檔案（鐵律 R4）。
final class CodeCoach {
    /// 同一個字在這段時間內不重複提示
    static let repeatInterval: TimeInterval = 600

    private let now: () -> Date
    private var lastHinted: [String: Date] = [:]

    init(now: @escaping () -> Date = Date.init) { self.now = now }

    /// 剛以 `typed` 送出 `text`。該提示時回傳較短的字碼。
    func hint(for text: String, typed: String, in table: CINTable) -> String? {
        guard let shorter = table.shorterCode(for: text, typed: typed) else { return nil }
        let time = now()
        if let last = lastHinted[text], time.timeIntervalSince(last) < Self.repeatInterval { return nil }
        lastHinted[text] = time
        return shorter
    }
}
