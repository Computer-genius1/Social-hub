import SwiftUI

struct AccountsView: View {
    @State private var selectedPlatform: SocialPlatform?

    var body: some View {
        NavigationView {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Your social accounts", systemImage: "person.2.crop.square.stack")
                            .font(.headline)
                        Text("Link your networks to use the multi-post composer. Account authorization is not yet wired to the backend.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                Section("Supported destinations") {
                    ForEach(SocialPlatform.allCases) { platform in
                        HStack(spacing: 12) {
                            Image(systemName: platform.symbol)
                                .font(.title2)
                                .foregroundStyle(platform.tint)
                                .frame(width: 42, height: 42)
                                .background(platform.tint.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(platform.rawValue).font(.headline)
                                Text("Not connected").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Connect") { selectedPlatform = platform }
                                .font(.subheadline.weight(.semibold))
                                .buttonStyle(.bordered)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Accounts")
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .alert(item: $selectedPlatform) { platform in
            Alert(
                title: Text("Connect \(platform.rawValue)?"),
                message: Text("OAuth and account linking are not yet configured in this iOS build. The connection button is a placeholder and won't open a login or link an account."),
                dismissButton: .default(Text("OK"))
            )
        }
    }
}
