import Foundation

/// Platform-independent input engine extracted from MiaoMiInputController.
/// The keyboard view controller calls methods here; the engine calls back via delegate.
protocol InputEngineDelegate: AnyObject {
    func engineDidUpdateComposing(_ text: String)
    func engineDidUpdateCandidates(_ candidates: [String])
    func engineDidCommit(_ text: String)
    func engineDidClearComposing()
    func engineDidShowToast(_ text: String)
    func engineDidShowCodeHint(_ text: String, duration: Double)
    func engineDidCoach(_ lesson: CodeCoach.Lesson)
    func engineDidDeleteBack()
    func engineDidPasteText(_ text: String)
    /// ,,AI／,,CM／,,SH／,,SAY：交給喵米小幫手
    func engineDidRequestHelper(_ signal: HelperLink.Signal)
}

final class InputEngine {
    weak var delegate: InputEngineDelegate?

    let cinTable: CINTable
    private let zhuyinLookup: ZhuyinLookup
    private let prefs: IMEPreferences
    private let languageState: InputLanguageState
    private let codeCoach: CodeCoach
    private let lock = NSRecursiveLock()

    private func sync<T>(_ body: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        return body()
    }

    init(cinTable: CINTable? = nil,
         zhuyinLookup: ZhuyinLookup = .shared,
         prefs: IMEPreferences = DefaultPreferences.shared,
         languageState: InputLanguageState = InputLanguageState(),
         codeCoach: CodeCoach = CodeCoach()) {
        self.cinTable = cinTable ?? CINTable()
        self.zhuyinLookup = zhuyinLookup
        self.prefs = prefs
        self.languageState = languageState
        self.codeCoach = codeCoach
        CommaCommandRunner.reload()
    }

    // MARK: - State

    private var _composing = ""
    private var _currentCandidates: [String] = []
    private var _isWildcard = false
    private var _isEnglishMode: Bool { languageState.isEnglishMode }
    private var _lastCommitted = ""
    var _lastCommittedText: String { _lastCommitted }
    private var _prevCommitted = ""

    // Snapshot for long-press undo
    private var _snapComposing = ""
    private var _snapCandidates: [String] = []
    private var _snapIsWildcard = false

    // Same-sound
    private var _isSameSoundMode = false
    private var _sameSoundBase = ""

    // Zhuyin reverse lookup
    private var _isZhuyinMode = false
    private var _zhuyinBuffer = ""
    private var _zyInitial = "", _zyMedial = "", _zyFinal = ""

    // ,, command
    private var _commaCommandBuffer = ""
    private var _isInCommaCommand = false

    // Input mode
    enum InputMode: String { case t, s, ts, st }
    private var _inputMode: InputMode = .t
    static let modeLabels: [InputMode: String] = [
        .t: "繁中", .s: "簡中", .ts: "繁→簡", .st: "簡→繁"
    ]

    // MARK: - Thread-safe public accessors

    var composing: String { sync { _composing } }
    var currentCandidates: [String] { sync { _currentCandidates } }
    var isEnglishMode: Bool { sync { _isEnglishMode } }
    var isZhuyinMode: Bool { sync { _isZhuyinMode } }
    var isSameSoundMode: Bool { sync { _isSameSoundMode } }
    var isInSpecialMode: Bool { sync { _isZhuyinMode || _isSameSoundMode } }
    var inputMode: InputMode { sync { _inputMode } }
    var selKeys: [Character] { cinTable.selKeys }
    var currentModeLabel: String { sync { _isEnglishMode ? "A" : (Self.modeLabels[_inputMode] ?? "繁中") } }
    var currentModeName: String { sync { _currentModeName } }

    func clearCandidates() { sync { _currentCandidates = [] } }
    func setCandidates(_ c: [String]) { sync { _currentCandidates = c } }

