import SwiftUI

@main
struct SocialHubApp: App {
    @StateObject private var store = HubStore()
    @StateObject private var wellbeing = WellbeingManager()
    @StateObject private var accounts = DirectAccounts()
    @Environment(\.scenePhase) private var scenePhase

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
                .onChange(of: scenePhase) { phase in
                    wellbeing.sceneChanged(phase)
                    if phase == .active { store.refreshConnections() }
                }
        }
    }
}
