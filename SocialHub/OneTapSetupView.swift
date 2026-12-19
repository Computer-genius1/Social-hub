import SwiftUI
import AuthenticationServices
import CryptoKit

/// Lists the networks that can post instantly from Mega Post and sets each one up.
struct OneTapAccountsView: View {
    @EnvironmentObject private var accounts: DirectAccounts
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("These networks post instantly when you tap Post in Mega Post, with your text, photos and video. Nothing opens; it's sent straight from Social Hub. X and YouTube need a free developer app of your own, and each setup screen walks you through it.")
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
                    Text("Facebook, Instagram, TikTok and Threads only let apps they have reviewed post for you. For those, Mega Post opens each site with your text and media already loaded, so you only tap its Post button.")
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
        case .x: XSetupView()
        case .youtube: YouTubeSetupView()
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

/// Runs a sign-in page in a secure Safari sheet and returns the redirect URL.
@MainActor
final class OAuthWebSession: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }

    /// Opens `url` and waits for the redirect to `callbackScheme`. Throws
    /// `CancellationError` if the person closes the sheet.
    func authorize(url: URL, callbackScheme: String, serviceName: String) async throws -> URL {
        defer { session = nil }
        return try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { url, error in
                if let url {
                    continuation.resume(returning: url)
                } else if let authError = error as? ASWebAuthenticationSessionError, authError.code == .canceledLogin {
                    continuation.resume(throwing: CancellationError())
                } else {
                    continuation.resume(throwing: error ?? PostError.invalidSetup("\(serviceName) sign-in didn't finish."))
                }
            }
            session.presentationContextProvider = self
            self.session = session
            if !session.start() {
                continuation.resume(throwing: PostError.invalidSetup("Couldn't open the \(serviceName) sign-in page."))
            }
        }
    }

    /// Reads `code` from the redirect, checking `state` so another app can't inject a sign-in.
    static func code(from callback: URL, expectedState: String?, serviceName: String) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let expectedState, items.first(where: { $0.name == "state" })?.value != expectedState {
            throw PostError.invalidSetup("\(serviceName) sign-in didn't match. Try again.")
        }
        if let error = items.first(where: { $0.name == "error" })?.value {
            throw PostError.invalidSetup(error == "access_denied" ? "You didn't allow access." : "\(serviceName) sign-in failed: \(error)")
        }
        guard let code = items.first(where: { $0.name == "code" })?.value else {
            throw PostError.invalidSetup("\(serviceName) didn't grant access.")
        }
        return code
    }
}

/// Proof Key for Code Exchange: lets an app sign in without a client secret.
struct PKCE {
    let verifier: String
    let challenge: String
    let state: String

    init() {
        verifier = PKCE.random(48)
        challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncoded
        state = PKCE.random(16)
    }

    private static func random(_ count: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes).base64URLEncoded
    }
}

extension Data {
    var base64URLEncoded: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Mastodon sign-in: registers Social Hub with the person's server, then runs the
/// standard OAuth flow.
@MainActor
final class MastodonAuthenticator: ObservableObject {
    private static let redirectURI = "socialhub://mastodon-auth"
    private static let scopes = "read:accounts write:statuses write:media"
    private let web = OAuthWebSession()

    static func normalizedHost(_ text: String) -> String? {
        var value = text.trimmed.lowercased()
        for prefix in ["https://", "http://"] where value.hasPrefix(prefix) { value.removeFirst(prefix.count) }
        if let slash = value.firstIndex(of: "/") { value = String(value[..<slash]) }
        if let at = value.lastIndex(of: "@") { value = String(value[value.index(after: at)...]) }
        guard value.contains("."), !value.contains(" "), URL(string: "https://\(value)")?.host != nil else { return nil }
        return value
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
        let pkce = PKCE()
        var authorize = URLComponents(url: base.appendingPathComponent("oauth/authorize"), resolvingAgainstBaseURL: false)!
        authorize.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "scope", value: Self.scopes),
            URLQueryItem(name: "state", value: pkce.state),
        ]
        let callback = try await web.authorize(url: authorize.url!, callbackScheme: "socialhub", serviceName: "Mastodon")
        let code = try OAuthWebSession.code(from: callback, expectedState: pkce.state, serviceName: "Mastodon")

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

/// Signs in to X and YouTube with the person's own developer app (OAuth 2.0 + PKCE).
@MainActor
final class DeveloperAppAuthenticator: ObservableObject {
    private let web = OAuthWebSession()

