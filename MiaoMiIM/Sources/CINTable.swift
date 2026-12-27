import Foundation

/// Unified CIN table — mmap binary reader (.bin via CINCompiler) + text .cin fallback.
/// Binary path: liu.bin loaded via mappedIfSafe (zero-copy). Text path: parse .cin into Dict.
///
/// 執行緒安全：所有可變狀態都收在不可變的 `Snapshot` 裡。載入端在區域變數上組好一份完整
/// 快照後，才在鎖內「整份原子替換」；讀取端只在鎖內取出快照參考，之後全部在鎖外操作。
/// 因此背景建表與主執行緒重載不會同時讀寫同一批 Dictionary（舊版會寫壞 heap 而在
/// `activateServer` 裡 SIGTRAP，表現為切輸入法靜默失敗）。
final class CINTable {

    // MARK: - Immutable snapshot

    fileprivate struct Snapshot {
        var binData: Data?
        var entryCount = 0
        var codesOff = 0
        var valsOff = 0
        var stringsOff = 0
        var valueTableOff = 0
        var shortestOff = 0
        var valuePoolOff = 0
        var valueCount = 0
        /// Text fallback + overlay (extras, emoji — small Dict)
        var overlay: [String: [String]] = [:]
        var t2s: [String: String] = [:]
        var s2t: [String: String] = [:]
        var selKeys: [Character] = Array("1234567890")
        var cinName: String = ""
        var maxCodeLength: Int = 4

        var isEmpty: Bool { entryCount == 0 && overlay.isEmpty }
    }

    // MARK: - Shared state (lock-protected)

    private let lock = NSLock()
    private var snap = Snapshot()
    /// 每次替換快照就 +1；快取用它判斷自己是不是還屬於現在這份表。
    private var generation = 0

    private var _reverseTable: [String: [String]]?
    private var _reverseGen = -1

    private var current: Snapshot {
        lock.lock(); defer { lock.unlock() }
        return snap
    }

    private func publish(_ s: Snapshot) {
        lock.lock()
        snap = s
        generation &+= 1
        _reverseTable = nil; _reverseGen = -1
        lock.unlock()
    }

    // MARK: - Public scalar accessors

    var t2s: [String: String] { current.t2s }
    var s2t: [String: String] { current.s2t }
    var selKeys: [Character] { current.selKeys }
    var cinName: String { current.cinName }
    var isEmpty: Bool { current.isEmpty }
    var maxCodeLength: Int { current.maxCodeLength }

    /// 不同字的數量。只掃一次碼表把 codepoint 收進 Set，不會像 reverseTable 那樣
    /// 配置整份反查字典（匯入完成的訊息只要這個數字）。
    var distinctCharCount: Int { current.distinctCharCount() }

    /// 每次重載都會改變；外部快取用它判斷是否過期。
    var tableGeneration: Int { lock.lock(); defer { lock.unlock() }; return generation }

    // MARK: - Reverse lookup caches
    //
    // 只有注音／同音模式與「顯示字碼提示」會用到。
    // 一般打字路徑完全不碰，所以刻意維持 lazy — 不在啟動或切換輸入法時預先建表
    // （那份表是 peak footprint 的主因，多數使用者從來用不到）。

    private var reverseTable: [String: [String]] {
        lock.lock()
        if let cached = _reverseTable, _reverseGen == generation { lock.unlock(); return cached }
        let s = snap, gen = generation
        lock.unlock()
        guard MemoryBudget.canAfford(MemoryBudget.reverseTable) else { return [:] }
        let r = s.buildReverseTable()   // 在鎖外用快照建表，不擋按鍵路徑
        lock.lock()
        if generation == gen { _reverseTable = r; _reverseGen = gen }
        lock.unlock()
        return r
    }

    func releaseOptionalCaches() {
        lock.lock()
        _reverseTable = nil; _reverseGen = -1
        lock.unlock()
    }

    // MARK: - Load

