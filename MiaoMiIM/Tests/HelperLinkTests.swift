import Foundation

/// socket 路徑上限約 104 bytes，測試資料夾太長，改用 /tmp
private func socketPath() -> String { "/tmp/mmt-\(UUID().uuidString.prefix(8))/h.sock" }
private func pump(_ s: Double = 0.2) { RunLoop.main.run(until: Date() + s) }

func testHelperLink() {
    let path = socketPath()
    defer { try? FileManager.default.removeItem(atPath: (path as NSString).deletingLastPathComponent) }
    check(!HelperLink.send(path: path), "小幫手沒開")
    var count = 0
    let server = HelperServer(path: path) { count += 1 }
    check(server.start(), "啟動")
    check(HelperLink.send(path: path), "送出訊號")
    pump()
    checkEqual(count, 1, "收到一次")

    let fm = FileManager.default
    checkEqual((try? fm.attributesOfItem(atPath: path))?[.posixPermissions] as? Int, 0o600, "socket 只有本人可用")
    checkEqual((try? fm.attributesOfItem(atPath: (path as NSString).deletingLastPathComponent))?[.posixPermissions] as? Int, 0o700, "資料夾只有本人可用")

    check(!HelperServer(path: path) {}.start(), "已有一份在執行時不重複啟動")
    check(HelperLink.send(path: path), "原本那份不受影響")
    check(!HelperLink.send(path: path, message: "亂七八糟"), "不認得的訊號不回應")
    pump()
    checkEqual(count, 2, "不認得的訊號不觸發")

    server.stop()
    check(!HelperLink.send(path: path), "關閉後送不到")
    fm.createFile(atPath: path, contents: nil)
    check(!HelperServer(path: path) {}.start(), "不覆蓋不是 socket 的檔案")
    try? fm.removeItem(atPath: path)
}

func testHelperLinkStaleSocket() {
    let path = socketPath()
    defer { try? FileManager.default.removeItem(atPath: (path as NSString).deletingLastPathComponent) }
    let old = HelperServer(path: path) {}
    check(old.start(), "啟動")
    old.closeWithoutUnlink()
    check(FileManager.default.fileExists(atPath: path), "模擬當掉後留下的 socket")
    let again = HelperServer(path: path) {}
    check(again.start(), "能重新啟動")
    again.stop()
    check(!HelperServer(path: "/tmp/" + String(repeating: "x", count: 120)) {}.start(), "路徑太長時失敗，不閃退")
}
