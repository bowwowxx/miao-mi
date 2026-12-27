import AppKit
import Carbon.HIToolbox

/// 以模擬 ⌘C 取得選取的文字，失敗才用「輔助使用」讀到的內容：Obsidian 即時預覽這類編輯器，
/// 輔助使用可能只給畫面上的文字，⌘C 才有完整的 Markdown。替換一律模擬 ⌘V，原 app 的復原（⌘Z）才有效。
final class SystemTextAccess: TextAccess {
    private let pasteboard = NSPasteboard.general

    /// 等一下再讀：預覽視窗剛關閉時，鍵盤焦點還沒回到原 app，模擬的按鍵會送錯地方
    func read(_ done: @escaping (Result<TextSelection, TextAccessError>) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.readNow(done) }
    }

    func target(_ done: @escaping (Result<pid_t, TextAccessError>) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { done(self.targetNow()) }
    }

    private func targetNow() -> Result<pid_t, TextAccessError> {
        guard !IsSecureEventInputEnabled() else { return .failure(.secureInput) }
        guard AXIsProcessTrusted() else { return .failure(.noPermission) }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier, pid != getpid() else { return .failure(.noSelection) }
        return .success(pid)
    }

    private func readNow(_ done: @escaping (Result<TextSelection, TextAccessError>) -> Void) {
        let pid: pid_t
        switch targetNow() {
        case .failure(let error): done(.failure(error)); return
        case .success(let found): pid = found
        }
        // 確定沒有選取時不送 ⌘C，有些編輯器會因此複製整行
        let visible = selectedText(of: pid)
        guard visible != "" else { done(.failure(.noSelection)); return }
        copySelection { copied in
            guard let text = copied ?? visible else { done(.failure(.noSelection)); return }
            done(.success(.init(pid: pid, text: text)))
        }
    }

    /// nil＝這個 app 不支援；空字串＝確定沒有選取
    private func selectedText(of pid: pid_t) -> String? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value) == .success,
              let text = value as? String else { return nil }
        if !text.isEmpty { return text }
        // 有些 app 對有選取的內容也回傳空字串，要以選取範圍確認
        var range: CFTypeRef?
        var selected = CFRange()
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &range) == .success,
              let range, CFGetTypeID(range) == AXValueGetTypeID(),
              AXValueGetValue(range as! AXValue, .cfRange, &selected), selected.length == 0 else { return nil }
        return ""
    }

    private func copySelection(_ done: @escaping (String?) -> Void) {
        let snapshot = ClipboardSnapshot(pasteboard), before = pasteboard.changeCount
        press(kVK_ANSI_C)
        func poll(_ left: Int) {
            if pasteboard.changeCount != before {
                let text = pasteboard.string(forType: .string) ?? ""
                snapshot.restore(to: pasteboard)
                done(text.isEmpty ? nil : text)
            } else if left == 0 {
                done(nil)
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { poll(left - 1) }
            }
        }
        poll(20)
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
