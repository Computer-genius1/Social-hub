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
    private var observations: [NSKeyValueObservation] = []
    private var transferTask: Task<Void, Never>?
    private var transferGeneration = 0

    /// Largest total size sent into a web page (bigger files are attached with the site's own button).
    static let maxWebMediaBytes = 200 * 1024 * 1024

    init(desktopMode: Bool, autoFillText: String? = nil, media: [MediaItem] = []) {
        self.media = media
        let configuration = WKWebViewConfiguration()
        let proxy = ScriptMessageProxy()
        configuration.userContentController.add(proxy, name: "socialhub")
        if let autoFillText, let script = Self.autoFillScript(for: autoFillText) {
            configuration.userContentController.addUserScript(
                WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        configuration.defaultWebpagePreferences.preferredContentMode = desktopMode ? .desktop : .mobile
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        proxy.target = self
        webView.customUserAgent = desktopMode ? desktopUserAgent : mobileUserAgent
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = UIColor(Color.hubBackground)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        observations = [
            webView.observe(\.canGoBack, options: [.initial, .new]) { [weak self] view, _ in
                Task { @MainActor in self?.canGoBack = view.canGoBack }
            },
            webView.observe(\.canGoForward, options: [.initial, .new]) { [weak self] view, _ in
                Task { @MainActor in self?.canGoForward = view.canGoForward }
            },
            webView.observe(\.isLoading, options: [.initial, .new]) { [weak self] view, _ in
                Task { @MainActor in self?.isLoading = view.isLoading }
            },
            webView.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] view, _ in
                Task { @MainActor in self?.progress = view.estimatedProgress }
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
    private static func autoFillScript(for text: String) -> String? {
        guard let literal = jsonLiteral(text) else { return nil }
        return """
        (function () {
          if (window.__socialHubFill) { return; }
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

    private func transferAndAttach() async {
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
        // App links (mailto:, tel:, app schemes) open only when the person tapped them,
        // so a site can't bounce them out of Social Hub on its own.
        if navigationAction.navigationType == .linkActivated {
            _ = await UIApplication.shared.open(url)
        }
        return .cancel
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
                                                        autoFillText: autoFillText, media: media))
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
                        Button { UIPasteboard.general.url = current } label: {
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

/// Full-screen browser for one hub, opened by tapping its tile.
struct HubBrowserView: View {
    let hub: Hub
    @EnvironmentObject private var store: HubStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 18, weight: .semibold))
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel("Close \(hub.name)")
                HubBadge(hub: hub, size: 30)
                Text(hub.name).font(.headline)
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.hubCard)
            HubWebPane(hub: hub)
        }
        .background(Color.hubBackground.ignoresSafeArea())
        .onDisappear { store.refreshConnections() }
    }
}
