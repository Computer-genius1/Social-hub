import Foundation
import UIKit

/// Networks Social Hub can post to directly, in the background, with one tap.
enum DirectService: String, CaseIterable, Identifiable, Codable {
    case bluesky, mastodon, discord, x, youtube, tiktok, instagram

    var id: String { rawValue }

    /// The hub tile this service posts for.
    var hubID: String { rawValue }

    var displayName: String {
        switch self {
        case .bluesky: return "Bluesky"
        case .mastodon: return "Mastodon"
        case .discord: return "Discord"
        case .x: return "X"
        case .youtube: return "YouTube"
        case .tiktok: return "TikTok"
        case .instagram: return "Instagram"
        }
    }

    /// These need the person's own developer app (see the setup screens).
    var needsDeveloperApp: Bool { [.x, .youtube, .tiktok, .instagram].contains(self) }

    /// YouTube, TikTok and Instagram can only be posted to directly with a video
    /// (TikTok and Instagram photo posts need the photos on a public web server).
    func canPost(_ media: [MediaItem]) -> Bool {
        switch self {
        case .youtube, .tiktok, .instagram: return media.contains { $0.kind == .video }
        default: return true
        }
    }
}

/// An OAuth access token that can be refreshed without signing in again.
struct OAuthToken: Codable, Equatable {
    var accessToken: String
    var refreshToken: String?
    var expiresAt: Date

    var isExpiring: Bool { expiresAt < Date().addingTimeInterval(120) }

    /// Reads a standard OAuth token response.
    static func from(_ json: [String: Any]?, keepingRefreshToken previous: String? = nil) -> OAuthToken? {
        guard let json, let access = json["access_token"] as? String else { return nil }
        let lifetime = (json["expires_in"] as? Double) ?? Double(json["expires_in"] as? Int ?? 3600)
        return OAuthToken(accessToken: access,
                          refreshToken: (json["refresh_token"] as? String) ?? previous,
                          expiresAt: Date().addingTimeInterval(lifetime))
    }

    func refreshed(tokenURL: URL, clientID: String, serviceName: String) async throws -> OAuthToken {
        guard let refreshToken else {
            throw PostError.invalidSetup("\(serviceName) signed you out. Connect it again in Settings → One-tap posting.")
        }
        let response = try await HTTP.send(HTTP.formRequest(tokenURL, fields: [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": clientID,
        ]))
        guard response.ok, let token = OAuthToken.from(response.json, keepingRefreshToken: refreshToken) else {
            throw PostError.invalidSetup("\(serviceName) signed you out. Connect it again in Settings → One-tap posting.")
        }
        return token
    }
}

struct BlueskyCredentials: Codable, Equatable {
    var service: String   // e.g. https://bsky.social
    var identifier: String
    var appPassword: String
}

struct MastodonCredentials: Codable, Equatable {
    var instance: String  // host only, e.g. mastodon.social
    var accessToken: String
    var username: String
}

struct DiscordCredentials: Codable, Equatable {
    var webhookURL: String
    var channelLabel: String
    var guildID: String?
}

struct XCredentials: Codable, Equatable {
    var clientID: String
    var token: OAuthToken
    var username: String
}

struct YouTubeCredentials: Codable, Equatable {
    var clientID: String
    var token: OAuthToken
    var channelTitle: String
    /// public, unlisted or private
    var privacy: String
}

struct TikTokCredentials: Codable, Equatable {
    var clientKey: String
    var clientSecret: String
    var redirectURI: String
    var token: OAuthToken
    var displayName: String
    /// SELF_ONLY, MUTUAL_FOLLOW_FRIENDS, FOLLOWER_OF_CREATOR or PUBLIC_TO_EVERYONE
    var privacy: String
}

struct InstagramCredentials: Codable, Equatable {
    var appID: String
    var accessToken: String
    var expiresAt: Date
    var instagramUserID: String
    var username: String
}

struct DirectAccountsData: Codable, Equatable {
    var bluesky: BlueskyCredentials?
    var mastodon: MastodonCredentials?
    var discord: DiscordCredentials?
    var x: XCredentials?
    var youtube: YouTubeCredentials?
    var tiktok: TikTokCredentials?
    var instagram: InstagramCredentials?
}

/// One-tap posting accounts. Stored in the Keychain because they include passwords
/// and tokens.
@MainActor
final class DirectAccounts: ObservableObject {
    private static let keychainKey = "socialhub.direct-accounts.v1"
    @Published private(set) var data: DirectAccountsData

    init() {
        if let json = Keychain.read(Self.keychainKey),
           let decoded = try? JSONDecoder().decode(DirectAccountsData.self, from: Data(json.utf8)) {
            data = decoded
        } else {
            data = DirectAccountsData()
        }
    }

    func isConnected(_ service: DirectService) -> Bool {
        guard service.isAvailable else { return false }
        switch service {
        case .bluesky: return data.bluesky != nil
        case .mastodon: return data.mastodon != nil
        case .discord: return data.discord != nil
        case .x: return data.x != nil
        case .youtube: return data.youtube != nil
        case .tiktok: return data.tiktok != nil
        case .instagram: return data.instagram != nil
        }
    }

    /// The direct service for a hub, if it's set up and can post this media.
    func service(for hub: Hub, media: [MediaItem]) -> DirectService? {
        guard let service = service(for: hub), service.canPost(media) else { return nil }
        return service
    }

    /// The direct service for a hub, if one is set up.
    func service(for hub: Hub) -> DirectService? {
        guard let service = DirectService(rawValue: hub.id), isConnected(service) else { return nil }
        return service
    }

    func accountLabel(_ service: DirectService) -> String? {
        switch service {
        case .bluesky: return data.bluesky.map { "@\($0.identifier)" }
        case .mastodon: return data.mastodon.map { "@\($0.username)@\($0.instance)" }
        case .discord: return data.discord.map { $0.channelLabel }
        case .x: return data.x.map { "@\($0.username)" }
        case .youtube: return data.youtube.map { $0.channelTitle }
        case .tiktok: return data.tiktok.map { $0.displayName }
        case .instagram: return data.instagram.map { "@\($0.username)" }
        }
    }

    func setBluesky(_ value: BlueskyCredentials?) { data.bluesky = value; save() }
    func setMastodon(_ value: MastodonCredentials?) { data.mastodon = value; save() }
    func setDiscord(_ value: DiscordCredentials?) { data.discord = value; save() }
    func setX(_ value: XCredentials?) { data.x = value; save() }
    func setYouTube(_ value: YouTubeCredentials?) { data.youtube = value; save() }