    /// Internal computed (called from within queue)
    private var _currentModeName: String {
        if _isZhuyinMode { return "zh" }
        if _isSameSoundMode { return "to" }
        return _inputMode.rawValue
    }

    private var _currentModeLabel: String {
        _isEnglishMode ? "A" : (Self.modeLabels[_inputMode] ?? "繁中")
    }

    // MARK: - Public API (called by KeyboardViewController)

    func handleLetter(_ char: String) { sync {
        _snapComposing = _composing; _snapCandidates = _currentCandidates; _snapIsWildcard = _isWildcard

        // Same-sound mode: direct code input (no ' prefix)
        if _isSameSoundMode && _composing.isEmpty && _sameSoundBase.isEmpty {
            if char == "," {
                // Don't intercept comma — let ,, command system handle it
            } else if char >= "a" && char <= "z" || char == "*" {
                _composing = String(char)
                _refreshCandidates()
                _notifyComposing(); _notifyCandidates(); return
            }
        }

        // ,, command: second comma
        if _composing == "," && char == "," {
            _isInCommaCommand = true; _commaCommandBuffer = ""; _composing = ",,"
            // `,` 的候選字要清掉，否則命令裡的 V/R/S/F 會被當成快速選字
            _currentCandidates = []
            _notifyComposing(); _notifyCandidates(); return
        }

        // ,, command: collecting
        if _isInCommaCommand {
            _commaCommandBuffer += char; _composing = ",," + _commaCommandBuffer
            _notifyComposing(); return
        }

        let newComposing = _composing + char
        let maxLen = cinTable.maxCodeLength

        if newComposing.count > maxLen && !_currentCandidates.isEmpty {
            _commitText(_currentCandidates[0])
            _composing = char; _isWildcard = false
        } else {
            // 無候選字時不清空、不限長度——讓使用者繼續打，空白鍵原樣送出（英文直印）
            _composing = newComposing
        }

        _refreshCandidates()

        _notifyComposing(); _notifyCandidates()
    } }

    func handleSpace() { sync {
        if _composing.isEmpty { return }
        if _isInCommaCommand {
            if _commaCommandBuffer.isEmpty {
                _isInCommaCommand = false; _resetComposing()
                delegate?.engineDidCommit("\u{3000}"); return
            }
            _dispatchCommaCommand(); return
        }
        // 無候選字：把打到一半的字母原樣送出（無蝦米下快速輸入英文）
        if _currentCandidates.isEmpty {
            _commitText(_composing); return
        }
        _commitText(_currentCandidates[0])
    } }

    func handleBackspace() { sync {
        if _isInCommaCommand {
            if _commaCommandBuffer.isEmpty {
                _isInCommaCommand = false; _composing = ","
                _refreshCandidates(); _notifyComposing(); _notifyCandidates()
            } else {
                _commaCommandBuffer = String(_commaCommandBuffer.dropLast())
                _composing = ",," + _commaCommandBuffer; _notifyComposing()
            }
            return
        }
        if _isZhuyinMode {
            if _currentCandidates.isEmpty && !_zhuyinBuffer.isEmpty {
                _backspaceZhuyin()
                if _zhuyinBuffer.isEmpty { delegate?.engineDidClearComposing() }
                else { delegate?.engineDidUpdateComposing(_zhuyinBuffer) }
            } else if !_currentCandidates.isEmpty {
                _currentCandidates = []; _notifyCandidates()
                delegate?.engineDidUpdateComposing(_zhuyinBuffer)
            }
            return
        }
        if _composing.isEmpty {
            if !_currentCandidates.isEmpty { _currentCandidates = []; _notifyCandidates() }
            delegate?.engineDidDeleteBack()
            return
        }
        _composing = String(_composing.dropLast())
        if _composing.isEmpty { _resetComposing() }
        else {
            _isWildcard = _composing.contains("*")
            _refreshCandidates(); _notifyComposing(); _notifyCandidates()
        }
    } }

