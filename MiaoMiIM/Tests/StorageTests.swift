import Foundation

/// 建一個隨機子資料夾給單一測試用（位於測試專用的資料根目錄內，結束時一併刪除）
func makeTestDir() -> String {
    let dir = AppConstants.sharedDir + "/" + UUID().uuidString
    try! FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    return dir
}

func testDataRootOverride() {
    checkEqual(AppConstants.sharedDir, testDataRoot, "測試使用暫存的資料根目錄")
    for path in [AppConstants.cinPath, AppConstants.tablesDir] {
        check(path.hasPrefix(testDataRoot + "/"), "\(path) 由資料根目錄推導")
    }
}
