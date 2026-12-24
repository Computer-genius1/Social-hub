import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: HubStore
    @EnvironmentObject private var wellbeing: WellbeingManager
    @EnvironmentObject private var accounts: DirectAccounts
    @State private var openHub: Hub?
    @State private var showSettings = false
    @State private var showAddHub = false
    @State private var showMegaPost = false
    @State private var hubToRemove: Hub?
    @AppStorage(HubOpenPreference.key) private var openInNativeApps = false

    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var tilesAppeared = false

    /// Two tiles across on iPhone; on iPad as many as fit (3 or 4 in portrait), like
    /// the Android app on tablets.
    private var columns: [GridItem] {
        sizeClass == .regular
            ? [GridItem(.adaptive(minimum: 200), spacing: 14)]
            : [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
    }

    /// Tiles fade and rise into place one after another, as on Android.
    private func entrance(_ index: Int) -> Animation {
        .easeOut(duration: 0.26).delay(min(Double(index) * 0.03, 0.24))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(Array(store.hubs.enumerated()), id: \.element.id) { index, hub in
                        HubTile(hub: hub, status: store.status(for: hub), compact: sizeClass == .regular) {
                            open(hub)
                        } menu: {
                            tileMenu(for: hub)
                        }
                        // Drag a tile onto another to reorder.
                        .draggable(hub.id) {
                            HubBadge(hub: hub, size: 72)
                        }
                        .dropDestination(for: String.self) { ids, _ in
                            guard let id = ids.first, id != hub.id else { return false }
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { store.move(id: id, to: hub.id) }
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            return true
                        }
                        .opacity(tilesAppeared ? 1 : 0)
                        .offset(y: tilesAppeared ? 0 : 20)
                        .animation(entrance(index), value: tilesAppeared)
                    }
                    ActionTile(title: "Add Hub", subtitle: nil, symbol: "plus", style: .dashed, compact: sizeClass == .regular) {
                        showAddHub = true
                    }
                    .accessibilityIdentifier("add-hub")
                    ActionTile(title: "Mega Post", subtitle: nil, symbol: "paperplane.fill", style: .solid, compact: sizeClass == .regular) {
                        showMegaPost = true
                    }
                    .accessibilityIdentifier("mega-post")
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .background(Color.hubBackground.ignoresSafeArea())
        .onAppear { tilesAppeared = true }
        .fullScreenCover(item: $openHub) { hub in
            presented(HubBrowserView(hub: hub))
        }
        .fullScreenCover(isPresented: $showMegaPost) {
            presented(MegaPostView())
        }
        .sheet(isPresented: $showSettings) {
            presented(SettingsView())
        }
        .sheet(isPresented: $showAddHub) {
            presented(AddHubView())
        }
        .confirmationDialog("Remove \(hubToRemove?.name ?? "hub")?", isPresented: Binding(
            get: { hubToRemove != nil }, set: { if !$0 { hubToRemove = nil } }
        ), titleVisibility: .visible) {
            Button("Remove Hub", role: .destructive) {
                if let hub = hubToRemove { store.remove(hub) }
                hubToRemove = nil
            }
            Button("Cancel", role: .cancel) { hubToRemove = nil }
        } message: {
            Text("You can add it back any time from Add Hub. You'll stay signed in unless you sign out first.")
        }
    }

    private var header: some View {
        ZStack {
            Text("Social Hub")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Color.hubTitle)
            HStack {
                Spacer()
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("settings")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func tileMenu(for hub: Hub) -> some View {
        Button { openHub = hub } label: { Label("Open in Social Hub", systemImage: "square.grid.2x2") }
        if !hub.isCustom {
            Button { openNativeApp(hub) } label: { Label("Open \(hub.name) app", systemImage: "arrow.up.forward.app") }
        }
        if let url = URL(string: hub.homeURL) {
            Button { UIApplication.shared.open(url) } label: { Label("Open in Safari", systemImage: "safari") }
        }
        Divider()
        Button { store.move(hub, by: -1) } label: { Label("Move earlier", systemImage: "arrow.backward") }
            .disabled(store.hubs.first?.id == hub.id)
        Button { store.move(hub, by: 1) } label: { Label("Move later", systemImage: "arrow.forward") }
            .disabled(store.hubs.last?.id == hub.id)
        Divider()
        if store.status(for: hub) == .connected {
            Button(role: .destructive) { store.signOut(hub) } label: {
                Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
            }
        }
        Button(role: .destructive) { hubToRemove = hub } label: { Label("Remove Hub", systemImage: "trash") }
    }

    /// Opens a hub the way the person chose in Settings: inside Social Hub, or in the
    /// platform's own app when it is installed (falling back to Social Hub otherwise).
    private func open(_ hub: Hub) {
        guard openInNativeApps, !hub.isCustom, let url = hub.appLinkURL else {
            openHub = hub
            return
        }
        UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { opened in
            if !opened { openHub = hub }
        }
    }

    /// Opens the platform's app; if it isn't installed, the website opens in Safari.
    private func openNativeApp(_ hub: Hub) {
        guard let url = hub.appLinkURL else { return }
        UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { opened in
            if !opened { UIApplication.shared.open(url) }
        }
    }

    /// Sheets get the shared objects and the wellbeing locks explicitly.
    private func presented<V: View>(_ view: V) -> some View {
        view
            .modifier(WellbeingGuard())
            .environmentObject(store)
            .environmentObject(wellbeing)
            .environmentObject(accounts)
            .preferredColorScheme(.dark)
            .tint(Color.hubAccent)
    }
}

enum HubOpenPreference {
    static let key = "socialhub.openInNativeApps"
}

struct HubTile<MenuContent: View>: View {
    let hub: Hub
    let status: HubStatus
    /// Shorter tiles on iPad, like the Android app on tablets.
    var compact = false
    let onOpen: () -> Void
    @ViewBuilder let menu: () -> MenuContent

    private var foreground: Color { hub.darkForeground ? .black : .white }

    var body: some View {
        Button(action: onOpen) {
            VStack(spacing: 0) {
                HubGlyph(hub: hub, size: compact ? 60 : 72)
                Text(hub.name)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(foreground)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 8)
                    .padding(.horizontal, 4)
                statusLabel
                    .padding(.top, 3)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(height: compact ? 160 : 180)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: hub.gradient.map { Color(hex: $0) },
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
            )
        }
        .buttonStyle(TilePressStyle())
        .accessibilityIdentifier("hub-\(hub.id)")
        .contextMenu { menu() }
        .overlay(alignment: .topTrailing) {
            Menu(content: menu) {
                Image(systemName: "chevron.down.circle")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(foreground.opacity(0.9))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(foreground.opacity(0.13)))
                    .contentShape(Circle())
            }
            .padding(8)
            .accessibilityLabel("\(hub.name) options")
        }
        .accessibilityElement(children: .contain)
    }

    /// "● SIGNED IN" / "○ NOT SIGNED IN", hidden when sign-in can't be told (as on Android).
    @ViewBuilder
    private var statusLabel: some View {
        switch status {
        case .connected:
            Text("● SIGNED IN")
                .font(.system(size: 10, weight: .black)).tracking(0.8)
                .foregroundStyle(hub.darkForeground ? Color(hex: "1B5E20") : Color(hex: "7CFC9A"))
        case .signedOut:
            Text("○ NOT SIGNED IN")
                .font(.system(size: 10, weight: .black)).tracking(0.8)
                .foregroundStyle(foreground.opacity(0.87))
        case .unknown:
            EmptyView()
        }
    }
}