    func handleEnter() { sync {
        if _isInCommaCommand { _dispatchCommaCommand(); return }
        if _isSameSoundMode && !_sameSoundBase.isEmpty {
            // Same-sound: Enter dismisses homophone candidates, stay in mode
            _sameSoundBase = ""; _composing = ""; _currentCandidates = []
            delegate?.engineDidClearComposing(); _notifyCandidates()
            return
        }
        if _composing.isEmpty { return }
        _commitText(_composing)
    } }

    func handleEscape() { sync {
        let wasSpecial = _isZhuyinMode || _isSameSoundMode
        if _isInCommaCommand { _isInCommaCommand = false; _commaCommandBuffer = "" }
        if _isZhuyinMode { _isZhuyinMode = false; _clearZhuyinSlots() }
        _isSameSoundMode = false
        _currentCandidates = []; _notifyCandidates()
        _resetComposing()
        if wasSpecial { delegate?.engineDidShowToast(_currentModeLabel) }
    } }

    func handleWildcard() { sync {
        guard !_composing.isEmpty else { return }
        _composing += "*"; _isWildcard = true
        _currentCandidates = cinTable.wildcardLookup(_composing)
        _notifyComposing(); _notifyCandidates()
    } }

    /// Undo the last handleLetter call (for long-press number)
    func undoLastLetter() { sync {
        if _composing != _snapComposing && _snapComposing.count < _composing.count {
            // Normal case: just added a letter
            _handleBackspaceImpl()
        } else if _composing.count == 1 && _snapComposing.isEmpty {
            // Added first letter
            _handleBackspaceImpl()
        } else {
            // Overflow happened — restore snapshot and undo commit
            delegate?.engineDidDeleteBack()
            _composing = _snapComposing; _currentCandidates = _snapCandidates; _isWildcard = _snapIsWildcard
            _notifyComposing(); _notifyCandidates()
        }
    } }

    func selectCandidate(at index: Int) { sync {
        DebugLog.log("MiaoMiKB: selectCandidate idx=\(index) count=\(_currentCandidates.count) zhuyin=\(_isZhuyinMode ? 1 : 0)")
        guard index < _currentCandidates.count else { return }
        if _isZhuyinMode {
            let full = _currentCandidates[index]
            let char = String(full.prefix(1))
            let codes = cinTable.reverseLookup(char)
            _commitText(char)
            if !codes.isEmpty { delegate?.engineDidShowCodeHint("\(char) → \(codes.joined(separator: " / "))", duration: 3.0) }
            _clearZhuyinSlots(); _currentCandidates = []; _notifyCandidates()
            // Auto-exit zhuyin after committing
            _exitZhuyinModeImpl()
        } else if _isSameSoundMode && !_sameSoundBase.isEmpty {
            // Same-sound step 2: user picked a homophone
            let char = _currentCandidates[index]
            let codes = cinTable.reverseLookup(char)
            delegate?.engineDidCommit(char)
            if !codes.isEmpty { delegate?.engineDidShowCodeHint("\(char) → \(codes.joined(separator: " / "))", duration: 3.0) }
            _sameSoundBase = ""; _composing = ""; _currentCandidates = []
            delegate?.engineDidClearComposing(); _notifyCandidates()
        } else if _composing.isEmpty {
            // Bigram suggestion — commit directly
            _commitText(_currentCandidates[index])
        } else {
            _commitText(_currentCandidates[index])
        }
    } }

    /// VRSF quick-select: returns true if handled
    func handleVRSF(_ char: String) -> Bool { sync {
        let map: [(String, Int)] = [("v", 1), ("r", 2), ("s", 3), ("f", 4)]
        for (letter, idx) in map {
            if char == letter && _currentCandidates.count > idx && !cinTable.hasPrefix(_composing + letter) {
                _commitText(_currentCandidates[idx]); return true
            }
        }
        return false
    } }

