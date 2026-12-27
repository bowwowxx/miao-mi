import Foundation

private func table(_ rows: [(String, String)]) -> CINTable {
    let path = makeTestDir() + "/t.cin"
    let body = rows.map { "\($0.0)\t\($0.1)" }.joined(separator: "\n")
    try! "%chardef begin\n\(body)\n%chardef end\n".write(toFile: path, atomically: true, encoding: .utf8)
    let t = CINTable()
    t.load(cinPath: path)
    return t
}

func testShorterCodeRules() {
    let t = table([
        ("abcd", "好"), ("abc", "好"), ("xy", "好"),          // 長度最短
        ("qqqq", "字"), ("ba", "甲"), ("ba", "字"), ("zz", "字"), // 同長：zz 位置較前
        ("wwww", "你好"), ("cc", "你好"), ("bb", "你好"),       // 同長同位置：字母順序
    ])
    checkEqual(t.shorterCode(for: "好", typed: "abcd"), "xy", "選最短的碼")
    checkEqual(t.shorterCode(for: "好", typed: "ABC"), "xy", "字碼不分大小寫")
    check(t.shorterCode(for: "好", typed: "xy") == nil, "已是最短碼")
    checkEqual(t.shorterCode(for: "字", typed: "qqqq"), "zz", "同長時選位置較前的")
    checkEqual(t.shorterCode(for: "你好", typed: "wwww"), "bb", "再相同時取字母順序；多字詞也可用")
    check(t.shorterCode(for: "甲", typed: "abcd") == nil, "該碼打不出的字不提示")
    check(t.shorterCode(for: "好", typed: "zzzz") == nil, "不存在的碼不提示")
}

func testShorterCodeSkipsSecondPage() {
    var rows = (0..<10).map { ("a", String(UnicodeScalar(0x4E00 + $0)!)) }
    rows += [("a", "遠"), ("abc", "遠"), ("abcd", "遠"), ("ab", "獨"), ("b", "獨")]
    let t = table(rows)
    checkEqual(t.shorterCode(for: "遠", typed: "abcd"), "abc", "排在第 11 個的碼不列入")
    checkEqual(t.lookup("a").count, 11, "候選不受影響")
}

func testShorterCodeOnlyFarCodes() {
    var rows = (0..<10).map { ("aa", String(UnicodeScalar(0x4E00 + $0)!)) }
    rows += [("aa", "遠")]
    check(table(rows).shorterCode(for: "遠", typed: "aa") == nil, "沒有合格字碼時不提示")
}

func testShorterCodeBeyond65535() {
    var rows: [(String, String)] = []
    func code(_ n: Int, _ len: Int) -> String {
        var n = n, r = ""
        for _ in 0..<len { r = String(UnicodeScalar(UInt8(97 + n % 26))) + r; n /= 26 }
        return r
    }
    for i in 0..<35_000 {
        let ch = String(UnicodeScalar(0x20000 + UInt32(i))!)
        rows.append((code(i, 4), ch)); rows.append((code(i, 4) + "z", ch))
    }
    let t = table(rows)
    for i in [0, 32_767, 32_768, 34_999] {
        let ch = String(UnicodeScalar(0x20000 + UInt32(i))!)
        checkEqual(t.shorterCode(for: ch, typed: code(i, 4) + "z"), code(i, 4), "第 \(i + 1) 個字的最短碼正確")
    }
}

/// Swift 的 String 比較把相容漢字視為同一字，但它們是不同的候選
func testShorterCodeDistinguishesCompatibilityIdeographs() {
    let compat = "\u{F900}", unified = "\u{8C48}"
    let t = table([("abcd", compat), ("ab", unified), ("wxyz", unified), ("wxyz", compat), ("wxy", compat)])
    let hint = t.shorterCode(for: compat, typed: "abcd")
    checkEqual(hint, "wxy", "相容漢字只提示打得出它自己的碼")
    checkEqual(t.shorterCode(for: compat, typed: "wxyz"), "wxy", "同碼中兩者並存時不混淆")
    checkEqual(t.shorterCode(for: unified, typed: "wxyz"), "ab", "一般漢字不受影響")
}
