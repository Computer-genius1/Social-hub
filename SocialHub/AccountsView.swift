import SwiftUI

struct AccountsView: View {
    @State private var accounts = SocialPlatform.allCases.map { SocialAccount(platform: $0, username: "Not connected", connected: false) }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Connect your networks to prepare multi-post publishing. Account authorization will be added with the Social Hub integration.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Section("Social networks") {
                    ForEach(accounts.indices, id: \.self) { index in
                        HStack(spacing: 12) {
                            Image(systemName: accounts[index].platform.symbol).font(.title2).foregroundStyle(accounts[index].platform.tint).frame(width: 40, height: 40).background(accounts[index].platform.tint.opacity(0.1)).clipShape(RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading) {
                                Text(accounts[index].platform.rawValue).font(.headline)
                                Text(accounts[index].username).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(accounts[index].connected ? "Connected" : "Connect") {
                                // OAuth flow is not configured in this repository yet.
                            }.font(.subheadline.weight(.semibold)).buttonStyle(.bordered).disabled(true)
                        }.padding(.vertical, 5)
                    }
                }
            }.navigationTitle("Accounts")
        }
    }
}