    func selectByDigit(_ digit: Int) -> Bool { sync {
        guard !_currentCandidates.isEmpty else { return false }
        let keys = cinTable.selKeys
        guard digit < keys.count else { return false }
        // digit 0 = first candidate on current page, etc.
        guard digit < _currentCandidates.count else { return false }
        _selectCandidateImpl(at: digit)
        return true
    } }

    func toggleEnglishMode() { sync {
        languageState.toggle()
        _resetComposing()
        delegate?.engineDidShowToast(_currentModeLabel)
    } }

    func exitZhuyinMode() { sync {
        _exitZhuyinModeImpl()
    } }

    private func _exitZhuyinModeImpl() {
        guard _isZhuyinMode else { return }
        _isZhuyinMode = false
        _clearZhuyinSlots(); _currentCandidates = []; _notifyCandidates()
        delegate?.engineDidShowToast(_currentModeLabel)
    }

    // MARK: - Zhuyin

    private static let zyInitials: Set<String> = [
        "ㄅ","ㄆ","ㄇ","ㄈ","ㄉ","ㄊ","ㄋ","ㄌ",
        "ㄍ","ㄎ","ㄏ","ㄐ","ㄑ","ㄒ","ㄓ","ㄔ","ㄕ","ㄖ","ㄗ","ㄘ","ㄙ",
    ]
    private static let zyMedials: Set<String> = ["ㄧ","ㄨ","ㄩ"]
    private static let zyFinals: Set<String> = [
        "ㄚ","ㄛ","ㄜ","ㄝ","ㄞ","ㄟ","ㄠ","ㄡ","ㄢ","ㄣ","ㄤ","ㄥ","ㄦ",
    ]

    func handleZhuyinSymbol(_ zy: String) { sync {
        if Self.zyInitials.contains(zy) { _zyInitial = zy }
        else if Self.zyMedials.contains(zy) { _zyMedial = zy }
        else if Self.zyFinals.contains(zy) { _zyFinal = zy }
        _zhuyinBuffer = _zyInitial + _zyMedial + _zyFinal
        delegate?.engineDidUpdateComposing(_zhuyinBuffer)
    } }

    func handleZhuyinTone(_ tone: String) { sync {
        guard !_zhuyinBuffer.isEmpty else { return }
        let zhuyin = tone == "˙" ? "˙" + _zhuyinBuffer : _zhuyinBuffer + tone
        _zhuyinLookup(zhuyin)
    } }

    func handleZhuyinSpace() { sync {
        guard !_zhuyinBuffer.isEmpty else { return }
        _zhuyinLookup(_zhuyinBuffer)  // tone 1
    } }

    private func _zhuyinLookup(_ zhuyin: String) {
        let raw = zhuyinLookup.charsForZhuyin(zhuyin)
        guard !raw.isEmpty else { return }
        let chars = zhuyinLookup.sortByFreq(raw, prevChar: _prevCommitted, curZhuyin: zhuyin)
        _currentCandidates = chars.map { char in
            let codes = cinTable.reverseLookup(char)
            return codes.isEmpty ? char : "\(char) \(codes.joined(separator: "/"))"
        }
        delegate?.engineDidUpdateComposing(zhuyin)
        _notifyCandidates()
    }

    private func _clearZhuyinSlots() {
        _zyInitial = ""; _zyMedial = ""; _zyFinal = ""; _zhuyinBuffer = ""
    }

    private func _backspaceZhuyin() {
        if !_zyFinal.isEmpty { _zyFinal = "" }
        else if !_zyMedial.isEmpty { _zyMedial = "" }
        else { _zyInitial = "" }
        _zhuyinBuffer = _zyInitial + _zyMedial + _zyFinal
    }

    // MARK: - Same-Sound