    func reload() {
        var s = Snapshot()

        let binPath = AppConstants.sharedDir + "/liu.bin"
        let cinPath = AppConstants.cinPath
        // 1. .bin 不存在、不是現行版本、損毀，或 liu.cin 比較新 → 由 liu.cin 重編
        Self.loadBin(path: binPath, into: &s)
        if FileManager.default.fileExists(atPath: cinPath),
           s.entryCount == 0 || Self.isNewer(cinPath, than: binPath) {
            if CINCompiler.compile(src: cinPath, dst: binPath) > 0 {
                s = Snapshot()
                Self.loadBin(path: binPath, into: &s)
            }
            // 2. 編不出來又沒有可用的 .bin → 直接解析文字檔
            if s.entryCount == 0 { Self.parseCINIntoOverlay(path: cinPath, into: &s) }
        }
        // 3. Extras
        Self.loadExtras(into: &s)
        // 4. Char maps
        Self.loadCharMaps(into: &s)
        // 5. maxCodeLength
        Self.computeMaxCodeLength(&s)

        publish(s)
        DebugLog.log("MiaoMiIM: maxCodeLength = \(s.maxCodeLength)")
    }

    /// Load from a .cin text file (compiles to temp .bin first). For tests and on-the-fly use.
    func load(cinPath: String) {
        let tmp = NSTemporaryDirectory() + "cin_\(UUID().uuidString).bin"
        CINCompiler.compile(src: cinPath, dst: tmp)
        var s = Snapshot()
        do {
            let d = try Data(contentsOf: URL(fileURLWithPath: tmp))
            try? FileManager.default.removeItem(atPath: tmp)
            Self.parseBinData(d, into: &s)
        } catch { DebugLog.log("CINTable load(cinPath:) read tmp: \(error.localizedDescription)") }
        // If compile failed, fall back to text parse
        if s.entryCount == 0 {
            Self.parseCINIntoOverlay(path: cinPath, into: &s)
        }
        Self.computeMaxCodeLength(&s)
        publish(s)
    }

    /// Load from a .cin text file directly (macOS legacy path, also used by reload fallback).
    func load(path: String) {
        var s = Snapshot()
        // Try compile to bin first
        let tmp = NSTemporaryDirectory() + "cin_\(UUID().uuidString).bin"
        CINCompiler.compile(src: path, dst: tmp)
        do {
            let d = try Data(contentsOf: URL(fileURLWithPath: tmp))
            try? FileManager.default.removeItem(atPath: tmp)
            Self.parseBinData(d, into: &s)
        } catch { DebugLog.log("CINTable load(path:) read tmp: \(error.localizedDescription)") }
        if s.entryCount == 0 {
            Self.parseCINIntoOverlay(path: path, into: &s)
        }
        Self.loadCharMaps(into: &s)
        Self.computeMaxCodeLength(&s)
        publish(s)
        DebugLog.log("MiaoMiIM: Loaded \(s.entryCount) bin entries + \(s.overlay.count) overlay entries from \(path)")
    }

    // MARK: - Binary loading

    private static func isNewer(_ a: String, than b: String) -> Bool {
        func mtime(_ path: String) -> Date? {
            (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
        }
        guard let ma = mtime(a), let mb = mtime(b) else { return false }
        return ma > mb
    }

    private static func loadBin(path: String, into s: inout Snapshot) {
        let d: Data
        do { d = try Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) }
        catch { DebugLog.log("CINTable loadBin: \(error.localizedDescription)"); return }
        parseBinData(d, into: &s)
    }

