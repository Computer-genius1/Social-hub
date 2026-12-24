import Foundation

enum GlyphStyle: String, Codable {
    /// An SF Symbol name.
    case symbol
    /// Plain text drawn large.
    case text
    /// Text cut out of a filled circle.
    case circle
    /// Text cut out of a filled rounded square.
    case square
    /// An official brand logo from the asset catalog (`logo-<glyph>`).
    case logo

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = GlyphStyle(rawValue: raw) ?? .symbol
    }
}

/// A social network (or any website) shown as a tile on the home screen.
struct Hub: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var homeURL: String
    /// Compose page used by Mega Post. Placeholders: `{text}` (whole post),
    /// `{title}` (first line), `{rest}` (everything after the first line).
    /// `nil` means open `homeURL` and let the person paste.
    var composeTemplate: String? = nil
    var gradient: [String]
    var glyph: String
    var glyphStyle: GlyphStyle = .symbol
    var darkForeground: Bool = false
    /// Cookie domain used to detect sign-in and to sign out.
    var cookieDomain: String? = nil
    var extraDomains: [String] = []
    /// Cookies that only exist when the person is signed in.
    var loginCookies: [String] = []
    /// For sites that keep sign-in in local storage: a URL path that only signed-in people reach.
    var signedInPathPrefix: String? = nil
    /// Load the desktop site (for services whose mobile site only says "get the app").
    var desktopMode: Bool = false
    var supportsMegaPost: Bool = true
    var isCustom: Bool = false

    init(id: String, name: String, homeURL: String, composeTemplate: String? = nil, gradient: [String],
         glyph: String, glyphStyle: GlyphStyle = .symbol, darkForeground: Bool = false,
         cookieDomain: String? = nil, extraDomains: [String] = [], loginCookies: [String] = [],
         signedInPathPrefix: String? = nil, desktopMode: Bool = false, supportsMegaPost: Bool = true,
         isCustom: Bool = false) {
        self.id = id
        self.name = name
        self.homeURL = homeURL
        self.composeTemplate = composeTemplate
        self.gradient = gradient
        self.glyph = glyph
        self.glyphStyle = glyphStyle
        self.darkForeground = darkForeground
        self.cookieDomain = cookieDomain
        self.extraDomains = extraDomains
        self.loginCookies = loginCookies
        self.signedInPathPrefix = signedInPathPrefix
        self.desktopMode = desktopMode
        self.supportsMegaPost = supportsMegaPost
        self.isCustom = isCustom
    }

    /// Tolerant decoding: a field added or changed in a later version never makes
    /// saved hubs unreadable.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        homeURL = try c.decode(String.self, forKey: .homeURL)
        composeTemplate = try c.decodeIfPresent(String.self, forKey: .composeTemplate)
        gradient = (try? c.decodeIfPresent([String].self, forKey: .gradient)) ?? ["546E7A", "37474F"]
        glyph = (try? c.decodeIfPresent(String.self, forKey: .glyph)) ?? "globe"
        glyphStyle = (try? c.decodeIfPresent(GlyphStyle.self, forKey: .glyphStyle)) ?? .symbol
        darkForeground = (try? c.decodeIfPresent(Bool.self, forKey: .darkForeground)) ?? false
        cookieDomain = try? c.decodeIfPresent(String.self, forKey: .cookieDomain)
        extraDomains = (try? c.decodeIfPresent([String].self, forKey: .extraDomains)) ?? []
        loginCookies = (try? c.decodeIfPresent([String].self, forKey: .loginCookies)) ?? []
        signedInPathPrefix = try? c.decodeIfPresent(String.self, forKey: .signedInPathPrefix)
        desktopMode = (try? c.decodeIfPresent(Bool.self, forKey: .desktopMode)) ?? false
        supportsMegaPost = (try? c.decodeIfPresent(Bool.self, forKey: .supportsMegaPost)) ?? true
        isCustom = (try? c.decodeIfPresent(Bool.self, forKey: .isCustom)) ?? false
    }

    /// The latest built-in definition of this hub, keeping the person's own server
    /// address for Mastodon.
    /// Teal, with a compass, like custom hubs in the Android app.
    static let customGradient = ["009688", "00796B"]

    func updatedFromCatalog() -> Hub {
        if isCustom {
            // Custom hubs made before the Android-matching style move to it.
            guard gradient == ["546E7A", "37474F"], glyph == "globe" else { return self }
            var updated = self
            updated.gradient = Hub.customGradient
            updated.glyph = "safari"
            return updated
        }
        guard var latest = HubCatalog.all.first(where: { $0.id == id }) else { return self }
        if id == "mastodon" {
            latest.homeURL = homeURL
            latest.composeTemplate = composeTemplate
            latest.cookieDomain = cookieDomain
        }
        return latest
    }

    /// Hosts whose pages belong to this hub (Mega Post only fills in text and
    /// media on these).
    var trustedHosts: [String] {
        var hosts = dataDomains
        if let host = URL(string: homeURL)?.host { hosts.append(host.droppingWWW) }
        return Array(Set(hosts.map { $0.lowercased() }))
    }

    func isTrusted(_ url: URL?) -> Bool {
        guard let host = url?.host?.lowercased() else { return false }
        return trustedHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    var canDetectSignIn: Bool { !loginCookies.isEmpty || signedInPathPrefix != nil }

    var prefillsText: Bool {
        guard let template = composeTemplate else { return false }
        return template.contains("{text}") || template.contains("{title}")
    }

    func composeURL(for text: String) -> URL? {
        guard let template = composeTemplate else { return URL(string: homeURL) }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = trimmed.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        let title = String((lines.first ?? "").prefix(300))
        let rest = lines.count > 1 ? String(lines[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let filled = template
            .replacingOccurrences(of: "{text}", with: trimmed.urlQueryEncoded)
            .replacingOccurrences(of: "{title}", with: title.urlQueryEncoded)
            .replacingOccurrences(of: "{rest}", with: rest.urlQueryEncoded)
        return URL(string: filled) ?? URL(string: homeURL)
    }

    /// Every domain whose website data belongs to this hub.
    var dataDomains: [String] {
        var domains = extraDomains
        if let cookieDomain { domains.append(cookieDomain) }
        else if let host = URL(string: homeURL)?.host { domains.append(host.droppingWWW) }
        return domains
    }

    enum MediaRequirement { case none, photoOrVideo, video }

    /// What a post must include on this network.
    var mediaRequirement: MediaRequirement {
        switch id {
        case "youtube", "tiktok": return .video
        case "instagram": return .photoOrVideo
        default: return .none
        }
    }

    /// The page Mega Post opens: the site's uploader when there are photos or
    /// videos, otherwise its text composer.
    func megaPostURL(text: String, hasMedia: Bool) -> URL? {
        if hasMedia {
            switch id {
            case "youtube": return URL(string: "https://www.youtube.com/upload")
            case "tiktok": return URL(string: "https://www.tiktok.com/tiktokstudio/upload")
            case "reddit":
                var copy = self
                copy.composeTemplate = "https://www.reddit.com/submit?type=IMAGE&title={title}"
                return copy.composeURL(for: text)
            default: break
            }
        }
        return composeURL(for: text)
    }

    /// YouTube's and TikTok's uploaders only exist on their desktop sites.
    func megaPostDesktopMode(hasMedia: Bool) -> Bool {
        desktopMode || (hasMedia && (id == "youtube" || id == "tiktok"))
    }

    /// Whether `megaPostURL` already contains the text.
    func megaPostPrefillsText(hasMedia: Bool) -> Bool {
        if hasMedia && (id == "youtube" || id == "tiktok") { return false }
        return prefillsText
    }

    /// Universal link that opens the platform's own iPhone app when it is installed.
    var appLinkURL: URL? {
        switch id {
        case "youtube": return URL(string: "https://www.youtube.com/")
        case "facebook": return URL(string: "https://www.facebook.com/")
        case "discord": return URL(string: "https://discord.com/channels/@me")
        case "twitch": return URL(string: "https://www.twitch.tv/")
        case "snapchat": return URL(string: "https://www.snapchat.com/")
        default: return URL(string: homeURL)
        }
    }

    static func custom(name: String, url: URL) -> Hub {
        Hub(id: "custom-\(UUID().uuidString)",
            name: name,
            homeURL: url.absoluteString,
            gradient: Hub.customGradient,
            glyph: "safari",
            cookieDomain: url.host?.droppingWWW,
            isCustom: true)
    }
}

extension String {
    var urlQueryEncoded: String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#")
        return addingPercentEncoding(withAllowedCharacters: allowed) ?? self
    }

    var droppingWWW: String { hasPrefix("www.") ? String(dropFirst(4)) : self }
}

enum HubCatalog {
    static let all: [Hub] = [
        Hub(id: "youtube", name: "YouTube", homeURL: "https://m.youtube.com",
            gradient: ["FF2A2A", "CC0000"], glyph: "youtube", glyphStyle: .logo,
            cookieDomain: "youtube.com", extraDomains: ["google.com"],
            loginCookies: ["LOGIN_INFO", "SAPISID", "__Secure-3PSID"]),
        Hub(id: "tiktok", name: "TikTok", homeURL: "https://www.tiktok.com",
            gradient: ["1C1C1E", "000000"], glyph: "tiktok", glyphStyle: .logo,
            cookieDomain: "tiktok.com", loginCookies: ["sessionid", "sid_tt"]),
        Hub(id: "instagram", name: "Instagram", homeURL: "https://www.instagram.com",
            gradient: ["833AB4", "C13584", "E1306C", "F56040"], glyph: "instagram", glyphStyle: .logo,
            cookieDomain: "instagram.com", loginCookies: ["sessionid", "ds_user_id"]),
        Hub(id: "x", name: "Twitter / X", homeURL: "https://x.com",
            composeTemplate: "https://x.com/intent/post?text={text}",
            gradient: ["1A1A1A", "000000"], glyph: "x", glyphStyle: .logo,
            cookieDomain: "x.com", extraDomains: ["twitter.com"], loginCookies: ["auth_token", "twid"]),
        Hub(id: "facebook", name: "Facebook", homeURL: "https://m.facebook.com",
            gradient: ["2D88FF", "0866FF"], glyph: "facebook", glyphStyle: .logo,
            cookieDomain: "facebook.com", loginCookies: ["c_user"]),
        Hub(id: "discord", name: "Discord", homeURL: "https://discord.com/app",
            gradient: ["5865F2", "4752C4"], glyph: "discord", glyphStyle: .logo,
            cookieDomain: "discord.com", signedInPathPrefix: "/channels", desktopMode: true),
        Hub(id: "reddit", name: "Reddit", homeURL: "https://www.reddit.com",
            composeTemplate: "https://www.reddit.com/submit?type=TEXT&title={title}&text={rest}",
            gradient: ["FF5700", "FF4500"], glyph: "reddit", glyphStyle: .logo,
            cookieDomain: "reddit.com", loginCookies: ["reddit_session"]),
        Hub(id: "threads", name: "Threads", homeURL: "https://www.threads.com",
            composeTemplate: "https://www.threads.com/intent/post?text={text}",
            gradient: ["2A2A2A", "000000"], glyph: "threads", glyphStyle: .logo,
            cookieDomain: "threads.com", extraDomains: ["threads.net"], loginCookies: ["sessionid"]),
        Hub(id: "linkedin", name: "LinkedIn", homeURL: "https://www.linkedin.com",
            composeTemplate: "https://www.linkedin.com/feed/?shareActive=true&text={text}",
            gradient: ["0A66C2", "004182"], glyph: "in", glyphStyle: .square,
            cookieDomain: "linkedin.com", loginCookies: ["li_at"]),
        Hub(id: "bluesky", name: "Bluesky", homeURL: "https://bsky.app",
            composeTemplate: "https://bsky.app/intent/compose?text={text}",
            gradient: ["1185FE", "0560C9"], glyph: "bluesky", glyphStyle: .logo, cookieDomain: "bsky.app"),
        Hub(id: "mastodon", name: "Mastodon", homeURL: "https://mastodon.social",
            composeTemplate: "https://mastodon.social/share?text={text}",
            gradient: ["6364FF", "563ACC"], glyph: "mastodon", glyphStyle: .logo,
            cookieDomain: "mastodon.social"),
        Hub(id: "pinterest", name: "Pinterest", homeURL: "https://www.pinterest.com",
            gradient: ["E60023", "AD081B"], glyph: "pinterest", glyphStyle: .logo,
            cookieDomain: "pinterest.com", loginCookies: ["_auth"], supportsMegaPost: false),
        Hub(id: "twitch", name: "Twitch", homeURL: "https://m.twitch.tv",
            gradient: ["9146FF", "6A2BD9"], glyph: "twitch", glyphStyle: .logo,
            cookieDomain: "twitch.tv", loginCookies: ["auth-token"], supportsMegaPost: false),
        Hub(id: "tumblr", name: "Tumblr", homeURL: "https://www.tumblr.com",
            composeTemplate: "https://www.tumblr.com/new/text",
            gradient: ["35465C", "001935"], glyph: "tumblr", glyphStyle: .logo,
            cookieDomain: "tumblr.com", loginCookies: ["logged_in"]),
        Hub(id: "snapchat", name: "Snapchat", homeURL: "https://web.snapchat.com",
            gradient: ["FFFC00", "F5D000"], glyph: "snapchat", glyphStyle: .logo, darkForeground: true,
            cookieDomain: "snapchat.com", desktopMode: true, supportsMegaPost: false),
    ]

    static let defaultIDs = ["youtube", "tiktok", "instagram", "x", "facebook", "discord", "reddit"]

    static var defaults: [Hub] { defaultIDs.compactMap { id in all.first { $0.id == id } } }
}
