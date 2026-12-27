import AppKit

// 把 1024px 白底的貓娘原圖去背、對齊、縮成 256px
// 用法：swift tools/import_mascot.swift <原圖資料夾> <輸出資料夾> [透明參考圖資料夾]
let n = 1024, args = CommandLine.arguments
let space = CGColorSpace(name: CGColorSpace.sRGB)!, info = CGImageAlphaInfo.premultipliedLast.rawValue
func load(_ path: String) -> [UInt8] {
    var b = [UInt8](repeating: 0, count: n * n * 4)
    let cg = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: path)))!.cgImage!
    CGContext(data: &b, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: space, bitmapInfo: info)!
        .draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
    return b
}
func neighbours(_ p: Int) -> [Int] {
    let x = p % n, y = p / n
    return [x > 0 ? p - 1 : -1, x < n - 1 ? p + 1 : -1, y > 0 ? p - n : -1, y < n - 1 ? p + n : -1].filter { $0 >= 0 }
}
// 各圖臉部中心的 x，對齊到待機圖
let faceX = ["idle": 486, "typing": 475, "combo": 495, "sleep": 453]
try! FileManager.default.createDirectory(atPath: args[2], withIntermediateDirectories: true)

for (name, fx) in faceX.sorted(by: { $0.key < $1.key }) {
    var b = load("\(args[1])/\(name).png")
    func low(_ p: Int) -> Int { Int(min(b[p * 4], b[p * 4 + 1], b[p * 4 + 2])) }
    // 從四邊往內填滿近白色
    var bg = [Bool](repeating: false, count: n * n)
    func fill(_ seeds: [Int], _ threshold: Int) -> [Int] {
        var stack = seeds.filter { !bg[$0] && low($0) > threshold }, done: [Int] = []
        stack.forEach { bg[$0] = true }
        while let p = stack.popLast() { done.append(p); for q in neighbours(p) where !bg[q] && low(q) > threshold { bg[q] = true; stack.append(q) } }
        return done
    }
    _ = fill((0..<n).flatMap { [$0, (n - 1) * n + $0, $0 * n, $0 * n + n - 1] }, 235)
    // 被線條包住的白底：參考圖在同一塊幾乎都透明才算背景
    if args.count > 3 {
        let ref = load("\(args[3])/\(name).png")
        for p in 0..<n * n where !bg[p] && low(p) > 247 && ref[p * 4 + 3] == 0 {
            let blob = fill([p], 235)
            let clear = blob.filter { ref[$0 * 4 + 3] == 0 }.count
            if clear * 10 < blob.count * 8 { blob.forEach { bg[$0] = false } } else if blob.count > 30 { print(name, "內部白底", p % n, p / n, blob.count, "px") }
        }
    }
    // 交界 3px 內依亮度還原半透明，去掉白邊
    var dist = bg.map { $0 ? 0 : 9 }, ring = (0..<n * n).filter { bg[$0] }
    for d in 1...3 { var next: [Int] = []; for p in ring { for q in neighbours(p) where dist[q] == 9 { dist[q] = d; next.append(q) } }; ring = next }
    let lows = (0..<n * n).map(low)
    for p in 0..<n * n where dist[p] < 9 {
        let i = p * 4, a = dist[p] == 0 ? 0 : max(0, min(1, Double(255 - lows[p]) / 200))
        for k in 0..<3 { b[i + k] = UInt8(max(0, min(255 * a, Double(b[i + k]) - 255 * (1 - a)))) }
        // 去背殘留的綠邊
        if b[i + 1] > max(b[i], b[i + 2]) && Int(b[i]) < 150 { b[i + 1] = max(b[i], b[i + 2]) }
        b[i + 3] = UInt8(255 * a)
    }
    let bottom = (0..<n).last { y in (0..<n).filter { b[(y * n + $0) * 4 + 3] > 200 }.count > 100 }!
    let src = CGContext(data: &b, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: space, bitmapInfo: info)!.makeImage()!
    let out = CGContext(data: nil, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info)!
    out.interpolationQuality = .high
    out.draw(src, in: CGRect(x: CGFloat(486 - fx) / 4, y: -CGFloat(n - 1 - bottom) / 4, width: 256, height: 256))
    try! NSBitmapImageRep(cgImage: out.makeImage()!).representation(using: .png, properties: [:])!
        .write(to: URL(fileURLWithPath: "\(args[2])/\(name).png"))
    print(name, "底邊", bottom)
}
