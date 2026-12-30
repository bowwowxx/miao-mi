import SwiftUI

struct ContentView: View {
    @Bindable var store: PrefsStore

    var body: some View {
        if store.hasSeenWelcome {
            mainView
        } else {
            WelcomeView { store.hasSeenWelcome = true }
        }
    }

    private var mainView: some View {
        TabView {
            InputTab(store: store).tabItem { Text("輸入") }
            AppearanceTab(store: store).tabItem { Text("外觀") }
            AboutTab().tabItem { Text("關於") }
        }
        .padding(.top, 8)
        .frame(minWidth: 460, minHeight: 480)
    }
}
