import Foundation

/// 匯入字表（.cin）與擴充表（.txt）。失敗時一律丟出錯誤，且原有的檔案維持可用。
enum TableImporter {

    struct ImportError: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    private static let formatHint = "可能是檔案格式或文字編碼不符（目前只支援 UTF-8）。"

    /// 匯入主字表。先在暫存檔編譯成功，才替換 liu.cin 與 liu.bin。
    static func importCIN(from src: URL) throws {
        let dir = AppConstants.sharedDir
        let id = UUID().uuidString
        let tmpCIN = "\(dir)/liu.cin.\(id).tmp", tmpBin = "\(dir)/liu.bin.\(id).tmp"
        defer { for p in [tmpCIN, tmpBin] { try? FileManager.default.removeItem(atPath: p) } }

        // 讀出內容再寫入（不用 copyItem），修改時間才會是現在；
        // CINTable.reload() 靠「liu.cin 比 .bin 新」判斷是否重編
        try Data(contentsOf: src).write(to: URL(fileURLWithPath: tmpCIN))
        guard CINCompiler.compile(src: tmpCIN, dst: tmpBin) > 0 else {
            throw ImportError("讀不到任何字碼。\(formatHint)")
        }
        try replace(AppConstants.cinPath, with: tmpCIN)
        try replace(dir + "/liu.bin", with: tmpBin)
    }

    /// 同名的擴充表是否已存在（存在時由 UI 先詢問是否覆蓋）
    static func extensionTableExists(for src: URL) -> Bool {
        FileManager.default.fileExists(atPath: extensionTablePath(for: src))
    }

    /// 匯入擴充表；同名檔案會被覆蓋。
    static func importExtensionTable(from src: URL) throws {
        let data = try Data(contentsOf: src)
        guard let text = String(data: data, encoding: .utf8), hasExtensionRow(text) else {
            throw ImportError("找不到「編碼<Tab>內容」格式的資料。\(formatHint)")
        }
        try FileManager.default.createDirectory(atPath: AppConstants.tablesDir, withIntermediateDirectories: true)
        try data.write(to: URL(fileURLWithPath: extensionTablePath(for: src)), options: .atomic)
    }

    /// 副檔名統一成小寫 .txt — CINTable 只載入這種檔名
    private static func extensionTablePath(for src: URL) -> String {
        AppConstants.tablesDir + "/" + src.deletingPathExtension().lastPathComponent + ".txt"
    }

    private static func hasExtensionRow(_ text: String) -> Bool {
        var found = false
        text.enumerateLines { line, stop in
            let t = line.trimmingCharacters(in: .whitespaces)
            if !t.hasPrefix("#"), t.split(separator: "\t", maxSplits: 1).count == 2 { found = true; stop = true }
        }
        return found
    }

    private static func replace(_ dst: String, with tmp: String) throws {
        guard rename(tmp, dst) == 0 else {
            throw ImportError("無法寫入 \(dst)：\(String(cString: strerror(errno)))")
        }
    }
}
