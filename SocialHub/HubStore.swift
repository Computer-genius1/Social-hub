import Foundation
import WebKit

enum HubStatus {
    case connected, signedOut, unknown
}

/// The person's hubs, their order, and whether each one is signed in.
@MainActor
final class HubStore: ObservableObject {
    private enum Keys {
        static let hubs = "socialhub.hubs.v1"
        static let flags = "socialhub.signedInFlags.v1"
    }

    @Published var hubs: [Hub] = [] {
        didSet { save() }
    }
    @Published private(set) var connected: Set<String> = []
    private var signedInFlags: Set<String> = []

    init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: Keys.hubs),
           let saved = try? JSONDecoder().decode([Hub].self, from: data) {
            // Refresh built-in hubs with the latest logos, links and settings.
            hubs = saved.map { $0.updatedFromCatalog() }
        } else {
            hubs = HubCatalog.defaults
        }
        signedInFlags = Set(defaults.stringArray(forKey: Keys.flags) ?? [])
        refreshConnections()
    }

    var availableToAdd: [Hub] {
        let added = Set(hubs.map(\.id))
        return HubCatalog.all.filter { !added.contains($0.id) }
    }

    var megaPostHubs: [Hub] { hubs.filter(\.supportsMegaPost) }

    func status(for hub: Hub) -> HubStatus {
        if connected.contains(hub.id) { return .connected }
        return hub.canDetectSignIn ? .signedOut : .unknown
    }

    func add(_ hub: Hub) {
        guard !hubs.contains(where: { $0.id == hub.id }) else { return }
        hubs.append(hub)
        refreshConnections()
    }

    /// Adds a catalog hub if it's missing, and lets the caller adjust it
    /// (for example, pointing Mastodon at the person's own server).
    func ensureHub(_ id: String, configure: ((inout Hub) -> Void)? = nil) {
        if let index = hubs.firstIndex(where: { $0.id == id }) {
            if let configure {
                var hub = hubs[index]
                configure(&hub)
                hubs[index] = hub
            }
        } else if var hub = HubCatalog.all.first(where: { $0.id == id }) {
            configure?(&hub)
            hubs.append(hub)
            refreshConnections()
        }
    }

    func remove(_ hub: Hub) {
        hubs.removeAll { $0.id == hub.id }
        WebViewCache.shared.remove(hub.id)
    }

    func move(_ hub: Hub, by offset: Int) {
        guard let index = hubs.firstIndex(where: { $0.id == hub.id }) else { return }
        let target = index + offset
        guard hubs.indices.contains(target) else { return }
        hubs.swapAt(index, target)
    }

    /// Moves the hub with `id` to where `targetID` is (drag-and-drop reordering).
    func move(id: String, to targetID: String) {
        guard let from = hubs.firstIndex(where: { $0.id == id }),
              let to = hubs.firstIndex(where: { $0.id == targetID }) else { return }
        var reordered = hubs
        let hub = reordered.remove(at: from)
        reordered.insert(hub, at: to)
        hubs = reordered
    }

    func markSignedIn(_ hubID: String) {
        guard !signedInFlags.contains(hubID) else { return }
        signedInFlags.insert(hubID)
        connected.insert(hubID)
        saveFlags()
    }

    func refreshConnections() {
        let hubs = self.hubs
        let flags = signedInFlags
        WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
            let now = Date()
            var result = Set<String>()
            for hub in hubs {
                if flags.contains(hub.id) {
                    result.insert(hub.id)
                    continue
                }
                guard let domain = hub.cookieDomain, !hub.loginCookies.isEmpty else { continue }
                let hasLoginCookie = cookies.contains { cookie in
                    hub.loginCookies.contains(cookie.name)
                        && cookie.domain.hasSuffix(domain)
                        && (cookie.expiresDate ?? .distantFuture) > now
                }
                if hasLoginCookie { result.insert(hub.id) }
            }
            let signedIn = result
            Task { @MainActor in
                // Only publish real changes, so the grid doesn't redraw for nothing.
                if self.connected != signedIn { self.connected = signedIn }
            }
        }
    }

    /// Deletes this hub's cookies and site data, which signs the person out.
    func signOut(_ hub: Hub, completion: (() -> Void)? = nil) {
        // A cached page would still show the signed-in site; start fresh next time.
        WebViewCache.shared.remove(hub.id)
        signedInFlags.remove(hub.id)
        connected.remove(hub.id)
        saveFlags()
        let domains = hub.dataDomains
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        store.fetchDataRecords(ofTypes: types) { records in
            let matching = records.filter { record in
                domains.contains { record.displayName == $0 || record.displayName.hasSuffix("." + $0) }
            }
            store.removeData(ofTypes: types, for: matching) {
                Task { @MainActor in
                    self.refreshConnections()
                    completion?()
                }
            }
        }
    }

    /// Signs out of every hub.
    func clearAllWebsiteData() {
        WebViewCache.shared.removeAll()
        signedInFlags.removeAll()
        connected.removeAll()
        saveFlags()
        WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                                modifiedSince: .distantPast) {
            Task { @MainActor in self.refreshConnections() }
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(hubs) {
            UserDefaults.standard.set(data, forKey: Keys.hubs)
        }
    }

    private func saveFlags() {
        UserDefaults.standard.set(Array(signedInFlags), forKey: Keys.flags)
    }
}
