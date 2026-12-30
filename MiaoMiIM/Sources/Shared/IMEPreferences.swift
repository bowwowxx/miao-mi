import Foundation

/// Protocol to decouple Shared/ engine layer from concrete MiaoMiPrefs.
/// Inject a test-double to unit-test engines without UserDefaults.
protocol IMEPreferences {
    var codeCoach: Bool { get }
}

/// Bridges the static MiaoMiPrefs into an instance conforming to IMEPreferences.
final class DefaultPreferences: IMEPreferences {
    static let shared = DefaultPreferences()
    var codeCoach: Bool { MiaoMiPrefs.codeCoach }
}