    func setTikTok(_ value: TikTokCredentials?) { data.tiktok = value; save() }
    func setInstagram(_ value: InstagramCredentials?) { data.instagram = value; save() }

    func setTikTokPrivacy(_ privacy: String) {
        guard data.tiktok != nil else { return }
        data.tiktok?.privacy = privacy
        save()
    }

    func setYouTubePrivacy(_ privacy: String) {
        guard data.youtube != nil else { return }
        data.youtube?.privacy = privacy
        save()
    }

    func disconnect(_ service: DirectService) {
        switch service {
        case .bluesky: data.bluesky = nil
        case .mastodon: data.mastodon = nil
        case .discord: data.discord = nil
        case .x: data.x = nil
        case .youtube: data.youtube = nil
        case .tiktok: data.tiktok = nil
        case .instagram: data.instagram = nil
        }
        save()
    }

    func post(to service: DirectService, text: String, media: [MediaItem]) async throws -> URL? {
        switch service {
        case .bluesky:
            guard let creds = data.bluesky else { throw PostError.notConnected }
            return try await BlueskyClient(credentials: creds).post(text: text, media: media)
        case .mastodon:
            guard let creds = data.mastodon else { throw PostError.notConnected }
            return try await MastodonClient(credentials: creds).post(text: text, media: media)
        case .discord:
            guard let creds = data.discord else { throw PostError.notConnected }
            return try await DiscordWebhookClient(webhookURL: creds.webhookURL, guildID: creds.guildID).post(text: text, media: media)
        case .x:
            guard var creds = data.x else { throw PostError.notConnected }
            if creds.token.isExpiring {
                creds.token = try await creds.token.refreshed(tokenURL: XClient.tokenURL, clientID: creds.clientID, serviceName: "X")
                data.x = creds
                save()
            }
            return try await XClient(accessToken: creds.token.accessToken).post(text: text, media: media)
        case .youtube:
            guard var creds = data.youtube else { throw PostError.notConnected }
            if creds.token.isExpiring {
                creds.token = try await creds.token.refreshed(tokenURL: YouTubeClient.tokenURL, clientID: creds.clientID, serviceName: "YouTube")
                data.youtube = creds
                save()
            }
            return try await YouTubeClient(accessToken: creds.token.accessToken, privacy: creds.privacy).post(text: text, media: media)
        case .tiktok:
            guard var creds = data.tiktok else { throw PostError.notConnected }
            if creds.token.isExpiring {
                creds.token = try await TikTokClient.refresh(creds)
                data.tiktok = creds
                save()
            }
            return try await TikTokClient(accessToken: creds.token.accessToken, preferredPrivacy: creds.privacy).post(text: text, media: media)
        case .instagram:
            guard let creds = data.instagram else { throw PostError.notConnected }
            guard creds.expiresAt > Date() else {
                throw PostError.invalidSetup("Instagram sign-in expired (it lasts about 60 days). Connect it again in Settings → One-tap posting.")
            }
            return try await InstagramClient(accessToken: creds.accessToken, instagramUserID: creds.instagramUserID).post(text: text, media: media)
        }
    }

    private func save() {
        guard let json = try? JSONEncoder().encode(data), let string = String(data: json, encoding: .utf8) else { return }
        Keychain.write(string, for: Self.keychainKey)
    }
}

enum PostError: LocalizedError {
    case notConnected
    case invalidSetup(String)
    case rejected(String)
    case tooLong(limit: Int)
    case fileTooLarge(String)
    case processingFailed(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .notConnected: return "This account isn't set up for one-tap posting."
        case .invalidSetup(let message): return message
        case .rejected(let message): return message
        case .tooLong(let limit): return "This post is too long here (limit \(limit) characters)."
        case .fileTooLarge(let message): return message
        case .processingFailed(let message): return message
        case .network(let message): return message
        }
    }
}

// MARK: - HTTP helpers

enum HTTP {
    static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 3600
        config.httpCookieStorage = nil
        return URLSession(configuration: config)
    }()

    struct Response {
        let status: Int
        let data: Data

        var json: [String: Any]? { (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] }
        var ok: Bool { (200..<300).contains(status) }

        /// Best human-readable error message from a JSON error body.
        var errorMessage: String {
            if let json {
                if let nested = json["error"] as? [String: Any], let message = nested["message"] as? String {
                    return message
                }
                if let errors = json["errors"] as? [[String: Any]], let first = errors.first,
                   let message = (first["message"] as? String) ?? (first["detail"] as? String) {
                    return message
                }
                for key in ["detail", "message", "error_description", "error", "title"] {
                    if let value = json[key] as? String, !value.isEmpty { return value }
                }
            }
            if let text = String(data: data.prefix(300), encoding: .utf8), !text.isEmpty, !text.contains("<html") {
                return text
            }
            return HTTPURLResponse.localizedString(forStatusCode: status).capitalized
        }
    }

    static func send(_ request: URLRequest) async throws -> Response {
        do {
            let (data, response) = try await session.data(for: request)
            return Response(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost:
                throw PostError.network("You're offline. Check your connection and try again.")
            case .timedOut:
                throw PostError.network("The upload timed out. Try again on a faster connection.")
            default:
                throw PostError.network(error.localizedDescription)
            }
        }
    }

    static func jsonRequest(_ url: URL, method: String = "POST", body: [String: Any]?, bearer: String? = nil) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bearer { request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return request
    }

    static func formRequest(_ url: URL, fields: [String: String]) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = fields.map { "\($0.key)=\($0.value.formEncoded)" }.joined(separator: "&").data(using: .utf8)
        return request
    }
}

/// Builds a multipart/form-data body in a temporary file, so large videos are
/// streamed from disk instead of being held in memory.
struct MultipartBody {
    let boundary = "SocialHub-\(UUID().uuidString)"
    private var parts: [(header: String, field: String?, file: URL?, data: Data?)] = []

    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    mutating func add(name: String, value: String) {
        parts.append(("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n", value, nil, nil))
    }

    mutating func add(name: String, value: String, contentType: String) {
        parts.append(("Content-Disposition: form-data; name=\"\(name)\"\r\nContent-Type: \(contentType)\r\n\r\n", value, nil, nil))
    }

    mutating func addFile(name: String, media: MediaItem) {
        parts.append(("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(media.fileName)\"\r\nContent-Type: \(media.mimeType)\r\n\r\n", nil, media.fileURL, nil))
    }

    mutating func addData(name: String, fileName: String, contentType: String, data: Data) {
        parts.append(("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(fileName)\"\r\nContent-Type: \(contentType)\r\n\r\n", nil, nil, data))
    }

