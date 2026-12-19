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

    var body: some View {
        NavigationStack {
            List {
                if !store.availableToAdd.isEmpty {
                    Section("Social networks") {
                        ForEach(store.availableToAdd) { hub in
                            Button {
                                store.add(hub)
                                dismiss()
                            } label: {
                                HStack(spacing: 14) {
                                    HubBadge(hub: hub, size: 44)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(hub.name).font(.headline).foregroundStyle(.white)
                                        Text(hub.supportsMegaPost ? "Works with Mega Post" : "Browse only")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill").font(.title2)
                                        .foregroundStyle(Color(hex: "AED581"))
                                }
                            }
                        }
                    }
                }
                Section {
                    TextField("Name (e.g. My Forum)", text: $customName)
                    TextField("Website (e.g. example.com)", text: $customURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Add Website") {
                        guard let url = normalizedCustomURL else { return }
                        let name = customName.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.add(.custom(name: name.isEmpty ? (url.host?.droppingWWW ?? "Website") : name, url: url))
                        dismiss()
                    }
                    .disabled(normalizedCustomURL == nil)
                } header: {
                    Text("Any website")
                } footer: {
                    Text("Custom hubs open in the Social Hub browser and can be included in Mega Post.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.hubBackground)
            .navigationTitle("Add Hub")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