    private func _handleSameSound() {
        let results = zhuyinLookup.lookup(_sameSoundBase)
        DebugLog.log("MiaoMiKB: handleSameSound results=\(results.count)")
        guard let first = results.first else { _resetComposing(); return }
        _currentCandidates = zhuyinLookup.sortByFreq(first.chars)
        _composing = _sameSoundBase
        delegate?.engineDidUpdateComposing("\(_sameSoundBase)[\(first.zhuyin)]")
        _notifyCandidates()
    }

    // MARK: - ,, Command

    /// 組字會取代選取的文字。有選取時，`,` 與 `,,` 指令打到一半不可寫進文件，否則選取的文字會消失
    static func keepsSelection(_ composing: String) -> Bool {
        composing == "," || composing.hasPrefix(",,")
    }

    private func _dispatchCommaCommand() {
        let cmd = _commaCommandBuffer.lowercased()
        _isInCommaCommand = false; _commaCommandBuffer = ""
        _resetComposing()

        let modeMap: [String: InputMode] = [
            "t": .t, "s": .s, "ts": .ts, "st": .st
        ]
        if cmd == "cm" { delegate?.engineDidRequestHelper(.commit); return }
        if cmd == "sh" { delegate?.engineDidRequestHelper(.shell); return }
        if cmd == "say" { delegate?.engineDidRequestHelper(.chat); return }
        if cmd == "ai" { delegate?.engineDidRequestHelper(.rewrite); return }
        if cmd == "rl" { cinTable.reload(); CommaCommandRunner.reload(); delegate?.engineDidShowToast("字表已重載"); return }
        // ── 剪貼簿處理 ,,v 系列 ──
        if cmd == "v" || cmd == "vt" || cmd == "vs" {
            guard let text = ClipboardProcessor.plainText(), !text.isEmpty else {
                delegate?.engineDidShowToast("剪貼簿為空"); return
            }
            let result: String
            switch cmd {
            case "vt":  result = ClipboardProcessor.toTraditional(text)
            case "vs":  result = ClipboardProcessor.toSimplified(text)
            default:    result = text
            }
            delegate?.engineDidPasteText(result); return
        }
        if cmd == "c" { delegate?.engineDidShowToast(_currentModeLabel); return }
        if cmd == "zh" {
            _isZhuyinMode.toggle()
            if _isZhuyinMode {
                _isSameSoundMode = false; _sameSoundBase = ""
            }
            delegate?.engineDidShowToast(_isZhuyinMode ? "注" : _currentModeLabel)
            if !_isZhuyinMode { _clearZhuyinSlots(); _currentCandidates = []; _notifyCandidates() }
            return
        }
        if cmd == "h" {
            let help = """
            【喵米輸入法 使用指南】

            ▎基本輸入
            • 輸入字根碼後按空白鍵送出
            • V/R/S/F 快速選第 2/3/4/5 個候選字
            • 數字鍵 1-9 選字（多候選時）

            ▎特殊指令（輸入 ,, 開頭）
            • ,,T 繁體  ,,S 簡體
            • ,,TS 繁→簡  ,,ST 簡→繁
            • ,,ZH 注音查碼  ,,TO 同音字
            • ,,RL 重載字表
            • ,,AI 修飾文句，可反覆修改；先複製文字會自動帶入（需開啟喵米小幫手）
            • ,,CM 用中文寫 commit 說明，轉成英文貼上
            • ,,SH 用中文問一行終端機指令，只貼上、不執行
            • ,,SAY 跟貓娘聊天
            • ,,C 顯示目前模式
            • ,,H 顯示本說明

            ▎剪貼簿處理
            • ,,V 貼上純文字（去格式）
            • ,,VT 貼上簡→繁  ,,VS 貼上繁→簡

            ▎自訂指令
            • 設定檔：~/Library/Application Support/MiaoMi/commands.json
            • ,,RL 重載字表及自訂指令
            """
            delegate?.engineDidCommit(help)
            return
        }
        if cmd == "to" {
            _isSameSoundMode.toggle()
            if _isSameSoundMode {
                _isZhuyinMode = false; _clearZhuyinSlots()
                _sameSoundBase = ""; _composing = ""
                delegate?.engineDidClearComposing()
                delegate?.engineDidShowToast("同音字模式：打碼送字後列同音字")
            } else {
                _sameSoundBase = ""; _composing = ""
                delegate?.engineDidClearComposing()
                _currentCandidates = []; _notifyCandidates()
                delegate?.engineDidShowToast(_currentModeLabel)
            }
            return
        }
        // ── 外部指令 commands.json ──
        if CommaCommandRunner.tryExecute(cmd, toast: { [weak self] msg in
            DispatchQueue.main.async { self?.delegate?.engineDidShowToast(msg) }
        }) { return }
        guard let mode = modeMap[cmd] else {
            delegate?.engineDidShowToast("未知命令 ,,\(cmd.uppercased())\n輸入 ,,H 查看說明"); return
        }
        // 清除所有查詢模式旗標
        _isZhuyinMode = false; _clearZhuyinSlots()
        _isSameSoundMode = false; _sameSoundBase = ""
        _currentCandidates = []; _notifyCandidates()
        _inputMode = mode
        delegate?.engineDidShowToast(Self.modeLabels[mode] ?? "繁中")
    }

