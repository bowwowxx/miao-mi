import Foundation

private let rows = """
ab 好
abcd 好
abcd 號
xy 號
xyz 體
x 體
q 『
qwer 『
"""

private final class Clock { var time = Date(timeIntervalSince1970: 1_000_000) }

private func coachTable() -> CINTable {
    let path = makeTestDir() + "/t.cin"
    try! "%chardef begin\n\(rows)\n%chardef end\n".write(toFile: path, atomically: true, encoding: .utf8)
    let t = CINTable()
    t.load(cinPath: path)
    return t
}

private func makeCoachEngine(coach: Bool = true, codeHint: Bool = false, autoCommit: Bool = false,
                             codeCoach: CodeCoach = CodeCoach()) -> (InputEngine, MockEngineDelegate) {
    let engine = InputEngine(cinTable: coachTable(), pinnedStore: PinnedStore(dir: makeTestDir()),
                             prefs: MockPreferences(autoCommit: autoCommit, showCodeHint: codeHint, codeCoach: coach),
                             codeCoach: codeCoach)
    let mock = MockEngineDelegate()
    engine.delegate = mock
    return (engine, mock)
}

private func type(_ s: String, _ engine: InputEngine) { for ch in s { engine.handleLetter(String(ch)) } }

func testCoachHintsShorterCode() {
    let (engine, mock) = makeCoachEngine()
    type("abcd", engine); engine.handleSpace()
    checkEqual(mock.commits, ["好"], "照常送字")
    checkEqual(mock.codeHints, ["好 → ab"], "空白送字後提示")
    type("abcd", engine); engine.selectCandidate(at: 1)
    checkEqual(mock.codeHints.last, "號 → xy", "選字後提示")
    type("abcd", engine); type("x", engine)
    checkEqual(mock.commits.count, 3, "超長自動送字")
    checkEqual(engine.composing, "x", "新的組字不受提示影響")
}

func testCoachHintsOnOverflowAndAutoCommit() {
    let (engine, mock) = makeCoachEngine()
    type("abcdx", engine)
    checkEqual(mock.codeHints, ["好 → ab"], "超長自動送字也提示")
    let (auto, autoMock) = makeCoachEngine(autoCommit: true)
    type("xyz", auto)
    checkEqual(autoMock.commits, ["體"], "滿碼自動送字")
    checkEqual(autoMock.codeHints, ["體 → x"], "滿碼自動送字也提示")
}

func testCoachStaysQuiet() {
    let (engine, mock) = makeCoachEngine()
    type("ab", engine); engine.handleSpace()
    check(mock.codeHints.isEmpty, "已用最短碼")
    type("abce", engine)                                   // 模糊比對 → abcd
    check(engine.currentCandidates.contains("好"), "模糊比對有候選（確認走到這條路徑）")
    engine.handleSpace()
    check(mock.codeHints.isEmpty, "模糊比對不提示")
    type("abc", engine); engine.handleWildcard()
    check(engine.currentCandidates.contains("好"), "萬用字元有候選（確認走到這條路徑）")
    engine.handleSpace()
    check(mock.codeHints.isEmpty, "萬用字元不提示")
    type("abcd", engine); engine.handleEnter()
    check(mock.codeHints.isEmpty, "送出原碼不提示")

    let (off, offMock) = makeCoachEngine(coach: false)
    type("abcd", off); off.handleSpace()
    check(offMock.codeHints.isEmpty, "關閉時不提示")
}

func testCoachIgnoresExtensionTable() {
    let fm = FileManager.default
    try! fm.createDirectory(atPath: AppConstants.tablesDir, withIntermediateDirectories: true)
    try! "abc\t好".write(toFile: AppConstants.tablesDir + "/x.txt", atomically: true, encoding: .utf8)
    try! "%chardef begin\n\(rows)\n%chardef end\n".write(toFile: AppConstants.cinPath, atomically: true, encoding: .utf8)
    let table = CINTable()
    table.reload()
    let engine = InputEngine(cinTable: table, pinnedStore: PinnedStore(dir: makeTestDir()),
                             prefs: MockPreferences(codeCoach: true))
    let mock = MockEngineDelegate()
    engine.delegate = mock
    type("abc", engine); engine.handleSpace()
    checkEqual(mock.commits, ["好"], "擴充表送字")
    check(mock.codeHints.isEmpty, "擴充表的內容不提示")
    try? fm.removeItem(atPath: AppConstants.tablesDir)
    try? fm.removeItem(atPath: AppConstants.cinPath)
    try? fm.removeItem(atPath: AppConstants.sharedDir + "/liu.bin")
}

func testCoachRepeatInterval() {
    let clock = Clock()
    let coach = CodeCoach(now: { clock.time })
    let (engine, mock) = makeCoachEngine(codeCoach: coach)
    let (other, otherMock) = makeCoachEngine(codeCoach: coach)
    type("abcd", engine); engine.handleSpace()
    clock.time += 599
    type("abcd", engine); engine.handleSpace()
    type("abcd", other); other.handleSpace()
    checkEqual(mock.codeHints.count, 1, "十分鐘內不重複提示")
    check(otherMock.codeHints.isEmpty, "換 app 也不重複提示")
    type("abcd", engine); engine.selectCandidate(at: 1)
    checkEqual(mock.codeHints.count, 2, "不同的字照常提示")
    clock.time += 2
    type("abcd", engine); engine.handleSpace()
    checkEqual(mock.codeHints.count, 3, "超過十分鐘後再次提示")
}

func testCoachWithCodeHint() {
    let (engine, mock) = makeCoachEngine(codeHint: true)
    type("abcd", engine); engine.handleSpace()
    checkEqual(mock.codeHints, ["好 → ab"], "兩者都開時只顯示教練提示")
    type("ab", engine); engine.handleSpace()
    checkEqual(mock.codeHints.count, 2, "沒有更短的碼時照舊顯示拆碼提示")
    check(mock.codeHints.last?.contains("abcd") == true, "拆碼提示列出所有字碼")
}

/// 鐵律 R2：開關前後，送出的文字與候選必須完全相同
func testCoachNeverChangesOutput() {
    func run(_ coach: Bool) -> ([String], [[String]], [String]) {
        let (engine, mock) = makeCoachEngine(coach: coach)
        for s in ["abcd", "ab", "xyz", "abce", "qwer", "abcdx", "zz"] { type(s, engine); engine.handleSpace() }
        type("abcd", engine); engine.selectCandidate(at: 1)
        type("abcd", engine); engine.handleBackspace(); engine.handleEnter()
        return (mock.commits, mock.candidateUpdates, mock.composingUpdates)
    }
    let on = run(true), off = run(false)
    checkEqual(on.0, off.0, "送出的文字相同")
    checkEqual(on.1, off.1, "候選相同")
    checkEqual(on.2, off.2, "組字過程相同")
}

func testCoachLogsNothing() {
    DebugLog.messages = []
    let (engine, _) = makeCoachEngine()
    DebugLog.messages = []
    type("abcd", engine); engine.handleSpace()
    let log = DebugLog.messages.joined()
    check(!log.contains("ab") && !log.contains("好"), "除錯紀錄不含字與字碼")
}