    /// Writes the body to a file and returns its URL. The caller deletes it.
    func writeToFile() throws -> URL {
        let url = MediaLoader.tempURL(ext: "multipart")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        for part in parts {
            try handle.write(contentsOf: Data("--\(boundary)\r\n\(part.header)".utf8))
            if let field = part.field { try handle.write(contentsOf: Data(field.utf8)) }
            if let data = part.data { try handle.write(contentsOf: data) }
            if let file = part.file {
                let input = try FileHandle(forReadingFrom: file)
                defer { try? input.close() }
                while let chunk = try input.read(upToCount: 1 << 20), !chunk.isEmpty {
                    try handle.write(contentsOf: chunk)
                }
            }
            try handle.write(contentsOf: Data("\r\n".utf8))
        }
        try handle.write(contentsOf: Data("--\(boundary)--\r\n".utf8))
        return url
    }

    func send(to url: URL, method: String = "POST", headers: [String: String] = [:]) async throws -> HTTP.Response {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        headers.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        let file = try writeToFile()
        defer { try? FileManager.default.removeItem(at: file) }
        do {
            let (data, response) = try await HTTP.session.upload(for: request, fromFile: file)
            return HTTP.Response(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
        } catch let error as URLError {
            throw PostError.network(error.code == .notConnectedToInternet
                                    ? "You're offline. Check your connection and try again."
                                    : error.localizedDescription)
        }
    }
}

extension String {
    var formEncoded: String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return addingPercentEncoding(withAllowedCharacters: allowed) ?? self
    }
}

// MARK: - Bluesky

/// Posts through the AT Protocol using an app password
/// (Bluesky → Settings → Privacy and security → App passwords).
struct BlueskyClient {
    let credentials: BlueskyCredentials

    private struct Session {
        let accessJwt: String
        let did: String
        let handle: String
        let pds: URL
    }

    static let maxImageBytes = 950_000
    static let maxVideoBytes = 100 * 1024 * 1024

    /// Signs in once to check the handle and app password.
    func verify() async throws -> String {
        try await createSession().handle
    }

    func post(text: String, media: [MediaItem]) async throws -> URL? {
        if text.count > 300 { throw PostError.tooLong(limit: 300) }
        let session = try await createSession()
        var record: [String: Any] = [
            "$type": "app.bsky.feed.post",
            "text": text,
            "createdAt": ISO8601DateFormatter.withFractionalSeconds.string(from: Date()),
            "langs": [Locale.current.language.languageCode?.identifier ?? "en"],
        ]
        let facets = Self.facets(for: text)
        if !facets.isEmpty { record["facets"] = facets }

        if let video = media.first(where: { $0.kind == .video }) {
            let blob = try await uploadVideo(video, session: session)
            record["embed"] = [
                "$type": "app.bsky.embed.video",
                "video": blob,
                "aspectRatio": ["width": Int(video.pixelSize.width), "height": Int(video.pixelSize.height)],
            ]
        } else if !media.isEmpty {
            var images: [[String: Any]] = []
            for item in media.prefix(4) {
                let blob = try await uploadImage(item, session: session)
                images.append([
                    "alt": "",
                    "image": blob,
                    "aspectRatio": ["width": max(1, Int(item.pixelSize.width)), "height": max(1, Int(item.pixelSize.height))],
                ])
            }
            record["embed"] = ["$type": "app.bsky.embed.images", "images": images]
        }

        let request = try HTTP.jsonRequest(session.pds.appendingPathComponent("xrpc/com.atproto.repo.createRecord"),
                                           body: ["repo": session.did, "collection": "app.bsky.feed.post", "record": record],
                                           bearer: session.accessJwt)
        let response = try await HTTP.send(request)
        guard response.ok, let uri = response.json?["uri"] as? String else {
            throw PostError.rejected("Bluesky didn't accept the post: \(response.errorMessage)")
        }
        let rkey = uri.split(separator: "/").last.map(String.init) ?? ""
        return URL(string: "https://bsky.app/profile/\(session.handle)/post/\(rkey)")
    }

    private func createSession() async throws -> Session {
        guard let base = URL(string: credentials.service) else { throw PostError.invalidSetup("The Bluesky server address isn't valid.") }
        let request = try HTTP.jsonRequest(base.appendingPathComponent("xrpc/com.atproto.server.createSession"),
                                           body: ["identifier": credentials.identifier, "password": credentials.appPassword])
        let response = try await HTTP.send(request)
        guard response.ok, let json = response.json,
              let jwt = json["accessJwt"] as? String, let did = json["did"] as? String else {
            if response.status == 401 {
                throw PostError.invalidSetup("Bluesky didn't accept that handle and app password. Check them in Settings → One-tap posting.")
            }
            throw PostError.rejected("Couldn't sign in to Bluesky: \(response.errorMessage)")
        }
        var pds = base
        if let didDoc = json["didDoc"] as? [String: Any], let services = didDoc["service"] as? [[String: Any]],
           let entry = services.first(where: { ($0["id"] as? String)?.hasSuffix("#atproto_pds") == true }),
           let endpoint = entry["serviceEndpoint"] as? String, let url = URL(string: endpoint) {
            pds = url
        }
        return Session(accessJwt: jwt, did: did, handle: json["handle"] as? String ?? credentials.identifier, pds: pds)
    }

