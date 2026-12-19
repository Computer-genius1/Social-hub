import SwiftUI
import AuthenticationServices

/// Lists the networks that can post instantly from Mega Post and sets each one up.
struct OneTapAccountsView: View {
    @EnvironmentObject private var accounts: DirectAccounts
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("These networks post instantly when you tap Post in Mega Post, with your text, photos and video. Nothing opens; it's sent straight from Social Hub.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Section("Instant posting") {
                    ForEach(DirectService.allCases) { service in
                        NavigationLink {
                            setupView(for: service)
                        } label: {
                            HStack(spacing: 14) {
                                if let hub = HubCatalog.all.first(where: { $0.id == service.hubID }) {
                                    HubBadge(hub: hub, size: 40)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(service.displayName).font(.headline)
                                    if let label = accounts.accountLabel(service) {
                                        Text(label).font(.caption).foregroundStyle(Color.hubConnected)
                                    } else {
                                        Text("Not set up").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
                Section {
                    Text("Facebook, Instagram, TikTok, Threads and YouTube only let apps they have reviewed post for you, and X charges developers for it. For those, Mega Post opens each site with your text and media already loaded, so you only tap its Post button.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Other networks")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.hubBackground)
            .navigationTitle("One-tap posting")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    @ViewBuilder
    private func setupView(for service: DirectService) -> some View {
        switch service {
        case .bluesky: BlueskySetupView()
        case .mastodon: MastodonSetupView()
        case .discord: DiscordSetupView()
        }
    }
}

private struct ConnectedAccountSection: View {
    let service: DirectService
    @EnvironmentObject private var accounts: DirectAccounts

    var body: some View {
        if let label = accounts.accountLabel(service) {
            Section {
                Label(label, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.hubConnected)
                Button("Disconnect", role: .destructive) { accounts.disconnect(service) }
            } header: {
                Text("Connected")
            }
        }
    }
}

struct BlueskySetupView: View {
    @EnvironmentObject private var accounts: DirectAccounts
    @EnvironmentObject private var store: HubStore
    @Environment(\.dismiss) private var dismiss
    @State private var handle = ""
    @State private var appPassword = ""
    @State private var server = "https://bsky.social"
    @State private var working = false
    @State private var error: String?

    var body: some View {
        Form {
            ConnectedAccountSection(service: .bluesky)
            Section {
                TextField("Handle (e.g. you.bsky.social)", text: $handle)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
                    .textContentType(.username)
                SecureField("App password (xxxx-xxxx-xxxx-xxxx)", text: $appPassword)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("Your Bluesky account")
            } footer: {
                Text("Use an app password, not your main password. Create one in Bluesky under Settings → Privacy and security → App passwords.")
            }
            Section {
                Button("Create an app password") {
                    UIApplication.shared.open(URL(string: "https://bsky.app/settings/app-passwords")!)
                }
                DisclosureGroup("Advanced") {
                    TextField("Server", text: $server)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                }
            }
            ConnectButtonSection(title: "Connect Bluesky", working: working, error: error,
                                 disabled: handle.trimmed.isEmpty || appPassword.trimmed.isEmpty, action: connect)
        }
        .scrollContentBackground(.hidden)
        .background(Color.hubBackground)
        .navigationTitle("Bluesky")
    }

    private func connect() {
        let cleanedHandle = handle.trimmed.replacingOccurrences(of: "@", with: "")
        var serverURL = server.trimmed
        if !serverURL.lowercased().hasPrefix("http") { serverURL = "https://" + serverURL }
        let credentials = BlueskyCredentials(service: serverURL, identifier: cleanedHandle, appPassword: appPassword.trimmed)
        working = true
        error = nil
        Task {
            do {
                let verifiedHandle = try await BlueskyClient(credentials: credentials).verify()
                var saved = credentials
                saved.identifier = verifiedHandle
                accounts.setBluesky(saved)
                store.ensureHub("bluesky")
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
            working = false
        }
    }
}

struct MastodonSetupView: View {
    @EnvironmentObject private var accounts: DirectAccounts
    @EnvironmentObject private var store: HubStore
    @Environment(\.dismiss) private var dismiss
    @State private var instance = "mastodon.social"
    @State private var working = false
    @State private var error: String?
    @StateObject private var authenticator = MastodonAuthenticator()

    var body: some View {
        Form {
            ConnectedAccountSection(service: .mastodon)
            Section {
                TextField("Server (e.g. mastodon.social)", text: $instance)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            } header: {
                Text("Your Mastodon server")
            } footer: {
                Text("You'll sign in on your server's own page. Social Hub only gets permission to post and upload media.")
            }
            ConnectButtonSection(title: "Sign in to Mastodon", working: working, error: error,
                                 disabled: MastodonAuthenticator.normalizedHost(instance) == nil, action: connect)
        }
        .scrollContentBackground(.hidden)
        .background(Color.hubBackground)
        .navigationTitle("Mastodon")
    }

    private func connect() {
        guard let host = MastodonAuthenticator.normalizedHost(instance) else { return }
        working = true
        error = nil
        Task {
            do {
                let credentials = try await authenticator.signIn(host: host)
                accounts.setMastodon(credentials)
                store.ensureHub("mastodon") { hub in
                    hub.homeURL = "https://\(host)"
                    hub.composeTemplate = "https://\(host)/share?text={text}"
                    hub.cookieDomain = host
                }
                dismiss()
            } catch is CancellationError {
                // The person closed the sign-in page.
            } catch {
                self.error = error.localizedDescription
            }
            working = false
        }
    }
}

struct DiscordSetupView: View {
    @EnvironmentObject private var accounts: DirectAccounts
    @Environment(\.dismiss) private var dismiss
    @State private var webhook = ""
    @State private var working = false
    @State private var error: String?

    var body: some View {
        Form {
            ConnectedAccountSection(service: .discord)
            Section {
                TextField("https://discord.com/api/webhooks/…", text: $webhook, axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                Button("Paste from clipboard") {
                    if let text = UIPasteboard.general.string { webhook = text.trimmed }
                }
            } header: {
                Text("Channel webhook link")
            } footer: {
                Text("In Discord, open the server's settings → Integrations → Webhooks → New Webhook, choose the channel, then tap Copy Webhook URL. Posts will appear in that channel.")
            }
            ConnectButtonSection(title: "Connect Discord", working: working, error: error,
                                 disabled: !DiscordWebhookClient.isValidWebhook(webhook), action: connect)
        }
        .scrollContentBackground(.hidden)
        .background(Color.hubBackground)
        .navigationTitle("Discord")
    }

    private func connect() {
        let url = webhook.trimmed
        working = true
        error = nil
        Task {
            do {
                let info = try await DiscordWebhookClient(webhookURL: url).verify()
                accounts.setDiscord(DiscordCredentials(webhookURL: url, channelLabel: info.label, guildID: info.guildID))
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
            working = false
        }
    }
}

private struct ConnectButtonSection: View {
    let title: String
    let working: Bool
    let error: String?
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        Section {
            Button(action: action) {
                HStack {
                    Spacer()
                    if working { ProgressView() } else { Text(title).fontWeight(.semibold) }
                    Spacer()
                }
            }
            .disabled(disabled || working)
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.hubWarning)
            }
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Mastodon sign-in: registers Social Hub with the person's server, then runs the
/// standard OAuth flow in a secure Safari sheet.
@MainActor
final class MastodonAuthenticator: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    private static let redirectURI = "socialhub://mastodon-auth"
    private static let scopes = "read:accounts write:statuses write:media"
    private var session: ASWebAuthenticationSession?

    static func normalizedHost(_ text: String) -> String? {
        var value = text.trimmed.lowercased()
        for prefix in ["https://", "http://"] where value.hasPrefix(prefix) { value.removeFirst(prefix.count) }
        if let slash = value.firstIndex(of: "/") { value = String(value[..<slash]) }
        if let at = value.lastIndex(of: "@") { value = String(value[value.index(after: at)...]) }
        guard value.contains("."), !value.contains(" "), URL(string: "https://\(value)")?.host != nil else { return nil }
        return value
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }

    func signIn(host: String) async throws -> MastodonCredentials {
        let base = URL(string: "https://\(host)")!

        // 1. Register the app with this server.
        let registration = try await HTTP.send(HTTP.formRequest(base.appendingPathComponent("api/v1/apps"), fields: [
            "client_name": "Social Hub",
            "redirect_uris": Self.redirectURI,
            "scopes": Self.scopes,
        ]))
        guard registration.ok, let clientID = registration.json?["client_id"] as? String,
              let clientSecret = registration.json?["client_secret"] as? String else {
            throw PostError.invalidSetup("Couldn't reach a Mastodon server at \(host). Check the address.")
        }

        // 2. Sign in on the server's page.
        var authorize = URLComponents(url: base.appendingPathComponent("oauth/authorize"), resolvingAgainstBaseURL: false)!
        authorize.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "scope", value: Self.scopes),
        ]
        let callback: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: authorize.url!, callbackURLScheme: "socialhub") { url, error in
                if let url {
                    continuation.resume(returning: url)
                } else if let authError = error as? ASWebAuthenticationSessionError, authError.code == .canceledLogin {
                    continuation.resume(throwing: CancellationError())
                } else {
                    continuation.resume(throwing: error ?? PostError.invalidSetup("Mastodon sign-in didn't finish."))
                }
            }
            session.presentationContextProvider = self
            self.session = session
            if !session.start() {
                continuation.resume(throwing: PostError.invalidSetup("Couldn't open the Mastodon sign-in page."))
            }
        }
        session = nil
        guard let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value else {
            throw PostError.invalidSetup("Mastodon didn't grant access.")
        }

        // 3. Exchange the code for an access token.
        let token = try await HTTP.send(HTTP.formRequest(base.appendingPathComponent("oauth/token"), fields: [
            "grant_type": "authorization_code",
            "code": code,
            "client_id": clientID,
            "client_secret": clientSecret,
            "redirect_uri": Self.redirectURI,
            "scope": Self.scopes,
        ]))
        guard token.ok, let accessToken = token.json?["access_token"] as? String else {
            throw PostError.invalidSetup("Mastodon sign-in failed: \(token.errorMessage)")
        }

        // 4. Look up the username to show in Settings.
        let me = try await HTTP.send(try HTTP.jsonRequest(base.appendingPathComponent("api/v1/accounts/verify_credentials"),
                                                          method: "GET", body: nil, bearer: accessToken))
        let username = (me.json?["username"] as? String) ?? "you"
        return MastodonCredentials(instance: host, accessToken: accessToken, username: username)
    }
}
