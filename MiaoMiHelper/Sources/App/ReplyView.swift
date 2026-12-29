import SwiftUI

struct ReplyView: View {
    @ObservedObject var flow: CommitFlow
    @ObservedObject var draft: ReplyDraft
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("幫我回").font(.headline)
                Spacer()
                Picker("語氣", selection: Binding(get: { draft.tone }, set: { draft.tone = $0; flow.resubmit() })) {
                    ForEach(ReplyDraft.Tone.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .fixedSize()
                Picker("來源", selection: Binding(get: { flow.config.source }, set: { flow.use($0) })) {
                    ForEach(AISource.allCases, id: \.self) { Text(flow.config.name(of: $0)).tag($0) }
                }
                .fixedSize()
            }
            Text("剛複製的訊息").font(.caption).foregroundStyle(.secondary)
            Text(draft.message).lineLimit(6).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
            TextField("想回的重點，例如：可以，但要延到週五（可留空）", text: $flow.input, axis: .vertical)
                .lineLimit(2...5)
                .textFieldStyle(.roundedBorder)
                .focused($typing)
                .disabled(flow.state != .editing)
                .onSubmit { flow.submit() }
            switch flow.state {
            case .working:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("\(flow.config.name(of: flow.config.source)) 寫回覆中⋯").foregroundStyle(.secondary)
                }
            case .result(let reply):
                ViewThatFits(in: .vertical) {
                    replyText(reply)
                    ScrollView { replyText(reply) }
                }
                .frame(maxHeight: 260)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(0.1)))
                Text("只會貼上，不會送出").font(.caption).foregroundStyle(.secondary)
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
                    Button("貼上 ↩") { flow.accept { $0 } }.keyboardShortcut(.defaultAction)
                case .failed:
                    Button("重試") { flow.submit() }.keyboardShortcut(.defaultAction)
                default:
                    Button("寫回覆") { flow.submit() }.disabled(flow.state == .working)
                }
            }
        }
        .padding(16)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { typing = true }
        .onChange(of: flow.state) { if flow.state == .editing { typing = true } }
    }

    private func replyText(_ s: String) -> some View {
        Text(s).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(8)
    }
}