    private func uploadBlob(_ data: Data, mimeType: String, session: Session) async throws -> [String: Any] {
        var request = URLRequest(url: session.pds.appendingPathComponent("xrpc/com.atproto.repo.uploadBlob"))
        request.httpMethod = "POST"
        request.setValue(mimeType, forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(session.accessJwt)", forHTTPHeaderField: "Authorization")
        request.httpBody = data
        let response = try await HTTP.send(request)
        guard response.ok, let blob = response.json?["blob"] as? [String: Any] else {
            if response.status == 413 { throw PostError.fileTooLarge("This file is too large for Bluesky.") }
            throw PostError.rejected("Bluesky couldn't upload the file: \(response.errorMessage)")
        }
        return blob
    }

    private func uploadImage(_ item: MediaItem, session: Session) async throws -> [String: Any] {
        guard let image = UIImage(contentsOfFile: item.fileURL.path),
              let jpeg = image.jpegData(maxBytes: Self.maxImageBytes) else {
            throw PostError.fileTooLarge("A photo couldn't be made small enough for Bluesky (1 MB limit).")
        }
        return try await uploadBlob(jpeg, mimeType: "image/jpeg", session: session)
    }

    /// Uses Bluesky's video service (which processes the video for playback),
    /// falling back to a plain blob upload if the service is unavailable.
    private func uploadVideo(_ item: MediaItem, session: Session) async throws -> [String: Any] {
        guard item.byteCount <= Self.maxVideoBytes else {
            throw PostError.fileTooLarge("Bluesky videos can be up to 100 MB. This one is \(item.sizeText).")
        }
        if let duration = item.duration, duration > 180 {
            throw PostError.fileTooLarge("Bluesky videos can be up to 3 minutes long.")
        }
        if let blob = try? await uploadViaVideoService(item, session: session) { return blob }
        return try await uploadBlob(try item.data(), mimeType: item.mimeType, session: session)
    }

    private func uploadViaVideoService(_ item: MediaItem, session: Session) async throws -> [String: Any] {
        guard let pdsHost = session.pds.host else { throw PostError.processingFailed("Unknown server") }
        // 1. A short-lived token that lets the video service upload to this person's server.
        var auth = URLComponents(url: session.pds.appendingPathComponent("xrpc/com.atproto.server.getServiceAuth"),
                                 resolvingAgainstBaseURL: false)!
        auth.queryItems = [
            URLQueryItem(name: "aud", value: "did:web:\(pdsHost)"),
            URLQueryItem(name: "lxm", value: "com.atproto.repo.uploadBlob"),
            URLQueryItem(name: "exp", value: String(Int(Date().timeIntervalSince1970) + 1800)),
        ]
        let authResponse = try await HTTP.send(try HTTP.jsonRequest(auth.url!, method: "GET", body: nil, bearer: session.accessJwt))
        guard authResponse.ok, let serviceToken = authResponse.json?["token"] as? String else {
            throw PostError.processingFailed(authResponse.errorMessage)
        }

        // 2. Upload the video.
        var upload = URLComponents(string: "https://video.bsky.app/xrpc/app.bsky.video.uploadVideo")!
        upload.queryItems = [URLQueryItem(name: "did", value: session.did), URLQueryItem(name: "name", value: item.fileName)]
        var request = URLRequest(url: upload.url!)
        request.httpMethod = "POST"
        request.setValue(item.mimeType, forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(serviceToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await HTTP.session.upload(for: request, fromFile: item.fileURL)
        let uploadResponse = HTTP.Response(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
        let status = uploadResponse.json?["jobStatus"] as? [String: Any] ?? uploadResponse.json
        guard let jobId = status?["jobId"] as? String else { throw PostError.processingFailed(uploadResponse.errorMessage) }

        // 3. Wait for processing (up to about 5 minutes).
        for _ in 0..<150 {
            if let blob = status?["blob"] as? [String: Any], status?["state"] as? String == "JOB_STATE_COMPLETED" { return blob }
            try await Task.sleep(nanoseconds: 2_000_000_000)
            var poll = URLComponents(string: "https://video.bsky.app/xrpc/app.bsky.video.getJobStatus")!
            poll.queryItems = [URLQueryItem(name: "jobId", value: jobId)]
            let pollResponse = try await HTTP.send(try HTTP.jsonRequest(poll.url!, method: "GET", body: nil, bearer: session.accessJwt))
            guard let job = pollResponse.json?["jobStatus"] as? [String: Any] else { continue }
            switch job["state"] as? String {
            case "JOB_STATE_COMPLETED":
                if let blob = job["blob"] as? [String: Any] { return blob }
            case "JOB_STATE_FAILED":
                throw PostError.processingFailed((job["error"] as? String) ?? "Bluesky couldn't process this video.")
            default:
                continue
            }
        }
        throw PostError.processingFailed("Bluesky is taking too long to process the video.")
    }

    /// Makes links and #hashtags clickable on Bluesky (it needs their UTF-8 byte ranges).
    static func facets(for text: String) -> [[String: Any]] {
        var facets: [[String: Any]] = []
        let ns = text as NSString
        func byteRange(_ range: NSRange) -> [String: Int] {
            let start = ns.substring(to: range.location).utf8.count
            let length = ns.substring(with: range).utf8.count
            return ["byteStart": start, "byteEnd": start + length]
        }
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            for match in detector.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                guard let url = match.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { continue }
                facets.append(["index": byteRange(match.range),
                               "features": [["$type": "app.bsky.richtext.facet#link", "uri": url.absoluteString]]])
            }
        }
        if let regex = try? NSRegularExpression(pattern: "(?:^|\\s)(#[\\p{L}\\p{N}_]+)") {
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let range = match.range(at: 1)
                let tag = String(ns.substring(with: range).dropFirst())
                guard !tag.allSatisfy(\.isNumber) else { continue }
                facets.append(["index": byteRange(range),
                               "features": [["$type": "app.bsky.richtext.facet#tag", "tag": tag]]])
            }
        }
        return facets
    }
}

extension ISO8601DateFormatter {
    static let withFractionalSeconds: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
}

// MARK: - Mastodon

struct MastodonClient {
    let credentials: MastodonCredentials

    private var base: URL { URL(string: "https://\(credentials.instance)")! }

    func post(text: String, media: [MediaItem]) async throws -> URL? {
        var mediaIDs: [String] = []
        let attachments = media.contains { $0.kind == .video } ? Array(media.filter { $0.kind == .video }.prefix(1)) : Array(media.prefix(4))
        for item in attachments {
            mediaIDs.append(try await upload(item))
        }
        var body: [String: Any] = ["status": text]
        if !mediaIDs.isEmpty { body["media_ids"] = mediaIDs }
        var request = try HTTP.jsonRequest(base.appendingPathComponent("api/v1/statuses"), body: body, bearer: credentials.accessToken)
        request.setValue(UUID().uuidString, forHTTPHeaderField: "Idempotency-Key")
        let response = try await HTTP.send(request)
        guard response.ok else {
            if response.status == 401 {
                throw PostError.invalidSetup("Mastodon signed you out. Connect it again in Settings → One-tap posting.")
            }
            throw PostError.rejected("Mastodon didn't accept the post: \(response.errorMessage)")
        }
        return (response.json?["url"] as? String).flatMap(URL.init(string:))
    }

