import Foundation

/// Compiles a .cin text file into CINM binary format for mmap loading.
/// Called from App side after user imports a .cin file.
///
/// ⚠️  IMPORTANT: .cin files are copyrighted by their respective authors (e.g. 嘸蝦米 by 行易).
///    This compiler runs ON-DEVICE at import time only.
///    NEVER pre-compile or bundle .bin files — they are derived from copyrighted material.
enum CINCompiler {

    /// `liu.bin` 格式版本（檔頭位移 112）；讀取端只接受同一版。
    static let formatVersion: UInt32 = 2
    static let headerSize = 128

    /// 把 `srcPath` 的 .cin 編成 .bin。先寫同資料夾的暫存檔再 rename 替換，
    /// 不動到正被 mmap 的舊檔。成功回傳字碼數；失敗回傳 0，且 `dstPath` 維持原狀。
    @discardableResult
    static func compile(src srcPath: String, dst dstPath: String) -> Int {
        guard let data = FileManager.default.contents(atPath: srcPath),
              let content = String(data: data, encoding: .utf8) else { return 0 }

        var entries: [(code: String, values: [String])] = []
        var codeMap: [String: Int] = [:]  // code → index in entries
        var selkeys = "0123456789"
        var cname = ""
        var inChardef = false

        content.enumerateLines { line, _ in
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("%selkey ") {
                selkeys = String(t.dropFirst(8)).trimmingCharacters(in: .whitespaces); return
            }
            if t.hasPrefix("%cname ") {
                cname = String(t.dropFirst(7)).trimmingCharacters(in: .whitespaces); return
            }
            if t == "%chardef begin" { inChardef = true; return }
            if t == "%chardef end" { inChardef = false; return }
            guard inChardef else { return }
            let parts: [String]
            if t.contains("\t") { parts = t.split(separator: "\t", maxSplits: 1).map(String.init) }
            else { parts = t.split(separator: " ", maxSplits: 1).map(String.init) }
            guard parts.count == 2 else { return }
            let code = parts[0].lowercased()
            guard code.utf8.allSatisfy({ $0 < 0x80 }) else {
                DebugLog.log("CINCompiler: 略過非 ASCII 字碼 \(code)"); return
            }
            let value = parts[1].trimmingCharacters(in: .whitespaces)
            if let idx = codeMap[code] {
                entries[idx].values.append(value)
            } else {
                codeMap[code] = entries.count
                entries.append((code, [value]))
            }
        }

        // Sort by code (ASCII order)
        entries.sort { $0.code < $1.code }
        guard !entries.isEmpty else { return 0 }

        guard let buf = encode(entries, selkeys: selkeys, cname: cname) else {
            DebugLog.log("CINCompiler: 數值超出格式範圍，編譯中止"); return 0
        }

        let tmpPath = dstPath + ".\(UUID().uuidString).tmp"
        do { try buf.write(to: URL(fileURLWithPath: tmpPath)) } catch {
            DebugLog.log("CINCompiler: 寫入失敗 \(error.localizedDescription)")
            try? FileManager.default.removeItem(atPath: tmpPath)
            return 0
        }
        guard rename(tmpPath, dstPath) == 0 else {
            try? FileManager.default.removeItem(atPath: tmpPath)
            return 0
        }
        return entries.count
    }

    /// 組出 v2 內容；任何數值超出欄位範圍就回傳 nil，不截斷。
    private static func encode(_ entries: [(code: String, values: [String])],
                               selkeys: String, cname: String) -> Data? {
        var codes = Data(), vals = Data(), strings = Data(), valueTable = Data(), pool = Data()
        var valueCount = 0
        for e in entries {
            guard let codeOff = UInt32(exactly: strings.count),
                  let codeLen = UInt16(exactly: e.code.utf8.count),
                  let firstValue = UInt32(exactly: valueCount),
                  let count = UInt16(exactly: e.values.count) else { return nil }
            codes.appendU32(codeOff)
            codes.appendU16(codeLen)
            strings.append(contentsOf: e.code.utf8)
            vals.appendU32(firstValue)
            vals.appendU16(count)
            vals.appendU16(0) // reserved
            for v in e.values {
                guard let off = UInt32(exactly: pool.count),
                      let len = UInt16(exactly: v.utf8.count) else { return nil }
                valueTable.appendU32(off)
                valueTable.appendU16(len)
                valueTable.appendU16(0) // reserved
                pool.append(contentsOf: v.utf8)
            }
            valueCount += e.values.count
        }

        let codesOff = headerSize
        let valsOff = codesOff + codes.count
        let stringsOff = valsOff + vals.count
        let valueTableOff = stringsOff + strings.count
        let valuePoolOff = valueTableOff + valueTable.count
        // 後面的位移最大，它放得下，前面的就都放得下
        guard UInt32(exactly: valuePoolOff) != nil, UInt32(exactly: valueCount) != nil else { return nil }

        var buf = Data(count: headerSize)
        buf.replaceSubrange(0..<4, with: [0x43, 0x49, 0x4E, 0x4D]) // "CINM"
        buf.writeU32(4, UInt32(entries.count))
        let skData = (selkeys.data(using: .ascii) ?? Data()).prefix(10)
        buf[8] = UInt8(skData.count)
        buf.replaceSubrange(9..<(9 + skData.count), with: skData)
        // 欄位只有 64 bytes，過長時退到字元邊界
        var name = cname
        while name.utf8.count > 64 { name.removeLast() }
        let cnData = Data(name.utf8)
        buf.writeU16(20, UInt16(cnData.count))
        buf.replaceSubrange(22..<(22 + cnData.count), with: cnData)
        buf.writeU32(96, UInt32(codesOff))
        buf.writeU32(100, UInt32(valsOff))
        buf.writeU32(104, UInt32(stringsOff))
        buf.writeU32(108, UInt32(valueTableOff))
        buf.writeU32(112, formatVersion)
        buf.writeU32(116, UInt32(valuePoolOff))
        buf.writeU32(120, UInt32(valueCount))
        // 124：保留，填 0

        for section in [codes, vals, strings, valueTable, pool] { buf.append(section) }
        return buf
    }
}

// MARK: - Data write helpers
private extension Data {
    mutating func writeU32(_ off: Int, _ v: UInt32) {
        var le = v.littleEndian
        Swift.withUnsafeBytes(of: &le) { replaceSubrange(off..<(off+4), with: $0) }
    }
    mutating func writeU16(_ off: Int, _ v: UInt16) {
        var le = v.littleEndian
        Swift.withUnsafeBytes(of: &le) { replaceSubrange(off..<(off+2), with: $0) }
    }
    mutating func appendU32(_ v: UInt32) {
        var le = v.littleEndian
        append(Data(bytes: &le, count: 4))
    }
    mutating func appendU16(_ v: UInt16) {
        var le = v.littleEndian
        append(Data(bytes: &le, count: 2))
    }
}
