import SwiftUI
import UIKit
import WebKit

/// Detects if text contains renderable HTML card markup (ignoring pure `<style>`-only stubs).
public enum HtmlBlockDetector {
    public static func containsRenderableHtml(_ text: String) -> Bool {
        let lower = text.lowercased()
        let hasStructure = lower.contains("<div")
            || lower.contains("<details")
            || lower.contains("<table")
            || lower.contains("<section")
        guard hasStructure else { return false }
        // Ignore tiny inline tags inside prose unless balanced block HTML is present
        return lower.contains("</div") || lower.contains("</details") || lower.contains("</table") || lower.contains("</section")
    }

    public static func sanitize(_ raw: String) -> String {
        var cleaned = raw
        let blockedTags = ["iframe", "object", "embed", "form", "script", "meta"]
        for tag in blockedTags {
            let pat = tag == "meta"
                ? "<meta\\b[^>]*>"
                : "<\(tag)\\b[^>]*>[\\s\\S]*?</\(tag)>|<\(tag)\\b[^>]*/?>"
            if let rx = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) {
                cleaned = rx.stringByReplacingMatches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned), withTemplate: "")
            }
        }
        // Strip inline event handlers (onclick=, onerror=, onload=, etc.) and javascript: URLs
        if let onAttrRx = try? NSRegularExpression(pattern: "\\s+on[a-z]+\\s*=\\s*(?:\"[^\"]*\"|'[^']*'|[^\\s>]+)", options: [.caseInsensitive]) {
            cleaned = onAttrRx.stringByReplacingMatches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned), withTemplate: "")
        }
        if let jsHrefRx = try? NSRegularExpression(pattern: "(href|src)\\s*=\\s*([\"'])\\s*javascript:[^\"']*\\2", options: [.caseInsensitive]) {
            cleaned = jsHrefRx.stringByReplacingMatches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned), withTemplate: "$1=$2#$2")
        }
        if let importRx = try? NSRegularExpression(pattern: "@import\\s+[^;]+;", options: [.caseInsensitive]) {
            cleaned = importRx.stringByReplacingMatches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned), withTemplate: "")
        }
        cleaned = cleaned.replacingOccurrences(of: "position:fixed", with: "position:relative", options: .caseInsensitive)
        cleaned = cleaned.replacingOccurrences(of: "position: fixed", with: "position: relative", options: .caseInsensitive)
        cleaned = cleaned.replacingOccurrences(of: "100vh", with: "auto", options: .caseInsensitive)
        return cleaned
    }
}

/// Auto-sizing sandboxed `WKWebView` renderer for HTML/CSS preset cards with sanitization,
/// `--SmartTheme*` variables, `700pt` max height cap, and 140ms streaming reload debounce.
public struct HtmlCardWebView: UIViewRepresentable {
    private let htmlContent: String
    private let isDark: Bool
    private let fontScale: Double
    private let maxInlineHeight: CGFloat
    @Binding private var measuredHeight: CGFloat

    public init(
        htmlContent: String,
        isDark: Bool = true,
        fontScale: Double = 1.0,
        maxInlineHeight: CGFloat = 700,
        measuredHeight: Binding<CGFloat>
    ) {
        self.htmlContent = htmlContent
        self.isDark = isDark
        self.fontScale = fontScale
        self.maxInlineHeight = maxInlineHeight
        self._measuredHeight = measuredHeight
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(measuredHeight: $measuredHeight, maxInlineHeight: maxInlineHeight)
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
        webView.scrollView.isScrollEnabled = true
        webView.scrollView.bounces = false
        webView.scrollView.backgroundColor = .clear
        webView.navigationDelegate = context.coordinator
        return webView
    }

    public func updateUIView(_ webView: WKWebView, context: Context) {
        let renderKey = "\(isDark)|\(fontScale)|\(htmlContent)"
        guard context.coordinator.lastLoadedKey != renderKey else { return }
        context.coordinator.scheduleReload(webView: webView, key: renderKey, html: htmlContent, isDark: isDark, fontScale: fontScale)
    }

    public static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.reloadTask?.cancel()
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
        var reloadTask: Task<Void, Never>?
        let maxInlineHeight: CGFloat
        @Binding var measuredHeight: CGFloat

        init(measuredHeight: Binding<CGFloat>, maxInlineHeight: CGFloat) {
            self._measuredHeight = measuredHeight
            self.maxInlineHeight = maxInlineHeight
        }

        func scheduleReload(webView: WKWebView, key: String, html: String, isDark: Bool, fontScale: Double) {
            reloadTask?.cancel()
            reloadTask = Task { @MainActor [weak self, weak webView] in
                try? await Task.sleep(for: .milliseconds(140))
                guard !Task.isCancelled, let self, let webView else { return }
                self.lastLoadedKey = key
                let sanitized = HtmlBlockDetector.sanitize(html)
                let textHex = isDark ? "#F2F2F7" : "#1C1C1E"
                let mutedHex = isDark ? "#A5A5B0" : "#6C6C70"
                let borderHex = isDark ? "rgba(255,255,255,0.16)" : "rgba(0,0,0,0.14)"
                let cardBg = isDark ? "rgba(255,255,255,0.05)" : "rgba(0,0,0,0.04)"
                let scheme = isDark ? "dark" : "light"
                let fontPx = Int(round(14.0 * max(0.75, fontScale)))
                let wrapped = """
                <!doctype html>
                <html>
                <head>
                <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
                <style>
                  :root {
                    color-scheme: \(scheme);
                    --SmartThemeBodyColor: \(textHex);
                    --SmartThemeEmColor: \(mutedHex);
                    --SmartThemeQuoteColor: \(isDark ? "#93C5FD" : "#1D4ED8");
                    --SmartThemeBlurTintColor: \(cardBg);
                    --SmartThemeBorderColor: \(borderHex);
                  }
                  html, body {
                    margin: 0;
                    padding: 0;
                    background: transparent;
                    color: \(textHex);
                    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
                    font-size: \(fontPx)px;
                    line-height: 1.48;
                    overflow-x: hidden;
                    overflow-wrap: break-word;
                  }
                  #domchat-root { display: flow-root; max-width: 100%; overflow-x: hidden; }
                  img, svg { max-width: 100%; height: auto; }
                  a { color: #93C5FD; }
                  details {
                    border: 0.5px solid \(borderHex);
                    border-radius: 10px;
                    padding: 6px 10px;
                    background: \(cardBg);
                  }
                  summary { cursor: pointer; font-weight: 600; }
                </style>
                </head>
                <body>
                <div id="domchat-root">\(sanitized)</div>
                </body>
                </html>
                """
                webView.loadHTMLString(wrapped, baseURL: URL(string: "https://janitorai.com/"))
            }
        }

        func handleHeightMessage(_ body: Any) {
            if let num = body as? NSNumber, num.doubleValue >= 20 {
                measuredHeight = min(maxInlineHeight, CGFloat(ceil(num.doubleValue)))
            }
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView else { return }
                let measureJS = "var r=document.getElementById('domchat-root'); r ? r.getBoundingClientRect().height : document.documentElement.scrollHeight;"
                if let result = try? await webView.evaluateJavaScript(measureJS, in: nil, contentWorld: .defaultClient),
                   let h = (result as? NSNumber)?.doubleValue, h >= 20 {
                    self.measuredHeight = min(self.maxInlineHeight, CGFloat(ceil(h)))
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