    private func upload(_ item: MediaItem) async throws -> String {
        var body = MultipartBody()
        body.addFile(name: "file", media: item)
        let response = try await body.send(to: base.appendingPathComponent("api/v2/media"),
                                           headers: ["Authorization": "Bearer \(credentials.accessToken)"])
        guard response.ok, let id = response.json?["id"] as? String else {
            if response.status == 413 { throw PostError.fileTooLarge("This file is too large for your Mastodon server.") }
            throw PostError.rejected("Mastodon couldn't upload the file: \(response.errorMessage)")
        }
        // 202 means the server is still processing (usually video): wait until it's ready.
        if response.status == 202 {
            for _ in 0..<120 {
                try await Task.sleep(nanoseconds: 2_000_000_000)
                let check = try await HTTP.send(try HTTP.jsonRequest(base.appendingPathComponent("api/v1/media/\(id)"),
                                                                     method: "GET", body: nil, bearer: credentials.accessToken))
                if check.status == 200, check.json?["url"] is String { return id }
                if !(check.status == 206 || check.status == 200) {
                    throw PostError.processingFailed("Mastodon couldn't process the file: \(check.errorMessage)")
                }
            }
            throw PostError.processingFailed("Mastodon is taking too long to process the video.")
        }
        return id
    }
}

// MARK: - Discord

/// Posts to one Discord channel through a webhook
/// (Server Settings → Integrations → Webhooks → New Webhook → Copy Webhook URL).
struct DiscordWebhookClient {
    let webhookURL: String
    var guildID: String? = nil

    static func isValidWebhook(_ string: String) -> Bool {
        guard let url = URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https", let host = url.host?.lowercased() else { return false }
        let hosts = ["discord.com", "discordapp.com", "ptb.discord.com", "canary.discord.com"]
        return hosts.contains(host) && url.path.hasPrefix("/api/webhooks/")
    }

    /// Checks the webhook and returns its name and server ID.
    func verify() async throws -> (label: String, guildID: String?) {
        guard let url = URL(string: webhookURL) else { throw PostError.invalidSetup("That isn't a Discord webhook link.") }
        let response = try await HTTP.send(try HTTP.jsonRequest(url, method: "GET", body: nil))
        guard response.ok, let json = response.json else {
            throw PostError.invalidSetup("Discord didn't recognise that webhook. Copy it again from the channel's Integrations settings.")
        }
        let label = (json["name"] as? String).map { "Webhook “\($0)”" } ?? "Discord channel"
        return (label, json["guild_id"] as? String)
    }

    func post(text: String, media: [MediaItem]) async throws -> URL? {
        if text.count > 2000 { throw PostError.tooLong(limit: 2000) }
        guard var components = URLComponents(string: webhookURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw PostError.invalidSetup("The Discord webhook link isn't valid.")
        }
        components.queryItems = (components.queryItems ?? []) + [URLQueryItem(name: "wait", value: "true")]
        var body = MultipartBody()
        let payload: [String: Any] = ["content": text, "allowed_mentions": ["parse": []]]
        let payloadData = try JSONSerialization.data(withJSONObject: payload)
        body.add(name: "payload_json", value: String(data: payloadData, encoding: .utf8) ?? "{}", contentType: "application/json")
        for (index, item) in media.prefix(10).enumerated() {
            body.addFile(name: "files[\(index)]", media: item)
        }
        let response = try await body.send(to: components.url!)
        guard response.ok else {
            switch response.status {
            case 413: throw PostError.fileTooLarge("Too large for Discord (10 MB per message unless the server is boosted).")
            case 401, 404: throw PostError.invalidSetup("This Discord webhook was deleted. Add a new one in Settings → One-tap posting.")
            default: throw PostError.rejected("Discord didn't accept the post: \(response.errorMessage)")
            }
        }
        if let guildID, let json = response.json, let channel = json["channel_id"] as? String, let id = json["id"] as? String {
            return URL(string: "https://discord.com/channels/\(guildID)/\(channel)/\(id)")
        }
        return nil
    }
}

// MARK: - X

/// Posts through the X API v2 with the person's own developer app (OAuth 2.0 + PKCE).
struct XClient {
    static let authorizeURL = URL(string: "https://x.com/i/oauth2/authorize")!
    static let tokenURL = URL(string: "https://api.x.com/2/oauth2/token")!
    static let redirectURI = "socialhub://x-auth"
    static let scopes = "tweet.read tweet.write users.read media.write offline.access"
    private static let api = URL(string: "https://api.x.com/2/")!
    private static let chunkSize = 2 * 1024 * 1024

    let accessToken: String

    /// The signed-in username, used to show who's connected.
    func username() async throws -> String {
        let response = try await HTTP.send(try HTTP.jsonRequest(Self.api.appendingPathComponent("users/me"),
                                                                method: "GET", body: nil, bearer: accessToken))
        guard response.ok, let data = response.json?["data"] as? [String: Any], let name = data["username"] as? String else {
            throw PostError.invalidSetup("X signed you in but didn't share your profile: \(response.errorMessage)")
        }
        return name
    }

    func post(text: String, media: [MediaItem]) async throws -> URL? {
        var mediaIDs: [String] = []
        if let video = media.first(where: { $0.kind == .video }) {
            if let duration = video.duration, duration > 140 {
                throw PostError.fileTooLarge("X videos can be up to 2 minutes 20 seconds unless you have Premium.")
            }
            mediaIDs.append(try await uploadVideo(video))
        } else {
            for item in media.prefix(4) {
                mediaIDs.append(try await uploadImage(item))
            }
        }

        var body: [String: Any] = [:]
        if !text.isEmpty { body["text"] = text }
        if !mediaIDs.isEmpty { body["media"] = ["media_ids": mediaIDs] }
        let response = try await HTTP.send(try HTTP.jsonRequest(Self.api.appendingPathComponent("tweets"),
                                                                body: body, bearer: accessToken))
        guard response.ok, let data = response.json?["data"] as? [String: Any], let id = data["id"] as? String else {
            throw failure(response, action: "post")
        }
        return URL(string: "https://x.com/i/web/status/\(id)")
    }

    private func failure(_ response: HTTP.Response, action: String) -> PostError {
        switch response.status {
        case 401:
            return .invalidSetup("X signed you out. Connect it again in Settings → One-tap posting.")
        case 402, 403:
            return .rejected("X didn't let your developer app \(action) (\(response.errorMessage)). Check that the app has Read and write permission and that your X developer plan includes posting.")
        case 429:
            return .rejected("X's posting limit for your developer app has been reached. Try again later.")
        default:
            return .rejected("X couldn't \(action): \(response.errorMessage)")
        }
    }

    private func uploadImage(_ item: MediaItem) async throws -> String {
        guard let image = UIImage(contentsOfFile: item.fileURL.path),
              let jpeg = image.jpegData(maxBytes: 5_000_000) else {
            throw PostError.fileTooLarge("A photo couldn't be made small enough for X (5 MB limit).")
        }
        var offset = 0
        return try await upload(totalBytes: jpeg.count, mediaType: "image/jpeg", category: "tweet_image", fileName: "photo.jpg") {
            guard offset < jpeg.count else { return nil }
            let end = min(offset + Self.chunkSize, jpeg.count)
            defer { offset = end }
            return jpeg.subdata(in: offset..<end)
        }
    }

