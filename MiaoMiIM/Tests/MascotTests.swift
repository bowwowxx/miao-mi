import AppKit

private let t0 = Date(timeIntervalSince1970: 1_000_000)

func testMascotFaces() {
    var m = MascotMood()
    checkEqual(m.face(at: t0), .idle, "還沒打字是待機")
    check(m.nextChange(after: t0) == nil, "還沒打字不需要計時")
    m.press(at: t0)
    checkEqual(m.face(at: t0 + 1.4), .typing, "剛打字")
    checkEqual(m.nextChange(after: t0 + 1), t0 + 1.5, "下一次換圖：待機")
    checkEqual(m.face(at: t0 + 1.5), .idle, "停手變待機")
    checkEqual(m.nextChange(after: t0 + 1.5), t0 + 8, "下一次換圖：睡著")
    checkEqual(m.face(at: t0 + 8), .sleep, "久停變睡著")
    check(m.nextChange(after: t0 + 8) == nil, "睡著後不再計時")
    m.press(at: t0 + 100)
    checkEqual(m.face(at: t0 + 100), .typing, "再打字就醒來")
}

func testMascotCombo() {
    var m = MascotMood()
    for i in 0..<5 { m.press(at: t0 + Double(i) * 0.2) }
    checkEqual(m.face(at: t0 + 0.8), .typing, "五次還不是連打")
    m.press(at: t0 + 0.801)
    checkEqual(m.face(at: t0 + 0.81), .typing, "同一次按鍵引發的兩個更新只算一次")
    m.press(at: t0 + 1)
    checkEqual(m.face(at: t0 + 1), .combo, "六次是連打")
    checkEqual(m.face(at: t0 + 2.5), .idle, "連打後停手也變待機")
    m.press(at: t0 + 5)
    checkEqual(m.face(at: t0 + 5), .typing, "隔太久重新計算")
    var slow = MascotMood()
    for i in 0..<30 { slow.press(at: t0 + Double(i) * 0.5) }
    checkEqual(slow.face(at: t0 + 14.5), .typing, "慢慢打不算連打")
}

func testMascotPlacement() {
    let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
    func place(_ p: CGRect, up: Bool = false, in b: CGRect? = nil) -> CGRect? {
        MascotMood.origin(beside: p, size: 56, in: b ?? screen, growUp: up)
            .map { CGRect(origin: $0, size: CGSize(width: 56, height: 56)) }
    }
    let panel = CGRect(x: 100, y: 400, width: 80, height: 30)
    checkEqual(place(panel), CGRect(x: 184, y: 374, width: 56, height: 56), "右側、頂端對齊向下")
    checkEqual(place(panel, up: true), CGRect(x: 184, y: 400, width: 56, height: 56), "右側、底部對齊向上")
    checkEqual(place(CGRect(x: 910, y: 400, width: 80, height: 30))?.minX, 850, "右側放不下改左側")
    check(place(CGRect(x: 20, y: 400, width: 960, height: 30)) == nil, "兩側都放不下就不顯示")
    let left = CGRect(x: -1000, y: 0, width: 1000, height: 800)
    checkEqual(place(CGRect(x: -90, y: 400, width: 80, height: 30), in: left)?.minX, -150, "副螢幕座標為負")
    for y in stride(from: CGFloat(0), through: 770, by: 70) {
        for x in stride(from: CGFloat(0), through: 920, by: 40) {
            for up in [false, true] {
                let p = CGRect(x: x, y: y, width: 80, height: 30)
                guard let r = place(p, up: up) else { check(false, "應該放得下"); return }
                if r.intersects(p) || !screen.contains(r) { check(false, "重疊或超出螢幕 \(p) \(r)"); return }
            }
        }
    }
    check(true, "任何位置都不重疊、不超出螢幕")
}

func testMascotBubblePlacement() {
    let size = CGSize(width: 150, height: 40), cat = CGSize(width: 56, height: 56)
    for b in [CGRect(x: 0, y: 0, width: 1000, height: 800), CGRect(x: -1000, y: 200, width: 1000, height: 800)] {
        var sides: Set<MascotMood.Side> = []
        for y in stride(from: b.minY, through: b.maxY - 30, by: 35) {
            for x in stride(from: b.minX, through: b.maxX - 80, by: 20) {
                for up in [false, true] {
                    let panel = CGRect(x: x, y: y, width: 80, height: 30)
                    guard let o = MascotMood.origin(beside: panel, size: 56, in: b, growUp: up) else { check(false, "貓娘放得下"); return }
                    let c = CGRect(origin: o, size: cat)
                    guard let s = MascotMood.bubble(size, beside: c, avoiding: panel, in: b, growUp: up) else { check(false, "泡泡放得下 \(panel)"); return }
                    sides.insert(s.side)
                    if !b.contains(s.frame) || s.frame.intersects(panel) || s.frame.intersects(c) { check(false, "泡泡重疊或超出螢幕 \(panel)"); return }
                }
            }
        }
        check(sides.count >= 3, "會依位置換邊")
    }
    let tight = CGRect(x: 0, y: 0, width: 140, height: 60)
    check(MascotMood.bubble(size, beside: CGRect(x: 84, y: 0, width: 56, height: 56), avoiding: CGRect(x: 0, y: 0, width: 80, height: 30), in: tight, growUp: false) == nil, "放不下就不顯示")
    checkEqual(MascotBubble.text(.shorter(text: "好", code: "ab")).string, "「好」打 ab 就好喔", "提示")
    checkEqual(MascotBubble.text(.learned(text: "好", milestone: nil)).string, "「好」學會了！", "誇獎")
    checkEqual(MascotBubble.text(.learned(text: "好", milestone: 50)).string, "已經改用短碼 50 次了！", "里程碑")
}

func testMascotImages() {
    let bundled = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().path + "/Resources/mascot"
    checkEqual(CandidateMascot.loadImages(dir: bundled)?.count, 4, "四張圖都載得到")
    let dir = makeTestDir()
    check(CandidateMascot.loadImages(dir: dir) == nil, "沒有圖")
    for f in MascotMood.Face.allCases {
        try? FileManager.default.copyItem(atPath: "\(bundled)/\(f.rawValue).png", toPath: "\(dir)/\(f.rawValue).png")
    }
    check(CandidateMascot.loadImages(dir: dir) != nil, "複製後載得到")
    try! Data("壞檔".utf8).write(to: URL(fileURLWithPath: dir + "/combo.png"))
    check(CandidateMascot.loadImages(dir: dir) == nil, "壞檔視為載入失敗")
}
