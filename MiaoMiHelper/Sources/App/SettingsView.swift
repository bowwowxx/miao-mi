import SwiftUI
import Combine
import ServiceManagement

struct SettingsView: View {
    let configPath: String
    @State private var config = AIConfig()
    @State private var broken = false
    @State private var trusted = AXIsProcessTrusted()
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section("權限") {
                LabeledContent(AppConstants.accessibilityPermissionName) {
                    if trusted {
                        Label("已開啟", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("前往開啟⋯") {
                            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
                        }
                    }
                }
                Text(",,CM 與 ,,SH 貼上結果時需要。").font(.caption).foregroundStyle(.secondary)
            }
            Section("AI 來源") {
                if broken {
                    Text("ai.json 格式錯誤，請先修正。").foregroundStyle(.red)
                } else {
                    Picker("使用", selection: $config.source) {
                        ForEach(AISource.allCases, id: \.self) { Text(config.name(of: $0)).tag($0) }
                    }
                    if config.source == .local {
                        TextField("位址", text: $config.localURL, prompt: Text("http://主機:8888/v1"))
                        TextField("模型", text: $config.localModel)
                    } else {
                        TextField("模型", text: config.source == .claude ? $config.claudeModel : $config.codexModel,
                                  prompt: Text(followed.isEmpty ? "預設" : followed))
                        Text("自動讀取 \(config.source == .claude ? "Claude Code" : "Codex") 目前的設定；想固定用某個模型再填。")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("送出的文字會送到 \(config.source == .claude ? "Anthropic" : "OpenAI")。需要先安裝並登入 \(config.source.rawValue) 指令。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Button("在 Finder 顯示設定檔") {
                    if !FileManager.default.fileExists(atPath: configPath) { try? config.save(path: configPath) }
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: configPath)])
                }
            }
            Section {
                Toggle("登入時自動啟動", isOn: $atLogin)
                Button("結束小幫手") { NSApp.terminate(nil) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 490)
        .onAppear(perform: load)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in load() }
        .onReceive(tick) { _ in trusted = AXIsProcessTrusted() }
        .onChange(of: config) { if !broken { try? config.save(path: configPath) } }
        .onChange(of: atLogin) {
            try? atLogin ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        }
    }

    /// 留空時實際會用的模型
    private var followed: String { config.source == .claude ? CLISettings.claudeModel : CLISettings.codexModel }

    private func load() {
        if let c = try? AIConfig.load(path: configPath) { config = c; broken = false } else { broken = true }
    }
}
