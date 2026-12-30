import Foundation

/// 可注入的偏好測試替身 — 讓引擎測試不碰 UserDefaults。
final class MockPreferences: IMEPreferences {
    var codeCoach: Bool

    init(codeCoach: Bool = false) { self.codeCoach = codeCoach }
}
