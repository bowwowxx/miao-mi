import Foundation

final class FakeText: TextAccess {
    var current: Result<TextSelection, TextAccessError> = .success(.init(pid: 1, text: "原文"))
    var pasted: [String] = [], clipboard: [String] = []
    func read(_ done: @escaping (Result<TextSelection, TextAccessError>) -> Void) { done(current) }
    func target(_ done: @escaping (Result<pid_t, TextAccessError>) -> Void) { done(current.map(\.pid)) }
    func paste(_ text: String) { pasted.append(text) }
    func copyToClipboard(_ text: String) { clipboard.append(text) }
}

private func makeFlow(_ text: FakeText, _ config: AIConfig = AIConfig()) -> (RewriteFlow, () -> [(String, AISource)], (Result<String, AIError>) -> Void) {
    var calls: [(String, AISource)] = [], reply: ((Result<String, AIError>) -> Void)?
    let path = makeTestDir() + "/ai.json"
    try! config.save(path: path)
    let flow = RewriteFlow(text: text, configPath: path) { input, config, done in
        calls.append((input, config.source)); reply = done; return nil
    }
    return (flow, { calls }, { reply?($0) })
}

func testRewriteFlowAccept() {
    let text = FakeText(), (flow, calls, reply) = makeFlow(text)
    var closed = 0
    flow.onClose = { closed += 1 }
    flow.begin()
    checkEqual(flow.state, .working, "處理中")
    checkEqual(calls().map(\.0), ["原文"], "送出選取的文字")
    flow.accept()
    checkEqual(closed, 0, "還沒有結果時不能確認")
    reply(.success("改好"))
    checkEqual(flow.state, .result("改好"), "顯示結果")
    check(text.pasted.isEmpty, "確認前不動原文")
    flow.accept()
    checkEqual(closed, 1, "先關閉預覽")
    checkEqual(text.pasted, ["改好"], "確認後才替換")
    check(text.clipboard.isEmpty, "不動剪貼簿")
    checkEqual(flow.state, .idle, "回到待命")
}

func testRewriteFlowTargetChanged() {
    let changed: [Result<TextSelection, TextAccessError>] = [
        .success(.init(pid: 2, text: "原文")), .success(.init(pid: 1, text: "別的")), .failure(.noSelection),
    ]
    for now in changed {
        let text = FakeText(), (flow, _, reply) = makeFlow(text)
        var notice = ""
        flow.onNotice = { notice = $0 }
        flow.begin(); reply(.success("改好"))
        text.current = now
        flow.accept()
        check(text.pasted.isEmpty, "app 或選取變了就不貼上")
        checkEqual(text.clipboard, ["改好"], "改放剪貼簿")
        check(notice.contains("剪貼簿"), "有提示")
    }
}

func testRewriteFlowCancel() {
    let text = FakeText(), (flow, calls, reply) = makeFlow(text)
    flow.begin(); flow.begin()
    checkEqual(calls().count, 1, "進行中不重複開始")
    flow.cancel()
    reply(.success("太晚了"))
    checkEqual(flow.state, .idle, "取消後忽略晚到的結果")
    check(text.pasted.isEmpty && text.clipboard.isEmpty, "取消不動任何東西")
    flow.begin()
    checkEqual(calls().count, 2, "取消後可以再開始")
}

func testRewriteFlowErrors() {
    let text = FakeText(), (flow, calls, reply) = makeFlow(text, AIConfig(source: .local))
    var notice = "", access = 0
    flow.onNotice = { notice = $0 }; flow.onNeedsPermission = { access += 1 }
    text.current = .failure(.noSelection)
    flow.begin()
    check(!notice.isEmpty && calls().isEmpty && flow.state == .idle, "沒選文字只提示")
    text.current = .failure(.noPermission)
    flow.begin()
    checkEqual(access, 1, "沒有權限時引導開啟")
    text.current = .success(.init(pid: 1, text: "原文"))
    flow.begin(); reply(.failure(.unreachable("GB10")))
    checkEqual(flow.state, .failed(.unreachable("GB10")), "連不到就停下")
    checkEqual(calls().map(\.1), [.local], "不自動改用雲端")
    flow.use(.claude)
    checkEqual(calls().map(\.1), [.local, .claude], "手動換來源後重試")
    checkEqual((try? AIConfig.load(path: flow.configPath))?.source, .claude, "記住選擇")
    reply(.success("好"))
    flow.retry()
    checkEqual(calls().count, 3, "重試")
    flow.cancel()
    try! "{壞".write(toFile: flow.configPath, atomically: true, encoding: .utf8)
    flow.begin()
    checkEqual(flow.state, .failed(.failed("設定檔 ai.json 格式錯誤")), "設定檔壞掉要說明")
    flow.use(.codex)
    checkEqual(try? String(contentsOfFile: flow.configPath, encoding: .utf8), "{壞", "不覆蓋壞掉的設定檔")
}
