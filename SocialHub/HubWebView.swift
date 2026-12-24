import SwiftUI
import WebKit

private let mobileUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
private let desktopUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

/// Messages from page scripts. Held weakly so the web view's script handler
/// doesn't keep the model (and the web view) alive forever.
private final class ScriptMessageProxy: NSObject, WKScriptMessageHandler {
    weak var target: WebViewModel?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let body = message.body as? String
        let target = self.target
        Task { @MainActor in target?.handleScriptMessage(body) }
    }
}

enum MediaAttachState: Equatable {
    case idle
    case transferring(Double)
    /// Ready in the page; attaches as soon as the site shows its upload box.
    case waitingForUploadBox
    case attached
    case tooLarge
    case failed
}

/// Owns one WKWebView. Every hub shares the default (persistent) website data store,
/// so signing in once keeps the person signed in, like the Android app.
@MainActor
final class WebViewModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let webView: WKWebView
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var isLoading = false
    @Published var progress: Double = 0
    @Published var currentURL: URL?
    @Published private(set) var mediaState: MediaAttachState = .idle
    var onURLChange: ((URL) -> Void)?

    private let media: [MediaItem]
    /// Mega Post text and media are only handed to pages on these hosts.
    private let trustedHosts: [String]
    private var observations: [NSKeyValueObservation] = []
    private var transferTask: Task<Void, Never>?
    private var transferGeneration = 0

    /// Largest total size sent into a web page (bigger files are attached with the site's own button).
    static let maxWebMediaBytes = 200 * 1024 * 1024

    init(desktopMode: Bool, autoFillText: String? = nil, media: [MediaItem] = [], trustedHosts: [String] = []) {
        self.media = media
        self.trustedHosts = trustedHosts
        let configuration = WKWebViewConfiguration()
        let proxy = ScriptMessageProxy()
        configuration.userContentController.add(proxy, name: "socialhub")
        if let autoFillText, let script = Self.autoFillScript(for: autoFillText, hosts: trustedHosts) {
            configuration.userContentController.addUserScript(
                WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        // iPad gets full websites, like Safari on iPad; iPhone gets mobile sites unless a hub needs desktop.
        let desktop = desktopMode || UIDevice.current.userInterfaceIdiom == .pad
        configuration.defaultWebpagePreferences.preferredContentMode = desktop ? .desktop : .mobile
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        proxy.target = self
        webView.customUserAgent = desktop ? desktopUserAgent : mobileUserAgent
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = UIColor(Color.hubBackground)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        observations = [
            webView.observe(\.canGoBack, options: [.initial, .new]) { [weak self] view, _ in
                Task { @MainActor in
                    guard let self, self.canGoBack != view.canGoBack else { return }
                    self.canGoBack = view.canGoBack
                }
            },
            webView.observe(\.canGoForward, options: [.initial, .new]) { [weak self] view, _ in
                Task { @MainActor in
                    guard let self, self.canGoForward != view.canGoForward else { return }
                    self.canGoForward = view.canGoForward
                }
            },
            webView.observe(\.isLoading, options: [.initial, .new]) { [weak self] view, _ in
                Task { @MainActor in
                    guard let self, self.isLoading != view.isLoading else { return }
                    self.isLoading = view.isLoading
                }
            },
            webView.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] view, _ in
                Task { @MainActor in
                    // Progress fires many times a second; redraw the bar in 5% steps only.
                    guard let self else { return }
                    let value = view.estimatedProgress
                    if value >= 1 || value < self.progress || value - self.progress >= 0.05 {
                        self.progress = value
                    }
                }
            },
            webView.observe(\.url, options: [.initial, .new]) { [weak self] view, _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.currentURL = view.url
                    if let url = view.url { self.onURLChange?(url) }
                }
            },
        ]
    }

    var hasMedia: Bool { !media.isEmpty }

    /// Pull down at the top of the page to reload, like the Android app.
    func enablePullToRefresh() {
        guard webView.scrollView.refreshControl == nil else { return }
        let control = UIRefreshControl()
        control.tintColor = UIColor(Color.hubAccent)
        control.addTarget(self, action: #selector(pulledToRefresh(_:)), for: .valueChanged)
        webView.scrollView.refreshControl = control
    }

    @objc private func pulledToRefresh(_ control: UIRefreshControl) {
        webView.reload()
        // Stop the spinner when loading ends (or after a few seconds at most).
        Task { @MainActor [weak self] in
            for _ in 0..<40 {
                try? await Task.sleep(nanoseconds: 150_000_000)
                if self?.webView.isLoading == false { break }
            }
            control.endRefreshing()
        }
    }

    /// Called when the hub's screen opens again: lets its videos play.
    func resume() {
        webView.setAllMediaPlaybackSuspended(false, completionHandler: nil)
    }

    /// Called when the hub's screen closes: stops videos and audio so a cached hub
    /// never keeps playing in the background.
    func suspend() {
        webView.pauseAllMediaPlayback(completionHandler: nil)
        webView.setAllMediaPlaybackSuspended(true, completionHandler: nil)
    }

    /// iOS can end a site's web process to free memory (common with video sites on
    /// iPad). Without this the page would stay blank; reload it instead.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView.url != nil {
            webView.reload()
        } else if let last = currentURL {
            webView.load(URLRequest(url: last))
        }
    }

    func loadIfNeeded(_ url: URL?) {
        guard webView.url == nil, let url else { return }
        webView.load(URLRequest(url: url))
    }

    func load(_ url: URL?) {
        guard let url else { return }
        webView.load(URLRequest(url: url))
    }

    /// Runs JavaScript and returns its result (nil on error). Uses the completion-handler
    /// API, which copes with scripts that return nothing.
    @discardableResult
    func runJavaScript(_ script: String) async -> Any? {
        await withCheckedContinuation { continuation in
            webView.evaluateJavaScript(script) { result, _ in continuation.resume(returning: result) }
        }
    }

    // MARK: Text auto-fill

    /// Mega Post helper for sites that can't be pre-filled by URL: the first time the
    /// person taps an empty post box (a textarea or rich-text editor, never a plain
    /// input such as search or login), the post is typed into it.
    private static func autoFillScript(for text: String, hosts: [String]) -> String? {
        guard let literal = jsonLiteral(text),
              let hostData = try? JSONEncoder().encode(hosts), let hostList = String(data: hostData, encoding: .utf8) else { return nil }
        return """
        (function () {
          if (window.__socialHubFill) { return; }
          var hosts = \(hostList);
          var here = location.hostname.toLowerCase();
          var trusted = hosts.length === 0 || hosts.some(function (h) { return here === h || here.slice(-(h.length + 1)) === '.' + h; });
          if (!trusted) { return; }
          var text = \(literal);
          var filled = false;
          function isPostBox(el) {
            return !!el && (el.tagName === 'TEXTAREA' || el.isContentEditable === true);
          }
          function currentText(el) {
            return ((el.tagName === 'TEXTAREA' ? el.value : el.innerText) || '').trim();
          }
          function insert(el) {
            el.focus();
            var ok = false;
            try { ok = document.execCommand('insertText', false, text); } catch (e) {}
            if (!ok && el.tagName === 'TEXTAREA') {
              var setter = Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value').set;
              setter.call(el, text);
              el.dispatchEvent(new Event('input', { bubbles: true }));
              ok = true;
            }
            if (ok) { filled = true; }
            return ok;
          }
          document.addEventListener('focusin', function (event) {
            var el = event.target;
            if (filled || !isPostBox(el) || currentText(el).length > 0) { return; }
            setTimeout(function () { if (!filled) { insert(el); } }, 60);
          }, true);
          window.__socialHubFill = function () {
            var el = document.activeElement;
            if (isPostBox(el)) { return insert(el); }
            return false;
          };
        })();
        """
    }

    /// Types the Mega Post text into the focused post box. Returns whether it worked.
    func insertPostText() async -> Bool {
        (await runJavaScript("window.__socialHubFill ? window.__socialHubFill() : false") as? Bool) ?? false
    }

    // MARK: Media attach

    /// Defines the page helpers that rebuild the photos/videos as Files and put them
    /// into the site's upload box (an `<input type=file>`), exactly as if the person
    /// had picked them.
    static let mediaHelperScript = """
    (function () {
      if (window.__shMedia) { return true; }
      var parts = {};
      var files = [];
      var attached = false;
      var observer = null;
      function accepts(input, file) {
        var list = (input.accept || '').toLowerCase().split(',').map(function (t) { return t.trim(); }).filter(Boolean);
        if (!list.length) { return true; }
        var name = file.name.toLowerCase();
        return list.some(function (t) {
          if (t.charAt(0) === '.') { return name.slice(-t.length) === t; }
          if (t.slice(-2) === '/*') { return file.type.indexOf(t.slice(0, -1)) === 0; }
          return file.type === t;
        });
      }
      function attach() {
        if (!files.length) { return 0; }
        var inputs = Array.prototype.slice.call(document.querySelectorAll('input[type=file]'))
          .filter(function (i) { return !i.disabled; });
        var usable = inputs.filter(function (i) { return accepts(i, files[0]); });
        if (!usable.length) { return 0; }
        usable.sort(function (a, b) { return (b.multiple ? 1 : 0) - (a.multiple ? 1 : 0); });
        var input = usable[0];
        var chosen = input.multiple ? files.filter(function (f) { return accepts(input, f); }) : [files[0]];
        var transfer = new DataTransfer();
        chosen.forEach(function (f) { transfer.items.add(f); });
        input.files = transfer.files;
        input.dispatchEvent(new Event('input', { bubbles: true }));
        input.dispatchEvent(new Event('change', { bubbles: true }));
        attached = true;
        if (observer) { observer.disconnect(); observer = null; }
        try { window.webkit.messageHandlers.socialhub.postMessage('attached'); } catch (e) {}
        return chosen.length;
      }
      window.__shMedia = {
        begin: function (i, name, type) { parts[i] = { name: name, type: type, chunks: [] }; return true; },
        chunk: function (i, b64) {
          var bin = atob(b64);
          var bytes = new Uint8Array(bin.length);
          for (var j = 0; j < bin.length; j++) { bytes[j] = bin.charCodeAt(j); }
          parts[i].chunks.push(bytes);
          return true;
        },
        end: function (i) {
          var p = parts[i];
          files[i] = new File(p.chunks, p.name, { type: p.type, lastModified: Date.now() });
          delete parts[i];
          return true;
        },
        count: function () { return files.filter(Boolean).length; },
        attached: function () { return attached; },
        attach: attach,
        // Attach as soon as an upload box shows up (many sites add it after a tap).
        watch: function () {
          if (attached) { return true; }
          if (attach() > 0) { return true; }
          if (!observer) {
            var pending = false;
            observer = new MutationObserver(function () {
              if (pending || attached) { return; }
              pending = true;
              setTimeout(function () { pending = false; if (!attached) { attach(); } }, 400);
            });
            observer.observe(document.documentElement, { childList: true, subtree: true });
          }
          return false;
        }
      };
      return true;
    })();
    """

    /// Sends the media into the current page (if it isn't there yet) and attaches it
    /// to the site's upload box now, or as soon as one appears.
    func attachMedia(restart: Bool = false) {
        guard hasMedia else { return }
        if transferTask != nil && !restart { return }
        transferTask?.cancel()
        let total = media.reduce(0) { $0 + $1.byteCount }
        guard total <= Self.maxWebMediaBytes else {
            mediaState = .tooLarge
            return
        }
        transferGeneration += 1
        let generation = transferGeneration
        transferTask = Task { [weak self] in
            await self?.transferAndAttach()
            if let self, self.transferGeneration == generation { self.transferTask = nil }
        }
    }

    /// Whether the page now showing belongs to the hub.
    private var pageIsTrusted: Bool {
        guard !trustedHosts.isEmpty else { return true }
        guard let host = webView.url?.host?.lowercased() else { return false }
        return trustedHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private func transferAndAttach() async {
        // Never hand the person's photos and videos to a page from another site.
        guard pageIsTrusted else {
            mediaState = .idle
            return
        }
        guard await runJavaScript(Self.mediaHelperScript) as? Bool == true else {
            mediaState = .failed
            return
        }
        let inPage = (await runJavaScript("window.__shMedia.count()") as? Int) ?? 0
        if inPage < media.count {
            let total = Double(max(1, media.reduce(0) { $0 + $1.byteCount }))
            var sent = 0.0
            mediaState = .transferring(0)
            for (index, item) in media.enumerated() {
                guard let name = Self.jsonLiteral(item.fileName), let type = Self.jsonLiteral(item.mimeType),
                      let handle = try? FileHandle(forReadingFrom: item.fileURL) else {
                    mediaState = .failed
                    return
                }
                defer { try? handle.close() }
                await runJavaScript("window.__shMedia.begin(\(index), \(name), \(type))")
                // 768 KB raw = 1 MB of base64 per call.
                while let chunk = try? handle.read(upToCount: 786_432), !chunk.isEmpty {
                    if Task.isCancelled { return }
                    let ok = await runJavaScript("window.__shMedia.chunk(\(index), '\(chunk.base64EncodedString())')") as? Bool
                    guard ok == true else {
                        // The page navigated away mid-transfer; the next page load restarts it.
                        if !Task.isCancelled { mediaState = .failed }
                        return
                    }
                    sent += Double(chunk.count)
                    mediaState = .transferring(sent / total)
                }
                await runJavaScript("window.__shMedia.end(\(index))")
            }
        }
        if Task.isCancelled { return }
        let attached = await runJavaScript("window.__shMedia.watch()") as? Bool ?? false
        if mediaState != .attached { mediaState = attached ? .attached : .waitingForUploadBox }
    }

    fileprivate func handleScriptMessage(_ body: String?) {
        if body == "attached" { mediaState = .attached }
    }

    // MARK: Navigation

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Every new page starts empty, so send the media again until it's attached.
        if hasMedia && mediaState != .attached && mediaState != .tooLarge {
            attachMedia(restart: true)
        }
    }

    // Links that open a new window (target="_blank", sign-in pop-ups) load in place.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased() else {
            return .allow
        }
        if ["http", "https", "about", "blob", "data"].contains(scheme) {
            return .allow
        }
        // App links (mailto:, tel:, app schemes) open only when the person tapped them
        // and confirms, so a site can't bounce them into another app on its own.
        if navigationAction.navigationType == .linkActivated {
            let target = url.scheme.map { "“\($0):” link" } ?? "link"
            if await confirm(title: "Open in another app?", message: "This page wants to open a \(target) outside Social Hub.",
                             confirmTitle: "Open") {
                _ = await UIApplication.shared.open(url)
            }
        }
        return .cancel
    }

    // MARK: Page dialogs (alert / confirm / prompt)

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {
        _ = await present(title: frame.request.url?.host, message: message, actions: [("OK", .cancel)])
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await present(title: frame.request.url?.host, message: message, actions: [("Cancel", .cancel), ("OK", .default)]) == 1
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        await withCheckedContinuation { continuation in
            let alert = UIAlertController(title: frame.request.url?.host, message: prompt, preferredStyle: .alert)
            alert.addTextField { $0.text = defaultText }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in continuation.resume(returning: nil) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in
                continuation.resume(returning: alert?.textFields?.first?.text ?? "")
            })
            guard let top = Self.topViewController() else { continuation.resume(returning: nil); return }
            top.present(alert, animated: true)
        }
    }

    private func confirm(title: String, message: String, confirmTitle: String) async -> Bool {
        await present(title: title, message: message, actions: [("Cancel", .cancel), (confirmTitle, .default)]) == 1
    }

    /// Shows an alert and returns the index of the tapped action.
    private func present(title: String?, message: String, actions: [(String, UIAlertAction.Style)]) async -> Int {
        await withCheckedContinuation { continuation in
            guard let top = Self.topViewController() else { continuation.resume(returning: 0); return }
            let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
            for (index, action) in actions.enumerated() {
                alert.addAction(UIAlertAction(title: action.0, style: action.1) { _ in continuation.resume(returning: index) })
            }
            top.present(alert, animated: true)
        }
    }

    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var top = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }

    private static func jsonLiteral(_ string: String) -> String? {
        guard let data = try? JSONEncoder().encode(string) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// A hub's website with a progress bar and back / forward / reload controls.
/// For Mega Post it can also type the post text and attach photos or videos.
struct HubWebPane: View {
    let hub: Hub
    let url: URL?
    let autoFillText: String?
    @EnvironmentObject private var store: HubStore
    @StateObject private var model: WebViewModel
    @State private var insertFailed = false

    init(hub: Hub, url: URL? = nil, autoFillText: String? = nil, media: [MediaItem] = [], desktopMode: Bool? = nil) {
        self.hub = hub
        self.url = url
        self.autoFillText = autoFillText
        _model = StateObject(wrappedValue: WebViewModel(desktopMode: desktopMode ?? hub.desktopMode,
                                                        autoFillText: autoFillText, media: media,
                                                        trustedHosts: hub.trustedHosts))
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                WebViewContainer(webView: model.webView)
                if model.isLoading {
                    ProgressView(value: model.progress)
                        .progressViewStyle(.linear)
                        .tint(Color.hubAccent)
                }
            }
            if model.hasMedia { mediaStatusBar }
            HStack(spacing: 24) {
                Button { model.webView.goBack() } label: { Image(systemName: "chevron.backward") }
                    .disabled(!model.canGoBack)
                    .accessibilityLabel("Back")
                Button { model.webView.goForward() } label: { Image(systemName: "chevron.forward") }
                    .disabled(!model.canGoForward)
                    .accessibilityLabel("Forward")
                Button {
                    if model.isLoading { model.webView.stopLoading() } else { model.webView.reload() }
                } label: {
                    Image(systemName: model.isLoading ? "xmark" : "arrow.clockwise")
                }
                .accessibilityLabel(model.isLoading ? "Stop" : "Reload")
                Spacer()
                if autoFillText != nil {
                    Button {
                        Task { insertFailed = !(await model.insertPostText()) }
                    } label: {
                        Image(systemName: "text.insert")
                    }
                    .accessibilityLabel("Insert post text")
                }
                Button { model.load(URL(string: hub.homeURL)) } label: { Image(systemName: "house") }
                    .accessibilityLabel("\(hub.name) home")
                Menu {
                    if let current = model.currentURL {
                        Button { UIApplication.shared.open(current) } label: {
                            Label("Open in Safari", systemImage: "safari")
                        }
                        Button { Clipboard.copy(current.absoluteString) } label: {
                            Label("Copy link", systemImage: "link")
                        }
                    }
                    Button(role: .destructive) {
                        store.signOut(hub) { model.load(URL(string: hub.homeURL)) }
                    } label: {
                        Label("Sign out of \(hub.name)", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("More")
            }
            .font(.system(size: 19, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background(Color.hubCard)
        }
        .alert("Tap the post box first", isPresented: $insertFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Tap the box where you'd write a post, then tap Insert again. You can also long-press the box and choose Paste.")
        }
        .onAppear {
            let store = self.store
            let hub = self.hub
            model.onURLChange = { url in
                if let prefix = hub.signedInPathPrefix, url.path.hasPrefix(prefix) {
                    store.markSignedIn(hub.id)
                }
            }
            model.loadIfNeeded(url ?? URL(string: hub.homeURL))
        }
    }

    private var mediaStatusBar: some View {
        HStack(spacing: 10) {
            switch model.mediaState {
            case .idle:
                ProgressView().tint(Color.hubAccent)
                Text("Preparing your media…")
            case .transferring(let fraction):
                ProgressView().tint(Color.hubAccent)
                Text("Preparing your media… \(Int(fraction * 100))%")
            case .waitingForUploadBox:
                Image(systemName: "paperclip").foregroundStyle(Color.hubAccent)
                Text("Media ready: it attaches when you open the site's upload or photo button.")
            case .attached:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.hubConnected)
                Text("Media attached")
            case .tooLarge:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.hubWarning)
                Text("Too large to attach automatically. Use the site's upload button and pick it from Photos.")
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.hubWarning)
                Text("Couldn't attach automatically.")
                Spacer(minLength: 0)
                Button("Try again") { model.attachMedia(restart: true) }.fontWeight(.semibold)
            }
            Spacer(minLength: 0)
        }
        .font(.footnote)
        .foregroundStyle(.white.opacity(0.9))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.hubField)
    }
}

