import AppKit

/// 借用剪貼簿前後的保存與還原
struct ClipboardSnapshot {
    /// 剪貼簿管理工具的慣例：有這個標記的內容不收錄
    static let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    private let items: [[(NSPasteboard.PasteboardType, Data)]]

    init(_ pb: NSPasteboard) {
        items = (pb.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }
    }

    func restore(to pb: NSPasteboard) {
        pb.clearContents()
        pb.writeObjects(items.map { contents in
            let item = NSPasteboardItem()
            contents.forEach { item.setData($0.1, forType: $0.0) }
            return item
        })
    }

    /// 暫時放入文字
    static func put(_ text: String, on pb: NSPasteboard) {
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setString("", forType: transient)
        pb.clearContents()
        pb.writeObjects([item])
    }
}
