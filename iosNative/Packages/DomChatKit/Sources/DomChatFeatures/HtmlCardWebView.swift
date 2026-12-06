import SwiftUI
import UIKit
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
/// Measures `<div id="domchat-root">` `getBoundingClientRect().height` via `ResizeObserver`
/// so accordions can both grow and shrink accurately while keeping page `<script>` disabled.
public struct HtmlCardWebView: UIViewRepresentable {
    private let htmlContent: String
    private let isDark: Bool
    private let fontScale: Double
    @Binding private var measuredHeight: CGFloat

    public init(
        htmlContent: String,
        isDark: Bool = true,
        fontScale: Double = 1.0,
        measuredHeight: Binding<CGFloat>
    ) {
        self.htmlContent = htmlContent
        self.isDark = isDark
        self.fontScale = fontScale
        self._measuredHeight = measuredHeight
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(measuredHeight: $measuredHeight)
    }

    public func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let controller = WKUserContentController()
        controller.add(WeakScriptHandler(target: context.coordinator), contentWorld: .defaultClient, name: "heightObserver")
        config.userContentController = controller

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.backgroundColor = .clear
        webView.navigationDelegate = context.coordinator
        return webView
    }

    public func updateUIView(_ webView: WKWebView, context: Context) {
        let renderKey = "\(isDark)|\(fontScale)|\(htmlContent)"
        if context.coordinator.lastLoadedKey != renderKey {
            context.coordinator.lastLoadedKey = renderKey
            let textHex = isDark ? "#F2F2F7" : "#1C1C1E"
            let scheme = isDark ? "dark" : "light"
            let fontPx = Int(round(14.0 * max(0.75, fontScale)))
            let wrapped = """
            <!doctype html>
            <html>
            <head>
            <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
            <style>
              :root { color-scheme: \(scheme); }
              html, body {
                margin: 0;
                padding: 0;
                background: transparent;
                color: \(textHex);
                font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
                font-size: \(fontPx)px;
                line-height: 1.48;
                overflow-wrap: break-word;
              }
              #domchat-root {
                display: flow-root;
              }
            </style>
            </head>
            <body>
            <div id="domchat-root">\(htmlContent)</div>
            </body>
            </html>
            """
            webView.loadHTMLString(wrapped, baseURL: nil)
        }
    }

    public static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "heightObserver", contentWorld: .defaultClient)
    }

    @MainActor
    private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
        weak var target: Coordinator?
        init(target: Coordinator) { self.target = target }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            target?.handleHeightMessage(message.body)
        }
    }

    @MainActor
    public final class Coordinator: NSObject, WKNavigationDelegate {
        var lastLoadedKey: String = ""
        @Binding var measuredHeight: CGFloat

        init(measuredHeight: Binding<CGFloat>) {
            self._measuredHeight = measuredHeight
        }

        func handleHeightMessage(_ body: Any) {
            if let num = body as? NSNumber, num.doubleValue >= 20 {
                measuredHeight = CGFloat(ceil(num.doubleValue))
            }
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView else { return }
                let measureJS = "var r=document.getElementById('domchat-root'); r ? r.getBoundingClientRect().height : document.documentElement.scrollHeight;"
                if let result = try? await webView.evaluateJavaScript(measureJS, in: nil, contentWorld: .defaultClient),
                   let h = (result as? NSNumber)?.doubleValue, h >= 20 {
                    self.measuredHeight = CGFloat(ceil(h))
                }
                let observerScript = """
                if (!window.__domchatRO && window.ResizeObserver) {
                  var rootEl = document.getElementById('domchat-root') || document.body;
                  window.__domchatRO = new ResizeObserver(function() {
                    var h = rootEl.getBoundingClientRect().height;
                    window.webkit.messageHandlers.heightObserver.postMessage(h);
                  });
                  window.__domchatRO.observe(rootEl);
                }
                """
                _ = try? await webView.evaluateJavaScript(observerScript, in: nil, contentWorld: .defaultClient)
            }
        }

        public func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url,
               (url.scheme == "http" || url.scheme == "https") {
                _ = await UIApplication.shared.open(url)
                return .cancel
            }
            return .allow
        }
    }
}
