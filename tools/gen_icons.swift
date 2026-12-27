import AppKit
import CoreText

// 產生喵米圖示：橘色貓耳鍵帽＋白色「喵」。選單與 app 共用 icon.icns。
// 選單圖示不可用向量 PDF，系統會把它當模板轉成單色。
// 用法：swift tools/gen_icons.swift <輸出目錄>  → AppIcon.iconset/，再以 iconutil 轉成 icon.icns

let orange = CGColor(srgbRed: 0.93, green: 0.42, blue: 0.10, alpha: 1)

/// 貓耳鍵帽外形，填滿 rect（耳朵佔上方 18%）
func capPath(_ r: CGRect) -> CGPath {
    let ear = r.height * 0.18, body = r.height - ear
    let radius = body * 0.28
    let cap = CGPath(roundedRect: CGRect(x: r.minX, y: r.minY, width: r.width, height: body),
                     cornerWidth: radius, cornerHeight: radius, transform: nil)
    let w = r.width, top = r.minY + body
    func earPath(_ mirrored: Bool) -> CGPath {
        func x(_ f: CGFloat) -> CGFloat { mirrored ? r.maxX - f * w : r.minX + f * w }
        let p = CGMutablePath()
        p.move(to: CGPoint(x: x(0), y: top - radius))
        p.addLine(to: CGPoint(x: x(0.05), y: r.maxY))
        p.addLine(to: CGPoint(x: x(0.36), y: top))
        p.addLine(to: CGPoint(x: x(0.36), y: top - radius))
        p.closeSubpath()
        return p
    }
    return cap.union(earPath(false)).union(earPath(true))
}

/// 「喵」置中於鍵帽本體，墨高為 rect 高度的 ratio 倍
func glyphPath(_ r: CGRect, ratio: CGFloat) -> CGPath {
    let font = CTFontCreateWithName("PingFangTC-Semibold" as CFString, 100, nil)
    var ch = Array("喵".utf16), glyph = CGGlyph()
    guard CTFontGetGlyphsForCharacters(font, &ch, &glyph, 1),
          let path = CTFontCreatePathForGlyph(font, glyph, nil) else { fatalError("找不到「喵」的字形") }
    let b = path.boundingBoxOfPath, k = r.height * ratio / b.height
    let center = CGPoint(x: r.midX, y: r.minY + r.height * 0.41)
    var t = CGAffineTransform(translationX: center.x, y: center.y).scaledBy(x: k, y: k)
        .translatedBy(x: -b.midX, y: -b.midY)
    return path.copy(using: &t)!
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."

let setDir = outDir + "/AppIcon.iconset"
try! FileManager.default.createDirectory(atPath: setDir, withIntermediateDirectories: true)
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = pt * scale, s = CGFloat(px)
        let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let r = CGRect(x: 0, y: 0, width: s, height: s).insetBy(dx: s * 0.02, dy: s * 0.02)
        ctx.addPath(capPath(r)); ctx.setFillColor(orange); ctx.fillPath()
        ctx.addPath(glyphPath(r, ratio: 0.66)); ctx.setFillColor(.white); ctx.fillPath()
        let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
        try! png.write(to: URL(fileURLWithPath: "\(setDir)/icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"))
    }
}
