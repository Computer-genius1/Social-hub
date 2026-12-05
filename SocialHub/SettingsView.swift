import SwiftUI

struct SettingsView: View {
    @AppStorage("socialhub.appearance") private var appearance = "system"

    var body: some View {
        NavigationView {
            List {
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                }
                Section("Social Hub") {
                    NavigationLink(destination: PrivacyInfoView()) {
                        Label("Privacy & security", systemImage: "hand.raised")
                    }
                    NavigationLink(destination: HelpInfoView()) {
                        Label("Help & support", systemImage: "questionmark.circle")
                    }
                    NavigationLink(destination: AboutInfoView()) {
                        Label("About Social Hub", systemImage: "info.circle")
                    }
                }
                Section("Notifications") {
                    Label("Push notifications", systemImage: "bell")
                    Text("Notification delivery will be available after the backend is connected.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Text("Social Hub iOS · Beta development")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .preferredColorScheme(appearance == "system" ? nil : (appearance == "dark" ? .dark : .light))
    }
}

struct PrivacyInfoView: View {
    var body: some View {
        List {
            Section("Privacy-first development") {
                Label("Draft text is saved locally on this device.", systemImage: "lock")
                Label("Selected publishing targets are stored locally.", systemImage: "checkmark.shield")
                Label("This preview does not send posts or sign in to social networks.", systemImage: "wifi.slash")
            }
            Section("Before beta") {
                Text("A full privacy review, secure token storage, and backend data-handling disclosure are required before real accounts or publishing are enabled.")
            }
        }
        .navigationTitle("Privacy & security")
    }
}

struct HelpInfoView: View {
    var body: some View {
        List {
            Section("Getting started") {
                Text("Use Create to draft a message, choose destinations, and preview the multi-post flow. Publishing is currently a non-sending demo.")
                Text("Accounts displays available destinations. Account linking is not active in this build.")
            }
            Section("Beta status") {
                Text("This build is under active development. Feedback and issue reporting will be added when a beta distribution channel is ready.")
            }
        }
        .navigationTitle("Help & support")
    }
}

struct AboutInfoView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 54))
                .foregroundStyle(.indigo)
            Text("Social Hub").font(.largeTitle.bold())
            Text("Native iOS development preview").foregroundStyle(.secondary)
            Text("Compose once and prepare to share across your connected social platforms.")
                .multilineTextAlignment(.center)
        }
        .padding()
        .navigationTitle("About")
    }
}
