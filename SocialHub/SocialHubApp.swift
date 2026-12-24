import SwiftUI

@main
struct SocialHubApp: App {
    @StateObject private var store = HubStore()
    @StateObject private var wellbeing = WellbeingManager()
    @StateObject private var accounts = DirectAccounts()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSplash = !AppLaunch.isUITesting
    @State private var showWelcome = false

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
            ZStack {
                // WellbeingGuard reads the environment objects, so it must sit inside
                // (before) the .environmentObject modifiers that provide them.
                HomeView()
                    .modifier(WellbeingGuard())
                    .environmentObject(store)
                    .environmentObject(wellbeing)
                    .environmentObject(accounts)

                if showSplash {
                    AuroraSplash {
                        withAnimation(.easeOut(duration: 0.2)) { showSplash = false }
                        if AppLaunch.shouldShowWelcome && wellbeing.lock == nil { showWelcome = true }
                    }
                    .transition(.opacity)
                    .zIndex(1)
                }
            }
                .sheet(isPresented: $showWelcome) { WelcomeView() }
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
