import SwiftUI

struct AccountsView: View {
    @AppStorage("socialhub.accountProfiles") private var profilesRaw = "{}"
    @State private var editingPlatform: SocialPlatform?
    @State private var showingResetConfirmation = false

    private var profiles: [String: String] {
        guard let data = profilesRaw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return decoded
    }

    var body: some View {
        NavigationView {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Account profiles", systemImage: "person.2.crop.square.stack")
                            .font(.headline)
                        Text("Save the usernames or profile names you use on each network. These details stay on this iPhone and do not sign in to external accounts.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                Section("Your destinations") {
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
                                Text(profiles[platform.rawValue] ?? "No profile details saved")
                                    .font(.caption)
                                    .foregroundColor(profiles[platform.rawValue] == nil ? .secondary : .green)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button(profiles[platform.rawValue] == nil ? "Add" : "Edit") {
                                editingPlatform = platform
                            }
                            .font(.subheadline.weight(.semibold))
                            .buttonStyle(.bordered)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section {
                    Button(role: .destructive) {
                        showingResetConfirmation = true
                    } label: {
                        Label("Clear all saved profile details", systemImage: "trash")
                    }
                    .disabled(profiles.isEmpty)
                }
            }
            .navigationTitle("Accounts")
            .confirmationDialog("Clear all saved profile details?", isPresented: $showingResetConfirmation, titleVisibility: .visible) {
                Button("Clear details", role: .destructive) { saveProfiles([:]) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This only removes profile names stored locally in Social Hub.")
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(item: $editingPlatform) { platform in
            AccountProfileEditor(
                platform: platform,
                initialValue: profiles[platform.rawValue] ?? "",
                onSave: { value in
                    var updated = profiles
                    let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
                    if cleaned.isEmpty {
                        updated.removeValue(forKey: platform.rawValue)
                    } else {
                        updated[platform.rawValue] = cleaned
                    }
                    saveProfiles(updated)
                    editingPlatform = nil
                },
                onCancel: { editingPlatform = nil }
            )
        }
    }

    private func saveProfiles(_ values: [String: String]) {
        guard let data = try? JSONEncoder().encode(values),
              let string = String(data: data, encoding: .utf8) else { return }
        profilesRaw = string
    }
}

private struct AccountProfileEditor: View {
    let platform: SocialPlatform
    let onSave: (String) -> Void
    let onCancel: () -> Void
    @State private var value: String

    init(platform: SocialPlatform, initialValue: String, onSave: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        self.platform = platform
        self.onSave = onSave
        self.onCancel = onCancel
        _value = State(initialValue: initialValue)
    }

    var body: some View {
        NavigationView {
            Form {
                Section("Profile details") {
                    TextField("Username or profile name", text: $value)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section {
                    Text("This is a private local note to help organize your destinations. It does not authorize Social Hub to access the account.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle(platform.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(value) }
                }
            }
        }
    }
}