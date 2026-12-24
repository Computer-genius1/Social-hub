import SwiftUI

extension View {
    /// Keeps forms and lists a comfortable reading width on iPad, centred.
    func readableWidth(_ maxWidth: CGFloat = 720) -> some View {
        frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }

    static let hubBackground = Color(hex: "1A1A20")
    static let hubCard = Color(hex: "25242C")
    static let hubField = Color(hex: "2E2D36")
    static let hubAccent = Color(hex: "B98CF8")
    static let hubTitle = Color(hex: "2196F3")
    static let hubConnected = Color(hex: "4CAF50")
    static let hubWarning = Color(hex: "FFB74D")
}

/// Big purple capsule button used for primary actions (matches "Save Settings").
struct PrimaryCapsuleButtonStyle: ButtonStyle {
    /// nil draws a capsule; a number draws a rounded rectangle (Android's dialog buttons).
    var cornerRadius: CGFloat?
    @Environment(\.isEnabled) private var isEnabled

    init(cornerRadius: CGFloat? = nil) {
        self.cornerRadius = cornerRadius
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.black.opacity(0.85))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius ?? 100, style: .continuous)
                    .fill(Color.hubAccent.opacity(isEnabled ? 1 : 0.35))
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Rounded card container used on the settings and Mega Post screens.
struct HubCard<Content: View>: View {
    let title: String?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let title {
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
            }
            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.hubCard))
    }
}