    private func uploadVideo(_ item: MediaItem) async throws -> String {
        guard item.byteCount <= 512 * 1024 * 1024 else {
            throw PostError.fileTooLarge("X videos can be up to 512 MB. This one is \(item.sizeText).")
        }
        let handle = try FileHandle(forReadingFrom: item.fileURL)
        defer { try? handle.close() }
        return try await upload(totalBytes: item.byteCount, mediaType: item.mimeType, category: "tweet_video", fileName: item.fileName) {
            let chunk = try handle.read(upToCount: Self.chunkSize)
            return (chunk?.isEmpty ?? true) ? nil : chunk
        }
    }

    /// Chunked upload: initialize, append each piece, finalize, then wait for processing.
    private func upload(totalBytes: Int, mediaType: String, category: String, fileName: String,
                        nextChunk: () throws -> Data?) async throws -> String {
        let initResponse = try await HTTP.send(try HTTP.jsonRequest(
            Self.api.appendingPathComponent("media/upload/initialize"),
            body: ["media_type": mediaType, "total_bytes": totalBytes, "media_category": category],
            bearer: accessToken))
        guard initResponse.ok, let initData = initResponse.json?["data"] as? [String: Any],
              let mediaID = (initData["id"] as? String) ?? (initData["media_id_string"] as? String) else {
            throw failure(initResponse, action: "start the upload")
        }

        var segment = 0
        while let chunk = try nextChunk() {
            var body = MultipartBody()
            body.add(name: "segment_index", value: String(segment))
            body.addData(name: "media", fileName: fileName, contentType: "application/octet-stream", data: chunk)
            let response = try await body.send(to: Self.api.appendingPathComponent("media/upload/\(mediaID)/append"),
                                               headers: ["Authorization": "Bearer \(accessToken)"])
            guard response.ok else { throw failure(response, action: "upload the file") }
            segment += 1
        }

        let finalize = try await HTTP.send(try HTTP.jsonRequest(
            Self.api.appendingPathComponent("media/upload/\(mediaID)/finalize"), body: nil, bearer: accessToken))
        guard finalize.ok else { throw failure(finalize, action: "finish the upload") }
        var processing = (finalize.json?["data"] as? [String: Any])?["processing_info"] as? [String: Any]

        // Videos are processed by X before they can be posted.
        for _ in 0..<120 {
            guard let info = processing else { return mediaID }
            switch info["state"] as? String {
            case "succeeded", nil:
                return mediaID
            case "failed":
                let message = (info["error"] as? [String: Any])?["message"] as? String
                throw PostError.processingFailed(message ?? "X couldn't process this video.")
            default:
                let wait = max(1, min(10, (info["check_after_secs"] as? Int) ?? 2))
                try await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000_000)
                var status = URLComponents(url: Self.api.appendingPathComponent("media/upload"), resolvingAgainstBaseURL: false)!
                status.queryItems = [URLQueryItem(name: "command", value: "STATUS"), URLQueryItem(name: "media_id", value: mediaID)]
                let check = try await HTTP.send(try HTTP.jsonRequest(status.url!, method: "GET", body: nil, bearer: accessToken))
                guard check.ok else { throw failure(check, action: "check the video") }
                processing = (check.json?["data"] as? [String: Any])?["processing_info"] as? [String: Any]
            }
        }
        throw PostError.processingFailed("X is taking too long to process the video.")
    }
}

// MARK: - YouTube

/// Uploads videos through the YouTube Data API with the person's own Google Cloud
/// OAuth client (type iOS).
struct YouTubeClient {
    static let authorizeURL = URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!
    static let scopes = "https://www.googleapis.com/auth/youtube.upload https://www.googleapis.com/auth/youtube.readonly"

    /// Google's iOS redirect: the client ID reversed, e.g. com.googleusercontent.apps.123-abc
    static func redirectScheme(for clientID: String) -> String {
        clientID.split(separator: ".").reversed().joined(separator: ".")
    }

    static func redirectURI(for clientID: String) -> String { "\(redirectScheme(for: clientID)):/oauth2redirect" }

    static func isValidClientID(_ id: String) -> Bool {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasSuffix(".apps.googleusercontent.com") && !trimmed.contains(" ")
    }

    let accessToken: String
    var privacy: String = "public"

    func channelTitle() async throws -> String {
        let url = URL(string: "https://www.googleapis.com/youtube/v3/channels?part=snippet&mine=true")!
        let response = try await HTTP.send(try HTTP.jsonRequest(url, method: "GET", body: nil, bearer: accessToken))
        guard response.ok else { throw PostError.invalidSetup("Couldn't read your YouTube channel: \(response.errorMessage)") }
        guard let items = response.json?["items"] as? [[String: Any]], let first = items.first,
              let snippet = first["snippet"] as? [String: Any], let title = snippet["title"] as? String else {
            throw PostError.invalidSetup("This Google account doesn't have a YouTube channel yet. Create one in the YouTube app first.")
        }
        return title
    }

