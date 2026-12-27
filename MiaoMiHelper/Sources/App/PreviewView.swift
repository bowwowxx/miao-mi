import SwiftUI

struct PreviewView: View {
    @ObservedObject var flow: RewriteFlow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("AI 改寫").font(.headline)
                Spacer()
                Picker("來源", selection: Binding(get: { flow.config.source }, set: { flow.use($0) })) {
                    ForEach(AISource.allCases, id: \.self) { Text(flow.config.name(of: $0)).tag($0) }
                }
                .fixedSize()
            }
            block("原文", flow.original, .secondary)
            switch flow.state {
            case .result(let text):
                block("改寫後", text, .primary)
            case .failed(let error):
                VStack(alignment: .leading, spacing: 8) {
                    Label(error.message, systemImage: "exclamationmark.triangle").textSelection(.enabled)
                    if case .unreachable = error {
                        Button("改用 \(flow.config.name(of: .claude))（文字會送到雲端）") { flow.use(.claude) }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            default:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("\(flow.config.name(of: flow.config.source)) 改寫中⋯").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 70)
            }
            HStack {
                Button("重試") { flow.retry() }.disabled(flow.state == .working)
                Spacer()
                Button("取消") { flow.cancel() }.keyboardShortcut(.cancelAction)
                Button("替換") { flow.accept() }.keyboardShortcut(.defaultAction).disabled(!hasResult)
            }
        }
        .padding(16)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var hasResult: Bool { if case .result = flow.state { return true } else { return false } }

    private func block(_ title: String, _ text: String, _ color: HierarchicalShapeStyle) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            ScrollView {
                Text(text).foregroundStyle(color).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(8)
            }
            .frame(height: min(180, max(44, CGFloat(text.count / 30 + text.filter(\.isNewline).count + 1) * 18 + 16)))
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
        }
    }
}
