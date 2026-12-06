import SwiftUI
import UIKit

struct ContentView: View {
    @State private var selectedTab = 0
    @AppStorage("socialhub.appearance") private var appearance = "system"

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(
                onCompose: { selectedTab = 2 },
                onAccounts: { selectedTab = 1 },
                onSettings: { selectedTab = 4 }
            )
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
        .tint(Color(red: 0.60, green: 0.36, blue: 0.91))
        .preferredColorScheme(appearance == "system" ? nil : (appearance == "dark" ? .dark : .light))
    }
}

struct DashboardView: View {
    let onCompose: () -> Void
    let onAccounts: () -> Void
    let onSettings: () -> Void
    @State private var selectedPlatform: SocialPlatform?
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationView {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    header
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(SocialPlatform.allCases) { platform in
                            Button {
                                selectedPlatform = platform
                            } label: {
                                platformTile(platform)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .accessibilityHint("Opens the full-screen \(platform.rawValue) website")
                        }

                        Button(action: onAccounts) {
                            VStack(spacing: 13) {
                                Image(systemName: "plus")
                                    .font(.system(size: 38, weight: .medium))
                                    .foregroundColor(Color(red: 0.70, green: 0.88, blue: 0.43))
                                Text("Add Hub")
                                    .font(.headline)
                                    .foregroundColor(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 176)
                            .background(Color(UIColor.secondarySystemGroupedBackground))
                            .overlay(
                                RoundedRectangle(cornerRadius: 25, style: .continuous)
                                    .stroke(Color.secondary.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [7, 6]))
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
                        }
                        .buttonStyle(PlainButtonStyle())

                        Button(action: onCompose) {
                            VStack(spacing: 13) {
                                Image(systemName: "paperplane.fill")
                                    .font(.system(size: 34, weight: .semibold))
                                    .foregroundColor(.white)
                                Text("Mega Post")
                                    .font(.headline)
                                    .foregroundColor(.white)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 176)
                            .background(
                                LinearGradient(
                                    colors: [Color(red: 0.34, green: 0.34, blue: 0.38), Color(red: 0.17, green: 0.17, blue: 0.20)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
                        }
                        .buttonStyle(PlainButtonStyle())
                    }

                    Text("Manage local profile details, save drafts, review activity, and customize Social Hub. Mega Posting is preview-only.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                        .padding(.top, 5)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .background(Color(UIColor.systemBackground))
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(item: $selectedPlatform) { platform in
            PlatformBrowserView(platform: platform)
        }
    }

    private var header: some View {
        HStack {
            Spacer(minLength: 42)
            Text("Social Hub")
                .font(.system(size: 27, weight: .bold, design: .rounded))
                .foregroundColor(Color(red: 0.20, green: 0.58, blue: 0.92))
            Spacer()
            Button(action: onSettings) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundColor(.primary)
                    .frame(width: 42, height: 42)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlainButtonStyle())
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 7)
    }

    private func platformTile(_ platform: SocialPlatform) -> some View {
        VStack(spacing: 12) {
            Image(systemName: platform.symbol)
                .font(.system(size: 47, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
            Text(platform.rawValue)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            HStack(spacing: 5) {
                Circle().fill(Color.white.opacity(0.72)).frame(width: 6, height: 6)
                Text("OPEN WEBSITE")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.7)
            }
            .foregroundColor(.white.opacity(0.82))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 176)
        .padding(.horizontal, 7)
        .background(
            LinearGradient(
                colors: [platform.tint, platform.tint.opacity(0.78)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
    }
}
