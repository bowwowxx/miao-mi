import Foundation

private func loadTable(_ rows: String, cname: String = "Test") -> CINTable {
    let path = makeTestDir() + "/t.cin"
    try! "%cname \(cname)\n%chardef begin\n\(rows)\n%chardef end\n".write(toFile: path, atomically: true, encoding: .utf8)
    let t = CINTable()
    t.load(cinPath: path)
    return t
}

/// 鐵律 R4：除錯紀錄不得含有打的字、字碼或注音
func testDebugLogHasNoTypedContent() {
    // 讓測試載得到注音資料（正式 app 從 bundle 讀）
    let fm = FileManager.default
    for f in ["zhuyin_data.json", "char_freq.json"] {
        try? fm.copyItem(atPath: fm.currentDirectoryPath + "/Resources/" + f, toPath: AppConstants.sharedDir + "/" + f)
    }
    let engine = InputEngine(cinTable: loadTable("qzx 好\nqzx 號"), pinnedStore: PinnedStore(dir: makeTestDir()),
                             zhuyinLookup: ZhuyinLookup())
    let mock = MockEngineDelegate()
    engine.delegate = mock
    func type(_ s: String) { for ch in s { engine.handleLetter(String(ch)) } }

    DebugLog.messages = []
    type("qzx"); engine.selectCandidate(at: 1)          // 一般選字
    type("qzx"); _ = engine.selectByDigit(0)            // 數字選字
    type("qzx"); engine.handleEnter()                   // 送出原碼
    type(",,to"); engine.handleSpace()                  // 同音字
    type("qzx"); engine.handleSpace()
    check(!engine.currentCandidates.isEmpty, "同音字有候選（確認測試走到這條路徑）")
    engine.handleEscape()
    type(",,zh"); engine.handleSpace()                  // 注音反查
    for z in ["ㄏ", "ㄠ"] { engine.handleZhuyinSymbol(z) }
    engine.handleZhuyinTone("ˇ")
    engine.selectCandidate(at: 0)
    check(mock.commits.count >= 3, "有送出文字")

    let log = DebugLog.messages.joined(separator: "\n")
    for secret in ["好", "號", "qzx", "ㄏ", "ㄠ"] {
        check(!log.contains(secret), "除錯紀錄不含「\(secret)」")
    }
    for f in ["zhuyin_data.json", "char_freq.json"] { try? fm.removeItem(atPath: AppConstants.sharedDir + "/" + f) }
}

func testConvertPhrase() {
    let t = CINTable()
    let map = ["體": "体", "國": "国"]
    checkEqual(t.convert("國", map: map), "国", "單字轉換")
    checkEqual(t.convert("國體 A", map: map), "国体 A", "多字詞逐字轉換")
    checkEqual(t.convert("好", map: map), "好", "沒有對照的字不變")
}

func testLongTableName() {
    let name = String(repeating: "字", count: 30)   // 90 bytes，64 bytes 處落在字元中間
    checkEqual(loadTable("a 好", cname: name).cinName, String(repeating: "字", count: 21), "過長的字表名稱在字元邊界截斷")
}
