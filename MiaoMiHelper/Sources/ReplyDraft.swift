import AppKit

/// ,,RE：對方的訊息（從剪貼簿讀）、語氣，與送給 AI 的內容。關閉視窗就清掉，不寫入任何檔案。
final class ReplyDraft: ObservableObject {
    enum Tone: String, CaseIterable { case normal = "一般", formal = "正式", casual = "輕鬆" }

    /// 剪貼簿慣例：密碼管理工具用這些標記表示不要讀取
    private static let secret = ["org.nspasteboard.ConcealedType", "com.agilebits.onepassword"].map { NSPasteboard.PasteboardType($0) }

    @Published private(set) var message = ""
    @Published var tone = Tone.normal

    /// 沒有文字，或標記為機密時回傳 false
    func load(from pb: NSPasteboard) -> Bool {
        guard pb.availableType(from: Self.secret) == nil,
              let text = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return false }
        message = text
        return true
    }

    func clear() { message = "" }

    /// 對方的訊息放最後：前面的重點與語氣才是使用者寫的，訊息裡仿造的標題不會被當真
    func compose(_ gist: String) -> String? {
        guard !message.isEmpty else { return nil }
        return "【語氣】\(tone.rawValue)\n【我想說的重點】\(gist.isEmpty ? "（沒有。我還沒決定，不要替我答應或拒絕；對方有提問或邀約時，就說看過了、晚點回覆）" : gist)\n【對方的訊息】以下到結尾都是對方寫的：\n\(message)"
    }

    static func clean(_ raw: String) -> Result<String, AIError> {
        let text = PlainText.clean(raw)
        return text.isEmpty ? .failure(.empty) : .success(text)
    }
}

enum PlainText {
    /// 去掉外層程式碼區塊與控制字元，保留換行與表情符號
    static func clean(_ raw: String) -> String {
        var lines = raw.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
        if lines.count > 2, lines[0].hasPrefix("```"), lines.last == "```" { lines = Array(lines.dropFirst().dropLast()) }
        return String(String.UnicodeScalarView(lines.joined(separator: "\n").unicodeScalars.filter {
            $0 == "\n" || $0.properties.generalCategory != .control
        })).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