    /// 檢查檔頭與所有區段；不是完整的現行版本就不載入（s 維持空表）。
    private static func parseBinData(_ d: Data, into s: inout Snapshot) {
        guard d.count >= CINCompiler.headerSize,
              d[0] == 0x43, d[1] == 0x49, d[2] == 0x4E, d[3] == 0x4D,
              d.u32(112) == CINCompiler.formatVersion else { return }
        let entryCount = Int(d.u32(4)), valueCount = Int(d.u32(120))
        let codesOff = Int(d.u32(96)), valsOff = Int(d.u32(100)), stringsOff = Int(d.u32(104))
        let valueTableOff = Int(d.u32(108)), valuePoolOff = Int(d.u32(116)), shortestOff = Int(d.u32(124))
        guard entryCount > 0, valueCount > 0,
              codesOff == CINCompiler.headerSize,
              valsOff == codesOff + entryCount * 6,
              stringsOff == valsOff + entryCount * 8,
              valueTableOff >= stringsOff,
              shortestOff == valueTableOff + valueCount * 8,
              valuePoolOff == shortestOff + valueCount * 4,
              valuePoolOff <= d.count else { return }
        // 最後一筆的結尾必須剛好是區段結尾，截斷的檔案在這裡就會被擋下
        let lastCode = codesOff + (entryCount - 1) * 6
        let lastValue = valueTableOff + (valueCount - 1) * 8
        guard stringsOff + Int(d.u32(lastCode)) + Int(d.u16(lastCode + 4)) == valueTableOff,
              valuePoolOff + Int(d.u32(lastValue)) + Int(d.u16(lastValue + 4)) == d.count else { return }

        s.entryCount = entryCount
        s.codesOff = codesOff
        s.valsOff = valsOff
        s.stringsOff = stringsOff
        s.valueTableOff = valueTableOff
        s.shortestOff = shortestOff
        s.valuePoolOff = valuePoolOff
        s.valueCount = valueCount
        let skLen = Int(d[8])
        if skLen > 0, skLen <= 20, 9 + skLen <= d.count { s.selKeys = (0..<skLen).map { Character(UnicodeScalar(d[9 + $0])) } }
        let cnLen = Int(d.u16(20))
        if cnLen > 0, 22 + cnLen <= d.count, let str = String(data: d[22..<(22+cnLen)], encoding: .utf8) { s.cinName = str }
        s.binData = d
    }

    private static func computeMaxCodeLength(_ s: inout Snapshot) {
        var maxLen = 4
        if let d = s.binData {
            for i in 0..<s.entryCount {
                let len = Int(d.u16(s.codesOff + i * 6 + 4))
                if len > maxLen { maxLen = len }
            }
        }
        for k in s.overlay.keys { if k.count > maxLen { maxLen = k.count } }
        s.maxCodeLength = maxLen
    }

    // MARK: - Text CIN parser (fallback + overlay)

    private static func parseCINIntoOverlay(path: String, into s: inout Snapshot) {
        // 檔案大小限制
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        let fileSize = attrs?[.size] as? UInt64 ?? 0
        guard fileSize <= 100_000_000 else {
            DebugLog.log("CIN file too large: \(fileSize) bytes, skipped")
            return
        }
        guard let data = FileManager.default.contents(atPath: path),
              let content = String(data: data, encoding: .utf8) else { return }
        var inChardef = false
        var lineCount = 0
        var selKeys = s.selKeys
        var cinName = s.cinName
        var overlay = s.overlay
        let maxLines = 500_000
        content.enumerateLines { line, stop in
            lineCount += 1
            if lineCount > maxLines { stop = true; return }
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("%selkey ") {
                let keys = String(t.dropFirst(8)).trimmingCharacters(in: .whitespaces)
                if !keys.isEmpty { selKeys = Array(keys) }; return
            }
            if t.hasPrefix("%cname ") {
                cinName = String(t.dropFirst(7)).trimmingCharacters(in: .whitespaces); return
            }
            if t == "%chardef begin" { inChardef = true; return }
            if t == "%chardef end" { inChardef = false; return }
            guard inChardef else { return }
            let parts: [String]
            if t.contains("\t") { parts = t.split(separator: "\t", maxSplits: 1).map(String.init) }
            else { parts = t.split(separator: " ", maxSplits: 1).map(String.init) }
            guard parts.count == 2 else { return }
            let code = parts[0].lowercased()
            let value = parts[1].trimmingCharacters(in: .whitespaces)
            overlay[code, default: []].append(value)
        }
        s.selKeys = selKeys
        s.cinName = cinName
        s.overlay = overlay
    }

