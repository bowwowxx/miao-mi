import AppKit
import Carbon.HIToolbox

/// 貼上一律模擬 ⌘V，原 app 的復原（⌘Z）才有效。
final class SystemTextAccess: TextAccess {
    private let pasteboard = NSPasteboard.general

    /// 等一下再確認：小幫手視窗剛關閉時，鍵盤焦點還沒回到原 app，模擬的按鍵會送錯地方
    func target(_ done: @escaping (Result<pid_t, TextAccessError>) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { done(self.targetNow()) }
    }

    private func targetNow() -> Result<pid_t, TextAccessError> {
        guard !IsSecureEventInputEnabled() else { return .failure(.secureInput) }
        guard AXIsProcessTrusted() else { return .failure(.noPermission) }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, pid != getpid() else { return .failure(.noTarget) }
        return .success(pid)
    }

    func paste(_ text: String) {
        let snapshot = ClipboardSnapshot(pasteboard)
        ClipboardSnapshot.put(text, on: pasteboard)
        let mine = pasteboard.changeCount
        press(kVK_ANSI_V)
        // 原 app 讀取剪貼簿需要時間；期間使用者若又複製了別的東西就不還原
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [pasteboard] in
            if pasteboard.changeCount == mine { snapshot.restore(to: pasteboard) }
        }
    }

    func copyToClipboard(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private func press(_ key: Int) {
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: down)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }
}
