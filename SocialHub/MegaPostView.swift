import SwiftUI
import PhotosUI

/// Mega Post: write once (text, photos or a video), tap Post, and it goes out to every
/// selected hub. Hubs set up for one-tap posting are posted to directly in the
/// background; every other hub opens one after another with the text and media
/// already loaded, so all that's left is the site's own Post button.
struct MegaPostView: View {
    enum HubPostState: Equatable {
        case sending
        case posted(URL?)
        case failed(String)
        case needsFinish
        case finished
        case skipped
    }

    private enum Screen: Equatable {
        case compose
        case progress
        case guided(Int)
    }

    @EnvironmentObject private var store: HubStore
    @EnvironmentObject private var accounts: DirectAccounts
    @Environment(\.dismiss) private var dismiss
    @AppStorage("socialhub.megapost.draft") private var draft = ""

    @State private var media: [MediaItem] = []
    @State private var photoPicks: [PhotosPickerItem] = []
    @State private var videoPicks: [PhotosPickerItem] = []
    @State private var loadingMedia = false
    @State private var mediaError: String?

    @State private var selected: Set<String> = []
    @State private var didLoadSelection = false
    @State private var screen: Screen = .compose
    @State private var showAccounts = false
    @FocusState private var editorFocused: Bool

    // The post being sent (a snapshot, so editing the draft doesn't change it mid-way).
    @State private var postText = ""
    @State private var postMedia: [MediaItem] = []
    @State private var postHubs: [Hub] = []
    @State private var states: [String: HubPostState] = [:]
    @State private var guidedQueue: [Hub] = []
    @State private var composerReloads = 0
    @State private var showCopied = false

    private var trimmedDraft: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Added on its own line after the person's text on every post that has text.
    static let watermark = "This post was made with Social Hub"

    /// What actually gets posted: the person's text, then the watermark.
    private var outgoingText: String {
        trimmedDraft.isEmpty ? "" : trimmedDraft + "\n\n" + Self.watermark
    }
    private var hasVideo: Bool { media.contains { $0.kind == .video } }
    private var canPost: Bool {
        (!trimmedDraft.isEmpty || !media.isEmpty) && !selected.isEmpty && !loadingMedia
    }

