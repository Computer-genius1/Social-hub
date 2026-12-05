import SwiftUI

struct ContentView: View {
    @State private var tab = 0
    @AppStorage("socialhub.appearance") private var appearance = "system"

    var body: some View {
        TabView(selection: $tab) {
            DashboardView(onCompose: { tab = 2 }, onAccounts: { tab = 1 })
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)
            AccountsView()
                .tabItem { Label("Accounts", systemImage: "person.2.fill") }
                .tag(1)
            ComposerView()
                .tabItem { Label("Create", systemImage: "square.and.pencil") }
                .tag(2)
            ActivityView()
                .tabItem { Label("Activity", systemImage: "clock.arrow.circlepath") }
                .tag(3)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "slider.horizontal.3") }
                .tag(4)
        }
        .tint(Color.accentColor)
        .preferredColorScheme(appearance == "system" ? nil : (appearance == "dark" ? .dark : .light))
    }
}

struct DashboardView: View {
    var onCompose: () -> Void
    var onAccounts: () -> Void

    private let platforms = SocialPlatform.allCases

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    header

                    Button(action: onCompose) {
                        HStack(spacing: 16) {
                            Image(systemName: "square.and.pencil")
                                .font(.title2.weight(.semibold))
                                .frame(width: 48, height: 48)
                                .background(.white.opacity(0.17), in: RoundedRectangle(cornerRadius: 15))
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Create a post")
                                    .font(.headline)
                                Text("Write once. Choose where it goes.")
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.82))
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.up.right")
                                .font(.headline.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(18)
                        .background(
                            LinearGradient(
                                colors: [Color.indigo, Color(red: 0.40, green: 0.25, blue: 0.78)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the multi-platform post composer")

                    VStack(alignment: .leading, spacing: 14) {
                        sectionHeading("Get started", subtitle: "Your workspace, all in one place")
                        Button(action: onAccounts) {
                            HStack(spacing: 14) {
                                Image(systemName: "person.2.crop.square.stack")
                                    .font(.title3)
                                    .foregroundStyle(.indigo)
                                    .frame(width: 44, height: 44)
                                    .background(Color.indigo.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Connect your accounts")
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    Text("Set up the platforms you use")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(16)
                            .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.quaternary, lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 12) {
                            featureTile(
                                symbol: "square.stack.3d.up",
                                title: "One composer",
                                detail: "Prepare content for multiple platforms"
                            )
                            featureTile(
                                symbol: "heart.text.square",
                                title: "Digital wellbeing",
                                detail: "Build healthier scrolling habits"
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeading("Your platforms", subtitle: "Choose from your supported destinations")
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(platforms) { platform in
                                HStack(spacing: 10) {
                                    Image(systemName: platform.symbol)
                                        .font(.headline)
                                        .foregroundStyle(platform.tint)
                                        .frame(width: 34, height: 34)
                                        .background(platform.tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 11))
                                    Text(platform.rawValue)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(11)
                                .background(.background, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(.quaternary, lineWidth: 1))
                            }
                        }
                    }

                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(.secondary)
                        Text("You're viewing the iOS development preview. Account sign-in and live publishing will become available when the Social Hub services are connected.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 28)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text("SOCIAL HUB")
                    .font(.caption.weight(.bold))
                    .tracking(1.5)
                    .foregroundStyle(.secondary)
                Text("Your social,
in one place.")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .tracking(-0.8)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Image(systemName: "square.stack.3d.up.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 54, height: 54)
                .background(LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityLabel("Social Hub")
        }
    }

    private func sectionHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.weight(.bold))
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func featureTile(symbol: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.indigo)
                .frame(width: 40, height: 40)
                .background(Color.indigo.opacity(0.10), in: RoundedRectangle(cornerRadius: 13))
            Text(title).font(.headline)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 126, alignment: .leading)
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.quaternary, lineWidth: 1))
    }
}