/// Full-screen browser for one hub, opened by tapping its tile. The site fills the
/// screen; a single floating X closes it (hold it for more, drag it to move it).
struct HubBrowserView: View {
    let hub: Hub
    @EnvironmentObject private var store: HubStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var model: WebViewModel
    @AppStorage("socialhub.closeButtonCorner") private var cornerRaw = Corner.bottomTrailing.rawValue
    @AppStorage("socialhub.closeButtonTipsShown") private var tipsShown = 0
    @State private var dragOffset: CGSize = .zero
    @State private var containerSize: CGSize = .zero
    @State private var showTip = false
    /// The small top-right "open in Safari" button shows for a few seconds after
    /// opening, then fades so it doesn't cover the site's own top-right buttons.
    @State private var showExternalButton = true

    enum Corner: String, CaseIterable {
        case topLeading, topTrailing, bottomLeading, bottomTrailing

        var alignment: Alignment {
            switch self {
            case .topLeading: return .topLeading
            case .topTrailing: return .topTrailing
            case .bottomLeading: return .bottomLeading
            case .bottomTrailing: return .bottomTrailing
            }
        }

        var isTop: Bool { self == .topLeading || self == .topTrailing }
        var isLeading: Bool { self == .topLeading || self == .bottomLeading }
    }

