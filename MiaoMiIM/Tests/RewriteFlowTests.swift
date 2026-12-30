import AppKit

final class FakeText: TextAccess {
    var current: Result<pid_t, TextAccessError> = .success(1)
    var pasted: [String] = [], clipboard: [String] = []
    func target(_ done: @escaping (Result<pid_t, TextAccessError>) -> Void) { done(current) }
    func paste(_ text: String) { pasted.append(text) }
    func copyToClipboard(_ text: String) { clipboard.append(text) }
}

private final class Bench {
    let pb = NSPasteboard(name: .init("miaomi-test-" + UUID().uuidString)), path = makeTestDir() + "/ai.json"
    var sent: [(String, AISource)] = [], reply: ((Result<String, AIError>) -> Void)?, opened = 0, closed = 0
    lazy var flow = RewriteFlow(configPath: path, pasteboard: pb) { [unowned self] s, c, done in sent.append((s, c.source)); reply = done; return nil }

    init(_ config: AIConfig = AIConfig()) {
        try! config.save(path: path)
        pb.clearContents()
        flow.onOpen = { [unowned self] in opened += 1 }
        flow.onClose = { [unowned self] in closed += 1 }
    }
    deinit { pb.releaseGlobally() }

    func copy(_ s: String) { pb.clearContents(); pb.setString(s, forType: .string) }
}

func testRewriteFlowClipboard() {
    let b = Bench(), flow = b.flow
    flow.begin()
    check(flow.state == .editing && flow.old.isEmpty && b.opened == 1, "沒有複製就開空白視窗")
    flow.submit(); check(b.sent.isEmpty, "空白不送出")
    flow.close()
    b.copy(" \n"); flow.begin(); checkEqual(flow.old, "", "只有空白不帶入"); flow.close()
    b.copy("第一份"); flow.begin()
    check(flow.old == "第一份" && flow.new.isEmpty && b.sent.isEmpty, "帶入上框，但不自動送出")
    flow.old = "改到一半"; b.copy("別的"); flow.begin()
    check(flow.old == "改到一半" && b.opened == 4, "開著時再打 ,,AI 只叫回視窗，不動文字")
    flow.close(); flow.begin()
    checkEqual(flow.old, "別的", "開著時另外複製的，下次帶入")
    flow.close(); flow.begin(); checkEqual(flow.old, "", "同一份只帶入一次")
    flow.new = "完成的文字"; flow.copy(flow.new); flow.new = "又改了"
    checkEqual(b.pb.string(forType: .string), "完成的文字", "複製全文")
    flow.close(); flow.begin(); checkEqual(flow.old, "", "用圖示複製的成品不會又帶進來")
    flow.new = "前面，選取的部分"; b.copy("選取的部分")
    flow.close(); flow.begin(); checkEqual(flow.old, "", "選取複製的成品也不會")
    flow.close()
    let secret = NSPasteboardItem()
    secret.setString("密碼", forType: .string); secret.setString("", forType: .init("org.nspasteboard.ConcealedType"))
    b.pb.clearContents(); b.pb.writeObjects([secret])
    flow.begin(); checkEqual(flow.old, "", "標記為機密的不讀")
}

func testRewriteFlowRounds() {
    let b = Bench(), flow = b.flow
    flow.begin(); flow.old = "原文"; flow.tone = .formal
    flow.submit(); flow.submit()
    check(b.sent.count == 1 && flow.state == .working, "處理中不重複送")
    check(b.sent[0].0.contains("正式") && b.sent[0].0.hasSuffix("原文"), "帶語氣，文字放最後")
    b.reply?(.success("第一版\n第二行\n"))
    check(flow.state == .editing && flow.old == "原文" && flow.new == "第一版\n第二行", "上面是舊的，下面是新的，保留多行")
    flow.new = "第一版，我改過"; flow.submit()
    check(b.sent.count == 2 && b.sent[1].0.hasSuffix("第一版，我改過"), "改過下框再送")
    b.reply?(.success("第二版"))
    check(flow.old == "原文" && flow.new == "第二版", "再送只送下框，上框不動")
    flow.new = " "; flow.submit(); checkEqual(b.sent.count, 2, "下框清成空白就不送，不會改送上框")
    checkEqual(b.closed, 0, "不會自己關閉")
    flow.clear(); check(flow.old.isEmpty && flow.new.isEmpty && !flow.polished, "清空兩框，從頭開始")
    flow.old = "```\ncode\n```"; flow.submit(); b.reply?(.success("```\ncode\n```"))
    checkEqual(flow.new, "```\ncode\n```", "原文就是程式碼區塊時保留")
}

func testRewriteFlowStopAndClose() {
    let b = Bench(), flow = b.flow
    flow.begin(); flow.old = "原文"; flow.submit()
    flow.clear(); checkEqual(flow.old, "原文", "處理中不能清空")
    flow.stop(); b.reply?(.success("晚到"))
    check(flow.state == .editing && flow.old == "原文" && flow.new.isEmpty, "停止後文字不變，忽略晚到的結果")
    flow.submit(); flow.close(); b.reply?(.success("晚到"))
    check(flow.state == .closed && flow.old.isEmpty && flow.new.isEmpty && b.closed == 1, "關閉後不留內容")
}

func testRewriteFlowErrors() {
    let b = Bench(AIConfig(source: .local)), flow = b.flow
    flow.begin(); flow.old = "原文"; flow.submit(); b.reply?(.success("結果")); flow.submit()
    b.reply?(.failure(.unreachable("GB10")))
    check(flow.state == .failed(.unreachable("GB10")) && flow.old == "原文" && flow.new == "結果", "失敗時兩框都不變")
    checkEqual(b.sent.map(\.1), [.local, .local], "不自動改用雲端")
    flow.use(.claude); checkEqual(b.sent.count, 2, "換來源不會自動送出")
    checkEqual((try? AIConfig.load(path: b.path))?.source, .claude, "記住選擇")
    flow.submit(); checkEqual(b.sent.map(\.1), [.local, .local, .claude], "失敗後可以直接重送")
    b.reply?(.success("\u{1b}")); check(flow.state == .failed(.empty) && flow.new == "結果", "空的結果不會清掉文字")
    try! "{壞".write(toFile: b.path, atomically: true, encoding: .utf8)
    flow.submit(); checkEqual(flow.state, .failed(.failed("設定檔 ai.json 格式錯誤")), "設定檔壞掉要說明")
    flow.use(.codex); checkEqual(try? String(contentsOfFile: b.path, encoding: .utf8), "{壞", "不覆蓋壞掉的設定檔")
}

func testPlainText() {
    checkEqual(PlainText.clean("```\n好的\r\n\t👨‍👩‍👧\u{1b}\n```\n"), "好的\n\t👨‍👩‍👧", "去掉程式碼區塊與控制字元，保留換行、Tab 與表情")
}
