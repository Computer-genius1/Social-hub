import SwiftUI

enum AppLaunch {
    /// UI tests skip the splash and the welcome screen.
    static let isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
    private static let welcomeVersionKey = "socialhub.welcomeSeenVersion"

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    /// The welcome screen shows on first launch and after an update, like on Android.
    static var shouldShowWelcome: Bool {
        !isUITesting && UserDefaults.standard.string(forKey: welcomeVersionKey) != currentVersion
    }

    static func markWelcomeSeen() {
        UserDefaults.standard.set(currentVersion, forKey: welcomeVersionKey)
    }
}

/// The Aurora brand splash the Android app shows at launch: the logo fades and grows
/// in, holds briefly, then the splash fades away (about 0.7 seconds in all).
struct AuroraSplash: View {
    let onFinished: () -> Void
    @State private var logoShown = false

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(hex: "0D0628"), Color(hex: "050312"), Color(hex: "020208")],
                           center: UnitPoint(x: 0.5, y: 0.48), startRadius: 0, endRadius: 700)
                .ignoresSafeArea()
            Image("aurora-logo")
                .resizable()
                .scaledToFit()
                .padding(28)
                .frame(maxWidth: 560)
                .scaleEffect(logoShown ? 1 : 0.88)
                .opacity(logoShown ? 1 : 0)
                .accessibilityLabel("Aurora")
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.26)) { logoShown = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onFinished() }
        }
    }
}

/// "Welcome to Social Hub", shown once per version, like the Android app's welcome dialog.
struct WelcomeView: View {
    @Environment(\.dismiss) private var dismiss

    private let features: [(String, String, String)] = [
        ("square.grid.2x2.fill", "All your networks in one place",
         "YouTube, TikTok, Instagram, Twitter / X, Facebook, Discord and Reddit, and you stay signed in."),
        ("paperplane.fill", "Mega Post",
         "Write once and post everywhere, with photos or a video. Some networks post instantly with one-tap posting."),
        ("plus.circle.fill", "Add any hub",
         "More networks, or any website you like."),
        ("lock.fill", "Security & privacy",
         "Passcode Lock with Face ID, and your sign-ins stay on this device."),
        ("hourglass", "Digital Wellbeing",
         "Daily time limits, stretch reminders, Bedtime Lock and parental controls."),
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    Image("socialhub-logo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .padding(.top, 32)
                        .accessibilityHidden(true)
                    Text("Welcome to Social Hub")
                        .font(.system(size: 26, weight: .bold))
                        .multilineTextAlignment(.center)
                    Text("Your social media, together in one app.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(features, id: \.1) { symbol, title, detail in
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: symbol)
                                    .font(.system(size: 20))
                                    .foregroundStyle(Color.hubAccent)
                                    .frame(width: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(title).font(.headline)
                                    Text(detail).font(.subheadline).foregroundStyle(.white.opacity(0.7))
                                }
                            }
                        }
                    }
                    .padding(20)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.hubCard))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .readableWidth(560)
            }
            Button("Get Started") {
                AppLaunch.markWelcomeSeen()
                dismiss()
            }
            .buttonStyle(PrimaryCapsuleButtonStyle())
            .padding(20)
            .readableWidth(560)
        }
        .background(Color.hubBackground.ignoresSafeArea())
        .interactiveDismissDisabled()
    }
}
