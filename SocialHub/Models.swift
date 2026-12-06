import SwiftUI

enum SocialPlatform: String, CaseIterable, Identifiable {
    case instagram = "Instagram"
    case x = "Twitter / X"
    case facebook = "Facebook"
    case discord = "Discord"
    case reddit = "Reddit"
    case threads = "Threads"
    case linkedin = "LinkedIn"
    case tiktok = "TikTok"
    case youtube = "YouTube"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .instagram: return "camera.fill"
        case .x: return "xmark"
        case .facebook: return "f.circle.fill"
        case .discord: return "gamecontroller.fill"
        case .reddit: return "bubble.left.and.bubble.right.fill"
        case .threads: return "at"
        case .linkedin: return "link"
        case .tiktok: return "music.note"
        case .youtube: return "play.rectangle.fill"
        }
    }

    var websiteURL: URL {
        let address: String
        switch self {
        case .instagram: address = "https://www.instagram.com/"
        case .x: address = "https://x.com/"
        case .facebook: address = "https://www.facebook.com/"
        case .discord: address = "https://discord.com/app"
        case .reddit: address = "https://www.reddit.com/"
        case .threads: address = "https://www.threads.net/"
        case .linkedin: address = "https://www.linkedin.com/"
        case .tiktok: address = "https://www.tiktok.com/"
        case .youtube: address = "https://www.youtube.com/"
        }
        return URL(string: address)!
    }

    var tint: Color {
        switch self {
        case .instagram: return Color(red: 0.88, green: 0.16, blue: 0.38)
        case .x: return Color(red: 0.08, green: 0.08, blue: 0.09)
        case .facebook: return Color(red: 0.08, green: 0.40, blue: 0.88)
        case .discord: return Color(red: 0.35, green: 0.38, blue: 0.88)
        case .reddit: return Color(red: 1.0, green: 0.25, blue: 0.02)
        case .threads: return Color(red: 0.20, green: 0.20, blue: 0.22)
        case .linkedin: return Color(red: 0.05, green: 0.43, blue: 0.68)
        case .tiktok: return Color(red: 0.08, green: 0.66, blue: 0.62)
        case .youtube: return Color(red: 0.90, green: 0.08, blue: 0.08)
        }
    }
}

struct SocialAccount: Identifiable {
    let id = UUID()
    let platform: SocialPlatform
    let username: String
    var connected: Bool
}

struct PostDraft {
    var text: String = ""
    var destinations: Set<SocialPlatform> = [.instagram, .facebook]
}
