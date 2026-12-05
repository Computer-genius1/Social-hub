import SwiftUI

struct AccountsView: View {
    @State private var selectedPlatform: SocialPlatform?

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Bring your networks together.")
                            .font(.title2.weight(.bold))
                        Text("Choose the platforms you want to use with Social Hub.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 12) {
                        Image(systemName: "lock.shield")
                            .font(.title2)
                            .foregroundStyle(.indigo)
                            .frame(width: 46, height: 46)
                            .background(Color.indigo.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Your accounts stay yours")
                                .font(.subheadline.weight(.semibold))
                            Text("Secure sign-in will be enabled with the account service.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(15)
                    .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.quaternary, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Available platforms")
                            .font(.headline)
                        ForEach(SocialPlatform.allCases) { platform in
                            HStack(spacing: 13) {
                                Image(systemName: platform.symbol)
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(platform.tint)
                                    .frame(width: 46, height: 46)
                                    .background(platform.tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 14))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(platform.rawValue)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Label("Not connected", systemImage: "circle.dashed")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Connect") { selectedPlatform = platform }
                                    .font(.subheadline.weight(.semibold))
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .tint(.indigo)
                            }
                            .padding(12)
                            .background(.background, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(.quaternary, lineWidth: 1))
                        }
                    }
                }
                .padding(18)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Accounts")
            .navigationBarTitleDisplayMode(.large)
        }
        .alert(item: $selectedPlatform) { platform in
            Alert(
                title: Text("Connect \(platform.rawValue)"),
                message: Text("Account authorization is not yet configured in this iOS preview. No sign-in will be started and no account will be linked."),
                dismissButton: .default(Text("Got it"))
            )
        }
    }
}