    /// Switch to a named mode (used by space-swipe cycle). Returns the display label.
    @discardableResult
    func switchToMode(_ name: String) -> String { sync {
        let modeMap: [String: InputMode] = [
            "t": .t, "s": .s, "ts": .ts, "st": .st
        ]
        if name == "zh" {
            if !_isZhuyinMode { _isZhuyinMode = true; _clearZhuyinSlots() }
            _isSameSoundMode = false; _sameSoundBase = ""; _composing = ""
            delegate?.engineDidShowToast("注")
            return "注"
        }
        if name == "to" {
            if !_isSameSoundMode {
                _isSameSoundMode = true; _sameSoundBase = ""; _composing = ""
                delegate?.engineDidClearComposing()
            }
            if _isZhuyinMode { _exitZhuyinModeImpl() }
            delegate?.engineDidShowToast("同音字模式")
            return "同"
        }
        // Regular input mode
        if _isZhuyinMode { _isZhuyinMode = false; _clearZhuyinSlots(); _currentCandidates = []; _notifyCandidates() }
        if _isSameSoundMode { _isSameSoundMode = false; _sameSoundBase = ""; _composing = "" }
        if let mode = modeMap[name] {
            _inputMode = mode
            let label = Self.modeLabels[mode] ?? "繁中"
            delegate?.engineDidShowToast(label)
            return label
        }
        return ""
    } }

    // MARK: - Internal impl (called from within queue, no locking)

    private func _handleBackspaceImpl() {
        if _isInCommaCommand {
            if _commaCommandBuffer.isEmpty {
                _isInCommaCommand = false; _composing = ","
                _refreshCandidates(); _notifyComposing(); _notifyCandidates()
            } else {
                _commaCommandBuffer = String(_commaCommandBuffer.dropLast())
                _composing = ",," + _commaCommandBuffer; _notifyComposing()
            }
            return
        }
        if _isZhuyinMode {
            if _currentCandidates.isEmpty && !_zhuyinBuffer.isEmpty {
                _backspaceZhuyin()
                if _zhuyinBuffer.isEmpty { delegate?.engineDidClearComposing() }
                else { delegate?.engineDidUpdateComposing(_zhuyinBuffer) }
            } else if !_currentCandidates.isEmpty {
                _currentCandidates = []; _notifyCandidates()
                delegate?.engineDidUpdateComposing(_zhuyinBuffer)
            }
            return
        }
        if _composing.isEmpty { return }
        _composing = String(_composing.dropLast())
        if _composing.isEmpty { _resetComposing() }
        else {
            _isWildcard = _composing.contains("*")
            _refreshCandidates(); _notifyComposing(); _notifyCandidates()
        }
    }

