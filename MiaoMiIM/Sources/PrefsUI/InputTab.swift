import SwiftUI

struct InputTab: View {
    @Bindable var store: PrefsStore

    var body: some View {
        Form {
            Section {
                LabeledContent("嘸蝦米字表") {
                    Button("匯入⋯") { MiaoMiInputController.importTable(attachedTo: NSApp.keyWindow) }
                }
            } footer: {
                Text("選擇 liu.cin。只在這台電腦使用，不會上傳。")
            }

            EnglishToggleSection(store: store)

            Section {
                Toggle("拆碼教練", isOn: $store.codeCoach)
                if store.codeCoach { CoachCountRow() }
            } footer: {
                Text("同一個字有更短的打法時，貓娘會教你。")
            }
        }
        .formStyle(.grouped)
    }
}

/// 拆碼教練的統計（只有兩個總數）
private struct CoachCountRow: View {
    @State private var counts = MiaoMiInputController.codeCoach.counts

    var body: some View {
        LabeledContent("教過 \(counts.hints) 次，學會 \(counts.adopted) 次") {
            Button("歸零") {
                MiaoMiInputController.codeCoach.reset()
                refresh()
            }
            .disabled(counts == .init())
        }
        .onAppear { refresh() }
        // 設定視窗關閉只是隱藏，再打開時要重新讀取
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in refresh() }
    }

    private func refresh() { counts = MiaoMiInputController.codeCoach.counts }
}
