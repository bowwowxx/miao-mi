import AppKit

/// 選字窗旁的貓娘。純裝飾：獨立視窗，不搶焦點、不接收滑鼠，圖片載入失敗就不顯示。
/// 顯示工作都排到主執行緒的下一輪，不佔用按鍵處理的時間（鐵律 R2）。
final class CandidateMascot {
    static let shared = CandidateMascot()

    private static let size: CGFloat = 56
    /// 選字窗關閉後的停留時間。每次送字都會關閉選字窗，立刻收掉會一直閃
    private static let lingerCursor: TimeInterval = 1.5
    private static let lingerFixed: TimeInterval = 20
    private static let bubbleTime: TimeInterval = 2

    private lazy var images = Self.loadImages(dir: (Bundle.main.resourcePath ?? "") + "/mascot")
    private let imageView = NSImageView()
    private lazy var window: NSPanel = makeWindow()
    private var mood = MascotMood()
    private var timer: Timer?
    private var panelOpen = false
    private var shown = false
    private var hideAt: Date?
    private let bubble = MascotBubble()
    private var speech: (face: MascotMood.Face, until: Date)?
    /// 最近一次貼著選字窗的位置，泡泡依此避開選字窗
    private var spot: (panel: CGRect, bounds: CGRect, growUp: Bool)?
    /// 收起後，先前排入但還沒執行的顯示工作一律作廢
    private var generation = 0

    /// 缺任何一張或無法解碼時回傳 nil
    static func loadImages(dir: String) -> [MascotMood.Face: NSImage]? {
        var result: [MascotMood.Face: NSImage] = [:]
        for face in MascotMood.Face.allCases {
            guard let image = NSImage(contentsOfFile: "\(dir)/\(face.rawValue).png"), image.isValid else { return nil }
            result[face] = image
        }
        return result
    }

    private func makeWindow() -> NSPanel {
        let w = NSPanel(contentRect: NSRect(x: 0, y: 0, width: Self.size, height: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        w.level = .popUpMenu
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.isReleasedWhenClosed = false
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.setAccessibilityElement(false)
        w.contentView = imageView
        return w
    }

    /// 選字窗更新了（＝一次按鍵）
    func follow(_ panel: CandidatePanel) {
        let gen = generation
        DispatchQueue.main.async { [self] in
            guard gen == generation, images != nil else { return }
            mood.press(at: Date())
            panelOpen = true
            hideAt = nil
            reposition(beside: panel)
            refresh()
        }
    }

    /// 送字（空白、數字選字）也算一次按鍵，但不會讓貓娘出現
    func committed() {
        let gen = generation
        DispatchQueue.main.async { [self] in
            guard gen == generation, shown else { return }
            mood.press(at: Date())
            refresh()
        }
    }

    /// 選字窗被拖曳或重新定位
    func reposition(beside panel: CandidatePanel) {
        guard panelOpen, let screen = panel.effectiveScreen else { return }
        let bounds = panel.isFixedMode ? screen.frame : screen.visibleFrame
        let growUp = panel.isFixedMode || panel.isAboveCursor
        spot = (panel.frame, bounds, growUp)
        guard let origin = MascotMood.origin(beside: panel.frame, size: Self.size, in: bounds, growUp: growUp) else {
            window.orderOut(nil)
            bubble.hide()
            return
        }
        window.setFrameOrigin(origin)
        window.orderFront(nil)
        shown = true
        if speech != nil { placeBubble() }
    }

    /// 用泡泡說一句話。貓娘不在場或泡泡放不下時改呼叫 `otherwise`
    func say(_ lesson: CodeCoach.Lesson, otherwise: @escaping () -> Void) {
        let gen = generation
        DispatchQueue.main.async { [self] in
            guard gen == generation else { return }
            guard shown, window.isVisible else { otherwise(); return }
            bubble.set(lesson)
            guard placeBubble() else { speech = nil; otherwise(); return }
            if case .learned = lesson { speech = (.combo, Date() + Self.bubbleTime) } else { speech = (.typing, Date() + Self.bubbleTime) }
            refresh()
        }
    }

    @discardableResult
    private func placeBubble() -> Bool {
        guard let spot else { return false }
        return bubble.place(beside: window.frame, avoiding: spot.panel, in: spot.bounds, growUp: spot.growUp)
    }

    /// 選字窗關閉：稍後才收起
    func panelClosed(fixed: Bool) {
        let gen = generation
        DispatchQueue.main.async { [self] in
            guard gen == generation, panelOpen else { return }
            panelOpen = false
            hideAt = Date() + (fixed ? Self.lingerFixed : Self.lingerCursor)
            refresh()
        }
    }

    /// 立即收起（Secure Input、停用輸入法、關閉功能）
    func dismiss() {
        generation += 1
        timer?.invalidate()
        timer = nil
        hideAt = nil
        panelOpen = false
        speech = nil
        bubble.hide()
        if shown { window.orderOut(nil); shown = false }
    }

    private func refresh() {
        timer?.invalidate()
        timer = nil
        let now = Date()
        if let s = speech, now >= s.until { speech = nil; bubble.hide() }
        // 話沒說完不收起
        let hideAt = hideAt.map { max($0, speech?.until ?? $0) }
        if let hideAt, now >= hideAt { dismiss(); return }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        imageView.image = images?[still ? .idle : speech?.face ?? mood.face(at: now)]
        guard let next = [hideAt, speech?.until, still ? nil : mood.nextChange(after: now)].compactMap({ $0 }).min() else { return }
        timer = Timer.scheduledTimer(withTimeInterval: next.timeIntervalSince(now) + 0.01, repeats: false) { [weak self] _ in
            self?.refresh()
        }
    }
}
