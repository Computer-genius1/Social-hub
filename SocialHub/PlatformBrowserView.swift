import SwiftUI
import WebKit

/// Full-screen website container for a social destination.
/// Uses the persistent, system-managed WKWebView website data store so normal
/// website cookies and sessions can be retained by the platform.
struct PlatformBrowserView: View {
    let platform: SocialPlatform
    @Environment(\.presentationMode) private var presentationMode
    @State private var canGoBack = false
    @State private var canGoForward = false
    @State private var currentURL: URL?
    @State private var showBrowserError = false
    @State private var browserError = ""

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                PlatformWebView(
                    platform: platform,
                    canGoBack: $canGoBack,
                    canGoForward: $canGoForward,
                    currentURL: $currentURL,
                    showError: $showBrowserError,
                    errorMessage: $browserError
                )
                .background(Color(UIColor.systemBackground))

                Divider()
                HStack(spacing: 0) {
                    browserButton("chevron.left", enabled: canGoBack) {
                        PlatformWebViewCoordinator.activeWebView?.goBack()
                    }
                    browserButton("chevron.right", enabled: canGoForward) {
                        PlatformWebViewCoordinator.activeWebView?.goForward()
                    }
                    browserButton("arrow.clockwise", enabled: true) {
                        PlatformWebViewCoordinator.activeWebView?.reload()
                    }
                    Spacer()
                    Button {
                        UIApplication.shared.open(currentURL ?? platform.websiteURL)
                    } label: {
                        Label("Open in Safari", systemImage: "safari")
                            .font(.footnote.weight(.semibold))
                    }
                    .padding(.horizontal, 12)
                }
                .padding(.vertical, 9)
                .padding(.horizontal, 8)
                .background(Color(UIColor.secondarySystemBackground))
            }
            .navigationTitle(platform.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { presentationMode.wrappedValue.dismiss() }
                }
            }
            .alert("Continue in Safari?", isPresented: $showBrowserError) {
                Button("Open Safari") {
                    UIApplication.shared.open(currentURL ?? platform.websiteURL)
                }
                Button("Stay here", role: .cancel) {}
            } message: {
                Text(browserError.isEmpty
                     ? "This website may require Safari for secure sign-in."
                     : browserError)
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func browserButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 34)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .foregroundColor(enabled ? .primary : .secondary.opacity(0.45))
    }
}

private struct PlatformWebView: UIViewRepresentable {
    let platform: SocialPlatform
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool
    @Binding var currentURL: URL?
    @Binding var showError: Bool
    @Binding var errorMessage: String

    func makeCoordinator() -> PlatformWebViewCoordinator {
        PlatformWebViewCoordinator(parent: self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.preferences.javaScriptEnabled = true

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.isOpaque = false
        webView.backgroundColor = UIColor.systemBackground
        webView.scrollView.backgroundColor = UIColor.systemBackground
        context.coordinator.webView = webView
        PlatformWebViewCoordinator.activeWebView = webView
        webView.load(URLRequest(url: platform.websiteURL, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        PlatformWebViewCoordinator.activeWebView = webView
    }
}

private final class PlatformWebViewCoordinator: NSObject, WKNavigationDelegate {
    static weak var activeWebView: WKWebView?
    var parent: PlatformWebView
    weak var webView: WKWebView?

    init(parent: PlatformWebView) {
        self.parent = parent
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        updateState(webView)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        updateState(webView)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handle(error)
        updateState(webView)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handle(error)
        updateState(webView)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url,
              let scheme = url.scheme?.lowercased() else {
            decisionHandler(.cancel)
            return
        }

        // Keep normal HTTPS website navigation, redirects, and sign-in flows inside
        // the embedded browser. Never load arbitrary non-web schemes in the web view.
        if scheme == "https" || scheme == "http" || scheme == "about" {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
            if UIApplication.shared.canOpenURL(url) {
                DispatchQueue.main.async {
                    UIApplication.shared.open(url)
                }
            }
        }
    }

    private func updateState(_ webView: WKWebView) {
        DispatchQueue.main.async {
            self.parent.canGoBack = webView.canGoBack
            self.parent.canGoForward = webView.canGoForward
            self.parent.currentURL = webView.url
        }
    }

    private func handle(_ error: Error) {
        let nsError = error as NSError
        guard nsError.code != NSURLErrorCancelled else { return }
        DispatchQueue.main.async {
            self.parent.errorMessage = "This site could not complete its page load or sign-in inside the embedded browser. Some services require Safari for authentication."
            self.parent.showError = true
        }
    }
}
