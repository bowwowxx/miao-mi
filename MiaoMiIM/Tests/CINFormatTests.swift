import Foundation

/// 寫一份假字表，回傳路徑
private func writeCIN(_ rows: [(String, String)], to path: String) {
    let body = rows.map { "\($0.0)\t\($0.1)" }.joined(separator: "\n")
    try! "%gen_inp\n%cname Test\n%selkey 1234567890\n%chardef begin\n\(body)\n%chardef end\n"
        .write(toFile: path, atomically: true, encoding: .utf8)
}

private func table(_ rows: [(String, String)]) -> CINTable {
    let path = makeTestDir() + "/t.cin"
    writeCIN(rows, to: path)
    let t = CINTable()
    t.load(cinPath: path)
    return t
}

/// 0 → "aaaa"、1 → "aaab"⋯
private func code(_ n: Int) -> String {
    var n = n, r: [Character] = []
    for _ in 0..<4 { r.insert(Character(UnicodeScalar(UInt8(97 + n % 26))), at: 0); n /= 26 }
    return String(r)
}

private func char(_ n: Int) -> String { String(UnicodeScalar(0x20000 + UInt32(n % 40000))!) }

func testCINMoreThan65535Values() {
    let n = 70_000
    let t = table((0..<n).map { (code($0), char($0)) })
    for i in [0, 65_534, 65_535, 65_536, 65_537, n - 1] {
        checkEqual(t.lookup(code(i)), [char(i)], "第 \(i + 1) 筆查得正確")
    }
}

func testCINValueIsOneCandidate() {
    let t = table([("a", "你好"), ("a", "𠮷"), ("a", "👨‍👩‍👧‍👦"), ("a", "好"), ("b", "🇹🇼")])
    checkEqual(t.lookup("a"), ["你好", "𠮷", "👨‍👩‍👧‍👦", "好"], "一個值就是一個候選，順序不變")
    checkEqual(t.lookup("b"), ["🇹🇼"], "國旗 emoji 不拆")
    checkEqual(t.reverseLookup("你好"), ["a"], "多字詞可反查")
}

func testCINSkipsNonASCIICode() {
    let t = table([("é", "錯"), ("a", "好")])
    checkEqual(t.lookup("a"), ["好"], "非 ASCII 字碼不影響其他字")
    check(t.lookup("").isEmpty, "沒有空字碼")
    checkEqual(t.binCodes(), ["a"], "非 ASCII 字碼已略過")
}

func testCINCompileOutOfRange() {
    let dir = makeTestDir()
    let src = dir + "/t.cin", dst = dir + "/t.bin"
    writeCIN([("a", "好")], to: src)
    checkEqual(CINCompiler.compile(src: src, dst: dst), 1, "正常字表可編譯")
    let original = FileManager.default.contents(atPath: dst)

    let cases: [(String, [(String, String)])] = [
        ("單一字碼的值超過 65,535 個", (0...65_535).map { ("a", char($0)) }),
        ("單一值超過 65,535 bytes", [("a", String(repeating: "x", count: 65_536))]),
        ("字碼超過 65,535 bytes", [(String(repeating: "a", count: 65_536), "好")]),
    ]
    for (name, rows) in cases {
        writeCIN(rows, to: src)
        checkEqual(CINCompiler.compile(src: src, dst: dst), 0, "\(name) → 編譯失敗")
        checkEqual(FileManager.default.contents(atPath: dst), original, "\(name) → 原 .bin 不變")
    }
    checkEqual(try! FileManager.default.contentsOfDirectory(atPath: dir).sorted(), ["t.bin", "t.cin"], "不留暫存檔")
}

func testCINCompileKeepsMappedFile() {
    let dir = makeTestDir()
    let src = dir + "/t.cin", dst = dir + "/t.bin"
    writeCIN([("a", "好")], to: src)
    CINCompiler.compile(src: src, dst: dst)
    let before = FileManager.default.contents(atPath: dst)!
    let mapped = try! Data(contentsOf: URL(fileURLWithPath: dst), options: .alwaysMapped)
    writeCIN([("b", "不")], to: src)
    CINCompiler.compile(src: src, dst: dst)
    check(mapped == before, "重新編譯不動到已 mmap 的舊檔")
}

/// 在資料根目錄放 liu.cin／liu.bin 後 reload，結束後清掉
private func withInstalledTable(cin: [(String, String)]?, bin: Data?, _ body: (CINTable) -> Void) {
    let fm = FileManager.default
    let binPath = AppConstants.sharedDir + "/liu.bin"
    if let cin { writeCIN(cin, to: AppConstants.cinPath) }
    if let bin { try! bin.write(to: URL(fileURLWithPath: binPath)) }
    let t = CINTable()
    t.reload()
    body(t)
    try? fm.removeItem(atPath: binPath)
    try? fm.removeItem(atPath: AppConstants.cinPath)
}

private func compiled(_ rows: [(String, String)]) -> Data {
    let dir = makeTestDir()
    writeCIN(rows, to: dir + "/t.cin")
    CINCompiler.compile(src: dir + "/t.cin", dst: dir + "/t.bin")
    return FileManager.default.contents(atPath: dir + "/t.bin")!
}

