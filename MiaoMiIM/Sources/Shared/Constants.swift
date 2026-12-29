import Foundation

enum AppConstants {
    /// 系統設定裡的權限名稱：macOS 27 把「輔助使用」改名了
    static let accessibilityPermissionName: String = {
        if #available(macOS 27, *) { return "裝置控制和資料取用" }
        return "輔助使用"
    }()

    /// 覆寫資料根目錄（只給測試用；正式 app 不設定），讓測試不碰使用者的真實資料。
    static var dataRootOverride: String?

    static var sharedDir: String {
        let dir: String
        if let root = dataRootOverride {
            dir = root
        } else if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            dir = appSupport.appendingPathComponent("MiaoMi").path
        } else {
            return NSHomeDirectory() + "/Library/Application Support/MiaoMi"
        }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        return dir
    }

    static var cinPath: String { sharedDir + "/liu.cin" }
    static var pinnedPath: String { sharedDir + "/pinned.db" }
    static var tablesDir: String { sharedDir + "/tables" }
}
