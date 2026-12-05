import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 0
    @AppStorage("socialhub.appearance") private var appearance = "system"

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(onCompose: { selectedTab = 2 }, onAccounts: { selectedTab = 1 })
                .tabItem { Label("Home", systemImage: "house.fill") }.tag(0)
            AccountsView()
                .tabItem { Label("Accounts", systemImage: "person.2.fill") }.tag(1)
            ComposerView()
                .tabItem { Label("Create", systemImage: "square.and.pencil") }.tag(2)
            ActivityView()
                .tabItem { Label("Activity", systemImage: "clock.arrow.circlepath") }.tag(3)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "slider.horizontal.3") }.tag(4)
        }
        .tint(.indigo)
        .preferredColorScheme(appearance == "system" ? nil : (appearance == "dark" ? .dark : .light))
    }
}

struct DashboardView: View {
    let onCompose: () -> Void
    let onAccounts: () -> Void
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationView {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    Button(action: onCompose) {
                        HStack(spacing: 14) {
                            Image(systemName: "square.and.pencil").font(.title2.weight(.semibold))
                                .frame(width: 48, height: 48)
                                .background(Color.white.opacity(0.16))
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Create a post").font(.headline)
                                Text("One draft. Your chosen platforms.")
                                    .font(.subheadline).foregroundColor(.white.opacity(0.82))
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.up.right").font(.headline)
                        }
                        .foregroundColor(.white).padding(18).frame(maxWidth: .infinity, alignment: .leading)
                        .background(LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                    .buttonStyle(PlainButtonStyle())
                    .accessibilityHint("Opens the post composer")

                    VStack(alignment: .leading, spacing: 12) {
                        sectionTitle("Your workspace", subtitle: "Everything you need to get started")
                        Button(action: onAccounts) {
                            HStack(spacing: 13) {
                                Image(systemName: "person.2.crop.square.stack").font(.title3).foregroundColor(.indigo)
                                    .frame(width: 44, height: 44).background(Color.indigo.opacity(0.10))
                                    .clipShape(RoundedRectangle(cornerRadius: 13))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Connect your accounts").font(.headline).foregroundColor(.primary)
                                    Text("Manage your social destinations").font(.subheadline).foregroundColor(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundColor(.secondary)
                            }
                            .padding(15).background(Color(UIColor.secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                        }
                        .buttonStyle(PlainButtonStyle())
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        sectionTitle("Made for a better balance", subtitle: "Stay connected with more intention")
                        LazyVGrid(columns: columns, spacing: 12) {
                            featureCard("square.stack.3d.up", title: "One composer", detail: "Prepare content for multiple destinations")
                            featureCard("heart.text.square", title: "Digital wellbeing", detail: "Make room for healthier screen habits")
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        sectionTitle("Your platforms", subtitle: "Destinations available in Social Hub")
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(SocialPlatform.allCases) { platform in
                                HStack(spacing: 9) {
                                    Image(systemName: platform.symbol).foregroundColor(platform.tint)
                                    Text(platform.rawValue).font(.subheadline.weight(.medium)).lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(12).background(Color(UIColor.secondarySystemGroupedBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 13))
                            }
                        }
                    }

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "info.circle.fill").foregroundColor(.secondary)
                        Text("Development preview: account sign-in and live publishing are not connected yet. Your drafts stay on this device.")
                            .font(.footnote).foregroundColor(.secondary)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(UIColor.tertiarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 15))
                }
                .padding(.horizontal, 17).padding(.top, 18).padding(.bottom, 28)
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("SOCIAL HUB").font(.caption.weight(.bold)).tracking(1.6).foregroundColor(.secondary)
                Text("Your social,\\nin one place.")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .tracking(-0.7).foregroundColor(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Image(systemName: "square.stack.3d.up.fill").font(.title2.weight(.semibold))
                .foregroundColor(.white).frame(width: 54, height: 54)
                .background(LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                .accessibilityLabel("Social Hub")
        }
    }

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.weight(.bold))
            Text(subtitle).font(.subheadline).foregroundColor(.secondary)
        }
    }

    private func featureCard(_ symbol: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: symbol).font(.title3).foregroundColor(.indigo)
                .frame(width: 39, height: 39).background(Color.indigo.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            Text(title).font(.headline)
            Text(detail).font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 125, alignment: .leading)
        .padding(13).background(Color(UIColor.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 17))
    }
}
