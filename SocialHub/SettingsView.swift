import SwiftUI

struct SettingsView: View {
    @AppStorage("socialhub.appearance") private var appearance = "system"
    @AppStorage("socialhub.incognito") private var incognito = false
    @AppStorage("socialhub.notifications.enabled") private var notificationsEnabled = false
    @State private var showingNotificationInfo = false

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Privacy")) {
                    Toggle(isOn: $incognito) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Incognito Mode")
                            Text("Hides draft previews from the Activity screen while enabled.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Section(header: Text("Appearance")) {
                    Text("Theme").font(.headline)
                    appearanceChoice("Light", value: "light")
                    appearanceChoice("Dark", value: "dark")
                    appearanceChoice("System default", value: "system")
                }

                Section(header: Text("Notifications")) {
                    Toggle("In-app notifications", isOn: $notificationsEnabled)
                    Text("Controls Social Hub's local notification preference. Remote push alerts are not required for local app features.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section(header: Text("Social Hub")) {
                    NavigationLink(destination: PrivacyInfoView()) {
                        Label("Privacy information", systemImage: "hand.raised")
                    }
                    NavigationLink(destination: HelpInfoView()) {
                        Label("Help & support", systemImage: "questionmark.circle")
                    }
                    NavigationLink(destination: AboutInfoView()) {
                        Label("About Social Hub", systemImage: "info.circle")
                    }
                }

                Section {
                    Text("Social Hub for iOS")
                        .foregroundColor(.secondary)
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Settings")
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func appearanceChoice(_ title: String, value: String) -> some View {
        Button {
            appearance = value
        } label: {
            HStack(spacing: 12) {
                Image(systemName: appearance == value ? "largecircle.fill.circle" : "circle")
                    .font(.title3)
                    .foregroundColor(appearance == value ? .purple : .secondary)
                Text(title).foregroundColor(.primary)
                Spacer()
            }
            .contentShape(Rectangle())
            .padding(.vertical, 5)
        }
        .buttonStyle(PlainButtonStyle())
        .accessibilityAddTraits(appearance == value ? .isSelected : [])
    }
}

struct PrivacyInfoView: View {
    var body: some View {
        List {
            Section("Privacy-first demo") {
                Label("Draft text and demo history stay on this device.", systemImage: "lock")
                Label("Saved destination profile details stay on this device.", systemImage: "checkmark.shield")
                Label("Mega Posting is preview-only and does not send posts or sign in to social networks.", systemImage: "wifi.slash")
            }
            Section("Security") {
                Text("Real passcode and biometric app locking will be added only with a secure authentication flow. This preview does not claim to protect the app with Face ID or Touch ID.")
            }
        }
        .navigationTitle("Privacy & security")
    }
}

struct HelpInfoView: View {
    var body: some View {
        List {
            Section("Getting started") {
                Text("Use Accounts to save and edit local usernames or profile names for each destination. These details do not sign in to social networks.")
                Text("Use Create to write a post, add up to four photos, choose destinations, and save a reusable draft. Draft text, selected destinations, and photos are stored locally.")
                Text("Open Activity to review or delete your local demo history.")
                Text("Use Settings to change the app theme and preview privacy and notification preferences.")
            }
            Section("Demo limitations") {
                Text("Mega Posting is the only preview-only feature. No content is transmitted to Instagram, Facebook, X, Discord, Reddit, Threads, LinkedIn, or TikTok.")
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
                .foregroundColor(.purple)
            Text("Social Hub").font(.largeTitle.bold())
            Text("Native iOS demo preview").foregroundColor(.secondary)
            Text("Compose once, select destinations, and test your multi-post workflow in a safe local simulation.")
                .multilineTextAlignment(.center)
        }
        .padding()
        .navigationTitle("About")
    }
}
