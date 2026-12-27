import Foundation

/// 小幫手端：收到輸入法的訊號就在主執行緒呼叫 onSignal
final class HelperServer {
    private let path: String
    private let onSignal: (HelperLink.Signal) -> Void
    private var fd: Int32 = -1
    private var source: DispatchSourceRead?

    init(path: String, onSignal: @escaping (HelperLink.Signal) -> Void) {
        self.path = path
        self.onSignal = onSignal
    }

    /// 已有另一份在執行，或 socket 建不起來時回傳 false
    func start() -> Bool {
        guard var addr = HelperLink.address(path) else { return false }
        if let other = HelperLink.connect(path: path) { close(other); return false }
        let dir = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        guard chmod(dir, 0o700) == 0 else { return false }
        // 只清掉上次當掉留下的 socket，不碰其他檔案
        var info = stat()
        if lstat(path, &info) == 0 {
            guard info.st_mode & S_IFMT == S_IFSOCK else { return false }
            unlink(path)
        }
        fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0, chmod(path, 0o600) == 0, listen(fd, 4) == 0 else { close(fd); fd = -1; return false }
        let listening = fd
        let source = DispatchSource.makeReadSource(fileDescriptor: listening, queue: DispatchQueue(label: "miaomi.helper"))
        source.setEventHandler { [weak self] in self?.accept(listening) }
        source.setCancelHandler { close(listening) }
        source.resume()
        self.source = source
        return true
    }

    private func accept(_ listening: Int32) {
        let client = Darwin.accept(listening, nil, nil)
        guard client >= 0 else { return }
        defer { close(client) }
        HelperLink.configure(client)
        var uid = uid_t(), gid = gid_t()
        guard getpeereid(client, &uid, &gid) == 0, uid == getuid() else { return }
        var buffer = [UInt8](repeating: 0, count: 64)
        let n = recv(client, &buffer, buffer.count, 0)
        guard n > 0, let signal = HelperLink.Signal(rawValue: String(decoding: buffer[0..<n], as: UTF8.self)) else { return }
        _ = "ok".withCString { send(client, $0, 2, 0) }
        DispatchQueue.main.async { [onSignal] in onSignal(signal) }
    }

    func stop() {
        guard source != nil else { return }
        closeWithoutUnlink()
        unlink(path)
    }

    func closeWithoutUnlink() {
        source?.cancel()
        source = nil
        fd = -1
        usleep(20_000)   // 等佇列把 socket 關掉
    }
}
