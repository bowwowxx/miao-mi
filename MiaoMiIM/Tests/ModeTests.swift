import Foundation

private func runCommand(_ cmd: String, on engine: InputEngine) {
    for ch in ",,\(cmd)" { engine.handleLetter(String(ch)) }
    engine.handleSpace()
}

func testRemovedCommandsAreUnknown() {
    let engine = InputEngine()
    let mock = MockEngineDelegate()
    engine.delegate = mock
    for start in ["t", "s"] {
        runCommand(start, on: engine)
        let before = engine.inputMode
        for cmd in ["sp", "sl", "j", "pys", "pyt", "re", "mi", "pin", "unpinhj"] {
            mock.reset()
            runCommand(cmd, on: engine)
            check(mock.toasts.last?.contains("未知命令") == true, ",,\(cmd) 顯示未知命令")
            checkEqual(engine.inputMode, before, ",,\(cmd) 不改變模式")
            check(!engine.isInSpecialMode, ",,\(cmd) 不進入特殊模式")
        }
    }
}

func testKeptModeCommands() {
    let engine = InputEngine()
    let mock = MockEngineDelegate()
    engine.delegate = mock
    let modes: [(String, InputEngine.InputMode, String)] =
        [("s", .s, "簡中"), ("ts", .ts, "繁→簡"), ("st", .st, "簡→繁"), ("t", .t, "繁中")]
    for (cmd, mode, label) in modes {
        runCommand(cmd, on: engine)
        checkEqual(engine.inputMode, mode, ",,\(cmd) 切換模式")
        checkEqual(mock.toasts.last, label, ",,\(cmd) 顯示模式名稱")
    }
    runCommand("zh", on: engine)
    check(engine.isZhuyinMode, ",,zh 進入注音反查")
    runCommand("zh", on: engine)
    check(!engine.isZhuyinMode, ",,zh 離開注音反查")
    runCommand("to", on: engine)
    check(engine.isSameSoundMode, ",,to 進入同音字")
    runCommand("to", on: engine)
    check(!engine.isSameSoundMode, ",,to 離開同音字")
}