    // MARK: - Extras + char maps

    private static func loadExtras(into s: inout Snapshot) {
        let dir = AppConstants.tablesDir
        var dirs = [dir]
        if let sync = MiaoMiPrefs.syncFolder {
            dirs.append((sync as NSString).appendingPathComponent("tables"))
        }
        for d in dirs {
            loadTablesFromDir(d, into: &s)
        }
    }

    private static func loadTablesFromDir(_ dir: String, into s: inout Snapshot) {
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return }
        var overlay = s.overlay
        for file in files where file.hasSuffix(".txt") {
            let path = dir + "/" + file
            guard let data = FileManager.default.contents(atPath: path),
                  let content = String(data: data, encoding: .utf8) else { continue }
            content.enumerateLines { line, _ in
                let t = line.trimmingCharacters(in: .whitespaces)
                if t.isEmpty || t.hasPrefix("#") { return }
                let parts = t.split(separator: "\t", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { return }
                let code = parts[0].lowercased()
                overlay[code, default: []].append(parts[1])
            }
        }
        s.overlay = overlay
    }

    private static func loadCharMaps(into s: inout Snapshot) {
        let sharedDir = AppConstants.sharedDir + "/"
        let bundlePath = (Bundle.main.resourcePath ?? "") + "/"
        for name in ["t2s", "s2t"] {
            let shared = sharedDir + name + ".json"
            let bundled = bundlePath + name + ".json"
            let p = FileManager.default.fileExists(atPath: shared) ? shared : bundled
            guard let data = FileManager.default.contents(atPath: p) else { continue }
            do {
                let map = try JSONDecoder().decode([String: String].self, from: data)
                if name == "t2s" { s.t2s = map } else { s.s2t = map }
            } catch { DebugLog.log("CINTable loadCharMaps \(name): \(error.localizedDescription)") }
        }
    }

    // MARK: - Lookup (public API)

    func lookup(_ code: String) -> [String] { current.lookup(code) }
    /// 只查主字表（不含擴充表）— 設定頁用
    func binLookup(_ code: String) -> [String] { current.binLookup(code) }
    /// 以 `typed` 打出 `text` 時，若主字表有更短的字碼就回傳它。最短碼在編譯時算好，這裡只做一次二分搜尋。
    func shorterCode(for text: String, typed: String) -> String? { current.shorterCode(for: text, typed: typed) }
    /// 主字表的所有字碼（不含擴充表，否則使用者的快捷碼會被判定成與自己衝突）
    func binCodes() -> Set<String> { current.binCodes() }
    func hasPrefix(_ prefix: String) -> Bool { current.hasPrefix(prefix) }
    func validNextKeys(after prefix: String) -> Set<Character> { current.validNextKeys(after: prefix) }
    func wildcardLookup(_ pattern: String) -> [String] { current.wildcardLookup(pattern) }
    func reverseLookup(_ char: String) -> [String] { reverseTable[char] ?? [] }
    /// 單字直接查表；多字詞逐字轉換
    func convert(_ text: String, map: [String: String]) -> String {
        if let hit = map[text] { return hit }
        guard text.count > 1 else { return text }
        return text.map { map[String($0)] ?? String($0) }.joined()
    }
}

// MARK: - Snapshot readers (pure — 只讀不可變快照，可在任意執行緒呼叫)