    init(hub: Hub) {
        self.hub = hub
        // Reuse the hub's web view if it was opened recently, so it reopens instantly
        // where the person left off.
        _model = ObservedObject(wrappedValue: WebViewCache.shared.model(for: hub))
    }

    private var corner: Corner { Corner(rawValue: cornerRaw) ?? .bottomTrailing }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: corner.alignment) {
                VStack(spacing: 0) {
                    // Status bar area, tinted like the site.
                    Color.hubBackground
                        .frame(height: geometry.safeAreaInsets.top)
                    ZStack(alignment: .top) {
                        WebViewContainer(webView: model.webView)
                        if model.isLoading {
                            ProgressView(value: model.progress)
                                .progressViewStyle(.linear)
                                .tint(Color.hubAccent)
                        }
                    }
                }
                .ignoresSafeArea(edges: [.top, .bottom])

                // Small "open in Safari" button, top right, as on Android (moves left if
                // the close button has been dragged to the top-right corner).
                if showExternalButton, let current = model.currentURL {
                    Button { UIApplication.shared.open(current) } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(.black.opacity(0.5)))
                            .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                    }
                    .accessibilityLabel("Open in Safari")
                    .accessibilityIdentifier("browser-open-external")
                    .frame(maxWidth: .infinity, maxHeight: .infinity,
                           alignment: corner == .topTrailing ? .topLeading : .topTrailing)
                    .padding(.top, 8)
                    .padding(.horizontal, 8)
                    .transition(.opacity)
                }

                closeButton
                    .padding(.horizontal, 20)
                    .padding(.vertical, corner.isTop ? 12 : 10)
                    .offset(dragOffset)

                if showTip {
                    tip
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner.isTop ? .top : .bottom)
                        .padding(.vertical, corner.isTop ? 120 : 90)
                        .transition(.opacity)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .coordinateSpace(name: "browser")
            .background(Color.hubBackground.ignoresSafeArea())
            .onAppear { containerSize = geometry.size }
            .onChange(of: geometry.size) { size in
                containerSize = size
                dragOffset = .zero
            }
        }
        .persistentSystemOverlays(.hidden)
        .onAppear {
            let store = self.store
            let hub = self.hub
            model.onURLChange = { url in
                if let prefix = hub.signedInPathPrefix, url.path.hasPrefix(prefix) {
                    store.markSignedIn(hub.id)
                }
            }
            model.loadIfNeeded(URL(string: hub.homeURL))
            model.enablePullToRefresh()
            model.resume()
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                withAnimation(.easeOut(duration: 0.4)) { showExternalButton = false }
            }
            if tipsShown < 2 {
                tipsShown += 1
                withAnimation(.easeIn(duration: 0.3).delay(1)) { showTip = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) { withAnimation { showTip = false } }
            }
        }
        .onDisappear {
            model.suspend()
            store.refreshConnections()
        }
    }

    private var closeButton: some View {
        // A plain button (tap closes) with a long-press menu. A Menu with a primary
        // action doesn't reliably pass taps through on iPad.
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            dismiss()
        } label: {
            // The Android app's close button: a purple floating action button.
            Image(systemName: "xmark")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 56, height: 56)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.hubAccent))
                .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contextMenu { browserMenuItems }
        .accessibilityLabel("Close \(hub.name)")
        .accessibilityHint("Double-tap to close. Hold for back, reload and more.")
        .accessibilityIdentifier("browser-close")
        .highPriorityGesture(
            DragGesture(minimumDistance: 14, coordinateSpace: .named("browser"))
                .onChanged { value in dragOffset = value.translation }
                .onEnded { value in snap(to: value.location) }
        )
    }

    @ViewBuilder private var browserMenuItems: some View {
        Button { model.webView.goBack() } label: { Label("Back", systemImage: "chevron.backward") }
            .disabled(!model.canGoBack)
        Button { model.webView.goForward() } label: { Label("Forward", systemImage: "chevron.forward") }
            .disabled(!model.canGoForward)
        Button { model.webView.reload() } label: { Label("Reload", systemImage: "arrow.clockwise") }
        Button { model.load(URL(string: hub.homeURL)) } label: { Label("\(hub.name) home", systemImage: "house") }
        Divider()
        if let current = model.currentURL {
            Button { UIApplication.shared.open(current) } label: { Label("Open in Safari", systemImage: "safari") }
            Button { Clipboard.copy(current.absoluteString) } label: { Label("Copy link", systemImage: "link") }
        }
        Button(role: .destructive) {
            store.signOut(hub) { model.load(URL(string: hub.homeURL)) }
        } label: {
            Label("Sign out of \(hub.name)", systemImage: "rectangle.portrait.and.arrow.right")
        }
    }

    /// Drops the button in the corner nearest to where the drag ended.
    private func snap(to location: CGPoint) {
        let size = containerSize == .zero ? UIScreen.main.bounds.size : containerSize
        let top = location.y < size.height / 2
        let leading = location.x < size.width / 2
        let newCorner: Corner = top ? (leading ? .topLeading : .topTrailing) : (leading ? .bottomLeading : .bottomTrailing)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            cornerRaw = newCorner.rawValue
            dragOffset = .zero
        }
    }

    private var tip: some View {
        Text("Tap ✕ to close · hold it for back, reload and more · drag it to move it")
            .font(.footnote.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(.black.opacity(0.75)))
            .padding(.horizontal, 24)
            .allowsHitTesting(false)
    }
}

