import Foundation
import UIKit

/// Networks Social Hub can post to directly, in the background, with one tap.
enum DirectService: String, CaseIterable, Identifiable, Codable {
    case bluesky, mastodon, discord

    var id: String { rawValue }

    /// The hub tile this service posts for.
    var hubID: String { rawValue }

    var displayName: String {
        switch self {
        case .bluesky: return "Bluesky"
        case .mastodon: return "Mastodon"
        case .discord: return "Discord"
        }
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

struct DirectAccountsData: Codable, Equatable {
    var bluesky: BlueskyCredentials?
    var mastodon: MastodonCredentials?
    var discord: DiscordCredentials?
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
        switch service {
        case .bluesky: return data.bluesky != nil
        case .mastodon: return data.mastodon != nil
        case .discord: return data.discord != nil
        }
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
        }
    }

    func setBluesky(_ value: BlueskyCredentials?) { data.bluesky = value; save() }
    func setMastodon(_ value: MastodonCredentials?) { data.mastodon = value; save() }
    func setDiscord(_ value: DiscordCredentials?) { data.discord = value; save() }

    func disconnect(_ service: DirectService) {
        switch service {
        case .bluesky: data.bluesky = nil
        case .mastodon: data.mastodon = nil
        case .discord: data.discord = nil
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
        config.timeoutIntervalForResource = 600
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
                for key in ["message", "error_description", "error"] {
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
    private var parts: [(header: String, field: String?, file: URL?)] = []

    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    mutating func add(name: String, value: String) {
        parts.append(("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n", value, nil))
    }

    mutating func add(name: String, value: String, contentType: String) {
        parts.append(("Content-Disposition: form-data; name=\"\(name)\"\r\nContent-Type: \(contentType)\r\n\r\n", value, nil))
    }

    mutating func addFile(name: String, media: MediaItem) {
        parts.append(("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(media.fileName)\"\r\nContent-Type: \(media.mimeType)\r\n\r\n", nil, media.fileURL))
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
