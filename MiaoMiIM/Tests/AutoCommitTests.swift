import Foundation

private func makeEngine(autoCommit: Bool) -> (InputEngine, MockEngineDelegate) {
    let path = makeTestDir() + "/t.cin"
    try! "%chardef begin\nab 哈\ncd 的\n%chardef end\n".write(toFile: path, atomically: true, encoding: .utf8)
    let table = CINTable()
    table.load(cinPath: path)
    let engine = InputEngine(cinTable: table, pinnedStore: PinnedStore(dir: makeTestDir()),
                             prefs: MockPreferences(autoCommit: autoCommit))
    let mock = MockEngineDelegate()
    engine.delegate = mock
    return (engine, mock)
}

/// 比照 controller 的空白鍵流程。回傳 true＝吃掉，false＝放行（app 會收到空白）
private func pressSpace(_ engine: InputEngine) -> Bool {
    if engine.consumePendingSpace() { return true }
    if engine.composing.isEmpty { return false }
    engine.handleSpace()
    return true
}

private func type(_ s: String, _ engine: InputEngine) { for ch in s { engine.handleLetter(String(ch)) } }

func testAutoCommitEatsOneSpace() {
    let (engine, mock) = makeEngine(autoCommit: true)
    type("ab", engine)
    checkEqual(mock.commits, ["哈"], "滿碼自動送字")
    check(pressSpace(engine), "緊接的空白被吃掉")
    checkEqual(mock.commits, ["哈"], "被吃掉的空白不送出任何字")
}

func testAutoCommitSecondSpacePasses() {
    let (engine, _) = makeEngine(autoCommit: true)
    type("ab", engine)
    _ = pressSpace(engine)
    check(!pressSpace(engine), "第二次空白正常輸出")
}

func testAutoCommitOtherKeyClearsFlag() {
    let (engine, mock) = makeEngine(autoCommit: true)
    type("ab", engine)
    type("c", engine)
    check(pressSpace(engine), "空白送出組字")
    checkEqual(mock.commits, ["哈", "c"], "下一個字的空白沒有被吃掉")
    check(!pressSpace(engine), "之後的空白正常輸出")
}

func testAutoCommitOffSpaceUnchanged() {
    let (engine, mock) = makeEngine(autoCommit: false)
    type("ab", engine)
    check(mock.commits.isEmpty, "關閉時不自動送字")
    check(pressSpace(engine), "空白送字")
    checkEqual(mock.commits, ["哈"], "送出首選")
    check(!pressSpace(engine), "再按空白正常輸出")
}
