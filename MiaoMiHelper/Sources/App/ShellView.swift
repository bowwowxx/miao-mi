import SwiftUI

struct ShellView: View {
    @ObservedObject var flow: CommitFlow
    @FocusState private var typing: Bool

    private var answer: ShellAnswer? {
        if case .result(let text) = flow.state { return ShellAnswer(text: text) }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("用中文問指令").font(.headline)
                Spacer()
                Picker("來源", selection: Binding(get: { flow.config.source }, set: { flow.use($0) })) {
                    ForEach(AISource.allCases, id: \.self) { Text(flow.config.name(of: $0)).tag($0) }
                }
                .fixedSize()
            }
            TextField("想做什麼？例如：找這個資料夾裡有寫到高鐵的檔案", text: $flow.input, axis: .vertical)
                .lineLimit(2...5)
                .textFieldStyle(.roundedBorder)
                .focused($typing)
                .disabled(flow.state != .editing)
                .onSubmit { flow.submit() }
            switch flow.state {
            case .working:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("\(flow.config.name(of: flow.config.source)) 想指令中⋯").foregroundStyle(.secondary)
                }
            case .failed(let error):
                Label(error.message, systemImage: "exclamationmark.triangle").textSelection(.enabled)
            default:
                if let answer { result(answer) }
            }
            HStack {
                if flow.state != .editing { Button("修改") { flow.edit() } }
                Spacer()
                Button("取消") { flow.cancel() }.keyboardShortcut(.cancelAction)
                if let answer {
                    // 會改動的指令換一組按鍵，避免連按 Enter 就貼上又執行
                    if answer.risky {
                        Button("貼上 ⌘↩") { flow.accept { ShellAnswer(text: $0).command } }.keyboardShortcut(.return, modifiers: .command)
                    } else {
                        Button("貼上 ↩") { flow.accept { ShellAnswer(text: $0).command } }.keyboardShortcut(.defaultAction)
                    }
                } else if case .failed = flow.state {
                    Button("重試") { flow.submit() }.keyboardShortcut(.defaultAction)
                } else {
                    Button("想指令") { flow.submit() }.disabled(flow.state == .working)
                }
            }
        }
        .padding(16)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { typing = true }
        .onChange(of: flow.state) { if flow.state == .editing { typing = true } }
    }

    @ViewBuilder private func result(_ answer: ShellAnswer) -> some View {
        Text(answer.command).font(.system(.body, design: .monospaced)).textSelection(.enabled)
            .foregroundStyle(answer.risky ? Color.red : Color.primary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(8)
            .background(RoundedRectangle(cornerRadius: 6).fill((answer.risky ? Color.red : Color.primary).opacity(0.06)))
        if !answer.note.isEmpty { Text(answer.note).textSelection(.enabled) }
        if answer.risky {
            Label("會改動或刪除東西，執行前先確認內容與所在的主機、叢集", systemImage: "exclamationmark.triangle.fill")
                .font(.caption).foregroundStyle(.red)
        }
        Text((answer.hasBlanks ? "< > 要換成實際的名稱。" : "") + "只會貼上，不會執行").font(.caption).foregroundStyle(.secondary)
    }
}
