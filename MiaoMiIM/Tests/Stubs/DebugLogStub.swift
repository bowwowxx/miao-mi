/// 測試用替身：不寫檔，只把訊息留在記憶體供檢查
/// (which depends on MiaoMiPrefs.debugMode and file I/O).
enum DebugLog {
    static var messages: [String] = []
    static func log(_ msg: String) { messages.append(msg) }
}
