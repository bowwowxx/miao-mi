import Foundation

/// 輸入法 → 喵米小幫手的本機 Unix socket。只送「要做什麼」，不含任何文字（鐵律 R3、R4）。
enum HelperLink {
    enum Signal: String { case rewrite, commit, shell, reply, chat }

    static var socketPath: String { AppConstants.sharedDir + "/helper/ai.sock" }

    /// 會等回應（最多 1 秒），不可在按鍵路徑上直接呼叫。小幫手沒開或不認得訊號時回傳 false。
    static func send(_ signal: Signal, path: String = socketPath) -> Bool { send(raw: signal.rawValue, path: path) }

    static func send(raw message: String, path: String) -> Bool {
        guard let fd = connect(path: path) else { return false }
        defer { close(fd) }
        let sent = message.withCString { Darwin.send(fd, $0, strlen($0), 0) }
        guard sent == message.utf8.count else { return false }
        shutdown(fd, SHUT_WR)
        var reply = [UInt8](repeating: 0, count: 2)
        return recv(fd, &reply, 2, MSG_WAITALL) == 2 && reply == Array("ok".utf8)
    }

    static func connect(path: String) -> Int32? {
        guard var addr = address(path) else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        configure(fd)
        let r = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard r == 0 else { close(fd); return nil }
        return fd
    }

    /// 收發最多等 1 秒；對方提早關閉時不能讓整個程序因 SIGPIPE 結束
    static func configure(_ fd: Int32) {
        var on: Int32 = 1, limit = timeval(tv_sec: 1, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
    }

    /// 路徑超過系統上限時回傳 nil
    static func address(_ path: String) -> sockaddr_un? {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: bytes) }
        return addr
    }
}
