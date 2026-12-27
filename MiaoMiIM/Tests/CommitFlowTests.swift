import Foundation

private func makeFlow(_ text: FakeText, source: AISource = .claude) -> (CommitFlow, () -> [String], (Result<String, AIError>) -> Void) {
    var calls: [String] = [], reply: ((Result<String, AIError>) -> Void)?
    let path = makeTestDir() + "/ai.json"
    try! AIConfig(source: source).save(path: path)
    let flow = CommitFlow(text: text, configPath: path) { input, _, done in calls.append(input); reply = done; return nil }
    return (flow, { calls }, { reply?($0) })
}

func testCommitMessageCleanup() {
    checkEqual(CommitFlow.clean("fix: correct area\n"), "fix: correct area", "去掉換行，貼到終端機才不會直接執行")
    checkEqual(CommitFlow.clean("```\nfix: a\n```"), "fix: a", "去掉程式碼區塊")
    checkEqual(CommitFlow.clean("\"fix: a\""), "fix: a", "去掉外層引號")
    checkEqual(CommitFlow.clean("`fix: a`"), "fix: a", "去掉外層反引號")
    checkEqual(CommitFlow.clean("fix: use `max_size`"), "fix: use `max_size`", "內文的反引號保留")
    checkEqual(CommitFlow.clean("fix: a\n\n- more"), "fix: a", "只取第一行")
    checkEqual(CommitFlow.clean("fix: a\u{1b}[31m\rrm\tb"), "fix: a[31mrm b", "去掉控制字元")
    checkEqual(CommitFlow.clean(" \n"), "", "空白")
}

/// 貼進 shell 後，說明裡的任何字元都不能被當成指令
func testCommitCommandQuoting() {
    for m in ["fix: don't crash", "fix: $(touch /tmp/x) `id` \"q\" !! \\ $HOME", "feat: 中文"] {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-fc", "git() { printf '%s|%s|%s' \"$1\" \"$2\" \"$3\"; }; " + CommitFlow.command(m)]
        p.standardOutput = out
        try! p.run(); p.waitUntilExit()
        checkEqual(String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self), "commit|-am|" + m, "shell 收到的說明一字不差")
    }
}

func testCommitFlow() {
    for whole in [false, true] {
        let text = FakeText(), (flow, calls, reply) = makeFlow(text)
        var closed = 0
        flow.onClose = { closed += 1 }
        flow.begin()
        checkEqual(flow.state, .editing, "先顯示輸入框")
        flow.input = "  "; flow.submit()
        check(calls().isEmpty, "空白不送出")
        flow.input = " 修正面積 "; flow.submit()
        checkEqual(calls(), ["修正面積"], "送出說明")
        flow.accept(wholeCommand: whole)
        check(text.pasted.isEmpty, "還沒有結果時不能貼")
        reply(.success("fix: correct area\n"))
        checkEqual(flow.state, .result("fix: correct area"), "顯示結果")
        flow.accept(wholeCommand: whole)
        checkEqual(text.pasted, [whole ? "git commit -am 'fix: correct area'" : "fix: correct area"], "貼上")
        checkEqual(closed, 1, "關閉視窗")
        checkEqual(flow.input, "", "不留下內容")
    }
}

func testCommitFlowGuards() {
    let text = FakeText(), (flow, calls, reply) = makeFlow(text)
    var notice = "", access = 0
    flow.onNotice = { notice = $0 }; flow.onNeedsPermission = { access += 1 }
    text.current = .failure(.noPermission); flow.begin()
    check(access == 1 && flow.state == .idle, "沒有權限時引導開啟")
    text.current = .failure(.secureInput); flow.begin()
    check(!notice.isEmpty && flow.state == .idle, "密碼輸入中不開啟")

    text.current = .success(.init(pid: 1, text: "")); flow.begin()
    flow.input = "甲"; flow.submit(); flow.edit()
    checkEqual(flow.state, .editing, "可以回去修改")
    checkEqual(flow.input, "甲", "保留打好的字")
    reply(.success("fix: late"))
    checkEqual(flow.state, .editing, "忽略晚到的結果")
    flow.submit(); reply(.success("```\n```"))
    checkEqual(flow.state, .failed(.empty), "清理後沒有內容")
    flow.submit(); reply(.success("fix: a"))
    checkEqual(calls().count, 3, "可以重寫")
    text.current = .success(.init(pid: 2, text: ""))
    flow.accept(wholeCommand: false)
    check(text.pasted.isEmpty && text.clipboard == ["fix: a"] && notice.contains("剪貼簿"), "換了 app 就只放剪貼簿")

    flow.begin(); flow.input = "乙"; flow.cancel()
    check(flow.state == .idle && flow.input.isEmpty, "取消後清空")
}
