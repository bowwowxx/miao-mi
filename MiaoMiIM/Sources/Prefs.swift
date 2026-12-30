import Foundation
import Cocoa

/// User preferences stored in UserDefaults
struct MiaoMiPrefs {
    private static let defaults = UserDefaults.standard

    /// Candidate panel position: "cursor" (near input) or "fixed" (screen bottom-center)
    static var panelPosition: String {
        get { defaults.string(forKey: "panelPosition") ?? "cursor" }
        set { defaults.set(newValue, forKey: "panelPosition") }
    }

    /// Cursor mode layout: when true, display candidates horizontally instead of vertically
    static var cursorHorizontal: Bool {
        get { defaults.object(forKey: "cursorHorizontal") as? Bool ?? false }
        set { defaults.set(newValue, forKey: "cursorHorizontal") }
    }

    // MARK: - Fixed-mode panel settings

    /// Horizontal alignment: "center", "left", "right", "custom"（拖曳後記住的位置）
    static var fixedAlignment: String {
        get { defaults.string(forKey: "fixedAlignment") ?? "center" }
        set { defaults.set(newValue, forKey: "fixedAlignment") }
    }

    /// Panel opacity 0.3–1.0
    static var fixedAlpha: CGFloat {
        get {
            let v = defaults.object(forKey: "fixedAlpha") as? Double ?? 0.85
            return CGFloat(v)
        }
        set { defaults.set(Double(newValue), forKey: "fixedAlpha") }
    }

    /// Y offset above Dock (points)
    static var fixedYOffset: CGFloat {
        get { CGFloat(defaults.object(forKey: "fixedYOffset") as? Double ?? 8.0) }
        set { defaults.set(Double(newValue), forKey: "fixedYOffset") }
    }

    /// X offset from screen left edge (points); only used when fixedAlignment == "custom"
    static var fixedXOffset: CGFloat {
        get { CGFloat(defaults.object(forKey: "fixedXOffset") as? Double ?? 0.0) }
        set { defaults.set(Double(newValue), forKey: "fixedXOffset") }
    }

    // MARK: - Font size

    /// Candidate panel font size (cursor mode)
    static var fontSize: CGFloat {
        get { CGFloat(defaults.object(forKey: "fontSize") as? Double ?? 16.0) }
        set { defaults.set(Double(newValue), forKey: "fontSize") }
    }

    /// Fixed-mode font size
    static var fixedFontSize: CGFloat {
        get { CGFloat(defaults.object(forKey: "fixedFontSize") as? Double ?? 18.0) }
        set { defaults.set(Double(newValue), forKey: "fixedFontSize") }
    }

    // MARK: - Learning aids

    /// 拆碼教練：送字後，若同一字有更短的字碼就提示（預設開）
    static var codeCoach: Bool {
        get { defaults.object(forKey: "codeCoach") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "codeCoach") }
    }

    /// 拆碼教練的兩個總數
    static var coachCounts: CodeCoach.Counts {
        get { .init(hints: defaults.integer(forKey: "coachHints"), adopted: defaults.integer(forKey: "coachAdopted")) }
        set {
            defaults.set(newValue.hints, forKey: "coachHints")
            defaults.set(newValue.adopted, forKey: "coachAdopted")
        }
    }

    /// 選字窗旁的貓娘（預設開）
    static var showMascot: Bool {
        get { defaults.object(forKey: "showMascot") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "showMascot") }
    }

    // MARK: - Mode toast

    /// Toast font size
    static var toastFontSize: CGFloat {
        get { CGFloat(defaults.object(forKey: "toastFontSize") as? Double ?? 36.0) }
        set { defaults.set(Double(newValue), forKey: "toastFontSize") }
    }

    /// 切換進喵米時顯示模式 toast
    static var showActivateToast: Bool {
        get { defaults.object(forKey: "showActivateToast") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "showActivateToast") }
    }

    // MARK: - 英文模式切換

    /// 單擊 Shift 切換中／英文（預設開）
    static var shiftToggleEnglish: Bool {
        get { defaults.object(forKey: "shiftToggleEnglish") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "shiftToggleEnglish") }
    }

    /// 另外指定的中／英切換快速鍵（nil = 未設定）
    static var englishToggleShortcut: KeyShortcut? {
        get { KeyShortcut(dict: defaults.dictionary(forKey: "englishToggleShortcut")) }
        set {
            if let s = newValue { defaults.set(s.dict, forKey: "englishToggleShortcut") }
            else { defaults.removeObject(forKey: "englishToggleShortcut") }
        }
    }

    /// Debug mode: write detailed logs to AppConstants.sharedDir/debug.log
    static var debugMode: Bool {
        get { defaults.object(forKey: "debugMode") as? Bool ?? false }
        set { defaults.set(newValue, forKey: "debugMode") }
    }

    /// 候選字高對比模式：加粗 + 文字陰影
    static var highContrast: Bool {
        get { defaults.object(forKey: "highContrast") as? Bool ?? false }
        set { defaults.set(newValue, forKey: "highContrast") }
    }

    /// 同步資料夾（nil = 不開啟，使用本機 AppConstants.sharedDir）— 同步 tables/*.txt
    static var syncFolder: String? {
        get { defaults.string(forKey: "syncFolder") }
        set { defaults.set(newValue, forKey: "syncFolder") }
    }
}