    func signInToX(clientID: String) async throws -> XCredentials {
        let pkce = PKCE()
        var authorize = URLComponents(url: XClient.authorizeURL, resolvingAgainstBaseURL: false)!
        authorize.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: XClient.redirectURI),
            URLQueryItem(name: "scope", value: XClient.scopes),
            URLQueryItem(name: "state", value: pkce.state),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]
        let callback = try await web.authorize(url: authorize.url!, callbackScheme: "socialhub", serviceName: "X")
        let code = try OAuthWebSession.code(from: callback, expectedState: pkce.state, serviceName: "X")
        let response = try await HTTP.send(HTTP.formRequest(XClient.tokenURL, fields: [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": XClient.redirectURI,
            "client_id": clientID,
            "code_verifier": pkce.verifier,
        ]))
        guard response.ok, let token = OAuthToken.from(response.json) else {
            throw PostError.invalidSetup("X sign-in failed: \(response.errorMessage). Check the Client ID and that the app type is Native App.")
        }
        let username = try await XClient(accessToken: token.accessToken).username()
        return XCredentials(clientID: clientID, token: token, username: username)
    }

    func signInToYouTube(clientID: String, privacy: String) async throws -> YouTubeCredentials {
        let pkce = PKCE()
        let redirectURI = YouTubeClient.redirectURI(for: clientID)
        var authorize = URLComponents(url: YouTubeClient.authorizeURL, resolvingAgainstBaseURL: false)!
        authorize.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: YouTubeClient.scopes),
            URLQueryItem(name: "state", value: pkce.state),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
        ]
        let callback = try await web.authorize(url: authorize.url!,
                                               callbackScheme: YouTubeClient.redirectScheme(for: clientID),
                                               serviceName: "Google")
        let code = try OAuthWebSession.code(from: callback, expectedState: pkce.state, serviceName: "Google")
        let response = try await HTTP.send(HTTP.formRequest(YouTubeClient.tokenURL, fields: [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectURI,
            "client_id": clientID,
            "code_verifier": pkce.verifier,
        ]))
        guard response.ok, let token = OAuthToken.from(response.json) else {
            throw PostError.invalidSetup("Google sign-in failed: \(response.errorMessage)")
        }
        let channel = try await YouTubeClient(accessToken: token.accessToken).channelTitle()
        return YouTubeCredentials(clientID: clientID, token: token, channelTitle: channel, privacy: privacy)
    }
}

/// A value the person copies into a developer website, with a Copy button.
private struct CopyableValue: View {
    let label: String
    let value: String
    @State private var copied = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.caption).foregroundStyle(.secondary)
                Text(value).font(.footnote.monospaced()).textSelection(.enabled)
            }
            Spacer()
            Button(copied ? "Copied" : "Copy") {
                UIPasteboard.general.string = value
                copied = true
            }
            .font(.footnote.weight(.semibold))
            .buttonStyle(.borderless)
        }
    }
}

private struct SetupStep: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.black)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.hubAccent))
            Text(text).font(.subheadline)
        }
    }
}

struct XSetupView: View {
    @EnvironmentObject private var accounts: DirectAccounts
    @EnvironmentObject private var store: HubStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var authenticator = DeveloperAppAuthenticator()
    @State private var clientID = ""
    @State private var working = false
    @State private var error: String?

