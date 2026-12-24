import Foundation

/// Differences between the App Store build and the build you sideload.
///
/// The App Store build is made with the `APP_STORE` compilation condition (the
/// "App Store" workflow sets it). It avoids what App Review commonly rejects:
/// other companies' logos (tiles get neutral icons, and the app icon is the plain
/// grid), and setup steps that ask people to create their own developer apps
/// (only Bluesky, Mastodon and Discord one-tap posting is offered; the other
/// networks open their sites from Mega Post as usual).
enum StoreBuild {
    #if APP_STORE
    static let isAppStore = true
    #else
    static let isAppStore = false
    #endif

    /// Show the platforms' own logos on tiles.
    static var usesBrandLogos: Bool { !isAppStore }
}

extension DirectService {
    /// The one-tap services this build offers.
    static var available: [DirectService] {
        StoreBuild.isAppStore ? allCases.filter { !$0.needsDeveloperApp } : allCases
    }

    var isAvailable: Bool { DirectService.available.contains(self) }

    /// "Bluesky, Mastodon and Discord" (or the longer list in the sideloaded build).
    static var availableNames: String {
        let names = available.map(\.displayName)
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }
}

/// Neutral stand-ins for the platforms' logos in the App Store build.
enum NeutralGlyph {
    static func symbol(for hubID: String) -> String? {
        switch hubID {
        case "youtube": return "play.rectangle.fill"
        case "tiktok": return "music.note"
        case "instagram": return "camera.fill"
        case "x": return "text.bubble.fill"
        case "facebook": return "person.2.fill"
        case "discord": return "bubble.left.and.bubble.right.fill"
        case "reddit": return "text.alignleft"
        case "threads": return "at"
        case "bluesky": return "cloud.fill"
        case "mastodon": return "quote.bubble.fill"
        case "pinterest": return "pin.fill"
        case "twitch": return "tv.fill"
        case "tumblr": return "doc.richtext.fill"
        case "snapchat": return "camera.viewfinder"
        default: return nil
        }
    }
}
