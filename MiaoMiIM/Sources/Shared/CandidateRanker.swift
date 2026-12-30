import Foundation

/// 候選字維持字表順序，只依目前模式過濾或轉換繁簡。純記憶體操作，每個按鍵都會執行。
enum CandidateRanker {

    static func rank(raw: [String], mode: InputEngine.InputMode, cinTable: CINTable) -> [String] {
        var candidates = raw
        switch mode {
        case .ts:
            var seen = Set<String>()
            candidates = candidates.compactMap { ch in
                let s = cinTable.convert(ch, map: cinTable.t2s)
                return seen.insert(s).inserted ? s : nil
            }
        case .st:
            var seen = Set<String>()
            candidates = candidates.compactMap { ch in
                let t = cinTable.convert(ch, map: cinTable.s2t)
                return seen.insert(t).inserted ? t : nil
            }
        case .s:
            let t2s = cinTable.t2s
            candidates = candidates.filter { ch in
                guard let s = t2s[ch] else { return true }; return s == ch
            }
        case .t: break
        }

        return candidates
    }
}