    var body: some View {
        Group {
            switch screen {
            case .compose: composeScreen
            case .progress: progressScreen
            case .guided(let index): guidedScreen(index: index)
            }
        }
        .background(Color.hubBackground.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.2), value: screen)
        .onAppear(perform: prepare)
        .sheet(isPresented: $showAccounts) {
            OneTapAccountsView()
                .environmentObject(accounts)
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Color.hubAccent)
        }
        .alert("Couldn't add that", isPresented: Binding(get: { mediaError != nil }, set: { if !$0 { mediaError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(mediaError ?? "")
        }
    }

    // MARK: - Compose

    private var composeScreen: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Button { close() } label: {
                    Image(systemName: "xmark").font(.system(size: 20, weight: .regular))
                }
                .accessibilityLabel("Close")
                Text("Mega Post").font(.system(size: 24, weight: .regular))
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)

            ScrollView {
                VStack(spacing: 20) {
                    messageCard
                    mediaCard
                    destinationsCard
                    ShareLink(item: outgoingText) {
                        Label("Share text to other apps instead", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                    }
                    .disabled(trimmedDraft.isEmpty)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
                .readableWidth()
            }
            .scrollDismissesKeyboard(.interactively)

            Button(action: startPosting) {
                if loadingMedia {
                    Label("Preparing media…", systemImage: "hourglass")
                } else {
                    Label(selected.isEmpty ? "Choose where to post" : "Post to \(selected.count) hub\(selected.count == 1 ? "" : "s")",
                          systemImage: "paperplane.fill")
                }
            }
            .buttonStyle(PrimaryCapsuleButtonStyle())
            .disabled(!canPost)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private var messageCard: some View {
        HubCard("What do you want to say?") {
            // Material-style text box, as on Android: the hint floats up as a small
            // purple label once there's text, with an underline below.
            let hint = media.isEmpty ? "Type your post once — send it everywhere" : "Add a caption (optional)"
            VStack(alignment: .leading, spacing: 2) {
                if !draft.isEmpty {
                    Text(hint)
                        .font(.caption)
                        .foregroundStyle(editorFocused ? Color.hubAccent : .white.opacity(0.6))
                        .padding(.horizontal, 4)
                        .transition(.opacity)
                }
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $draft)
                        .focused($editorFocused)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 120)
                    if draft.isEmpty {
                        Text(hint)
                            .foregroundStyle(.white.opacity(0.4))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                }
                Rectangle()
                    .fill(editorFocused ? Color.hubAccent : Color.white.opacity(0.4))
                    .frame(height: editorFocused ? 2 : 1)
            }
            .animation(.easeOut(duration: 0.15), value: draft.isEmpty)
            if !trimmedDraft.isEmpty {
                Text("Ends with “\(Self.watermark)”")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Text(trimmedDraft.isEmpty ? "0 characters" : "\(outgoingText.count) characters with signature")
                Spacer()
                if let warning = lengthWarning {
                    Text(warning).foregroundStyle(Color.hubWarning)
                }
                // The keyboard covers the hub list, and a text box has no key to close it.
                if editorFocused {
                    Button("Done") { editorFocused = false }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.hubAccent)
                        .accessibilityIdentifier("editor-done")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var lengthWarning: String? {
        let count = outgoingText.count
        if count > 300 && selected.contains("bluesky") && accounts.isConnected(.bluesky) { return "Bluesky allows 300" }
        if count > 280 && selected.contains("x") { return "X allows 280 without Premium" }
        if count > 2000 && selected.contains("discord") { return "Discord allows 2000" }
        return nil
    }

    private var mediaCard: some View {
        HubCard("Photos & video") {
            HStack(spacing: 12) {
                PhotosPicker(selection: $photoPicks, maxSelectionCount: max(1, 4 - (hasVideo ? 0 : media.count)),
                             matching: .images, photoLibrary: .shared()) {
                    mediaButtonLabel("Photos", systemImage: "photo")
                }
                .disabled(!hasVideo && media.count >= 4)
                PhotosPicker(selection: $videoPicks, maxSelectionCount: 1, matching: .videos,
                             preferredItemEncoding: .current, photoLibrary: .shared()) {
                    mediaButtonLabel("Video", systemImage: "play.fill")
                }
            }
            .disabled(loadingMedia)
            .onChange(of: photoPicks) { picks in loadPicks(picks, kind: .image) }
            .onChange(of: videoPicks) { picks in loadPicks(picks, kind: .video) }

            if loadingMedia {
                HStack(spacing: 10) {
                    ProgressView().tint(Color.hubAccent)
                    Text("Preparing media…").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if !media.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(media) { item in thumbnail(item) }
                    }
                }
            }
            Text(media.isEmpty
                 ? "Up to 4 photos or 1 video. You can post media with no text."
                 : hasVideo ? "1 video · \(media[0].sizeText)" : "\(media.count) of 4 photos")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// Outlined capsule with a purple icon and label, like the Android app's buttons.
    private func mediaButtonLabel(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.hubAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
            .contentShape(Capsule())
    }

    private func thumbnail(_ item: MediaItem) -> some View {
        ZStack {
            if let image = item.thumbnail {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color.hubField
                Image(systemName: item.kind == .video ? "video" : "photo").foregroundStyle(.secondary)
            }
        }
        .frame(width: 96, height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            if item.kind == .video {
                Label(Self.durationText(item.duration), systemImage: "play.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(.black.opacity(0.6)))
                    .padding(6)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button {
                withAnimation {
                    item.deleteFile()
                    media.removeAll { $0.id == item.id }
                }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.65))
            }
            .padding(4)
            .accessibilityLabel("Remove")
        }
    }

    private static func durationText(_ seconds: Double?) -> String {
        guard let seconds, seconds.isFinite else { return "Video" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private var destinationsCard: some View {
        HubCard("Post to") {
            if store.megaPostHubs.isEmpty {
                Text("Add a hub from the home screen to use Mega Post.").foregroundStyle(.secondary)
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
                VStack(spacing: 8) {
                    ForEach(store.megaPostHubs) { hub in destinationChip(hub) }
                }
            }
            Button { showAccounts = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "bolt.fill").foregroundStyle(Color.hubAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("One-tap posting").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        Text("\(DirectService.availableNames) can post instantly.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.hubField))
            }
            .buttonStyle(.plain)
        }
    }

    private var allSelected: Bool {
        !store.megaPostHubs.isEmpty && selected.count == store.megaPostHubs.count
    }

    private func chipDetail(for hub: Hub) -> (text: String, color: Color) {
        switch hub.mediaRequirement {
        case .video where !hasVideo:
            return ("Needs a video", Color.hubWarning)
        case .photoOrVideo where media.isEmpty:
            return ("Needs a photo or video", Color.hubWarning)
        default:
            break
        }
        if accounts.service(for: hub, media: media) != nil { return ("⚡ Posts instantly", Color.hubConnected) }
        if accounts.service(for: hub) != nil { return ("⚡ Instant with a video", Color.secondary) }
        if store.status(for: hub) == .connected { return ("Opens ready to post", Color.secondary) }
        return ("Opens site · sign in once", Color.secondary)
    }

    private func destinationChip(_ hub: Hub) -> some View {
        let isOn = selected.contains(hub.id)
        let detail = chipDetail(for: hub)
        return Button {
            if isOn { selected.remove(hub.id) } else { selected.insert(hub.id) }
        } label: {
            // One full-width row per hub with a checkbox, outlined in purple when
            // selected, as in the Android app.
            HStack(spacing: 12) {
                HubBadge(hub: hub, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hub.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    Text(detail.text).font(.caption).foregroundStyle(detail.color).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 22))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(isOn ? Color.black : Color.white.opacity(0.7), Color.hubAccent)
                    .padding(.trailing, 4)
            }
            .foregroundStyle(.white)
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 14).fill(isOn ? Color.hubAccent.opacity(0.14) : Color.hubField))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(isOn ? Color.hubAccent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: - Media loading

    private func loadPicks(_ picks: [PhotosPickerItem], kind: MediaItem.Kind) {
        guard !picks.isEmpty else { return }
        loadingMedia = true
        Task {
            // One at a time on purpose: large photos are big in memory while they load.
            var loaded: [MediaItem] = []
            var failed = false
            for pick in picks {
                do { loaded.append(try await MediaLoader.load(pick)) } catch { failed = true }
            }
            withAnimation {
                if loaded.isEmpty {
                    // Nothing could be read: keep what was already attached.
                } else if kind == .video || hasVideo {
                    // A video replaces everything; photos replace a video.
                    media.forEach { $0.deleteFile() }
                    media = loaded
                } else {
                    let combined = media + loaded
                    media = Array(combined.prefix(4))
                    combined.dropFirst(4).forEach { $0.deleteFile() }
                }
            }
            if failed { mediaError = MediaError.unreadable.errorDescription }
            loadingMedia = false
            photoPicks = []
            videoPicks = []
        }
    }

    // MARK: - Posting

    private func prepare() {
        guard !didLoadSelection else { return }
        didLoadSelection = true
        // File clean-up off the main thread, so opening Mega Post never stutters.
        let cutoff = Date()
        Task.detached(priority: .utility) { MediaLoader.clearLeftovers(olderThan: cutoff) }
        let hubs = store.megaPostHubs
        let ready = hubs.filter { accounts.service(for: $0) != nil || store.status(for: $0) == .connected }
        selected = Set((ready.isEmpty ? hubs : ready).map(\.id))
        if draft.isEmpty { editorFocused = true }
    }

    private func startPosting() {
        guard canPost else { return }
        editorFocused = false
        postText = outgoingText
        postMedia = media
        postHubs = store.megaPostHubs.filter { selected.contains($0.id) }
        states = [:]
        if !postText.isEmpty { Clipboard.copy(postText) }

        var guided: [Hub] = []
        for hub in postHubs {
            if let service = accounts.service(for: hub, media: postMedia) {
                send(hub, via: service)
            } else {
                states[hub.id] = .needsFinish
                guided.append(hub)
            }
        }
        guidedQueue = guided
        composerReloads = 0
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        // Go straight into the first site; instant posts keep sending in the background.
        screen = guided.isEmpty ? .progress : .guided(0)
    }

    private func send(_ hub: Hub, via service: DirectService) {
        states[hub.id] = .sending
        let text = postText
        let media = postMedia
        Task {
            do {
                let url = try await accounts.post(to: service, text: text, media: media)
                states[hub.id] = .posted(url)
            } catch {
                states[hub.id] = .failed(error.localizedDescription)
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
        }
    }

    private var isSending: Bool { states.values.contains(.sending) }

    private var postedCount: Int {
        states.values.filter {
            switch $0 {
            case .posted, .finished: return true
            default: return false
            }
        }.count
    }

    private func close() {
        media.forEach { $0.deleteFile() }
        dismiss()
    }

    private func finishAndClose() {
        if postedCount > 0 {
            draft = ""
            postMedia.forEach { $0.deleteFile() }
            media = []
        }
        close()
    }

    // MARK: - Progress / results

    private var progressScreen: some View {
        VStack(spacing: 0) {
            HStack {
                Text(isSending ? "Posting…" : "Mega Post sent").font(.system(size: 28, weight: .semibold))
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 16)

            ScrollView {
                VStack(spacing: 12) {
                    ForEach(postHubs) { hub in resultRow(hub) }
                }
                .padding(.horizontal, 20)
                .readableWidth()
            }

            VStack(spacing: 12) {
                let remaining = postHubs.filter { states[$0.id] == .needsFinish }
                if !remaining.isEmpty {
                    Button {
                        guidedQueue = remaining
                        composerReloads = 0
                        screen = .guided(0)
                    } label: {
                        Text("Finish on \(remaining.count) site\(remaining.count == 1 ? "" : "s")")
                    }
                    .buttonStyle(PrimaryCapsuleButtonStyle())
                }
                if remaining.isEmpty {
                    Button("Done") { finishAndClose() }
                        .buttonStyle(PrimaryCapsuleButtonStyle())
                        .disabled(isSending)
                } else {
                    Button("Done for now") { finishAndClose() }
                        .font(.headline)
                        .foregroundStyle(Color.hubAccent)
                        .disabled(isSending)
                }
                Button("Edit post") { screen = .compose }
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                    .disabled(isSending)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private func resultRow(_ hub: Hub) -> some View {
        HStack(spacing: 12) {
            HubBadge(hub: hub, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(hub.name).font(.headline).foregroundStyle(.white)
                resultDetail(hub)
            }
            Spacer(minLength: 8)
            resultAction(hub)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.hubCard))
    }

    @ViewBuilder
    private func resultDetail(_ hub: Hub) -> some View {
        switch states[hub.id] {
        case .sending:
            Text(postMedia.isEmpty ? "Posting…" : "Uploading…").font(.caption).foregroundStyle(.secondary)
        case .posted:
            Label("Posted", systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(Color.hubConnected)
        case .finished:
            Label("Posted on the site", systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(Color.hubConnected)
        case .failed(let message):
            Text(message).font(.caption).foregroundStyle(Color.hubWarning).fixedSize(horizontal: false, vertical: true)
        case .needsFinish:
            Text("Tap Post on the site to finish").font(.caption).foregroundStyle(.secondary)
        case .skipped:
            Text("Skipped").font(.caption).foregroundStyle(.secondary)
        case .none:
            EmptyView()
        }
    }

    @ViewBuilder
    private func resultAction(_ hub: Hub) -> some View {
        switch states[hub.id] {
        case .sending:
            ProgressView().tint(Color.hubAccent)
        case .posted(let url):
            if let url {
                Button("View") { UIApplication.shared.open(url) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.hubAccent)
            }
        case .failed:
            Menu {
                if let service = accounts.service(for: hub) {
                    Button { send(hub, via: service) } label: { Label("Try again", systemImage: "arrow.clockwise") }
                }
                Button { openGuided([hub]) } label: { Label("Post on the site instead", systemImage: "safari") }
            } label: {
                Text("Retry").font(.subheadline.weight(.semibold)).foregroundStyle(Color.hubAccent)
            }
        case .needsFinish, .skipped:
            Button("Open") { openGuided([hub]) }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.hubAccent)
        case .finished, .none:
            EmptyView()
        }
    }

    private func openGuided(_ hubs: [Hub]) {
        guidedQueue = hubs
        hubs.forEach { states[$0.id] = .needsFinish }
        composerReloads = 0
        screen = .guided(0)
    }

    // MARK: - Guided (sites without one-tap posting)

    private func guidedScreen(index: Int) -> some View {
        let hub = guidedQueue[index]
        let hasMedia = !postMedia.isEmpty
        let prefilled = hub.megaPostPrefillsText(hasMedia: hasMedia)
        return VStack(spacing: 0) {
            HStack {
                Button("Stop") { screen = .progress }
                Spacer()
                VStack(spacing: 2) {
                    Text("\(index + 1) of \(guidedQueue.count)").font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        HubBadge(hub: hub, size: 24)
                        Text(hub.name).font(.headline)
                    }
                }
                Spacer()
                Button("Skip") { advance(from: index, posted: false) }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)

            ProgressView(value: Double(index), total: Double(max(1, guidedQueue.count)))
                .tint(Color.hubAccent)
                .padding(.horizontal, 18)

            if let directSummary { directSummaryBar(directSummary) }

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: prefilled || postText.isEmpty ? "checkmark.seal" : "text.badge.checkmark")
                    .foregroundStyle(Color.hubAccent)
                Text(guidedInstructions(for: hub, prefilled: prefilled, hasMedia: hasMedia))
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 8) {
                    if !postText.isEmpty {
                        Button(showCopied ? "Copied" : "Copy") {
                            Clipboard.copy(postText)
                            showCopied = true
                        }
                    }
                    Button("Reload") { composerReloads += 1 }
                        .accessibilityHint("Reopens the page, for example after you sign in")
                }
                .font(.footnote.weight(.semibold))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.hubCard))
            .padding(12)

            HubWebPane(hub: hub,
                       url: hub.megaPostURL(text: postText, hasMedia: hasMedia),
                       autoFillText: prefilled || postText.isEmpty ? nil : postText,
                       media: postMedia,
                       desktopMode: hub.megaPostDesktopMode(hasMedia: hasMedia))
                .id("\(hub.id)-\(composerReloads)")

            Button {
                advance(from: index, posted: true)
            } label: {
                Label(index + 1 < guidedQueue.count ? "Posted — next: \(guidedQueue[index + 1].name)" : "Posted — finish",
                      systemImage: "checkmark")
            }
            .buttonStyle(PrimaryCapsuleButtonStyle())
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
    }

    private func guidedInstructions(for hub: Hub, prefilled: Bool, hasMedia: Bool) -> String {
        var steps: [String] = []
        if store.status(for: hub) != .connected && hub.canDetectSignIn {
            steps.append("Sign in if asked (only the first time), then tap Reload.")
        }
        if hasMedia {
            steps.append(hub.megaPostURL(text: "", hasMedia: true) == hub.composeURL(for: "")
                         ? "Your media attaches when you open the site's photo or upload button."
                         : "Your media attaches to the uploader automatically.")
        }
        if !postText.isEmpty {
            steps.append(prefilled ? "Your text is filled in." : "Tap the text or caption box and your text is typed in.")
        }
        steps.append("Then tap the site's Post button.")
        return steps.joined(separator: " ")
    }

    private var directSummary: String? {
        let direct = postHubs.filter { accounts.service(for: $0, media: postMedia) != nil }
        guard !direct.isEmpty else { return nil }
        let sending = direct.filter { states[$0.id] == .sending }.count
        let failed = direct.filter { if case .some(.failed) = states[$0.id] { return true } else { return false } }.count
        let done = direct.count - sending - failed
        var parts: [String] = []
        if done > 0 { parts.append("\(done) posted") }
        if sending > 0 { parts.append("\(sending) sending") }
        if failed > 0 { parts.append("\(failed) failed") }
        return "Instant: " + parts.joined(separator: " · ")
    }

    private func directSummaryBar(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill").foregroundStyle(Color.hubAccent)
            Text(text)
            Spacer()
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white.opacity(0.85))
        .padding(.horizontal, 18)
        .padding(.top, 8)
    }

    private func advance(from index: Int, posted: Bool) {
        states[guidedQueue[index].id] = posted ? .finished : .skipped
        showCopied = false
        composerReloads = 0
        if !postText.isEmpty { Clipboard.copy(postText) }
        if posted { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        screen = index + 1 < guidedQueue.count ? .guided(index + 1) : .progress
        store.refreshConnections()
    }
}

