import Foundation

/// Protocol to decouple Shared/ engine layer from concrete MiaoMiPrefs.
/// Inject a test-double to unit-test engines without UserDefaults.
protocol IMEPreferences {
    var autoCommit: Bool { get }
    var fuzzyMatch: Bool { get }
    var showCodeHint: Bool { get }
    var codeCoach: Bool { get }
    var punctuationPairing: Bool { get }
    var englishTrailingSpace: Bool { get }
}

/// Bridges the static MiaoMiPrefs into an instance conforming to IMEPreferences.
final class DefaultPreferences: IMEPreferences {
    static let shared = DefaultPreferences()
    var autoCommit: Bool { MiaoMiPrefs.autoCommit }
    var fuzzyMatch: Bool { MiaoMiPrefs.fuzzyMatch }
    var showCodeHint: Bool { MiaoMiPrefs.showCodeHint }
    var codeCoach: Bool { MiaoMiPrefs.codeCoach }
    var punctuationPairing: Bool { MiaoMiPrefs.punctuationPairing }
    var englishTrailingSpace: Bool { MiaoMiPrefs.englishTrailingSpace }
}
