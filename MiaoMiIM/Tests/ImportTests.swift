import Foundation

private func cinFile(_ rows: String, name: String = "liu.cin") -> URL {
    let url = URL(fileURLWithPath: makeTestDir() + "/" + name)
    try! "%chardef begin\n\(rows)\n%chardef end\n".write(to: url, atomically: true, encoding: .utf8)
    return url
}

private func fails(_ body: () throws -> Void) -> Bool {
    do { try body(); return false } catch { return true }
}

private func leftovers(_ dir: String) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.contains(".tmp") }
}

private func cleanInstalled() {
    for p in [AppConstants.cinPath, AppConstants.sharedDir + "/liu.bin"] { try? FileManager.default.removeItem(atPath: p) }
}

func testImportReplacesTable() {
    let t = CINTable()
    try? TableImporter.importCIN(from: cinFile("a 甲"))
    t.reload()
    checkEqual(t.lookup("a"), ["甲"], "匯入 A")
    // 來源檔很舊也要生效
    let b = cinFile("a 乙")
    try! FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 0)], ofItemAtPath: b.path)
    try? TableImporter.importCIN(from: b)
    t.reload()
    checkEqual(t.lookup("a"), ["乙"], "再匯入 B，查到的是 B")
    cleanInstalled()
}

func testImportBadFileKeepsTable() {
    let t = CINTable()
    try? TableImporter.importCIN(from: cinFile("a 甲"))
    let big5 = URL(fileURLWithPath: makeTestDir() + "/big5.cin")
    try! Data([0x61, 0x20, 0xA6, 0x6E, 0x0A]).write(to: big5)
    let empty = URL(fileURLWithPath: makeTestDir() + "/empty.cin")
    try! Data().write(to: empty)
    let missing = URL(fileURLWithPath: makeTestDir() + "/missing.cin")
    for (name, url) in [("空檔", empty), ("非 UTF-8", big5), ("沒有字碼", cinFile("")), ("不存在", missing)] {
        check(fails { try TableImporter.importCIN(from: url) }, "\(name)：匯入失敗")
        t.reload()
        checkEqual(t.lookup("a"), ["甲"], "\(name)：原字表仍可用")
    }
    checkEqual(leftovers(AppConstants.sharedDir), [], "不留暫存檔")
    cleanInstalled()
}

func testImportInstalledFileItself() {
    try? TableImporter.importCIN(from: cinFile("a 甲"))
    let before = FileManager.default.contents(atPath: AppConstants.cinPath)
    check(!fails { try TableImporter.importCIN(from: URL(fileURLWithPath: AppConstants.cinPath)) }, "來源就是目標檔時可匯入")
    checkEqual(FileManager.default.contents(atPath: AppConstants.cinPath), before, "檔案不遺失")
    cleanInstalled()
}

func testImportExtensionTable() {
    let fm = FileManager.default
    let src = URL(fileURLWithPath: makeTestDir() + "/我的表.TXT")
    try! "# 註解\nqq\t第一版".write(to: src, atomically: true, encoding: .utf8)
    check(!TableImporter.extensionTableExists(for: src), "尚未匯入")
    try? TableImporter.importExtensionTable(from: src)
    check(TableImporter.extensionTableExists(for: src), "已匯入")
    let t = CINTable()
    t.reload()
    checkEqual(t.lookup("qq"), ["第一版"], "擴充表生效（副檔名大小寫不拘）")
    try! "qq\t第二版".write(to: src, atomically: true, encoding: .utf8)
    try? TableImporter.importExtensionTable(from: src)
    t.reload()
    checkEqual(t.lookup("qq"), ["第二版"], "同名檔案可覆蓋")
    try! "沒有定位字元".write(to: src, atomically: true, encoding: .utf8)
    check(fails { try TableImporter.importExtensionTable(from: src) }, "格式不符時失敗")
    t.reload()
    checkEqual(t.lookup("qq"), ["第二版"], "失敗時保留原擴充表")
    try? fm.removeItem(atPath: AppConstants.tablesDir)
}
