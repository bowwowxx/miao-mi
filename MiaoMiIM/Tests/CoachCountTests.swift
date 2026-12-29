import Foundation

private func makeCountEngine(_ coach: CodeCoach) -> InputEngine {
    let path = makeTestDir() + "/t.cin"
    try! "%chardef begin\nab 好\nabcd 好\nabc 好\nxy 號\nabcd 號\n%chardef end\n".write(toFile: path, atomically: true, encoding: .utf8)
    let t = CINTable()
    t.load(cinPath: path)
    return InputEngine(cinTable: t, pinnedStore: PinnedStore(dir: makeTestDir()),
                       prefs: MockPreferences(codeCoach: true), codeCoach: coach)
}

private func commit(_ code: String, _ engine: InputEngine) {
    for ch in code { engine.handleLetter(String(ch)) }
    engine.handleSpace()
}

func testCoachPraise() {
    let engine = makeCountEngine(CodeCoach(counts: .init(hints: 20, adopted: 8))), mock = MockEngineDelegate()
    engine.delegate = mock
    commit("ab", engine)
    check(mock.learned.isEmpty, "沒教過的不誇")
    commit("abcd", engine); commit("abc", engine)
    check(mock.learned.isEmpty, "還沒用最短碼不誇")
    commit("ab", engine)
    checkEqual(mock.learned, [.learned(text: "好", milestone: nil)], "改用短碼就誇")
    commit("ab", engine)
    checkEqual(mock.learned.count, 1, "只誇一次")
    for ch in "abcd" { engine.handleLetter(String(ch)) }
    engine.selectCandidate(at: 1); commit("xy", engine)
    checkEqual(mock.learned.last, .learned(text: "號", milestone: 10), "第十次是里程碑")
    checkEqual([1, 9, 10, 11, 50, 60, 100, 150, 200, 1000].compactMap(CodeCoach.milestone), [10, 50, 100, 200, 1000], "里程碑")
}

func testCoachCounts() {
    var saved: [CodeCoach.Counts] = []
    let coach = CodeCoach(counts: .init(hints: 5, adopted: 2), save: { saved.append($0) })
    let engine = makeCountEngine(coach)
    commit("ab", engine)
    checkEqual(coach.counts, .init(hints: 5, adopted: 2), "沒提示過就用短碼，不計入")
    commit("abcd", engine)
    checkEqual(coach.counts, .init(hints: 6, adopted: 2), "提示一次")
    commit("abc", engine)
    checkEqual(coach.counts, .init(hints: 6, adopted: 2), "較短但不是最短，不計入改用")
    commit("xy", engine)
    checkEqual(coach.counts, .init(hints: 6, adopted: 2), "別的字不計入")
    commit("ab", engine)
    checkEqual(coach.counts, .init(hints: 6, adopted: 3), "提示後改用最短碼")
    commit("ab", engine)
    checkEqual(coach.counts, .init(hints: 6, adopted: 3), "每次提示只計一次")

    check(saved.isEmpty, "打字時不寫入")
    coach.flush()
    checkEqual(saved, [.init(hints: 6, adopted: 3)], "flush 才寫入")
    coach.flush()
    checkEqual(saved.count, 1, "沒有變動就不重複寫入")

    commit("abcd", engine)
    coach.reset()
    checkEqual(coach.counts, .init(), "歸零")
    checkEqual(saved.last, .init(), "歸零立即寫入")
}
