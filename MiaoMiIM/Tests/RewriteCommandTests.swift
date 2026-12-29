import AppKit

private func makeAIEngine() -> (InputEngine, MockEngineDelegate) {
    let engine = InputEngine(cinTable: CINTable(), pinnedStore: PinnedStore(dir: makeTestDir()), prefs: MockPreferences())
    let mock = MockEngineDelegate()
    engine.delegate = mock
    return (engine, mock)
}

func testRewriteCommand() {
    for confirm in ["space", "enter"] {
        let (engine, mock) = makeAIEngine()
        for ch in ",,ai" { engine.handleLetter(String(ch)) }
        check(mock.helperRequests.isEmpty, "還沒確認")
        if confirm == "space" { engine.handleSpace() } else { engine.handleEnter() }
        checkEqual(mock.helperRequests, [.rewrite], "\(confirm) 送出 ,,AI")
        check(mock.commits.isEmpty && mock.toasts.isEmpty, "不送出任何文字，也不是未知命令")
        checkEqual(engine.composing, "", "結束組字")
    }
}

func testCommitCommand() {
    let (engine, mock) = makeAIEngine()
    for ch in ",,cm" { engine.handleLetter(String(ch)) }
    engine.handleSpace()
    checkEqual(mock.helperRequests, [.commit], ",,CM")
    for ch in ",,sh" { engine.handleLetter(String(ch)) }
    engine.handleSpace()
    checkEqual(mock.helperRequests, [.commit, .shell], ",,SH")
    for cmd in [",,re", ",,mi"] { for ch in cmd { engine.handleLetter(String(ch)) }; engine.handleSpace() }
    checkEqual(mock.helperRequests.suffix(2), [.reply, .chat], ",,RE 與 ,,MI")
    check(mock.commits.isEmpty && mock.toasts.isEmpty, "不送出任何文字")
}

/// 組字會取代選取的文字，所以 ,,AI 打完之前不能寫進文件
func testRewriteKeepsSelection() {
    for s in [",", ",,", ",,a", ",,ai", ",,pin"] { check(InputEngine.keepsSelection(s), "\(s) 不寫進文件") }
    for s in ["", ",a", "a", "a,", "PIN:", "a,,"] { check(!InputEngine.keepsSelection(s), "\(s) 照常組字") }
}

func testClipboardSnapshot() {
    let pb = NSPasteboard(name: .init("miaomi-test-" + UUID().uuidString))
    defer { pb.releaseGlobally() }
    let a = NSPasteboardItem(), b = NSPasteboardItem()
    a.setString("原本的文字", forType: .string)
    a.setString("<b>原本</b>", forType: .html)
    b.setData(Data([1, 2, 3]), forType: .png)
    pb.clearContents(); pb.writeObjects([a, b])
    let snapshot = ClipboardSnapshot(pb)
    ClipboardSnapshot.put("AI 結果", on: pb)
    checkEqual(pb.string(forType: .string), "AI 結果", "暫時放入結果")
    check(pb.types?.contains(ClipboardSnapshot.transient) == true, "標記為暫存，剪貼簿管理工具不該收錄")
    snapshot.restore(to: pb)
    checkEqual(pb.pasteboardItems?.count, 2, "項目數不變")
    checkEqual(pb.pasteboardItems?[0].string(forType: .html), "<b>原本</b>", "所有格式都還原")
    checkEqual(pb.pasteboardItems?[1].data(forType: .png), Data([1, 2, 3]), "圖片也還原")
    pb.clearContents()
    let empty = ClipboardSnapshot(pb)
    ClipboardSnapshot.put("x", on: pb)
    empty.restore(to: pb)
    check(pb.string(forType: .string) == nil, "原本是空的就清空")
}
