import AppKit

/// 貓娘的對話泡泡。獨立視窗，不搶焦點、不接收滑鼠。
final class MascotBubble {
    private let view = BubbleView()
    private lazy var window: NSPanel = {
        let w = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        w.level = .popUpMenu
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        w.ignoresMouseEvents = true
        w.isReleasedWhenClosed = false
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        w.contentView = view
        return w
    }()
    private var shown = false

    func set(_ lesson: CodeCoach.Lesson) { view.text = Self.text(lesson) }

    /// 放在貓娘旁邊；四邊都放不下就不顯示，回傳 false
    @discardableResult
    func place(beside cat: CGRect, avoiding panel: CGRect, in bounds: CGRect, growUp: Bool) -> Bool {
        guard let spot = MascotMood.bubble(view.bubbleSize, beside: cat, avoiding: panel, in: bounds, growUp: growUp) else {
            hide()
            return false
        }
        view.side = spot.side
        view.tailAt = spot.side.isHorizontal ? cat.midY - spot.frame.minY : cat.midX - spot.frame.minX
        window.setFrame(spot.frame, display: true)
        window.orderFront(nil)
        window.invalidateShadow()
        shown = true
        return true
    }

    func hide() {
        guard shown else { return }
        window.orderOut(nil)
        shown = false
    }

    static func text(_ lesson: CodeCoach.Lesson) -> NSAttributedString {
        let result = NSMutableAttributedString()
        func add(_ s: String, bold: Bool = false) {
            result.append(NSAttributedString(string: s, attributes: [
                .font: bold ? NSFont.monospacedSystemFont(ofSize: 15, weight: .bold) : NSFont.systemFont(ofSize: 13),
                .foregroundColor: bold ? NSColor.systemPurple : NSColor.labelColor,
            ]))
        }
        switch lesson {
        case .shorter(let text, let code):
            add("「\(text)」打 "); add(code, bold: true); add(" 就好喔")
        case .learned(let text, let milestone):
            if let milestone { add("已經改用短碼 "); add("\(milestone)", bold: true); add(" 次了！") } else { add("「\(text)」學會了！") }
        }
        return result
    }
}

final class BubbleView: NSView {
    static let tail: CGFloat = 6
    var text = NSAttributedString() { didSet { needsDisplay = true } }
    var side = MascotMood.Side.right { didSet { needsDisplay = true } }
    /// 尾巴對準貓娘的位置（視窗內座標）
    var tailAt: CGFloat = 0 { didSet { needsDisplay = true } }

    /// 四周都留尾巴的空間，換邊時大小不變
    var bubbleSize: CGSize {
        let t = text.size()
        return CGSize(width: ceil(t.width) + 20 + Self.tail * 2, height: ceil(t.height) + 12 + Self.tail * 2)
    }

    override func draw(_ dirtyRect: NSRect) {
        let t = Self.tail, body = bounds.insetBy(dx: t, dy: t), radius: CGFloat = 9
        let path = NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius)
        let limit = side.isHorizontal ? body.minY + radius + t...max(body.minY + radius + t, body.maxY - radius - t)
                                      : body.minX + radius + t...max(body.minX + radius + t, body.maxX - radius - t)
        let at = side.isHorizontal && limit.lowerBound == limit.upperBound ? body.midY : min(max(tailAt, limit.lowerBound), limit.upperBound)
        let points: [NSPoint]
        switch side {
        case .right: points = [.init(x: body.minX + 1, y: at + t), .init(x: body.minX - t, y: at), .init(x: body.minX + 1, y: at - t)]
        case .left:  points = [.init(x: body.maxX - 1, y: at + t), .init(x: body.maxX + t, y: at), .init(x: body.maxX - 1, y: at - t)]
        case .above: points = [.init(x: at - t, y: body.minY + 1), .init(x: at, y: body.minY - t), .init(x: at + t, y: body.minY + 1)]
        case .below: points = [.init(x: at - t, y: body.maxY - 1), .init(x: at, y: body.maxY + t), .init(x: at + t, y: body.maxY - 1)]
        }
        let tail = NSBezierPath()
        tail.move(to: points[0]); tail.line(to: points[1]); tail.line(to: points[2]); tail.close()
        NSColor.textBackgroundColor.setFill()
        path.fill(); tail.fill()
        let size = text.size()
        text.draw(at: NSPoint(x: body.midX - size.width / 2, y: body.midY - size.height / 2))
    }
}
