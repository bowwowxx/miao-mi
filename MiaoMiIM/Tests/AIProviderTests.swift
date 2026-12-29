import Foundation

private func script(_ body: String) -> String {
    let path = makeTestDir() + "/fake"
    try! ("#!/bin/bash\n" + body + "\n").write(toFile: path, atomically: true, encoding: .utf8)
    try! FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
    return path
}

private func wait(_ start: (@escaping (Result<String, AIError>) -> Void) -> AIJob?) -> Result<String, AIError>? {
    var result: Result<String, AIError>?
    let job = start { result = $0 }
    let end = Date() + 8
    while result == nil && Date() < end { RunLoop.main.run(until: Date() + 0.01) }
    _ = job
    return result
}

private func run(_ config: AIConfig, _ text: String = "原文") -> Result<String, AIError>? {
    wait { AIRewriter.run(.rewrite, text, config: config, session: stubSession, completion: $0) }
}

private func claude(_ body: String, timeout: Double = 5) -> AIConfig {
    AIConfig(source: .claude, timeout: timeout, claudePath: script(body))
}

func testAIConfig() {
    let path = makeTestDir() + "/ai.json"
    checkEqual(try? AIConfig.load(path: path), AIConfig(), "沒有設定檔時用預設值")
    checkEqual(AIConfig().source, .claude, "預設 Claude")
    checkEqual(AIConfig().localURL, "", "程式不寫死自架模型的位址")
    var c = AIConfig(); c.source = .local; c.localURL = "http://x:1/v1"
    try! c.save(path: path)
    checkEqual(try? AIConfig.load(path: path), c, "存取一致")
    try! #"{"source":"codex"}"#.write(toFile: path, atomically: true, encoding: .utf8)
    checkEqual((try? AIConfig.load(path: path))?.source, .codex, "缺少的欄位用預設值")
    try! "{壞".write(toFile: path, atomically: true, encoding: .utf8)
    check((try? AIConfig.load(path: path)) == nil, "壞檔要回報，不當成預設值")
}

