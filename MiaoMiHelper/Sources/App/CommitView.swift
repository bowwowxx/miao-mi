import SwiftUI

struct CommitView: View {
    @ObservedObject var flow: CommitFlow
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("寫 commit 說明").font(.headline)
                Spacer()
                Picker("來源", selection: Binding(get: { flow.config.source }, set: { flow.use($0) })) {
                    ForEach(AISource.allCases, id: \.self) { Text(flow.config.name(of: $0)).tag($0) }
                }
                .fixedSize()
            }
            TextField("用中文說改了什麼", text: $flow.input, axis: .vertical)
                .lineLimit(2...5)
                .textFieldStyle(.roundedBorder)
                .focused($typing)
                .disabled(flow.state != .editing)
                .onSubmit { flow.submit() }
            switch flow.state {
            case .working:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("\(flow.config.name(of: flow.config.source)) 寫英文說明中⋯").foregroundStyle(.secondary)
                }
            case .result(let message):
                Text(message).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                Text("只會貼上，不會執行").font(.caption).foregroundStyle(.secondary)
            case .failed(let error):
                Label(error.message, systemImage: "exclamationmark.triangle").textSelection(.enabled)
            default:
                EmptyView()
            }
            HStack {
                if flow.state != .editing { Button("修改") { flow.edit() } }
                Spacer()
                Button("取消") { flow.cancel() }.keyboardShortcut(.cancelAction)
                switch flow.state {
                case .result:
                    Button("貼上指令 ⌘↩") { flow.accept(wholeCommand: true) }.keyboardShortcut(.return, modifiers: .command)
                    Button("貼上說明 ↩") { flow.accept(wholeCommand: false) }.keyboardShortcut(.defaultAction)
                case .failed:
                    Button("重試") { flow.submit() }.keyboardShortcut(.defaultAction)
                default:
                    Button("寫成英文") { flow.submit() }.disabled(flow.state == .working)
                }
            }
        }
        .padding(16)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { typing = true }
        .onChange(of: flow.state) { if flow.state == .editing { typing = true } }
    }
}