    private func _selectCandidateImpl(at index: Int) {
        DebugLog.log("MiaoMiKB: selectCandidate idx=\(index) count=\(_currentCandidates.count) zhuyin=\(_isZhuyinMode ? 1 : 0)")
        guard index < _currentCandidates.count else { return }
        if _isZhuyinMode {
            let full = _currentCandidates[index]
            let char = String(full.prefix(1))
            let codes = cinTable.reverseLookup(char)
            _commitText(char)
            if !codes.isEmpty { delegate?.engineDidShowToast("\(char) → \(codes.joined(separator: " / "))") }
            _clearZhuyinSlots(); _currentCandidates = []; _notifyCandidates()
            _exitZhuyinModeImpl()
        } else if _isSameSoundMode && !_sameSoundBase.isEmpty {
            let char = _currentCandidates[index]
            let codes = cinTable.reverseLookup(char)
            delegate?.engineDidCommit(char)
            if !codes.isEmpty { delegate?.engineDidShowToast("\(char) → \(codes.joined(separator: " / "))") }
            _sameSoundBase = ""; _composing = ""; _currentCandidates = []
            delegate?.engineDidClearComposing(); _notifyCandidates()
        } else if _composing.isEmpty {
            _commitText(_currentCandidates[index])
        } else {
            _commitText(_currentCandidates[index])
        }
    }

    // MARK: - Internal

    public func validNextKeys() -> Set<Character> {
        sync {
            guard !_composing.isEmpty else { return [] }
            return cinTable.validNextKeys(after: _composing)
        }
    }

    private func _refreshCandidates() {
        let code = _composing
        let raw = _isWildcard ? cinTable.wildcardLookup(code) : cinTable.lookup(code)
        _currentCandidates = CandidateRanker.rank(raw: raw, mode: _inputMode, cinTable: cinTable)
    }

    private func _commitText(_ text: String) {
        DebugLog.log("MiaoMiKB: commitText count=\(text.count) sameSound=\(_isSameSoundMode ? 1 : 0)")
        // Same-sound step 1 → step 2
        if _isSameSoundMode && _sameSoundBase.isEmpty && text.count == 1 {
            let results = zhuyinLookup.lookup(text)
            DebugLog.log("MiaoMiKB: sameSound lookup results=\(results.count)")
            if !results.isEmpty {
                _sameSoundBase = text
                DebugLog.log("MiaoMiKB: sameSound chars=\(results.first?.chars.count ?? 0)")
                _handleSameSound(); return
            }
        }

        delegate?.engineDidCommit(text)
        _prevCommitted = _lastCommitted
        _lastCommitted = text.count == 1 ? text : String(text.suffix(1))

        // 教練只看一般打字：萬用字元、注音、同音字都不算
        let typed = _isWildcard || _isZhuyinMode || _isSameSoundMode ? "" : _composing
        _composing = ""; _currentCandidates = []
        _isWildcard = false
        if _isSameSoundMode {
            // Stay in same-sound mode — reset for next character
            _sameSoundBase = ""; _composing = ""
            delegate?.engineDidClearComposing()
        } else {
            _sameSoundBase = ""
        }
        _notifyCandidates()

        if prefs.codeCoach, !typed.isEmpty,
           let lesson = codeCoach.lesson(for: text, typed: typed, in: cinTable) {
            delegate?.engineDidCoach(lesson)
        }
    }

    private func _resetComposing() {
        _composing = ""; _currentCandidates = []; _isWildcard = false
        _sameSoundBase = ""
        _isInCommaCommand = false; _commaCommandBuffer = ""
        _clearZhuyinSlots()
        delegate?.engineDidClearComposing()
        _notifyCandidates()
    }

    private func _notifyComposing() { delegate?.engineDidUpdateComposing(_composing) }
    private func _notifyCandidates() { delegate?.engineDidUpdateCandidates(_currentCandidates) }
}