func testAIFollowsCLIModel() {
    let old = CLISettings.home, home = makeTestDir()
    CLISettings.home = home
    defer { CLISettings.home = old }
    let args = script(#"echo "$@""#)
    var c = AIConfig(source: .claude, claudePath: args), x = AIConfig(source: .codex, codexPath: args)
    func out(_ c: AIConfig) -> String { if case .success(let s)? = run(c) { return s }; return "失敗" }
    check(!out(c).contains("--model") && !out(x).contains(" -m "), "沒有設定檔時不指定模型")

    for d in ["/.claude", "/.codex"] { try! FileManager.default.createDirectory(atPath: home + d, withIntermediateDirectories: true) }
    let claude = home + "/.claude/settings.json", codex = home + "/.codex/config.toml"
    try! #"{"model":"opus"}"#.write(toFile: claude, atomically: true, encoding: .utf8)
    try! "# model = \"舊的\"\nmodel_provider = \"p\"\nmodel = \"m-1\" # 註解\n[profiles.a]\nmodel = \"m-2\"\n".write(toFile: codex, atomically: true, encoding: .utf8)
    check(out(c).contains("--model opus"), "留空時照 Claude Code 的模型")
    check(out(x).contains("-m m-1"), "留空時照 Codex 的模型，不拿其他設定組的")
    c.claudeModel = "haiku"; x.codexModel = "m-3"
    check(out(c).contains("--model haiku") && out(x).contains("-m m-3"), "有填就用填的")

    try! "{壞".write(toFile: claude, atomically: true, encoding: .utf8)
    try! "[profiles.a]\nmodel = \"m-2\"\n".write(toFile: codex, atomically: true, encoding: .utf8)
    checkEqual(CLISettings.claudeModel + CLISettings.codexModel, "", "壞檔或沒寫模型就不指定")
}

func testAIFindCommand() {
    let dir = makeTestDir(), real = script("true")
    try! FileManager.default.createSymbolicLink(atPath: dir + "/claude", withDestinationPath: real)
    checkEqual(AIRewriter.findCommand("claude", configured: "", in: ["/nope", dir]), dir + "/claude", "自動尋找")
    checkEqual(AIRewriter.findCommand("claude", configured: real, in: []), real, "指定的路徑優先")
    check(AIRewriter.findCommand("claude", configured: "/nope/claude", in: [dir]) == nil, "指定的路徑不存在就回報，不偷換")
}

func testAIProcess() {
    checkEqual(run(claude("cat; echo; echo")), .success("原文"), "文字由 stdin 傳入，去掉結尾換行")
    checkEqual(run(claude("cat"), "  原文\n"), .success("  原文\n"), "保留原文頭尾的空白")
    let long = String(repeating: "長", count: 19_000)
    checkEqual(run(claude("cat"), long), .success(long), "長文字不會卡住")
    checkEqual(run(claude("cat"), String(repeating: "長", count: 20_001)), .failure(.tooLong), "太長")
    checkEqual(run(claude("exit 0")), .failure(.empty), "沒有結果")
    checkEqual(run(claude("echo 'Please run /login'; exit 1")), .failure(.notLoggedIn("claude")), "沒登入")
    checkEqual(run(claude("echo 壞了 >&2; exit 3")), .failure(.failed("壞了")), "其他錯誤附上訊息")
    let t = Date()
    checkEqual(run(claude("sleep 30", timeout: 0.3)), .failure(.timeout), "逾時")
    check(Date().timeIntervalSince(t) < 2, "逾時立即回報")
    let args = script(#"printf '%s\n' "$@"; pwd; ls -A"#)
    for c in [AIConfig(source: .claude, claudePath: args), AIConfig(source: .codex, codexPath: args)] {
        guard case .success(let out)? = run(c, "機密內容") else { check(false, "應該成功"); continue }
        check(!out.contains("機密內容"), "\(c.source) 的指令參數不含文字")
        check(!out.contains("MiaoMi"), "\(c.source) 在空資料夾執行")
    }
    let missing = AIConfig(source: .codex, codexPath: "/nope/codex")
    checkEqual(run(missing), .failure(.notInstalled("codex")), "沒安裝")
}

func testAIProcessCancel() {
    let mark = makeTestDir() + "/done"
    var called = false
    let job = AIRewriter.run(.rewrite, "x", config: claude("sleep 0.5; touch '\(mark)'"), session: stubSession) { _ in called = true }
    RunLoop.main.run(until: Date() + 0.1)
    job?.cancel()
    RunLoop.main.run(until: Date() + 0.8)
    check(!called, "取消後不回呼")
    check(!FileManager.default.fileExists(atPath: mark), "取消後指令已停止")
}

private final class StubHTTP: URLProtocol {
    static var status = 200, body = "", error: URLError?, url: URL?, sent: [String: Any] = [:]
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.url = request.url
        if let s = request.httpBodyStream {
            s.open(); var d = Data(), b = [UInt8](repeating: 0, count: 4096)
            while case let n = s.read(&b, maxLength: 4096), n > 0 { d.append(contentsOf: b[0..<n]) }
            Self.sent = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
        }
        if let e = Self.error { client?.urlProtocol(self, didFailWithError: e); return }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
private let stubSession: URLSession = {
    let c = URLSessionConfiguration.ephemeral
    c.protocolClasses = [StubHTTP.self]
    return URLSession(configuration: c)
}()

func testAILocalModel() {
    var c = AIConfig(source: .local)
    checkEqual(run(c), .failure(.notConfigured("GB10")), "沒設位址")
    c.localURL = "http://box:8888/v1/"; c.localModel = "m"
    StubHTTP.body = #"{"choices":[{"message":{"content":"<think>想一下</think>\n改好了\n"}}]}"#
    checkEqual(run(c), .success("改好了"), "取出結果並去掉思考內容")
    checkEqual(StubHTTP.url?.absoluteString, "http://box:8888/v1/chat/completions", "位址結尾的斜線不影響")
    checkEqual(StubHTTP.sent["model"] as? String, "m", "送出模型名稱")
    checkEqual((StubHTTP.sent["messages"] as? [[String: String]])?.last?["content"], "原文", "送出文字")
    StubHTTP.status = 500; StubHTTP.body = "爆了"
    checkEqual(run(c), .failure(.failed("HTTP 500：爆了")), "伺服器錯誤")
    StubHTTP.status = 200
    checkEqual(run(c), .failure(.failed("看不懂回應")), "格式不對")
    StubHTTP.error = URLError(.cannotConnectToHost)
    checkEqual(run(c), .failure(.unreachable("GB10")), "連不到")
    StubHTTP.error = URLError(.timedOut)
    checkEqual(run(c), .failure(.timeout), "逾時")
    StubHTTP.error = nil
}
