import AppKit

// 產生選字窗旁的貓娘小圖（本專案原創造型，全部以向量畫成）
//   idle.png 待機、typing.png 打字、combo.png 連打、sleep.png 睡著
// 用法：swift tools/gen_mascot.swift MiaoMiIM/Resources/mascot

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
let line = rgb(0.30, 0.16, 0.12), hair = rgb(0.96, 0.52, 0.18), hairDark = rgb(0.84, 0.38, 0.10)
let skin = rgb(1.00, 0.90, 0.82), pink = rgb(1.00, 0.62, 0.62), white = rgb(1, 1, 1)
let eye = rgb(0.13, 0.52, 0.50), hoodie = rgb(0.32, 0.45, 0.70)

enum Mood: String, CaseIterable { case idle, typing, combo, sleep }

func draw(_ mood: Mood, _ c: CGContext) {
    func shape(_ fill: CGColor, stroke: Bool = true, width: CGFloat = 6, _ build: (CGMutablePath) -> Void) {
        let p = CGMutablePath(); build(p)
        c.addPath(p); c.setFillColor(fill)
        if stroke { c.setStrokeColor(line); c.setLineWidth(width); c.setLineJoin(.round); c.drawPath(using: .fillStroke) } else { c.fillPath() }
    }
    func curve(_ width: CGFloat, _ color: CGColor = line, _ build: (CGMutablePath) -> Void) {
        let p = CGMutablePath(); build(p)
        c.addPath(p); c.setStrokeColor(color); c.setLineWidth(width); c.setLineCap(.round); c.setLineJoin(.round); c.strokePath()
    }
    func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h) }

    // 後髮
    shape(hairDark) { p in
        p.move(to: pt(40, 40)); p.addCurve(to: pt(128, 222), control1: pt(6, 150), control2: pt(44, 222))
        p.addCurve(to: pt(216, 40), control1: pt(212, 222), control2: pt(250, 150)); p.closeSubpath()
    }
    // 連帽衣與領口
    shape(hoodie) { p in
        p.move(to: pt(58, 4)); p.addCurve(to: pt(100, 62), control1: pt(56, 40), control2: pt(72, 58))
        p.addLine(to: pt(156, 62)); p.addCurve(to: pt(198, 4), control1: pt(184, 58), control2: pt(200, 40)); p.closeSubpath()
    }
    // 耳朵
    for m in [false, true] {
        func x(_ v: CGFloat) -> CGFloat { m ? 256 - v : v }
        let droop: CGFloat = mood == .sleep ? 16 : 0
        shape(hair) { p in
            p.move(to: pt(x(44), 158)); p.addQuadCurve(to: pt(x(48 - droop), 246 - droop), control: pt(x(32), 208))
            p.addQuadCurve(to: pt(x(112), 206), control: pt(x(84), 236)); p.closeSubpath()
        }
        shape(pink, stroke: false) { p in
            p.move(to: pt(x(56), 180)); p.addQuadCurve(to: pt(x(58 - droop), 226 - droop), control: pt(x(50), 204))
            p.addQuadCurve(to: pt(x(92), 204), control: pt(x(78), 220)); p.closeSubpath()
        }
    }
    // 臉
    shape(skin) { p in
        p.move(to: pt(54, 130)); p.addCurve(to: pt(128, 52), control1: pt(54, 80), control2: pt(92, 52))
        p.addCurve(to: pt(202, 130), control1: pt(164, 52), control2: pt(202, 80))
        p.addCurve(to: pt(54, 130), control1: pt(202, 214), control2: pt(54, 214))
    }
    // 腮紅
    for x in [CGFloat(80), 176] { shape(rgb(1, 0.55, 0.55, 0.55), stroke: false) { $0.addEllipse(in: oval(x, 88, 28, 16)) } }
    // 眼睛
    for x in [CGFloat(94), 162] {
        switch mood {
        case .idle, .typing:
            let look: CGFloat = mood == .typing ? -7 : 0
            shape(white, width: 5) { $0.addEllipse(in: oval(x, 114, 34, 42)) }
            shape(eye, stroke: false) { $0.addEllipse(in: oval(x, 112 + look, 26, 28)) }
            shape(line, stroke: false) { $0.addEllipse(in: oval(x, 111 + look, 13, 17)) }
            shape(white, stroke: false) { $0.addEllipse(in: oval(x + 6, 120 + look, 9, 10)) }
        case .combo:
            let s: CGFloat = x < 128 ? 1 : -1
            curve(8) { $0.move(to: pt(x - 15 * s, 128)); $0.addLine(to: pt(x + 13 * s, 113)); $0.addLine(to: pt(x - 15 * s, 98)) }
        case .sleep:
            curve(7) { $0.move(to: pt(x - 17, 112)); $0.addQuadCurve(to: pt(x + 17, 112), control: pt(x, 92)) }
        }
    }
    // 嘴
    switch mood {
    case .idle, .typing:
        curve(5) { $0.move(to: pt(114, 84)); $0.addQuadCurve(to: pt(128, 84), control: pt(121, 72)); $0.addQuadCurve(to: pt(142, 84), control: pt(135, 72)) }
    case .combo:
        shape(rgb(0.86, 0.28, 0.30), width: 5) { $0.move(to: pt(110, 88)); $0.addLine(to: pt(146, 88)); $0.addQuadCurve(to: pt(110, 88), control: pt(128, 50)) }
    case .sleep:
        shape(rgb(0.86, 0.28, 0.30), width: 4) { $0.addEllipse(in: oval(128, 80, 12, 10)) }
    }
    // 瀏海與側髮
    shape(hair) { p in
        p.move(to: pt(42, 96)); p.addCurve(to: pt(128, 222), control1: pt(28, 176), control2: pt(62, 222))
        p.addCurve(to: pt(214, 96), control1: pt(194, 222), control2: pt(228, 176))
        p.addQuadCurve(to: pt(192, 156), control: pt(200, 126)); p.addQuadCurve(to: pt(158, 140), control: pt(172, 154))
        p.addQuadCurve(to: pt(142, 166), control: pt(156, 158)); p.addQuadCurve(to: pt(112, 138), control: pt(122, 160))
        p.addQuadCurve(to: pt(98, 164), control: pt(112, 156)); p.addQuadCurve(to: pt(64, 148), control: pt(78, 160))
        p.addQuadCurve(to: pt(42, 96), control: pt(54, 126))
    }
    curve(7, rgb(1, 0.76, 0.46)) { $0.move(to: pt(84, 190)); $0.addQuadCurve(to: pt(150, 202), control: pt(114, 206)) }

    // 貓掌：打字一上一下、連打雙手舉高、其餘放在胸前
    func paw(_ x: CGFloat, _ y: CGFloat) {
        shape(white) { $0.addEllipse(in: oval(x, y, 50, 42)) }
        for dx in [CGFloat(-8), 8] { curve(4) { $0.move(to: pt(x + dx, y + 4)); $0.addLine(to: pt(x + dx, y + 14)) } }
    }
    switch mood {
    case .idle:   paw(96, 28); paw(160, 28)
    case .typing: paw(82, 26); paw(174, 50)
    case .combo:
        paw(34, 70); paw(222, 70)
        let gold = rgb(1, 0.80, 0.16)
        for (x, y, r) in [(CGFloat(20), CGFloat(128), CGFloat(15)), (238, 128, 15), (128, 240, 12)] {
            shape(gold, width: 4) { p in
                for i in 0..<8 {
                    let a = CGFloat(i) * .pi / 4 + .pi / 2, rr = i % 2 == 0 ? r : r * 0.42
                    let q = pt(x + cos(a) * rr, y + sin(a) * rr)
                    if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                }
                p.closeSubpath()
            }
        }
    case .sleep:
        paw(104, 24); paw(152, 24)
        for (x, y, s) in [(CGFloat(196), CGFloat(196), CGFloat(20)), (224, 226, 26)] {
            for (w, color) in [(CGFloat(13), white), (6, line)] {
                curve(w, color) { $0.move(to: pt(x, y + s)); $0.addLine(to: pt(x + s, y + s)); $0.addLine(to: pt(x, y)); $0.addLine(to: pt(x + s, y)) }
            }
        }
    }
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
let px = 256
for mood in Mood.allCases {
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(mood, c)
    let png = NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: "\(out)/\(mood.rawValue).png"))
}
