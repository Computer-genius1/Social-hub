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

    /// Two tiles across on iPhone; as many as fit on iPad (3–5 depending on width).
    private var columns: [GridItem] {
        sizeClass == .regular
            ? [GridItem(.adaptive(minimum: 210, maximum: 300), spacing: 22)]
            : [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)]
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(store.hubs) { hub in
                        HubTile(hub: hub, status: store.status(for: hub)) {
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
                    }
                    ActionTile(title: "Add Hub", subtitle: nil, symbol: "plus", style: .dashed) {
                        showAddHub = true
                    }
                    .accessibilityIdentifier("add-hub")
                    ActionTile(title: "Mega Post", subtitle: "POST EVERYWHERE", symbol: "paperplane.fill", style: .solid) {
                        showMegaPost = true
                    }
                    .accessibilityIdentifier("mega-post")
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 40)
            }
        }
        .background(Color.hubBackground.ignoresSafeArea())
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
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(Color.hubTitle)
            HStack {
                Spacer()
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 26))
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
    let onOpen: () -> Void
    @ViewBuilder let menu: () -> MenuContent

    private var foreground: Color { hub.darkForeground ? .black : .white }

    var body: some View {
        Button(action: onOpen) {
            VStack(spacing: 10) {
                HubGlyph(hub: hub, size: 84)
                Text(hub.name)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                statusLabel
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(height: 200)
            .background(
                RoundedRectangle(cornerRadius: 34, style: .continuous)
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
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(foreground.opacity(0.9))
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(foreground.opacity(0.14)))
            }
            .padding(12)
            .accessibilityLabel("\(hub.name) options")
        }
        .accessibilityElement(children: .contain)
    }

    private var statusStyle: (text: String, color: Color) {
        switch status {
        case .connected: return ("CONNECTED", Color.hubConnected)
        case .signedOut: return ("TAP TO SIGN IN", hub.darkForeground ? Color.black.opacity(0.7) : Color.hubWarning)
        case .unknown: return (hub.isCustom ? "WEBSITE" : "TAP TO OPEN", foreground.opacity(0.7))
        }
    }

    private var statusLabel: some View {
        let style = statusStyle
        return HStack(spacing: 6) {
            Circle().fill(style.color).frame(width: 6, height: 6)
            Text(style.text).font(.system(size: 13, weight: .bold)).tracking(1.6).foregroundStyle(style.color)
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
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: style == .dashed ? 52 : 40, weight: .heavy))
                    .foregroundStyle(style == .dashed ? Color(hex: "AED581") : .white)
                Text(title)
                    .font(.system(size: 22, weight: style == .dashed ? .regular : .semibold))
                    .foregroundStyle(style == .dashed ? Color.white.opacity(0.75) : .white)
                if let subtitle {
                    Text(subtitle).font(.system(size: 12, weight: .bold)).tracking(1.6)
                        .foregroundStyle(Color.hubAccent)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 200)
            .background {
                let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
                if style == .dashed {
                    shape.fill(Color(hex: "38373D"))
                        .overlay(shape.strokeBorder(Color.white.opacity(0.35),
                                                    style: StrokeStyle(lineWidth: 2.5, dash: [12, 8])))
                } else {
                    shape.fill(LinearGradient(colors: [Color(hex: "3C3B42"), Color(hex: "26252A")],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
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
            case .logo:
                Image("logo-\(hub.glyph)")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(foreground)
                    .padding(size * 0.06)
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
