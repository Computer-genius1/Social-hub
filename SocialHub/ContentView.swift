import SwiftUI

struct ContentView: View {
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            DashboardView(onCompose: { tab = 2 })
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)
            AccountsView()
                .tabItem { Label("Accounts", systemImage: "person.2.fill") }
                .tag(1)
            ComposerView()
                .tabItem { Label("Create", systemImage: "plus.square.fill") }
                .tag(2)
            ActivityView()
                .tabItem { Label("Activity", systemImage: "bell.fill") }
                .tag(3)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(4)
        }
        .tint(.indigo)
    }
}

struct DashboardView: View {
    var onCompose: () -> Void

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Good morning")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Text("Your social hub")
                                .font(.largeTitle.bold())
                        }
                        Spacer()
                        Image(systemName: "sparkles")
                            .font(.title2)
                            .foregroundStyle(.indigo)
                    }

                    Button(action: onCompose) {
                        HStack(spacing: 12) {
                            Image(systemName: "square.and.pencil").font(.title2)
                            VStack(alignment: .leading) {
                                Text("Create a post").font(.headline)
                                Text("Share once. Reach everywhere.").font(.caption)
                            }
                            Spacer()
                            Image(systemName: "arrow.right.circle.fill").font(.title2)
                        }
                        .padding()
                        .foregroundColor(.white)
                        .background(LinearGradient(colors: [.indigo, .purple], startPoint: .leading, endPoint: .trailing))
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 12) {
                        MetricCard(title: "Connected", value: "0", symbol: "link")
                        MetricCard(title: "Posts this week", value: "0", symbol: "paperplane")
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Quick start").font(.title3.bold())
                        QuickRow(icon: "person.2", title: "Connect your accounts", detail: "Bring your social profiles together")
                        QuickRow(icon: "square.stack", title: "Post to multiple platforms", detail: "Choose destinations in one composer")
                        QuickRow(icon: "chart.bar", title: "Track your content", detail: "Review activity and performance")
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Coming online").font(.headline)
                        Text("This initial build is a native UI preview. Connectors and live analytics will be enabled when the existing Social Hub API/backend is available.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.thinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .padding()
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct MetricCard: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(.indigo)
            Text(value).font(.largeTitle.bold())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

struct QuickRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.indigo)
                .frame(width: 42, height: 42)
                .background(.indigo.opacity(0.09))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}