fileprivate extension CINTable.Snapshot {

    func distinctCharCount() -> Int {
        var seen = Set<String>()
        if let d = binData {
            for i in 0..<entryCount { for ch in readChars(d, at: i) { seen.insert(ch) } }
        }
        for chars in overlay.values { for c in chars { seen.insert(c) } }
        return seen.count
    }

    func buildReverseTable() -> [String: [String]] {
        var r: [String: [String]] = [:]
        if let d = binData {
            for i in 0..<entryCount {
                let code = readCode(d, at: i)
                for ch in readChars(d, at: i) { r[ch, default: []].append(code) }
            }
        }
        for (code, chars) in overlay { for c in chars { r[c, default: []].append(code) } }
        return r
    }

    // MARK: Binary helpers

    @inline(__always) func readCode(_ d: Data, at i: Int) -> String {
        let off = Int(d.u32(codesOff + i * 6))
        let len = Int(d.u16(codesOff + i * 6 + 4))
        let start = stringsOff + off
        guard start >= 0, start + len <= d.count else { return "" }
        return String(data: d[start..<(start + len)], encoding: .ascii) ?? ""
    }

    @inline(__always) func readChars(_ d: Data, at i: Int) -> [String] {
        let entryOff = valsOff + i * 8
        let first = Int(d.u32(entryOff)), cnt = Int(d.u16(entryOff + 4))
        guard first + cnt <= valueCount else { return [] }
        var r: [String] = []
        r.reserveCapacity(cnt)
        for j in first..<(first + cnt) {
            let off = valueTableOff + j * 8
            let start = valuePoolOff + Int(d.u32(off)), len = Int(d.u16(off + 4))
            guard start + len <= d.count,
                  let s = String(data: d[start..<(start + len)], encoding: .utf8) else { continue }
            r.append(s)
        }
        return r
    }

    func binSearch(_ code: String) -> Int {
        guard let d = binData, entryCount > 0 else { return -1 }
        let target = code.utf8
        var lo = 0, hi = entryCount - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            let cmp = compareCode(d, at: mid, with: target)
            if cmp == 0 { return mid }
            else if cmp < 0 { lo = mid + 1 }
            else { hi = mid - 1 }
        }
        return -1
    }

    func lowerBound(_ prefix: String) -> Int {
        guard let d = binData, entryCount > 0 else { return 0 }
        let target = prefix.utf8
        var lo = 0, hi = entryCount
        while lo < hi {
            let mid = (lo + hi) / 2
            if comparePrefixCode(d, at: mid, with: target) < 0 { lo = mid + 1 }
            else { hi = mid }
        }
        return lo
    }

    @inline(__always) func compareCode(_ d: Data, at i: Int, with target: String.UTF8View) -> Int {
        let idxOff = codesOff + i * 6
        guard idxOff >= 0, idxOff + 6 <= d.count else { return -1 }
        let off = stringsOff + Int(d.u32(idxOff))
        let len = Int(d.u16(idxOff + 4))
        guard off >= 0, off + len <= d.count else { return -1 }
        var ti = target.startIndex
        for j in 0..<len {
            if ti == target.endIndex { return 1 }
            let a = d[off + j], b = target[ti]
            if a != b { return Int(a) - Int(b) }
            ti = target.index(after: ti)
        }
        if ti != target.endIndex { return -1 }
        return 0
    }

    @inline(__always) func comparePrefixCode(_ d: Data, at i: Int, with prefix: String.UTF8View) -> Int {
        let idxOff = codesOff + i * 6
        guard idxOff >= 0, idxOff + 6 <= d.count else { return -1 }
        let off = stringsOff + Int(d.u32(idxOff))
        let len = Int(d.u16(idxOff + 4))
        guard off >= 0, off + len <= d.count else { return -1 }
        var ti = prefix.startIndex
        for j in 0..<min(len, prefix.count) {
            if ti == prefix.endIndex { return 0 }
            let a = d[off + j], b = prefix[ti]
            if a != b { return Int(a) - Int(b) }
            ti = prefix.index(after: ti)
        }
        if len < prefix.count { return -1 }
        return 0
    }

    @inline(__always) func codeHasPrefix(_ d: Data, at i: Int, _ prefix: String.UTF8View) -> Bool {
        let idxOff = codesOff + i * 6
        guard idxOff >= 0, idxOff + 6 <= d.count else { return false }
        let off = stringsOff + Int(d.u32(idxOff))
        let len = Int(d.u16(idxOff + 4))
        guard off >= 0, off + len <= d.count else { return false }
        guard len >= prefix.count else { return false }
        var ti = prefix.startIndex
        for j in 0..<prefix.count {
            if d[off + j] != prefix[ti] { return false }
            ti = prefix.index(after: ti)
        }
        return true
    }

    // MARK: Lookup

    func binLookup(_ code: String) -> [String] {
        let idx = binSearch(code.lowercased())
        guard idx >= 0, let d = binData else { return [] }
        return readChars(d, at: idx)
    }

    func shorterCode(for text: String, typed: String) -> String? {
        let idx = binSearch(typed.lowercased())
        guard idx >= 0, let d = binData else { return nil }
        guard let pos = readChars(d, at: idx).firstIndex(where: { $0.utf8.elementsEqual(text.utf8) }) else { return nil }
        let value = Int(d.u32(valsOff + idx * 8)) + pos
        let shortest = Int(d.u32(shortestOff + value * 4))
        guard shortest < entryCount else { return nil }
        let code = readCode(d, at: shortest)
        return !code.isEmpty && code.count < typed.count ? code : nil
    }

    func binCodes() -> Set<String> {
        guard let d = binData else { return [] }
        return Set((0..<entryCount).map { readCode(d, at: $0) })
    }

    func lookup(_ code: String) -> [String] {
        let result = binLookup(code)
        if let extra = overlay[code.lowercased()] { return extra + result }
        return result
    }

    func hasPrefix(_ prefix: String) -> Bool {
        let p = prefix.lowercased()
        // Binary: check via binary search
        if let d = binData {
            let i = lowerBound(p)
            if i < entryCount && codeHasPrefix(d, at: i, p.utf8) { return true }
        }
        // Overlay: scan keys
        return overlay.keys.contains { $0.hasPrefix(p) }
    }

    func validNextKeys(after prefix: String) -> Set<Character> {
        let p = prefix.lowercased()
        var result = Set<Character>()
        let pLen = p.utf8.count
        // Binary: scan from lowerBound
        if let d = binData {
            let start = lowerBound(p)
            for i in start..<entryCount {
                guard codeHasPrefix(d, at: i, p.utf8) else { break }
                let codeLen = Int(d.u16(codesOff + i * 6 + 4))
                if codeLen > pLen {
                    let off = stringsOff + Int(d.u32(codesOff + i * 6))
                    guard off + pLen < d.count else { continue }
                    result.insert(Character(UnicodeScalar(d[off + pLen])))
                }
            }
        }
        // Overlay
        for key in overlay.keys where key.hasPrefix(p) && key.count > p.count {
            result.insert(key[key.index(key.startIndex, offsetBy: p.count)])
        }
        return result
    }

    func wildcardLookup(_ pattern: String) -> [String] {
        let pat = pattern.lowercased()
        guard pat.contains("*") else { return lookup(pat) }
        let regex = "^" + NSRegularExpression.escapedPattern(for: pat)
            .replacingOccurrences(of: "\\*", with: ".+") + "$"
        guard let re = try? NSRegularExpression(pattern: regex) else { return [] }
        let fix = String(pat.prefix(while: { $0 != "*" }))
        var results: [String] = []; var seen = Set<String>()
        // Binary
        if let d = binData {
            let start = fix.isEmpty ? 0 : lowerBound(fix)
            for i in start..<entryCount {
                if !fix.isEmpty && !codeHasPrefix(d, at: i, fix.utf8) { break }
                let code = readCode(d, at: i)
                if re.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)) != nil {
                    for c in readChars(d, at: i) where seen.insert(c).inserted { results.append(c) }
                }
            }
        }
        // Overlay
        for (code, chars) in overlay {
            guard fix.isEmpty || code.hasPrefix(fix) else { continue }
            if re.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)) != nil {
                for c in chars where seen.insert(c).inserted { results.append(c) }
            }
        }
        return results
    }
}
