import SwiftUI

@main
struct MyScreenTranslatorApp: App {
    @StateObject private var settings = AppSettings.shared
    @StateObject private var history = HistoryStore.shared
    @StateObject private var bridge = DeepLinkBridge.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(history)
                .environmentObject(bridge)
                .onAppear {
                    bridge.checkPending()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        bridge.checkPending()
                    }
                }
                .onOpenURL { _ in
                    bridge.checkPending()
                }
        }
    }
}
