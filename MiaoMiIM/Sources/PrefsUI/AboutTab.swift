import SwiftUI

struct AboutTab: View {
    private static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    private static let mascot = NSImage(contentsOfFile: (Bundle.main.resourcePath ?? "") + "/mascot/idle.png")

    var body: some View {
        Form {
            VStack(spacing: 4) {
                if let image = Self.mascot {
                    Image(nsImage: image).resizable().scaledToFit().frame(height: 110).accessibilityHidden(true)
                }
                Text("喵米").font(.title.bold())
                Text("版本 \(Self.version)").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)

            Section {
                row("空白鍵", "送字")
                row("數字鍵", "選字")
                row("Shift + 8", "不確定的碼用 * 代替")
                row(",,ZH", "用注音查嘸蝦米碼")
                row(",,TO", "找同音字")
            } header: {
                Text("打字")
            }

            Section {
                row(",,AI", "修飾文句")
                row(",,SAY", "跟貓娘聊天")
                row(",,SH", "用中文問終端機指令")
                row(",,CM", "用中文寫 commit 說明")
            } header: {
                Text("喵米小幫手")
            } footer: {
                Text("指令打完按空白鍵。打 ,,H 可看全部指令。")
            }

            Section {
                DisclosureGroup("授權") {
                    credit("OhMyBias（原始程式）", "MIT", "https://github.com/plateaukao/ohmybias")
                    credit("威注音（注音對照）", "MIT")
                    credit("OpenCC（繁簡對照）", "Apache 2.0")
                    credit("萌典（字頻）", "CC0")
                }
                Button("打開喵米資料夾") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: AppConstants.sharedDir))
                }
            }
        }
        .formStyle(.grouped)
    }

    private func row(_ key: String, _ text: String) -> some View {
        LabeledContent(key) { Text(text) }
    }

    @ViewBuilder
    private func credit(_ name: String, _ license: String, _ url: String? = nil) -> some View {
        LabeledContent {
            Text(license)
        } label: {
            if let url { Link(name, destination: URL(string: url)!) } else { Text(name) }
        }
    }
}