    func post(text: String, media: [MediaItem]) async throws -> URL? {
        guard let video = media.first(where: { $0.kind == .video }) else {
            throw PostError.rejected("YouTube needs a video. Add one to post here.")
        }
        // YouTube doesn't allow < or > in titles and descriptions.
        let clean = text.replacingOccurrences(of: "<", with: "").replacingOccurrences(of: ">", with: "")
        let lines = clean.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        var title = String((lines.first ?? "").prefix(100)).trimmingCharacters(in: .whitespaces)
        if title.isEmpty { title = "New video" }
        let description = lines.count > 1 ? String(lines[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""

        // 1. Start a resumable upload with the video's details.
        let metadata: [String: Any] = [
            "snippet": ["title": title, "description": String(description.prefix(4900)), "categoryId": "22"],
            "status": ["privacyStatus": privacy, "selfDeclaredMadeForKids": false],
        ]
        var start = URLRequest(url: URL(string: "https://www.googleapis.com/upload/youtube/v3/videos?uploadType=resumable&part=snippet,status")!)
        start.httpMethod = "POST"
        start.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        start.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        start.setValue(String(video.byteCount), forHTTPHeaderField: "X-Upload-Content-Length")
        start.setValue(video.mimeType, forHTTPHeaderField: "X-Upload-Content-Type")
        start.httpBody = try JSONSerialization.data(withJSONObject: metadata)
        let (startData, startResponse) = try await HTTP.session.data(for: start)
        let startHTTP = startResponse as? HTTPURLResponse
        guard let startHTTP, (200..<300).contains(startHTTP.statusCode),
              let location = startHTTP.value(forHTTPHeaderField: "Location"), let uploadURL = URL(string: location) else {
            let response = HTTP.Response(status: startHTTP?.statusCode ?? 0, data: startData)
            throw failure(response)
        }

        // 2. Send the video file.
        var put = URLRequest(url: uploadURL)
        put.httpMethod = "PUT"
        put.setValue(video.mimeType, forHTTPHeaderField: "Content-Type")
        let (data, response) = try await HTTP.session.upload(for: put, fromFile: video.fileURL)
        let result = HTTP.Response(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
        guard result.ok, let id = result.json?["id"] as? String else { throw failure(result) }
        return URL(string: "https://youtu.be/\(id)")
    }

    private func failure(_ response: HTTP.Response) -> PostError {
        switch response.status {
        case 401:
            return .invalidSetup("YouTube signed you out. Connect it again in Settings → One-tap posting.")
        case 403 where response.errorMessage.localizedCaseInsensitiveContains("quota"):
            return .rejected("Your Google project's daily YouTube upload quota is used up. It resets at midnight Pacific time.")
        default:
            return .rejected("YouTube didn't accept the video: \(response.errorMessage)")
        }
    }
}

// MARK: - TikTok

/// Posts videos through TikTok's Content Posting API (Direct Post) with the
/// person's own TikTok developer app.
struct TikTokClient {
    static let authorizeURL = URL(string: "https://www.tiktok.com/v2/auth/authorize/")!
    static let tokenURL = URL(string: "https://open.tiktokapis.com/v2/oauth/token/")!
    static let scopes = "user.info.basic,video.publish"
    private static let api = URL(string: "https://open.tiktokapis.com/v2/")!

    let accessToken: String
    var preferredPrivacy: String = "SELF_ONLY"

    static func refresh(_ creds: TikTokCredentials) async throws -> OAuthToken {
        guard let refreshToken = creds.token.refreshToken else {
            throw PostError.invalidSetup("TikTok signed you out. Connect it again in Settings → One-tap posting.")
        }
        let response = try await HTTP.send(HTTP.formRequest(tokenURL, fields: [
            "client_key": creds.clientKey,
            "client_secret": creds.clientSecret,
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
        ]))
        guard response.ok, let token = OAuthToken.from(response.json, keepingRefreshToken: refreshToken) else {
            throw PostError.invalidSetup("TikTok signed you out. Connect it again in Settings → One-tap posting.")
        }
        return token
    }

    /// TikTok answers 200 with `error.code` set when something is wrong.
    private static func check(_ response: HTTP.Response, action: String) throws -> [String: Any] {
        let error = response.json?["error"] as? [String: Any]
        let code = error?["code"] as? String ?? (response.ok ? "ok" : "error")
        guard response.ok, code == "ok" else {
            let message = (error?["message"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? response.errorMessage
            switch code {
            case "access_token_invalid", "access_token_expired":
                throw PostError.invalidSetup("TikTok signed you out. Connect it again in Settings → One-tap posting.")
            case "unaudited_client_can_only_post_to_private_accounts":
                throw PostError.rejected("TikTok only lets unaudited developer apps post to private accounts. Make your TikTok account private, or apply for TikTok's audit.")
            case "spam_risk_too_many_posts", "spam_risk_user_banned_from_posting", "rate_limit_exceeded":
                throw PostError.rejected("TikTok isn't accepting more posts from this account right now. Try again later.")
            default:
                throw PostError.rejected("TikTok couldn't \(action): \(message)")
            }
        }
        return response.json?["data"] as? [String: Any] ?? [:]
    }

    private func call(_ path: String, body: [String: Any], action: String) async throws -> [String: Any] {
        var request = try HTTP.jsonRequest(Self.api.appendingPathComponent(path), body: body, bearer: accessToken)
        request.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        return try Self.check(try await HTTP.send(request), action: action)
    }

    func displayName() async throws -> String {
        var url = URLComponents(url: Self.api.appendingPathComponent("user/info/"), resolvingAgainstBaseURL: false)!
        url.queryItems = [URLQueryItem(name: "fields", value: "open_id,display_name")]
        let data = try Self.check(try await HTTP.send(try HTTP.jsonRequest(url.url!, method: "GET", body: nil, bearer: accessToken)),
                                  action: "read your profile")
        return ((data["user"] as? [String: Any])?["display_name"] as? String) ?? "TikTok account"
    }

    func post(text: String, media: [MediaItem]) async throws -> URL? {
        guard let video = media.first(where: { $0.kind == .video }) else {
            throw PostError.rejected("TikTok one-tap posting needs a video.")
        }

        // 1. What this creator is allowed to post right now.
        let creator = try await call("post/publish/creator_info/query/", body: [:], action: "check your account")
        let options = creator["privacy_level_options"] as? [String] ?? ["SELF_ONLY"]
        let privacy = options.contains(preferredPrivacy) ? preferredPrivacy : (options.contains("SELF_ONLY") ? "SELF_ONLY" : options.first ?? "SELF_ONLY")
        if let maxSeconds = creator["max_video_post_duration_sec"] as? Int, let duration = video.duration, duration > Double(maxSeconds) {
            throw PostError.fileTooLarge("TikTok lets this account post videos up to \(maxSeconds / 60) minutes.")
        }

        // 2. Start the post. Videos up to 64 MB go in one piece; larger ones in 10 MB chunks.
        let size = video.byteCount
        let chunkSize = size <= 64 * 1024 * 1024 ? size : 10_000_000
        let chunkCount = max(1, size / chunkSize)
        let start = try await call("post/publish/video/init/", body: [
            "post_info": [
                "title": String(text.prefix(2200)),
                "privacy_level": privacy,
                "disable_duet": false,
                "disable_comment": false,
                "disable_stitch": false,
                "video_cover_timestamp_ms": 1000,
            ],
            "source_info": [
                "source": "FILE_UPLOAD",
                "video_size": size,
                "chunk_size": chunkSize,
                "total_chunk_count": chunkCount,
            ],
        ], action: "start the upload")
        guard let publishID = start["publish_id"] as? String,
              let uploadString = start["upload_url"] as? String, let uploadURL = URL(string: uploadString) else {
            throw PostError.rejected("TikTok didn't return an upload address.")
        }

        // 3. Upload the chunks in order (the last one includes any remainder).
        let handle = try FileHandle(forReadingFrom: video.fileURL)
        defer { try? handle.close() }
        for index in 0..<chunkCount {
            let first = index * chunkSize
            let last = index == chunkCount - 1 ? size - 1 : first + chunkSize - 1
            try handle.seek(toOffset: UInt64(first))
            guard let chunk = try handle.read(upToCount: last - first + 1) else { throw MediaError.unreadable }
            var put = URLRequest(url: uploadURL)
            put.httpMethod = "PUT"
            put.setValue(video.mimeType, forHTTPHeaderField: "Content-Type")
            put.setValue(String(chunk.count), forHTTPHeaderField: "Content-Length")
            put.setValue("bytes \(first)-\(last)/\(size)", forHTTPHeaderField: "Content-Range")
            let (_, response) = try await HTTP.session.upload(for: put, from: chunk)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 || status == 201 || status == 206 else {
                throw PostError.rejected("TikTok stopped the upload (error \(status)). Try again.")
            }
        }

        // 4. Wait for TikTok to publish it.
        for _ in 0..<100 {
            try await Task.sleep(nanoseconds: 3_000_000_000)
            let status = try await call("post/publish/status/fetch/", body: ["publish_id": publishID], action: "check the post")
            switch status["status"] as? String {
            case "PUBLISH_COMPLETE", "SEND_TO_USER_INBOX":
                if let username = creator["creator_username"] as? String {
                    return URL(string: "https://www.tiktok.com/@\(username)")
                }
                return nil
            case "FAILED":
                throw PostError.processingFailed("TikTok couldn't publish the video: \((status["fail_reason"] as? String) ?? "unknown reason").")
            default:
                continue
            }
        }
        throw PostError.processingFailed("TikTok is still processing the video. Check your TikTok profile in a few minutes.")
    }
}

// MARK: - Instagram

/// Publishes videos as Reels through the Instagram Graph API (Facebook Login),
/// uploading the file straight from the phone.
struct InstagramClient {
    static let scopes = "instagram_basic,instagram_content_publish,pages_show_list,pages_read_engagement,business_management"
    private static let graph = URL(string: "https://graph.facebook.com/")!

    let accessToken: String
    let instagramUserID: String

    /// Finds the Instagram professional account linked to one of the person's Facebook Pages.
    static func linkedAccount(accessToken: String) async throws -> (id: String, username: String) {
        var url = URLComponents(url: graph.appendingPathComponent("me/accounts"), resolvingAgainstBaseURL: false)!
        url.queryItems = [
            URLQueryItem(name: "fields", value: "name,instagram_business_account{id,username}"),
            URLQueryItem(name: "access_token", value: accessToken),
        ]
        let response = try await HTTP.send(try HTTP.jsonRequest(url.url!, method: "GET", body: nil))
        guard response.ok else { throw PostError.invalidSetup("Couldn't read your Facebook Pages: \(response.errorMessage)") }
        let pages = response.json?["data"] as? [[String: Any]] ?? []
        for page in pages {
            if let account = page["instagram_business_account"] as? [String: Any], let id = account["id"] as? String {
                return (id, account["username"] as? String ?? "instagram")
            }
        }
        throw PostError.invalidSetup("No Instagram professional account was found. Switch your Instagram to a Business or Creator account, link it to a Facebook Page you manage, and allow that Page when signing in.")
    }

    private func form(_ path: String, _ fields: [String: String]) async throws -> HTTP.Response {
        var all = fields
        all["access_token"] = accessToken
        return try await HTTP.send(HTTP.formRequest(Self.graph.appendingPathComponent(path), fields: all))
    }

    private func failure(_ response: HTTP.Response, action: String) -> PostError {
        if response.status == 401 || response.errorMessage.localizedCaseInsensitiveContains("session has expired") {
            return .invalidSetup("Instagram signed you out. Connect it again in Settings → One-tap posting.")
        }
        return .rejected("Instagram couldn't \(action): \(response.errorMessage)")
    }

    func post(text: String, media: [MediaItem]) async throws -> URL? {
        guard let video = media.first(where: { $0.kind == .video }) else {
            throw PostError.rejected("Instagram one-tap posting needs a video (posted as a Reel).")
        }

        // 1. Create a Reel container that accepts an upload from this phone.
        let create = try await form("\(instagramUserID)/media", [
            "media_type": "REELS",
            "upload_type": "resumable",
            "caption": String(text.prefix(2200)),
            "share_to_feed": "true",
        ])
        guard create.ok, let containerID = create.json?["id"] as? String else { throw failure(create, action: "start the Reel") }
        let uploadURL = (create.json?["uri"] as? String).flatMap(URL.init(string:))
            ?? URL(string: "https://rupload.facebook.com/ig-api-upload/\(containerID)")!

        // 2. Upload the video.
        var upload = URLRequest(url: uploadURL)
        upload.httpMethod = "POST"
        upload.setValue("OAuth \(accessToken)", forHTTPHeaderField: "Authorization")
        upload.setValue("0", forHTTPHeaderField: "offset")
        upload.setValue(String(video.byteCount), forHTTPHeaderField: "file_size")
        let (data, response) = try await HTTP.session.upload(for: upload, fromFile: video.fileURL)
        let uploaded = HTTP.Response(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
        guard uploaded.ok else { throw failure(uploaded, action: "upload the video") }

        // 3. Wait for Instagram to process it.
        var ready = false
        for _ in 0..<100 where !ready {
            try await Task.sleep(nanoseconds: 3_000_000_000)
            var url = URLComponents(url: Self.graph.appendingPathComponent(containerID), resolvingAgainstBaseURL: false)!
            url.queryItems = [URLQueryItem(name: "fields", value: "status_code,status"),
                              URLQueryItem(name: "access_token", value: accessToken)]
            let check = try await HTTP.send(try HTTP.jsonRequest(url.url!, method: "GET", body: nil))
            guard check.ok else { throw failure(check, action: "check the video") }
            switch check.json?["status_code"] as? String {
            case "FINISHED": ready = true
            case "ERROR", "EXPIRED":
                throw PostError.processingFailed("Instagram couldn't process the video: \((check.json?["status"] as? String) ?? "unknown error"). Reels must be 3 seconds to 15 minutes long.")
            default: continue
            }
        }
        guard ready else { throw PostError.processingFailed("Instagram is taking too long to process the video.") }

        // 4. Publish it.
        let publish = try await form("\(instagramUserID)/media_publish", ["creation_id": containerID])
        guard publish.ok, let mediaID = publish.json?["id"] as? String else { throw failure(publish, action: "publish the Reel") }
        var link = URLComponents(url: Self.graph.appendingPathComponent(mediaID), resolvingAgainstBaseURL: false)!
        link.queryItems = [URLQueryItem(name: "fields", value: "permalink"), URLQueryItem(name: "access_token", value: accessToken)]
        let permalink = try? await HTTP.send(try HTTP.jsonRequest(link.url!, method: "GET", body: nil))
        return (permalink?.json?["permalink"] as? String).flatMap(URL.init(string:))
    }
}
