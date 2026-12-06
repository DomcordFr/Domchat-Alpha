import SwiftUI
import WebKit

/// Detects if text contains HTML blocks produced by presets like Vexa or Sola.
public enum HtmlBlockDetector {
    public static func containsRenderableHtml(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("<div") ||
            lower.contains("<style") ||
            lower.contains("<details") ||
            lower.contains("<table") ||
            lower.contains("<section")
    }
}

/// Auto-sizing sandboxed `WKWebView` renderer for HTML/CSS preset cards (e.g. Vexa Flightdeck).
public struct HtmlCardWebView: UIViewRepresentable {
    private let htmlContent: String
    @Binding private var measuredHeight: CGFloat

    public init(htmlContent: String, measuredHeight: Binding<CGFloat>) {
        self.htmlContent = htmlContent
        self._measuredHeight = measuredHeight
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(measuredHeight: $measuredHeight)
    }

    public func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.backgroundColor = .clear
        webView.navigationDelegate = context.coordinator
        return webView
    }

    public func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastLoadedHTML != htmlContent {
            context.coordinator.lastLoadedHTML = htmlContent
            let wrapped = """
            <!doctype html>
            <html>
            <head>
            <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
            <style>
              :root { color-scheme: dark; }
              html, body {
                margin: 0;
                padding: 0;
                background: transparent;
                color: #F2F2F7;
                font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
                font-size: 14px;
                line-height: 1.48;
                overflow-wrap: break-word;
              }
            </style>
            </head>
            <body>
            \(htmlContent)
            </body>
            </html>
            """
            webView.loadHTMLString(wrapped, baseURL: nil)
        }
    }

    @MainActor
    public final class Coordinator: NSObject, WKNavigationDelegate {
        var lastLoadedHTML: String = ""
        @Binding var measuredHeight: CGFloat

        init(measuredHeight: Binding<CGFloat>) {
            self._measuredHeight = measuredHeight
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView else { return }
                if let result = try? await webView.evaluateJavaScript("document.documentElement.scrollHeight"),
                   let h = (result as? NSNumber)?.doubleValue, h > 16 {
                    self.measuredHeight = CGFloat(h)
                }
            }
        }
    }
}
