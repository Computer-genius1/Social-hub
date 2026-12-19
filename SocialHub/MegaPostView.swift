import SwiftUI

/// Type once, pick hubs, then Social Hub opens each hub's composer in turn with the
/// post filled in (or on the clipboard, for sites that can't be pre-filled).
struct MegaPostView: View {
    private enum Phase: Equatable {
        case compose
        case posting(Int)
        case done
    }

    @EnvironmentObject private var store: HubStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("socialhub.megapost.draft") private var draft = ""
    @State private var selected: Set<String> = []
    @State private var phase: Phase = .compose
    @State private var queue: [Hub] = []
    @State private var posted: [String: Bool] = [:]
    @State private var didLoadSelection = false
    @State private var showCopied = false
    @State private var composerReloads = 0
    @FocusState private var editorFocused: Bool

    private var trimmedDraft: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Group {
            switch phase {
            case .compose: composeScreen
            case .posting(let index): postingScreen(index: index)
            case .done: doneScreen
            }
        }
        .background(Color.hubBackground.ignoresSafeArea())
        .onAppear(perform: loadSelection)
    }

    // MARK: Compose

    private var composeScreen: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 22, weight: .medium))
                }
                .accessibilityLabel("Close")
                Text("Mega Post").font(.system(size: 30, weight: .regular))
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)

            ScrollView {
                VStack(spacing: 20) {
                    HubCard("What do you want to say?") {
                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $draft)
                                .focused($editorFocused)
                                .scrollContentBackground(.hidden)
                                .frame(minHeight: 170)
                                .padding(8)
                            if draft.isEmpty {
                                Text("Type your post once — send it everywhere.")
                                    .foregroundStyle(.white.opacity(0.35))
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 16)
                                    .allowsHitTesting(false)
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.hubField))
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(editorFocused ? Color.hubAccent : .clear, lineWidth: 2))
                        HStack {
                            Text("\(draft.count) characters")
                            Spacer()
                            if draft.count > 280 && selected.contains("x") {
                                Text("X allows 280 unless you have Premium")
                                    .foregroundStyle(Color.hubWarning)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    HubCard("Post to") {
                        if store.megaPostHubs.isEmpty {
                            Text("Add a hub from the home screen to use Mega Post.")
                                .foregroundStyle(.secondary)
                        } else {
                            HStack {
                                Text("\(selected.count) of \(store.megaPostHubs.count) selected")
                                    .font(.subheadline).foregroundStyle(.secondary)
                                Spacer()
                                Button(allSelected ? "Clear all" : "Select all") {
                                    selected = allSelected ? [] : Set(store.megaPostHubs.map(\.id))
                                }
                                .font(.subheadline.weight(.semibold))
                            }
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                                ForEach(store.megaPostHubs) { hub in
                                    destinationChip(hub)
                                }
                            }
                        }
                    }

                    HubCard("How it works") {
                        Label("Social Hub opens each hub's composer one after another.", systemImage: "rectangle.stack")
                        Label("X, Threads, LinkedIn, Bluesky and Reddit open with your post filled in. On the others, tap the post box and Social Hub types it in for you.", systemImage: "text.badge.checkmark")
                        Label("You check it and tap the site's own Post button, so nothing is sent without you.", systemImage: "hand.tap")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))

                    ShareLink(item: trimmedDraft) {
                        Label("Share to other apps instead", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                    }
                    .disabled(trimmedDraft.isEmpty)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)

            Button(action: startPosting) {
                Label(selected.isEmpty ? "Choose where to post" : "Post to \(selected.count) hub\(selected.count == 1 ? "" : "s")",
                      systemImage: "paperplane.fill")
            }
            .buttonStyle(PrimaryCapsuleButtonStyle())
            .disabled(trimmedDraft.isEmpty || selected.isEmpty)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private var allSelected: Bool {
        !store.megaPostHubs.isEmpty && selected.count == store.megaPostHubs.count
    }

    private func destinationChip(_ hub: Hub) -> some View {
        let isOn = selected.contains(hub.id)
        return Button {
            if isOn { selected.remove(hub.id) } else { selected.insert(hub.id) }
        } label: {
            HStack(spacing: 10) {
                HubBadge(hub: hub, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(hub.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(store.status(for: hub) == .connected ? "Connected" : "Sign in when it opens")
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? Color.hubAccent : .secondary)
            }
            .foregroundStyle(.white)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14).fill(isOn ? Color.hubAccent.opacity(0.18) : Color.hubField))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(isOn ? Color.hubAccent : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func loadSelection() {
        guard !didLoadSelection else { return }
        didLoadSelection = true
        let hubs = store.megaPostHubs
        let connected = hubs.filter { store.status(for: $0) == .connected }
        selected = Set((connected.isEmpty ? hubs : connected).map(\.id))
        if draft.isEmpty { editorFocused = true }
    }

    private func startPosting() {
        editorFocused = false
        queue = store.megaPostHubs.filter { selected.contains($0.id) }
        posted = [:]
        guard !queue.isEmpty else { return }
        UIPasteboard.general.string = trimmedDraft
        phase = .posting(0)
    }

    // MARK: Posting

    private func postingScreen(index: Int) -> some View {
        let hub = queue[index]
        return VStack(spacing: 0) {
            HStack {
                Button("Stop") { phase = .done }
                Spacer()
                VStack(spacing: 2) {
                    Text("\(index + 1) of \(queue.count)").font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        HubBadge(hub: hub, size: 24)
                        Text(hub.name).font(.headline)
                    }
                }
                Spacer()
                Button("Skip") { advance(from: index, didPost: false) }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)

            ProgressView(value: Double(index), total: Double(queue.count))
                .tint(Color.hubAccent)
                .padding(.horizontal, 18)

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: hub.prefillsText ? "text.badge.checkmark" : "doc.on.clipboard")
                    .foregroundStyle(Color.hubAccent)
                Text(hub.prefillsText
                     ? "Your post is filled in. Check it, then tap the site's Post button."
                     : "Open the site's composer and tap the post box: Social Hub types your post in (or use the Insert button below). Then tap Post.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.9))
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 8) {
                    Button(showCopied ? "Copied" : "Copy") {
                        UIPasteboard.general.string = trimmedDraft
                        showCopied = true
                    }
                    Button("Reload") { composerReloads += 1 }
                        .accessibilityHint("Reopens the composer, for example after you sign in")
                }
                .font(.footnote.weight(.semibold))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.hubCard))
            .padding(12)

            HubWebPane(hub: hub, url: hub.composeURL(for: trimmedDraft),
                       autoFillText: hub.prefillsText ? nil : trimmedDraft)
                .id("\(hub.id)-\(composerReloads)")

            Button {
                advance(from: index, didPost: true)
            } label: {
                Label(index + 1 < queue.count ? "Posted — next: \(queue[index + 1].name)" : "Posted — finish",
                      systemImage: "checkmark")
            }
            .buttonStyle(PrimaryCapsuleButtonStyle())
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
    }

    private func advance(from index: Int, didPost: Bool) {
        posted[queue[index].id] = didPost
        showCopied = false
        composerReloads = 0
        UIPasteboard.general.string = trimmedDraft
        phase = index + 1 < queue.count ? .posting(index + 1) : .done
        store.refreshConnections()
    }

    // MARK: Done

    private var doneScreen: some View {
        let postedCount = posted.values.filter { $0 }.count
        return VStack(spacing: 22) {
            Spacer()
            Image(systemName: postedCount > 0 ? "checkmark.seal.fill" : "paperplane")
                .font(.system(size: 64))
                .foregroundStyle(Color.hubAccent)
            Text(postedCount > 0 ? "Posted to \(postedCount) hub\(postedCount == 1 ? "" : "s")" : "Nothing posted")
                .font(.title.bold())
                .foregroundStyle(.white)
            VStack(spacing: 10) {
                ForEach(queue) { hub in
                    HStack(spacing: 12) {
                        HubBadge(hub: hub, size: 32)
                        Text(hub.name).foregroundStyle(.white)
                        Spacer()
                        switch posted[hub.id] {
                        case .some(true):
                            Label("Posted", systemImage: "checkmark.circle.fill").foregroundStyle(Color.hubConnected)
                        case .some(false):
                            Label("Skipped", systemImage: "forward.circle").foregroundStyle(.secondary)
                        case .none:
                            Label("Not started", systemImage: "circle.dashed").foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline)
                }
            }
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 22).fill(Color.hubCard))
            .padding(.horizontal, 20)
            Spacer()
            VStack(spacing: 12) {
                Button("Done") {
                    if postedCount > 0 { draft = "" }
                    dismiss()
                }
                .buttonStyle(PrimaryCapsuleButtonStyle())
                Button("Back to my post") { phase = .compose }
                    .foregroundStyle(Color.hubAccent)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
    }
}
