import Foundation

func testPinnedDefaultSeed() {
    checkEqual(PinnedStore(dir: makeTestDir()).pinnedChars(forCode: "hj"), ["手", "乎"], "新資料庫有 hj 預設排序")
}

func testPinnedDefaultStaysRemoved() {
    let dir = makeTestDir()
    do { PinnedStore(dir: dir).unpin(code: "hj") }
    check(PinnedStore(dir: dir).pinnedChars(forCode: "hj") == nil, "解除 hj 後重開仍為解除")
}

func testPinnedDefaultKeepsUserOrder() {
    let dir = makeTestDir()
    do { PinnedStore(dir: dir).pin(code: "hj", chars: ["乎", "手"]) }
    checkEqual(PinnedStore(dir: dir).pinnedChars(forCode: "hj"), ["乎", "手"], "改過的順序重開後不變")
}
