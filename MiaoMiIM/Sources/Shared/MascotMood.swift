import Foundation

/// 貓娘的狀態與位置。只記按鍵時間，不知道打了什麼（鐵律 R4）。
struct MascotMood {
    /// rawValue 即圖檔名
    enum Face: String, CaseIterable { case idle, typing, combo, sleep }

    static let idleAfter: TimeInterval = 1.5
    static let sleepAfter: TimeInterval = 8
    static let comboWindow: TimeInterval = 2.5
    static let comboCount = 6
    /// 一次按鍵可能同時送字又更新候選，間隔這麼短只算一次
    static let sameKey: TimeInterval = 0.01

    /// 連打判定範圍內的按鍵時間，最後一個是最近一次
    private var presses: [Date] = []

    mutating func press(at t: Date) {
        if let last = presses.last, t.timeIntervalSince(last) < Self.sameKey { return }
        presses.removeAll { t.timeIntervalSince($0) >= Self.comboWindow }
        presses.append(t)
    }

    func face(at t: Date) -> Face {
        guard let last = presses.last else { return .idle }
        if t >= last + Self.sleepAfter { return .sleep }
        if t >= last + Self.idleAfter { return .idle }
        return presses.count >= Self.comboCount ? .combo : .typing
    }

    /// 沒有新按鍵時，下一次要換圖的時間
    func nextChange(after t: Date) -> Date? {
        guard let last = presses.last else { return nil }
        return [last + Self.idleAfter, last + Self.sleepAfter].first { $0 > t }
    }

    /// 放在選字窗右側，放不下改左側，兩側都放不下回傳 nil。
    /// `growUp`：與選字窗底部對齊向上延伸，否則與頂端對齊向下延伸。
    static func origin(beside panel: CGRect, size: CGFloat, in bounds: CGRect, growUp: Bool) -> CGPoint? {
        let gap: CGFloat = 4
        var x = panel.maxX + gap
        if x + size > bounds.maxX { x = panel.minX - gap - size }
        guard x >= bounds.minX else { return nil }
        let y = growUp ? panel.minY : panel.maxY - size
        return CGPoint(x: x, y: max(bounds.minY, min(y, bounds.maxY - size)))
    }
}