    var body: some View {
        Form {
            ConnectedAccountSection(service: .x)
            Section {
                SetupStep(number: 1, text: "Open the X Developer Portal and sign up for a developer account (signing in with your X account).")
                Button("Open developer.x.com") { UIApplication.shared.open(URL(string: "https://developer.x.com/en/portal/dashboard")!) }
                SetupStep(number: 2, text: "Open your app, then User authentication settings → Set up. Choose App permissions: Read and write, Type of App: Native App, and use these values:")
                CopyableValue(label: "Callback URI / Redirect URL", value: XClient.redirectURI)
                CopyableValue(label: "Website URL", value: "https://github.com/computer-genius1/social-hub")
                SetupStep(number: 3, text: "Save, then open Keys and tokens and copy the OAuth 2.0 Client ID. Paste it below.")
            } header: {
                Text("Create your X app (one time)")
            } footer: {
                Text("X charges for API access on some plans. Posting works if your developer plan or credits include creating posts.")
            }
            Section("OAuth 2.0 Client ID") {
                TextField("Client ID", text: $clientID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.footnote.monospaced())
            }
            ConnectButtonSection(title: "Sign in to X", working: working, error: error,
                                 disabled: clientID.trimmed.count < 10, action: connect)
        }
        .scrollContentBackground(.hidden)
        .background(Color.hubBackground)
        .navigationTitle("X")
        .onAppear { if clientID.isEmpty { clientID = accounts.data.x?.clientID ?? "" } }
    }

    private func connect() {
        working = true
        error = nil
        Task {
            do {
                let credentials = try await authenticator.signInToX(clientID: clientID.trimmed)
                accounts.setX(credentials)
                store.ensureHub("x")
                dismiss()
            } catch is CancellationError {
            } catch {
                self.error = error.localizedDescription
            }
            working = false
        }
    }
}

struct YouTubeSetupView: View {
    @EnvironmentObject private var accounts: DirectAccounts
    @EnvironmentObject private var store: HubStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var authenticator = DeveloperAppAuthenticator()
    @State private var clientID = ""
    @State private var privacy = "public"
    @State private var working = false
    @State private var error: String?

    var body: some View {
        Form {
            ConnectedAccountSection(service: .youtube)
            if accounts.isConnected(.youtube) {
                Section {
                    privacyPicker
                        .onChange(of: privacy) { accounts.setYouTubePrivacy($0) }
                } footer: {
                    Text("Who can see videos Mega Post uploads.")
                }
            }
            Section {
                SetupStep(number: 1, text: "In Google Cloud Console, create a project and turn on the YouTube Data API v3.")
                Button("Open YouTube Data API v3") {
                    UIApplication.shared.open(URL(string: "https://console.cloud.google.com/apis/library/youtube.googleapis.com")!)
                }
                SetupStep(number: 2, text: "Under Google Auth Platform → Audience, choose External and add your own Google account as a test user.")
                SetupStep(number: 3, text: "Under Clients, create an OAuth client of type iOS with this bundle ID, then copy its Client ID and paste it below.")
                CopyableValue(label: "Bundle ID", value: Bundle.main.bundleIdentifier ?? "com.computergenius.socialhub")
                Button("Open Google Auth Platform") {
                    UIApplication.shared.open(URL(string: "https://console.cloud.google.com/auth/clients")!)
                }
            } header: {
                Text("Create your Google client (one time)")
            } footer: {
                Text("Until Google verifies your project, YouTube keeps API uploads private; you can make them public in YouTube Studio. While the project is in Testing, Google asks you to sign in again every 7 days. The free quota allows about 6 uploads a day.")
            }
            Section("OAuth Client ID") {
                TextField("1234-abc.apps.googleusercontent.com", text: $clientID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.footnote.monospaced())
                if !accounts.isConnected(.youtube) { privacyPicker }
            }
            ConnectButtonSection(title: "Sign in with Google", working: working, error: error,
                                 disabled: !YouTubeClient.isValidClientID(clientID), action: connect)
        }
        .scrollContentBackground(.hidden)
        .background(Color.hubBackground)
        .navigationTitle("YouTube")
        .onAppear {
            if clientID.isEmpty { clientID = accounts.data.youtube?.clientID ?? "" }
            privacy = accounts.data.youtube?.privacy ?? "public"
        }
    }

    private var privacyPicker: some View {
        Picker("Video visibility", selection: $privacy) {
            Text("Public").tag("public")
            Text("Unlisted").tag("unlisted")
            Text("Private").tag("private")
        }
    }

    private func connect() {
        working = true
        error = nil
        Task {
            do {
                let credentials = try await authenticator.signInToYouTube(clientID: clientID.trimmed, privacy: privacy)
                accounts.setYouTube(credentials)
                store.ensureHub("youtube")
                dismiss()
            } catch is CancellationError {
            } catch {
                self.error = error.localizedDescription
            }
            working = false
        }
    }
}
