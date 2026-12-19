import SwiftUI

@main
struct SocialHubApp: App {
    @StateObject private var store = HubStore()
    @StateObject private var wellbeing = WellbeingManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .environmentObject(wellbeing)
                .modifier(WellbeingGuard())
                .preferredColorScheme(.dark)
                .tint(Color.hubAccent)
                .onChange(of: scenePhase) { phase in
                    wellbeing.sceneChanged(phase)
                    if phase == .active { store.refreshConnections() }
                }
        }
    }
}
