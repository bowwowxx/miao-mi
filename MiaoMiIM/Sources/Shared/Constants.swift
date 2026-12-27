import Foundation

enum AppConstants {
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
