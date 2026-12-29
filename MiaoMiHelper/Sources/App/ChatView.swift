import SwiftUI

struct ChatView: View {
    @ObservedObject var flow: ChatFlow
    /// 缺圖時只顯示文字
    var imageDir = (Bundle.main.resourcePath ?? "") + "/mascot"
    @FocusState private var typing: Bool
    /// 等超過 5 秒，多半是在上網查
    @State private var waiting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("跟貓娘聊天").font(.headline)
                Spacer()
                Picker("來源", selection: Binding(get: { flow.config.source }, set: { flow.use($0) })) {
                    ForEach(AISource.allCases, id: \.self) { Text(flow.config.name(of: $0)).tag($0) }
                }
                .fixedSize()
                .disabled(flow.state == .working)
                // 不放在輸入框旁邊，會被當成送出
                Button { flow.close() } label: { Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction).help("關閉").accessibilityLabel("關閉")
            }
            HStack(alignment: .center, spacing: 4) {
                if let image = NSImage(contentsOfFile: "\(imageDir)/\(flow.face).png") {
                    Image(nsImage: image).resizable().scaledToFit().frame(width: 96, height: 96).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 6) {
                    if !flow.question.isEmpty {
                        Text(flow.question).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    bubble
                }
                Spacer(minLength: 0)
            }
            TextField("想聊什麼？", text: $flow.input)
                .softField(focused: typing)
                .focused($typing)
                .disabled(flow.state == .working)
                .onSubmit { flow.submit() }
            Text("按 Enter 送出，Esc 關閉").font(.caption)
            Text("她不記得上一句，也看不到你的檔案和螢幕。" + (flow.canSearch ? "會變動的事會上網查" : "\(flow.config.name(of: flow.config.source)) 不能上網查")).font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { typing = true }
        .task(id: flow.state) {
            waiting = false
            guard flow.state == .working, flow.canSearch else { return }
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { waiting = true }
        }
        .onChange(of: flow.state) { if flow.state != .working { typing = true } }
    }

    private var bubble: some View {
        Group {
            switch flow.state {
            case .answered(let text): Text(text).textSelection(.enabled)
            case .failed(let error):  Label(error.message, systemImage: "exclamationmark.triangle").textSelection(.enabled)
            case .working:            Text(waiting ? "我查一下喔⋯⋯" : "嗯⋯⋯").foregroundStyle(.secondary)
            default:                  Text("主人，找我嗎？")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.08)))
        .overlay(alignment: .leading) {
            Path { p in p.move(to: .init(x: 0, y: 0)); p.addLine(to: .init(x: -7, y: 6)); p.addLine(to: .init(x: 0, y: 12)) }
                .fill(Color.primary.opacity(0.08)).frame(width: 0, height: 12)
        }
    }
}
