import SwiftUI

extension View {
    /// 輸入框：系統預設的藍色外框太搶眼，改成細框
    func softField(focused: Bool) -> some View {
        textFieldStyle(.plain)
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color(nsColor: .textBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(focused ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.18)))
    }
}
