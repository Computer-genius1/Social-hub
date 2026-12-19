import SwiftUI

@main
struct SocialHubApp: App {
    @StateObject private var store = HubStore()
    @StateObject private var wellbeing = WellbeingManager()
    @StateObject private var accounts = DirectAccounts()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        if ProcessInfo.processInfo.arguments.contains("-ui-testing") {
            // UI tests start from a clean, default app every time.
            if let domain = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: domain)
            }
            Keychain.deleteAll()
        }
        Keychain.clearIfFreshInstall()
    }

    var body: some Scene {
        WindowGroup {
            // WellbeingGuard reads the environment objects, so it must sit inside
            // (before) the .environmentObject modifiers that provide them.
            HomeView()
                .modifier(WellbeingGuard())
                .environmentObject(store)
                .environmentObject(wellbeing)
                .environmentObject(accounts)
                .preferredColorScheme(.dark)
                .tint(Color.hubAccent)
                .task {
                    // After the first frame, quietly start WebKit so the first hub opens fast.
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    WebViewCache.shared.prewarm()
                }
                .onChange(of: scenePhase) { phase in
                    wellbeing.sceneChanged(phase)
                    if phase == .active { store.refreshConnections() }
                }
        }
    }
}