struct TilePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct ActionTile: View {
    enum Style { case dashed, solid }
    let title: String
    let subtitle: String?
    let symbol: String
    let style: Style
    var compact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 40, weight: .heavy))
                    .foregroundStyle(style == .dashed ? Color(hex: "8BC34A") : .white)
                    .frame(height: 48)
                Text(title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(style == .dashed ? Color.white.opacity(0.53) : .white)
                if let subtitle {
                    Text(subtitle).font(.system(size: 11, weight: .bold)).tracking(1.2)
                        .foregroundStyle(Color.hubAccent)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: compact ? 160 : 180)
            .background {
                // Same look as the Android app's Add Hub and Mega Post tiles.
                let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
                if style == .dashed {
                    shape.fill(Color.white.opacity(0.13))
                        .overlay(shape.strokeBorder(Color.white.opacity(0.27),
                                                    style: StrokeStyle(lineWidth: 2, dash: [8, 8])))
                } else {
                    shape.fill(LinearGradient(colors: [Color(hex: "424242"), Color(hex: "212121")],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                        .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                }
            }
        }
        .buttonStyle(TilePressStyle())
    }
}

/// The large logo-style glyph drawn on a tile.
struct HubGlyph: View {
    let hub: Hub
    let size: CGFloat

    var body: some View {
        let foreground: Color = hub.darkForeground ? .black : .white
        let base = Color(hex: hub.gradient.first ?? "000000")
        Group {
            switch hub.glyphStyle {
            case .symbol:
                Image(systemName: hub.glyph)
                    .font(.system(size: size * 0.66, weight: .bold))
                    .foregroundStyle(foreground)
            case .text:
                Text(hub.glyph)
                    .font(.system(size: size * 0.8, weight: .black))
                    .foregroundStyle(foreground)
            case .circle:
                ZStack {
                    Circle().fill(foreground)
                    Text(hub.glyph)
                        .font(.system(size: size * 0.66, weight: .black, design: .rounded))
                        .foregroundStyle(base)
                        .offset(y: size * 0.04)
                }
            case .logo where !StoreBuild.usesBrandLogos:
                Image(systemName: NeutralGlyph.symbol(for: hub.id) ?? "globe")
                    .font(.system(size: size * 0.6, weight: .bold))
                    .foregroundStyle(foreground)
            case .logo:
                if hub.glyph == "tiktok" {
                    // TikTok in its own colours (white with cyan and red edges), as on Android.
                    Image("logo-tiktok-color")
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.06)
                } else {
                    Image("logo-\(hub.glyph)")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(foreground)
                        .padding(size * 0.06)
                }
            case .square:
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.22, style: .continuous).fill(foreground)
                    Text(hub.glyph)
                        .font(.system(size: size * 0.52, weight: .black, design: .rounded))
                        .foregroundStyle(base)
                }
                .padding(size * 0.06)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A small rounded square with a hub's colours and glyph, for lists and headers.
struct HubBadge: View {
    let hub: Hub
    let size: CGFloat

    var body: some View {
        HubGlyph(hub: hub, size: size * 0.62)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .fill(LinearGradient(colors: hub.gradient.map { Color(hex: $0) },
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            )
    }
}
