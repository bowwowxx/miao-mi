import SwiftUI

struct RewriteView: View {
    @ObservedObject var flow: RewriteFlow
    private enum Box { case old, new }
    @FocusState private var focus: Box?
    private var working: Bool { flow.state == .working }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("修飾文句").font(.headline)
                Spacer()
                Group {
                    Picker("語氣", selection: $flow.tone) {
                        ForEach(RewriteFlow.Tone.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("來源", selection: Binding(get: { flow.config.source }, set: { flow.use($0) })) {
                        ForEach(AISource.allCases, id: \.self) { Text(flow.config.name(of: $0)).tag($0) }
                    }
                }
                .fixedSize()
                .disabled(working)
                // 不設 Esc：誤按會丟掉改到一半的文字
                Button { flow.close() } label: { Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary) }
                    .buttonStyle(.plain).help("關閉").accessibilityLabel("關閉")
            }
            box("舊的", flow.old) {
                if flow.polished {
                    ScrollView {
                        Text(flow.old).font(.system(size: 15)).lineSpacing(4).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 5)
                    }
                    .softField(focused: false)
                } else {
                    editor("輸入或貼上要修飾的文字", $flow.old, .old).softField(focused: focus == .old)
                }
            }
            box("AI 修好的", flow.new) {
                editor("修好的文字會出現在這裡", $flow.new, .new)
                    .disabled(!flow.polished)
                    .padding(.trailing, 26)   // 留給複製圖示，不蓋住文字
                    .softField(focused: focus == .new)
                    .overlay(alignment: .topTrailing) {
                        if !flow.new.isEmpty { CopyButton { flow.copy(flow.new) }.padding(6) }
                    }
            }
            HStack(spacing: 8) {
                switch flow.state {
                case .working:
                    ProgressView().controlSize(.small)
                    Text("\(flow.config.name(of: flow.config.source)) 修飾中⋯").foregroundStyle(.secondary)
                case .failed(let error):
                    Label(error.message, systemImage: "exclamationmark.triangle").lineLimit(2).textSelection(.enabled)
                default:
                    Text(flow.polished ? "下面的文字可以再改、再送出" : "").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("清空") { flow.clear() }.disabled(working || flow.old.isEmpty && flow.new.isEmpty)
                if working {
                    Button("停止") { flow.stop() }
                } else {
                    Button("送出 ⌘↩") { flow.submit() }
                        .keyboardShortcut(.return, modifiers: .command)
                        .buttonStyle(.borderedProminent).disabled(!flow.canSubmit)
                }
            }
        }
        .padding(16)
        .frame(minWidth: 560, maxWidth: .infinity, minHeight: 420, maxHeight: .infinity)
        .onAppear { refocus() }
        .onChange(of: flow.state) { refocus() }
        .onChange(of: flow.polished) { refocus() }
    }

    private func refocus() { if !working { focus = flow.polished ? .new : .old } }

    private func box(_ title: String, _ text: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text.isEmpty ? title : "\(title)・\(text.count) 字").font(.caption).foregroundStyle(.secondary)
            content().frame(maxHeight: .infinity)
        }
    }

    private func editor(_ hint: String, _ text: Binding<String>, _ which: Box) -> some View {
        TextEditor(text: text)
            .font(.system(size: 15))
            .lineSpacing(4)
            .scrollContentBackground(.hidden)
            .focused($focus, equals: which)
            .disabled(working)
            .opacity(working ? 0.5 : 1)
            .overlay(alignment: .topLeading) {
                if text.wrappedValue.isEmpty {
                    Text(hint).font(.system(size: 15)).foregroundStyle(.tertiary).padding(.leading, 5).allowsHitTesting(false)
                }
            }
    }
}

/// 文字框右上角的複製圖示，按下後短暫變成打勾
private struct CopyButton: View {
    let copy: () -> Void
    @State private var copied = false

    var body: some View {
        Button { copy(); copied = true } label: {
            Image(systemName: copied ? "checkmark" : "doc.on.doc").foregroundStyle(copied ? Color.green : .secondary)
                .frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("複製全文").accessibilityLabel("複製全文")
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}
