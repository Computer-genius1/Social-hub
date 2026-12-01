import SwiftUI

struct SettingsView: View {
    @AppStorage("socialhub.appearance") private var appearance = "system"
    var body: some View {
        NavigationStack {
            List {
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                }
                Section("App") {
                    Label("Privacy & security", systemImage: "hand.raised")
                    Label("Notifications", systemImage: "bell")
                    Label("Help & support", systemImage: "questionmark.circle")
                    Label("About Social Hub", systemImage: "info.circle")
                }
                Section {
                    Text("Social Hub iOS · Initial native build").foregroundStyle(.secondary)
                }
            }.navigationTitle("Settings")
        }
        .preferredColorScheme(appearance == "system" ? nil : (appearance == "dark" ? .dark : .light))
    }
}
