import SwiftUI

struct AddHubView: View {
    @EnvironmentObject private var store: HubStore
    @Environment(\.dismiss) private var dismiss
    @State private var customName = ""
    @State private var customURL = ""

    private var normalizedCustomURL: URL? {
        var text = customURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        // Sign-ins travel over the connection, so custom hubs always use https.
        if text.lowercased().hasPrefix("http://") { text.removeFirst("http://".count) }
        if !text.lowercased().hasPrefix("https://") { text = "https://" + text }
        guard let url = URL(string: text), url.scheme?.lowercased() == "https",
              let host = url.host, host.contains("."), !host.hasPrefix("."), !host.hasSuffix(".") else { return nil }
        return url
    }

    @FocusState private var focusedField: Field?
    private enum Field { case name, url }

    var body: some View {
        VStack(spacing: 0) {
            // Same header as Settings and the Android app's "Add Custom Hub" screen.
            HStack(spacing: 28) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 20, weight: .regular))
                }
                .accessibilityLabel("Close")
                Text("Add Hub").font(.system(size: 24, weight: .regular))
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 16)

            ScrollView {
                VStack(spacing: 20) {
                    customHubCard
                    if !store.availableToAdd.isEmpty { networksCard }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
                .readableWidth()
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.hubBackground.ignoresSafeArea())
        .onAppear { if customURL.isEmpty { customURL = "https://" } }
    }

    private var customHubCard: some View {
        HubCard("Add Custom Hub") {
            OutlinedField(label: "Hub Name", focused: focusedField == .name) {
                HStack(spacing: 12) {
                    Image(systemName: "pencil").foregroundStyle(.white.opacity(0.6))
                    TextField("My Book Club", text: $customName)
                        .textInputAutocapitalization(.words)
                        .focused($focusedField, equals: .name)
                }
            }
            OutlinedField(label: "Hub URL (https://...)", focused: focusedField == .url) {
                HStack(spacing: 12) {
                    Image(systemName: "safari").foregroundStyle(.white.opacity(0.6))
                    TextField("https://", text: $customURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .url)
                }
            }
            Button("Add") {
                guard let url = normalizedCustomURL else { return }
                let name = customName.trimmingCharacters(in: .whitespacesAndNewlines)
                store.add(.custom(name: name.isEmpty ? (url.host?.droppingWWW ?? "Website") : name, url: url))
                dismiss()
            }
            .buttonStyle(PrimaryCapsuleButtonStyle(cornerRadius: 12))
            .disabled(normalizedCustomURL == nil)
            Text("Any website works. It opens in Social Hub's browser and can be included in Mega Post.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
        }
    }

    private var networksCard: some View {
        HubCard("Social networks") {
            VStack(spacing: 8) {
                ForEach(store.availableToAdd) { hub in
                    Button {
                        store.add(hub)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            HubBadge(hub: hub, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(hub.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                                Text(hub.supportsMegaPost ? "Works with Mega Post" : "Browse only")
                                    .font(.caption).foregroundStyle(.white.opacity(0.6))
                            }
                            Spacer()
                            Image(systemName: "plus")
                                .font(.system(size: 18, weight: .heavy))
                                .foregroundStyle(Color(hex: "8BC34A"))
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.hubField))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
