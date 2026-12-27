import SwiftUI
import WebKit
import DomChatDesignSystem

/// Lightweight in-app browser & HTML viewer matching Android `WebViewPage.kt`
/// with back/forward/reload controls, progress indicator, and Open in Safari.
public struct DomChatBrowserView: View {
    public enum ContentSource: Sendable {
        case url(URL)
        case html(String)
    }

    private let title: String
    private let source: ContentSource
    @Environment(\.dismiss) private var dismiss
    @State private var canGoBack = false
    @State private var canGoForward = false
    @State private var progress: Double = 0
    @State private var currentURL: URL? = nil
    @State private var controller = BrowserController()

    public init(title: String = "Browser", source: ContentSource) {
        self.title = title
        self.source = source
        if case .url(let u) = source {
            self._currentURL = State(initialValue: u)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(
                title: title,
                subtitle: currentURL?.host,
                onClose: { dismiss() }
            ) {
                if let url = currentURL {
                    Link(destination: url) {
                        Image(systemName: "safari")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.10), in: Circle())
                    }
                }
            }

            if progress > 0 && progress < 1.0 {
                ProgressView(value: progress)
                    .tint(.white)
                    .frame(height: 2)
            }

            WebViewContainer(
                source: source,
                controller: controller,
                canGoBack: $canGoBack,
                canGoForward: $canGoForward,
                progress: $progress,
                currentURL: $currentURL
            )

            HStack(spacing: 28) {
                Button { controller.goBack() } label: {
                    Image(systemName: "chevron.left")
                        .foregroundStyle(canGoBack ? .white : .white.opacity(0.3))
                }
                .disabled(!canGoBack)

                Button { controller.goForward() } label: {
                    Image(systemName: "chevron.right")
                        .foregroundStyle(canGoForward ? .white : .white.opacity(0.3))
                }
                .disabled(!canGoForward)

                Spacer()

                Button { controller.reload() } label: {
                    Image(systemName: "arrow.clockwise")
                        .foregroundStyle(.white)
                }
            }
            .font(.system(size: 16, weight: .semibold))
            .padding(.horizontal, 22)
            .frame(height: 46)
            .background(Color.black)
            .overlay(alignment: .top) { Divider().overlay(Color.white.opacity(0.10)) }
        }
        .background(Color.black.ignoresSafeArea())
    }
}

@MainActor
private final class BrowserController {
    weak var webView: WKWebView?
    func goBack() { webView?.goBack() }
    func goForward() { webView?.goForward() }
    func reload() { webView?.reload() }
}

private struct WebViewContainer: UIViewRepresentable {
    let source: DomChatBrowserView.ContentSource
    let controller: BrowserController
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool
    @Binding var progress: Double
    @Binding var currentURL: URL?

    func makeCoordinator() -> Coordinator {
        Coordinator(canGoBack: $canGoBack, canGoForward: $canGoForward, progress: $progress, currentURL: $currentURL)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        if case .html = source {
            config.defaultWebpagePreferences.allowsContentJavaScript = false
        }
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
        controller.webView = web
        context.coordinator.observe(web)
        switch source {
        case .url(let u):
            if u.scheme?.lowercased() == "http" || u.scheme?.lowercased() == "https" {
                web.load(URLRequest(url: u))
            }
        case .html(let html):
            web.loadHTMLString(HtmlBlockDetector.sanitize(html), baseURL: nil)
        }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.invalidate()
        uiView.stopLoading()
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        @Binding var canGoBack: Bool
        @Binding var canGoForward: Bool
        @Binding var progress: Double
        @Binding var currentURL: URL?
        private var observation: NSKeyValueObservation?

        init(canGoBack: Binding<Bool>, canGoForward: Binding<Bool>, progress: Binding<Double>, currentURL: Binding<URL?>) {
            self._canGoBack = canGoBack
            self._canGoForward = canGoForward
            self._progress = progress
            self._currentURL = currentURL
        }

        func observe(_ web: WKWebView) {
            observation = web.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                Task { @MainActor [weak self] in
                    self?.progress = wv.estimatedProgress
                    self?.canGoBack = wv.canGoBack
                    self?.canGoForward = wv.canGoForward
                }
            }
        }

        func invalidate() {
            observation?.invalidate()
            observation = nil
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            guard let scheme = navigationAction.request.url?.scheme?.lowercased() else { return .allow }
            if scheme == "about" || scheme == "http" || scheme == "https" {
                return .allow
            }
            return .cancel
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor in
                canGoBack = webView.canGoBack
                canGoForward = webView.canGoForward
                currentURL = webView.url
            }
        }
    }
}