/// Keeps the web views of the last few hubs alive, so reopening one is instant and
/// returns to the same place (feed position, open chat). Cleared when iOS warns that
/// memory is low.
@MainActor
final class WebViewCache {
    static let shared = WebViewCache()

    private var models: [String: WebViewModel] = [:]
    /// Most recently used last.
    private var order: [String] = []
    private var warmer: WKWebView?
    private let limit = UIDevice.current.userInterfaceIdiom == .pad ? 4 : 3

    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification,
                                               object: nil, queue: .main) { _ in
            Task { @MainActor in WebViewCache.shared.removeAll() }
        }
    }

    func model(for hub: Hub) -> WebViewModel {
        if let model = models[hub.id] {
            touch(hub.id)
            return model
        }
        let model = WebViewModel(desktopMode: hub.desktopMode, trustedHosts: hub.trustedHosts)
        models[hub.id] = model
        touch(hub.id)
        while order.count > limit {
            let oldest = order.removeFirst()
            models[oldest] = nil
        }
        return model
    }

    func remove(_ hubID: String) {
        models[hubID] = nil
        order.removeAll { $0 == hubID }
    }

    func removeAll() {
        models.removeAll()
        order.removeAll()
        warmer = nil
    }

    /// Starts WebKit's web and network processes in the background right after
    /// launch, so the first hub opens without that start-up delay.
    func prewarm() {
        guard warmer == nil, models.isEmpty else { return }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.loadHTMLString("<html></html>", baseURL: nil)
        warmer = view
    }

    private func touch(_ id: String) {
        order.removeAll { $0 == id }
        order.append(id)
        // Once a real web view exists, the warm-up one isn't needed.
        warmer = nil
    }
}
