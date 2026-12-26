import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var bridge: DeepLinkBridge

    var body: some View {
        TabView(selection: $bridge.activeTab) {
            HomeTranslateView()
                .tabItem {
                    Label("Dịch ảnh", systemImage: "text.bubble.fill")
                }
                .tag(0)

            HistoryView()
                .tabItem {
                    Label("Lịch sử", systemImage: "clock.arrow.circlepath")
                }
                .tag(1)

            SettingsView()
                .tabItem {
                    Label("Cài đặt", systemImage: "gearshape.fill")
                }
                .tag(2)
        }
    }
}
