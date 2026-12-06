import SwiftUI

struct SettingsView: View {
    @AppStorage("socialhub.appearance") private var appearance = "system"

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Security & Privacy")) {
                    securityPlaceholder("Passcode Lock", detail: "Passcode protection is not available in this preview.", symbol: "lock.fill")
                    securityPlaceholder("Biometric Unlock", detail: "Face ID and Touch ID support will be added with secure authentication.", symbol: "faceid")
                    securityPlaceholder("Incognito Mode", detail: "Private browsing controls are not available in this preview.", symbol: "eye.slash")
                }

                Section(header: Text("Appearance")) {
                    Text("Dark Mode")
                        .font(.headline)
                    appearanceChoice("Light", value: "light")
                    appearanceChoice("Dark", value: "dark")
                    appearanceChoice("System default", value: "system")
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

                Section(header: Text("Notifications")) {
                    Label("Push notifications", systemImage: "bell")
                    Text("Notification delivery will be available after the backend is connected.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section {
                    Text("Social Hub iOS · Beta development")
                        .foregroundColor(.secondary)
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Settings")
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func securityPlaceholder(_ title: String, detail: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundColor(.secondary)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .foregroundColor(.primary)
                Text(detail)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Text("Soon")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func appearanceChoice(_ title: String, value: String) -> some View {
        Button {
            appearance = value
        } label: {
            HStack(spacing: 12) {
                Image(systemName: appearance == value ? "largecircle.fill.circle" : "circle")
                    .font(.title3)
                    .foregroundColor(appearance == value ? .purple : .secondary)
                Text(title)
                    .foregroundColor(.primary)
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
                .foregroundColor(.purple)
            Text("Social Hub").font(.largeTitle.bold())
            Text("Native iOS development preview").foregroundColor(.secondary)
            Text("Compose once and prepare to share across your connected social platforms.")
                .multilineTextAlignment(.center)
        }
        .padding()
        .navigationTitle("About")
    }
}
