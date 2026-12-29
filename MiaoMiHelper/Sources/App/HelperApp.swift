import SwiftUI

/// 可接收鍵盤但不啟動 app，原 app 才會一直保持在最前面、選取範圍不變
private final class PreviewPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@main
final class HelperApp: NSObject, NSApplicationDelegate {
    private static let access = SystemTextAccess()
    private let configPath = AppConstants.sharedDir + "/ai.json"
    private lazy var flow = RewriteFlow(text: Self.access, configPath: configPath) {
        AIRewriter.run(.rewrite, $0, config: $1, completion: $2)
    }
    private lazy var commitFlow = CommitFlow(text: Self.access, configPath: configPath) {
        AIRewriter.run(.commit, $0, config: $1, completion: $2)
    }
    private lazy var shellFlow = CommitFlow(text: Self.access, configPath: configPath, command: ",,SH", clean: ShellAnswer.clean) {
        AIRewriter.run(.shell, $0, config: $1, completion: $2)
    }
    private let draft = ReplyDraft()
    private lazy var replyFlow = CommitFlow(text: Self.access, configPath: configPath, command: ",,RE", clean: ReplyDraft.clean,
                                            compose: { [draft] in draft.compose($0) }) {
        AIRewriter.run(.reply, $0, config: $1, completion: $2)
    }
    private lazy var chatFlow = ChatFlow(configPath: configPath) { AIRewriter.run(.chat, $0, config: $1, completion: $2) }
    private var server: HelperServer?
    private lazy var preview = Self.makePanel(PreviewView(flow: flow))
    private lazy var commitPanel = Self.makePanel(CommitView(flow: commitFlow))
    private lazy var shellPanel = Self.makePanel(ShellView(flow: shellFlow))
    private lazy var replyPanel = Self.makePanel(ReplyView(flow: replyFlow, draft: draft))
    private lazy var chatPanel = Self.makePanel(ChatView(flow: chatFlow))
    private var settings: NSWindow?
    private var notice: NSPanel?

    static func main() {
        let app = NSApplication.shared, delegate = HelperApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.makeMenu()
        flow.onOpen = { [weak self] in self?.open(\.preview) }
        flow.onClose = { [weak self] in self?.preview.orderOut(nil) }
        flow.onNotice = { [weak self] in self?.show($0) }
        flow.onNeedsPermission = { [weak self] in self?.openSettings() }
        commitFlow.onOpen = { [weak self] in self?.open(\.commitPanel) }
        commitFlow.onClose = { [weak self] in self?.commitPanel.orderOut(nil) }
        commitFlow.onNotice = { [weak self] in self?.show($0) }
        commitFlow.onNeedsPermission = { [weak self] in self?.openSettings() }
        shellFlow.onOpen = { [weak self] in self?.open(\.shellPanel) }
        shellFlow.onClose = { [weak self] in self?.shellPanel.orderOut(nil) }
        shellFlow.onNotice = { [weak self] in self?.show($0) }
        shellFlow.onNeedsPermission = { [weak self] in self?.openSettings() }
        replyFlow.onOpen = { [weak self] in
            guard let self else { return }
            if draft.load(from: .general) { open(\.replyPanel) } else {
                replyFlow.cancel()
                show("先複製對方的訊息，再打 ,,RE")
            }
        }
        replyFlow.onClose = { [weak self] in self?.replyPanel.orderOut(nil); self?.draft.clear() }
        replyFlow.onNotice = { [weak self] in self?.show($0) }
        replyFlow.onNeedsPermission = { [weak self] in self?.openSettings() }
        chatFlow.onOpen = { [weak self] in self?.open(\.chatPanel) }
        chatFlow.onClose = { [weak self] in self?.chatPanel.orderOut(nil) }
        let server = HelperServer(path: HelperLink.socketPath) { [weak self] signal in
            // 一次只開一個視窗
            guard let self, flow.state == .idle, commitFlow.state == .idle, shellFlow.state == .idle,
                  replyFlow.state == .idle, chatFlow.state == .closed else { return }
            switch signal {
            case .rewrite: flow.begin()
            case .commit:  commitFlow.begin()
            case .shell:   shellFlow.begin()
            case .reply:   replyFlow.begin()
            case .chat:    chatFlow.begin()
            }
        }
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
        commitFlow.cancel()
        shellFlow.cancel()
        replyFlow.cancel()
        chatFlow.close()
        server?.stop()
    }

    private static func makePanel(_ view: some View) -> PreviewPanel {
        let p = PreviewPanel(contentRect: .zero, styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = true
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let host = NSHostingController(rootView: view)
        host.sizingOptions = .preferredContentSize
        host.safeAreaRegions = []   // 標題列是透明的，不必在上方留空
        p.contentViewController = host
        return p
    }

    private func open(_ panel: KeyPath<HelperApp, PreviewPanel>) {
        self[keyPath: panel].center()
        self[keyPath: panel].makeKeyAndOrderFront(nil)
    }

    private func openSettings() {
        let window = settings ?? {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(configPath: configPath)))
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