func testCINBadBinRebuilds() {
    let rows = [("a", "好"), ("ab", "哈"), ("b", "你好")]
    let good = compiled(rows)
    var v1 = good; v1[112] = 0
    var v2 = good; v2[112] = 2
    var magic = good; magic[0] = 0
    var sections = good; sections.replaceSubrange(100..<104, with: [0xFF, 0xFF, 0xFF, 0xFF])
    let bad: [(String, Data)] = [
        ("空檔", Data()), ("只有檔頭", good.prefix(128)), ("截斷 1 byte", good.dropLast()),
        ("截斷一半", good.prefix(good.count / 2)), ("v1", v1), ("v2", v2), ("magic 錯誤", magic), ("區段錯誤", sections),
    ]
    for (name, data) in bad {
        withInstalledTable(cin: nil, bin: Data(data)) { t in
            check(t.isEmpty && t.lookup("a").isEmpty, "\(name)：沒有 liu.cin 時回傳空結果")
        }
        withInstalledTable(cin: rows, bin: Data(data)) { t in
            checkEqual(t.lookup("a"), ["好"], "\(name)：由 liu.cin 自動重編")
            checkEqual(t.binLookup("b"), ["你好"], "\(name)：重編後的 .bin 可用")
        }
    }
}

func testCINNewerSourceRebuilds() {
    let old = compiled([("a", "舊")])
    let binPath = AppConstants.sharedDir + "/liu.bin"
    let fm = FileManager.default
    writeCIN([("a", "新")], to: AppConstants.cinPath)
    try! old.write(to: URL(fileURLWithPath: binPath))
    try! fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -60)], ofItemAtPath: binPath)
    let t = CINTable()
    t.reload()
    checkEqual(t.lookup("a"), ["新"], "liu.cin 較新時重編")
    try! "壞檔".write(toFile: AppConstants.cinPath, atomically: true, encoding: .utf8)
    try! fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 60)], ofItemAtPath: AppConstants.cinPath)
    t.reload()
    checkEqual(t.lookup("a"), ["新"], "較新的 liu.cin 編不出來時沿用現有 .bin")
    try? fm.removeItem(atPath: binPath)
    try? fm.removeItem(atPath: AppConstants.cinPath)
}

/// 任意改壞內容都不可閃退（固定亂數種子，可重現）
func testCINCorruptionNeverCrashes() {
    let good = compiled((0..<50).map { (code($0 * 7), char($0)) })
    var seed: UInt64 = 42
    func next(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
    let path = AppConstants.sharedDir + "/liu.bin"
    let t = CINTable()
    for round in 0..<400 {
        var d = good
        for _ in 0..<(1 + next(8)) {
            // 一半的回合集中改檔頭的位移欄位
            let at = round % 2 == 0 ? 96 + next(32) : next(d.count)
            d[at] = UInt8(next(256))
        }
        try! d.write(to: URL(fileURLWithPath: path))
        t.reload()
        _ = t.lookup("aaaa"); _ = t.reverseLookup("好"); _ = t.wildcardLookup("a*")
        _ = t.validNextKeys(after: "a"); _ = t.hasPrefix("zz"); _ = t.binCodes(); _ = t.distinctCharCount
        for i in 0..<50 { _ = t.shorterCode(for: char(i), typed: code(i * 7)) }
    }
    try? FileManager.default.removeItem(atPath: path)
    check(true, "損毀內容不閃退")
}

func testBinLookupExcludesExtras() {
    let fm = FileManager.default
    try! fm.createDirectory(atPath: AppConstants.tablesDir, withIntermediateDirectories: true)
    let extra = AppConstants.tablesDir + "/user_shortcuts.txt"
    try! "zzzz\t我的快捷碼\na\t擴充".write(toFile: extra, atomically: true, encoding: .utf8)
    withInstalledTable(cin: [("a", "好")], bin: nil) { t in
        checkEqual(t.lookup("zzzz"), ["我的快捷碼"], "一般查詢含擴充表")
        check(t.binLookup("zzzz").isEmpty, "binLookup 不含擴充表")
        checkEqual(t.binLookup("A"), ["好"], "binLookup 只回主字表、不分大小寫")
        checkEqual(t.binCodes(), ["a"], "binCodes 不含擴充表")
        let g = t.tableGeneration
        t.reload()
        check(t.tableGeneration != g, "重載後 generation 改變，快取可據此失效")
    }
    try? fm.removeItem(atPath: extra)
}

func testPinOnlySingleCharacter() {
    let store = PinnedStore(dir: makeTestDir())
    let engine = InputEngine(cinTable: table([("a", "你好"), ("a", "好"), ("a", "𠮷")]), pinnedStore: store)
    let mock = MockEngineDelegate()
    engine.delegate = mock
    for ch in ",,pin" { engine.handleLetter(String(ch)) }
    engine.handleSpace()
    engine.handleLetter("a")
    engine.selectCandidate(at: 0)
    checkEqual(mock.toasts.last, "固定排序只支援單字", "多字詞不能固定")
    engine.selectCandidate(at: 2)
    engine.selectCandidate(at: 1)
    engine.handleSpace()
    checkEqual(store.pinnedChars(forCode: "a"), ["𠮷", "好"], "只固定單字")
}
