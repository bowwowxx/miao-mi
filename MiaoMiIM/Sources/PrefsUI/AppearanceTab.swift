import SwiftUI

struct AppearanceTab: View {
    @Bindable var store: PrefsStore

    private var isFixed: Bool { store.panelPosition == "fixed" }
    /// 兩種位置各記一個字級，這裡只調目前使用的那一個
    private var size: Binding<Double> {
        let source = isFixed ? $store.fixedFontSize : $store.fontSize
        return Binding(get: { source.wrappedValue }, set: { source.wrappedValue = $0.rounded() })
    }

    var body: some View {
        Form {
            Section("選字窗") {
                preview
                Picker("位置", selection: $store.panelPosition) {
                    Text("跟著游標").tag("cursor")
                    Text("螢幕下方").tag("fixed")
                }
                if !isFixed {
                    Picker("排列", selection: $store.cursorHorizontal) {
                        Text("直排").tag(false)
                        Text("橫排").tag(true)
                    }
                }
                LabeledContent("字體大小") {
                    HStack {
                        Slider(value: size, in: 10...(isFixed ? 48 : 30))
                        Text("\(Int(size.wrappedValue))").monospacedDigit().frame(width: 24, alignment: .trailing)
                    }
                }
                Toggle("字體加粗", isOn: $store.highContrast)
            }

            Section {
                Toggle("顯示貓娘", isOn: $store.showMascot)
                Toggle("切換到喵米時顯示目前模式", isOn: $store.showActivateToast)
            }
        }
        .formStyle(.grouped)
    }

    private var preview: some View {
        let layout = isFixed || store.cursorHorizontal
            ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
        return layout {
            Text("1 喵")
            Text("2 米").foregroundStyle(.secondary)
            Text("3 貓").foregroundStyle(.secondary)
        }
        .font(.system(size: size.wrappedValue, weight: store.highContrast ? .bold : .regular))
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.background, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator))
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}
