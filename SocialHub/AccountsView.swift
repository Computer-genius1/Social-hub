import SwiftUI

struct AccountsView: View {
    @AppStorage("socialhub.demo.connected") private var connectedRaw = ""
    @State private var selectedPlatform: SocialPlatform?
    @State private var showingDemoNotice = false

    private var connected: Set<String> {
        Set(connectedRaw.split(separator: ",").map(String.init))
    }

    var body: some View {
        NavigationView {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Your social accounts", systemImage: "person.2.crop.square.stack")
                            .font(.headline)
                        Text("Demo account management lets you mark destinations as connected so you can test the complete app flow. No social account is actually authorized.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                Section("Supported destinations") {
                    ForEach(SocialPlatform.allCases) { platform in
                        HStack(spacing: 12) {
                            Image(systemName: platform.symbol)
                                .font(.title2)
                                .foregroundColor(platform.tint)
                                .frame(width: 42, height: 42)
                                .background(platform.tint.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(platform.rawValue).font(.headline)
                                Text(connected.contains(platform.rawValue) ? "Demo connected" : "Not connected")
                                    .font(.caption)
                                    .foregroundColor(connected.contains(platform.rawValue) ? .green : .secondary)
                            }
                            Spacer()
                            Button(connected.contains(platform.rawValue) ? "Disconnect" : "Connect") {
                                selectedPlatform = platform
                            }
                            .font(.subheadline.weight(.semibold))
                            .buttonStyle(.bordered)
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section {
                    Button(role: .destructive) {
                        connectedRaw = ""
                    } label: {
                        Label("Reset all demo connections", systemImage: "arrow.counterclockwise")
                    }
                }
            }
            .navigationTitle("Accounts")
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .alert(item: $selectedPlatform) { platform in
            let isConnected = connected.contains(platform.rawValue)
            return Alert(
                title: Text(isConnected ? "Disconnect demo account?" : "Connect demo account?"),
                message: Text(isConnected
                    ? "This removes the demo connection for \(platform.rawValue)."
                    : "\(platform.rawValue) will be marked as connected for preview testing only. No login or real account authorization occurs."),
                primaryButton: .default(Text(isConnected ? "Disconnect" : "Connect")) {
                    var values = connected
                    if isConnected { values.remove(platform.rawValue) }
                    else { values.insert(platform.rawValue) }
                    connectedRaw = SocialPlatform.allCases
                        .filter { values.contains($0.rawValue) }
                        .map(\.rawValue)
                        .joined(separator: ",")
                },
                secondaryButton: .cancel()
            )
        }
    }
}
