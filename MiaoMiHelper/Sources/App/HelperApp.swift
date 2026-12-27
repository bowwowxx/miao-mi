import SwiftUI

/// 可接收鍵盤但不啟動 app，原 app 才會一直保持在最前面、選取範圍不變
private final class PreviewPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@main
final class HelperApp: NSObject, NSApplicationDelegate {
    private let flow = RewriteFlow(text: SystemTextAccess(), configPath: AppConstants.sharedDir + "/ai.json") {
        AIRewriter.rewrite($0, config: $1, completion: $2)
    }
    private var server: HelperServer?
    private var preview: PreviewPanel?
    private var settings: NSWindow?
    private var notice: NSPanel?

    static func main() {
        let app = NSApplication.shared, delegate = HelperApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.makeMenu()
        flow.onOpen = { [weak self] in self?.openPreview() }
        flow.onClose = { [weak self] in self?.preview?.orderOut(nil) }
        flow.onNotice = { [weak self] in self?.show($0) }
        flow.onNeedsPermission = { [weak self] in self?.openSettings() }
        let server = HelperServer(path: HelperLink.socketPath) { [weak self] in self?.flow.begin() }
        guard server.start() else { NSApp.terminate(nil); return }
        self.server = server
        if !AXIsProcessTrusted() { openSettings() }
    }

    /// 從 Finder 再開一次＝打開設定
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        flow.cancel()
        server?.stop()
    }

    private func openPreview() {
        let panel = preview ?? {
            let p = PreviewPanel(contentRect: .zero, styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.isMovableByWindowBackground = true
            p.isReleasedWhenClosed = false
            p.hidesOnDeactivate = false
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let host = NSHostingController(rootView: PreviewView(flow: flow))
            host.sizingOptions = .preferredContentSize
            p.contentViewController = host
            preview = p
            return p
        }()
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    private func openSettings() {
        let window = settings ?? {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(configPath: flow.configPath)))
            w.title = "喵米小幫手"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            settings = w
            return w
        }()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func show(_ text: String) {
        notice?.orderOut(nil)
        guard let screen = NSScreen.main else { return }
        let host = NSHostingView(rootView: Text(text).padding(.horizontal, 18).padding(.vertical, 10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10)))
        host.frame.size = host.fittingSize
        let p = NSPanel(contentRect: host.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .popUpMenu
        p.ignoresMouseEvents = true
        p.contentView = host
        p.setFrameOrigin(NSPoint(x: screen.frame.midX - host.frame.width / 2, y: screen.frame.midY + 60))
        p.orderFront(nil)
        notice = p
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            p.orderOut(nil)
            if self?.notice === p { self?.notice = nil }
        }
    }

    /// 沒有選單列的 app 也要有「編輯」選單，文字欄位才能用 ⌘C／⌘V
    private static func makeMenu() -> NSMenu {
        let edit = NSMenu(title: "編輯")
        edit.addItem(withTitle: "剪下", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "拷貝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "貼上", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全選", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu(), item = NSMenuItem()
        item.submenu = edit
        main.addItem(NSMenuItem())
        main.addItem(item)
        return main
    }
}
