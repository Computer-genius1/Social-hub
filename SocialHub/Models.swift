import SwiftUI

enum SocialPlatform: String, CaseIterable, Identifiable {
    case instagram = "Instagram"
    case facebook = "Facebook"
    case x = "X"
    case threads = "Threads"
    case linkedin = "LinkedIn"
    case tiktok = "TikTok"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .instagram: "camera"
        case .facebook: "f.circle.fill"
        case .x: "xmark"
        case .threads: "at"
        case .linkedin: "link"
        case .tiktok: "music.note"
        }
    }
    var tint: Color {
        switch self {
        case .instagram: Color(red: 0.78, green: 0.24, blue: 0.48)
        case .facebook: Color(red: 0.20, green: 0.42, blue: 0.82)
        case .x: .primary
        case .threads: .primary
        case .linkedin: Color(red: 0.12, green: 0.48, blue: 0.72)
        case .tiktok: Color(red: 0.18, green: 0.62, blue: 0.62)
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
