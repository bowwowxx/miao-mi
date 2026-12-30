import Foundation

enum TextAccessError: Error, Equatable { case noPermission, noTarget, secureInput }

/// 把文字貼到目前的 app
protocol TextAccess: AnyObject {
    /// 只確認目前的 app 可以貼上，不讀取內容
    func target(_ done: @escaping (Result<pid_t, TextAccessError>) -> Void)
    /// 貼到目前的位置，之後還原剪貼簿
    func paste(_ text: String)
    func copyToClipboard(_ text: String)
}
