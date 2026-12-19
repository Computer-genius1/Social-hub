import UIKit

/// Copies text without sending it to the person's other devices through Universal
/// Clipboard, and clears it after a while so drafts don't linger on the clipboard.
enum Clipboard {
    static func copy(_ text: String, expiresAfter seconds: TimeInterval = 1800) {
        UIPasteboard.general.setItems(
            [[UIPasteboard.typeAutomatic: text]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(seconds)]
        )
    }
}
