import SwiftUI
import WebKit

private let mobileUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
private let desktopUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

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
    var onURLChange: ((URL) -> Void)?
    private var observations: [NSKeyValueObservation] = []

    init(desktopMode: Bool, autoFillText: String? = nil) {
        let configuration = WKWebViewConfiguration()
        if let autoFillText, let script = Self.autoFillScript(for: autoFillText) {
            configuration.userContentController.addUserScript(
                WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        configuration.defaultWebpagePreferences.preferredContentMode = desktopMode ? .desktop : .mobile
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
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

    /// Mega Post helper for sites that can't be pre-filled by URL: the first time the
    /// person taps an empty post box (a textarea or rich-text editor, never a plain
    /// input such as search or login), the post is typed into it.
    private static func autoFillScript(for text: String) -> String? {
        guard let data = try? JSONEncoder().encode(text), let literal = String(data: data, encoding: .utf8) else { return nil }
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
        let result = try? await webView.evaluateJavaScript("window.__socialHubFill ? window.__socialHubFill() : false")
        return (result as? Bool) ?? false
    }

    func loadIfNeeded(_ url: URL?) {
        guard webView.url == nil, let url else { return }
        webView.load(URLRequest(url: url))
    }

    func load(_ url: URL?) {
        guard let url else { return }
        webView.load(URLRequest(url: url))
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
}

struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// A hub's website with a progress bar and back / forward / reload controls.
struct HubWebPane: View {
    let hub: Hub
    let url: URL?
    let autoFillText: String?
    @EnvironmentObject private var store: HubStore
    @StateObject private var model: WebViewModel
    @State private var insertFailed = false

    init(hub: Hub, url: URL? = nil, autoFillText: String? = nil) {
        self.hub = hub
        self.url = url
        self.autoFillText = autoFillText
        _model = StateObject(wrappedValue: WebViewModel(desktopMode: hub.desktopMode, autoFillText: autoFillText))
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
            HStack(spacing: 28) {
                Button { model.webView.goBack() } label: { Image(systemName: "chevron.backward") }
                    .disabled(!model.canGoBack)
                Button { model.webView.goForward() } label: { Image(systemName: "chevron.forward") }
                    .disabled(!model.canGoForward)
                Button {
                    if model.isLoading { model.webView.stopLoading() } else { model.webView.reload() }
                } label: {
                    Image(systemName: model.isLoading ? "xmark" : "arrow.clockwise")
                }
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
