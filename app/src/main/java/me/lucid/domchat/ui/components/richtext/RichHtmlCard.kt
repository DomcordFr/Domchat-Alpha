package me.lucid.domchat.ui.components.richtext

import android.graphics.Color as AndroidColor
import android.webkit.JavascriptInterface
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import me.lucid.domchat.ui.components.webview.WebView
import me.lucid.domchat.ui.components.webview.rememberWebViewState

/**
 * Classifies HTML blocks in chat messages and extracts lightweight CSS class rules
 * so simple HTML/colored dialogue stays 100% native Compose while rich CSS/SVG cards
 * (SillyTavern presets like Vexa, Sola V5, FF 5.6) render cleanly in a sandboxed WebView.
 */
object RichHtmlDetector {

    private val STYLE_TAG_REGEX = Regex("""<style\b[^>]*>([\s\S]*?)</style>""", RegexOption.IGNORE_CASE)
    private val HTML_COMMENT_REGEX = Regex("""<!--[\s\S]*?-->""")
    private val SCRIPT_TAG_REGEX = Regex("""<script\b[^>]*>[\s\S]*?</script>""", RegexOption.IGNORE_CASE)
    private val DANGEROUS_BLOCK_TAG_REGEX = Regex(
        """<(iframe|object|embed|applet|base|meta|form|link)\b[^>]*>([\s\S]*?</\1>)?""",
        RegexOption.IGNORE_CASE,
    )
    private val INLINE_EVENT_HANDLER_REGEX = Regex("""\s+on[a-z]+\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+)""", RegexOption.IGNORE_CASE)
    private val JAVASCRIPT_URI_REGEX = Regex("""(href|src)\s*=\s*(["'])\s*(?:javascript|vbscript):[^"']*\2""", RegexOption.IGNORE_CASE)
    private val CSS_IMPORT_REGEX = Regex("""@import\b[^;]*;?""", RegexOption.IGNORE_CASE)
    private val CSS_EXPRESSION_REGEX = Regex("""expression\s*\([^)]*\)""", RegexOption.IGNORE_CASE)
    private val CSS_FIXED_POS_REGEX = Regex("""position\s*:\s*(?:fixed|sticky)\b""", RegexOption.IGNORE_CASE)
    private val CSS_VIEWPORT_HEIGHT_REGEX = Regex("""((?:min-|max-)?height)\s*:\s*\d+(?:\.\d+)?(?:vh|dvh|svh|lvh)\b""", RegexOption.IGNORE_CASE)
    private val CSS_VIEWPORT_WIDTH_REGEX = Regex("""((?:min-|max-)?width)\s*:\s*\d+(?:\.\d+)?(?:vw|dvw|svw|lvw)\b""", RegexOption.IGNORE_CASE)
    private val CSS_JS_URL_REGEX = Regex("""url\s*\(\s*["']?\s*(?:javascript|data:text/html)[^)]*\)""", RegexOption.IGNORE_CASE)
    private val INLINE_STYLE_DOUBLE_REGEX = Regex("""(style\s*=\s*")([^"]*)(")""", RegexOption.IGNORE_CASE)
    private val INLINE_STYLE_SINGLE_REGEX = Regex("""(style\s*=\s*')([^']*)(')""", RegexOption.IGNORE_CASE)

    private val RICH_CSS_SIGNAL_REGEX = Regex(
        """(<style\b|<svg\b|linear-gradient\s*\(|radial-gradient\s*\(|conic-gradient\s*\(|display\s*:\s*(?:flex|grid|inline-flex)|box-shadow\s*:|text-shadow\s*:|backdrop-filter\s*:|clip-path\s*:|transform\s*:|@keyframes\b)""",
        RegexOption.IGNORE_CASE,
    )

    private val STYLED_CONTAINER_REGEX = Regex(
        """<(div|details|section|article|fieldset|aside|header|table|blockquote|figure)\b[^>]*style\s*=\s*["'][^"']*(?:border|background|padding|margin|border-radius|box-shadow|width|max-width|display)[^"']*["']""",
        RegexOption.IGNORE_CASE,
    )

    private val CSS_CLASS_RULE_REGEX = Regex("""(?:[a-z0-9_-]*)\.([a-zA-Z_-][a-zA-Z0-9_-]*)\s*\{([^}]*)\}""")

    /**
     * Returns true when an HTML snippet contains only `<style>` tags / comments and no visible elements.
     */
    fun isStyleOnlyBlock(html: String): Boolean {
        if (!html.contains("<style", ignoreCase = true)) return false
        val stripped = html
            .replace(STYLE_TAG_REGEX, "")
            .replace(HTML_COMMENT_REGEX, "")
            .trim()
        return stripped.isEmpty()
    }

    /**
     * Returns true when an HTML block uses rich CSS/SVG/card layouts that require a sandboxed WebView.
     */
    fun isRichStyledHtmlBlock(html: String): Boolean {
        if (html.isBlank() || isStyleOnlyBlock(html)) return false
        val withoutStyles = html
            .replace(STYLE_TAG_REGEX, "")
            .replace(HTML_COMMENT_REGEX, "")
            .trim()
        if (withoutStyles.isEmpty()) return false
        return RICH_CSS_SIGNAL_REGEX.containsMatchIn(html) || STYLED_CONTAINER_REGEX.containsMatchIn(html)
    }

    /**
     * Extracts simple CSS class declarations (e.g. `.dialogue { color: #ffb7c5; font-weight: 500; }`)
     * from any `<style>` tags in the message for native inline Compose rendering.
     */
    fun extractCssClassRules(text: String): Map<String, Map<String, String>> {
        if (!text.contains("<style", ignoreCase = true)) return emptyMap()
        val result = mutableMapOf<String, MutableMap<String, String>>()
        STYLE_TAG_REGEX.findAll(text).forEach { styleMatch ->
            val cssBody = styleMatch.groupValues[1]
            CSS_CLASS_RULE_REGEX.findAll(cssBody).forEach { ruleMatch ->
                val className = ruleMatch.groupValues[1].trim().lowercase()
                val declarations = ruleMatch.groupValues[2]
                val props = result.getOrPut(className) { mutableMapOf() }
                declarations.split(';').forEach { decl ->
                    val colon = decl.indexOf(':')
                    if (colon > 0) {
                        val key = decl.substring(0, colon).trim().lowercase()
                        val value = decl.substring(colon + 1)
                            .replace("!important", "", ignoreCase = true)
                            .trim()
                        if (key.isNotEmpty() && value.isNotEmpty()) {
                            props[key] = value
                        }
                    }
                }
            }
        }
        return result
    }

    private fun sanitizeCssBlock(css: String): String {
        return css
            .replace(CSS_IMPORT_REGEX, "")
            .replace(CSS_EXPRESSION_REGEX, "")
            .replace(CSS_FIXED_POS_REGEX, "position: relative")
            .replace(CSS_VIEWPORT_HEIGHT_REGEX, "$1: auto")
            .replace(CSS_VIEWPORT_WIDTH_REGEX, "$1: 100%")
            .replace(CSS_JS_URL_REGEX, "none")
    }

    /**
     * Sanitizes untrusted preset/character/creator HTML & CSS before placing it inside the sandboxed WebView.
     * Preserves HTML structure, safe inline styles, `<style>` tags, `<details>`, and `<svg>` while
     * stripping `<script>`, `<iframe>`, `<object>`, `<embed>`, `<form>`, `<link>`, inline JS event attributes,
     * `javascript:` URIs, `@import`, `position: fixed/sticky`, and viewport-hijacking units.
     */
    fun sanitizeRichHtmlForSandbox(rawHtml: String): String {
        var cleaned = rawHtml
            .replace(SCRIPT_TAG_REGEX, "")
            .replace(DANGEROUS_BLOCK_TAG_REGEX, "")
            .replace(INLINE_EVENT_HANDLER_REGEX, "")
            .replace(JAVASCRIPT_URI_REGEX, "$1=$2#$2")
        cleaned = STYLE_TAG_REGEX.replace(cleaned) { m ->
            "<style>${sanitizeCssBlock(m.groupValues[1])}</style>"
        }
        cleaned = INLINE_STYLE_DOUBLE_REGEX.replace(cleaned) { m ->
            "${m.groupValues[1]}${sanitizeCssBlock(m.groupValues[2])}${m.groupValues[3]}"
        }
        cleaned = INLINE_STYLE_SINGLE_REGEX.replace(cleaned) { m ->
            "${m.groupValues[1]}${sanitizeCssBlock(m.groupValues[2])}${m.groupValues[3]}"
        }
        return cleaned
    }
}

private class RichHtmlHeightBridge(
    private val onHeightChanged: (Int) -> Unit,
) {
    @JavascriptInterface
    fun updateHeight(heightCssPx: Int) {
        onHeightChanged(heightCssPx)
    }
}

/**
 * Sandboxed, transparent, auto-sizing WebView for rich SillyTavern preset HTML/CSS cards
 * and JanitorAI Creator Notes / Bios. Automatically maps theme CSS variables to Domchat's
 * AMOLED Liquid Glass palette and re-measures dynamically as images or fonts finish loading.
 */
@Composable
fun RichHtmlCard(
    html: String,
    modifier: Modifier = Modifier,
    maxHeightPx: Int = 4800,
) {
    val colorScheme = MaterialTheme.colorScheme
    var settledHtml by remember { mutableStateOf(html) }

    // Debounce rapid streaming updates so we don't churn WebView reloads mid-token
    LaunchedEffect(html) {
        if (settledHtml != html) {
            delay(180)
            settledHtml = html
        }
    }

    var contentHeightDp by remember(settledHtml) { mutableStateOf(56.dp) }
    val bridge = remember(maxHeightPx) {
        RichHtmlHeightBridge { cssPx ->
            val clamped = cssPx.coerceIn(28, maxHeightPx.coerceAtLeast(120))
            contentHeightDp = clamped.dp
        }
    }

    val documentHtml = remember(settledHtml, colorScheme) {
        buildDomChatRichHtmlDocument(
            sanitizedBody = RichHtmlDetector.sanitizeRichHtmlForSandbox(settledHtml),
            colorScheme = colorScheme,
        )
    }

    val webViewState = rememberWebViewState(
        data = documentHtml,
        mimeType = "text/html",
        encoding = "UTF-8",
        interfaces = mapOf("DomChatHtmlBridge" to bridge),
        blockExternalNavigation = true,
        settings = {
            builtInZoomControls = false
            displayZoomControls = false
            allowFileAccess = false
            allowContentAccess = false
            allowFileAccessFromFileURLs = false
            allowUniversalAccessFromFileURLs = false
            domStorageEnabled = false
            setSupportZoom(false)
        },
    )

    Box(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
    ) {
        WebView(
            state = webViewState,
            modifier = Modifier
                .fillMaxWidth()
                .height(contentHeightDp),
            onCreated = { webView ->
                webView.setBackgroundColor(AndroidColor.TRANSPARENT)
                webView.isVerticalScrollBarEnabled = false
                webView.isHorizontalScrollBarEnabled = false
                webView.overScrollMode = android.view.View.OVER_SCROLL_NEVER
            },
            onUpdated = { webView ->
                webView.setBackgroundColor(AndroidColor.TRANSPARENT)
                webView.evaluateJavascript("window.__domchatMeasure && window.__domchatMeasure();", null)
            },
        )
    }
}

private fun Color.toRichCssHex(): String {
    val argb = toArgb()
    val r = (argb shr 16) and 0xFF
    val g = (argb shr 8) and 0xFF
    val b = argb and 0xFF
    return String.format("#%02X%02X%02X", r, g, b)
}

private fun buildDomChatRichHtmlDocument(
    sanitizedBody: String,
    colorScheme: ColorScheme,
): String {
    val accentHex = colorScheme.primary.toRichCssHex()
    return """
<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
<style>
  :root {
    --SmartThemeBodyColor: #F2F2F7;
    --SmartThemeEmColor: #B8B8C4;
    --SmartThemeQuoteColor: #FFFFFF;
    --SmartThemeBorderColor: rgba(255, 255, 255, 0.14);
    --SmartThemeBlurTintColor: rgba(12, 12, 14, 0.85);
    --SmartThemeChatTintColor: #000000;
    --SmartThemeShadowColor: rgba(0, 0, 0, 0.55);
    --black30a: rgba(0, 0, 0, 0.30);
    --black50a: rgba(0, 0, 0, 0.50);
    --black70a: rgba(0, 0, 0, 0.72);
    --white30a: rgba(255, 255, 255, 0.30);
    --white50a: rgba(255, 255, 255, 0.50);
    --white70a: rgba(255, 255, 255, 0.72);
    --accent-color: $accentHex;
    --smart-theme-color: $accentHex;
    --domchat-surface: rgba(255, 255, 255, 0.04);
    --domchat-border: rgba(255, 255, 255, 0.12);
    color-scheme: dark;
  }
  *, *::before, *::after {
    box-sizing: border-box;
  }
  html, body {
    margin: 0;
    padding: 0;
    width: 100%;
    background: transparent !important;
    color: #F2F2F7;
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    font-size: 14.5px;
    line-height: 1.5;
    overflow-x: hidden;
    -webkit-font-smoothing: antialiased;
  }
  #domchat-root {
    width: 100%;
    padding: 4px 0 8px 0;
    word-wrap: break-word;
    overflow-wrap: anywhere;
    overflow-x: hidden;
  }
  #domchat-root * {
    max-width: 100% !important;
  }
  img, svg, video {
    max-width: 100% !important;
    height: auto !important;
  }
  /* Default Domchat Liquid Glass AMOLED look for unstyled <details> unless preset overrides it */
  details {
    background: rgba(255, 255, 255, 0.04);
    border: 1px solid rgba(255, 255, 255, 0.12);
    border-radius: 14px;
    padding: 10px 13px;
    margin: 4px 0;
    color: #F2F2F7;
  }
  details > summary {
    cursor: pointer;
    font-weight: 600;
    list-style: none;
    user-select: none;
    outline: none;
  }
  details > summary::-webkit-details-marker {
    display: none;
  }
  details[open] > summary {
    margin-bottom: 8px;
    padding-bottom: 8px;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
  }
  a {
    color: #93C5FD;
  }
</style>
</head>
<body>
<div id="domchat-root">$sanitizedBody</div>
<script>
  (function() {
    var lastH = 0;
    function measure() {
      var root = document.getElementById('domchat-root');
      if (!root) return;
      var maxBottom = 0;
      var rootTop = root.getBoundingClientRect().top;
      var nodes = root.querySelectorAll('*');
      for (var i = 0; i < nodes.length && i < 400; i++) {
        var r = nodes[i].getBoundingClientRect();
        if (r.height > 0 && (r.bottom - rootTop) > maxBottom) {
          maxBottom = r.bottom - rootTop;
        }
      }
      var h = Math.ceil(Math.max(root.scrollHeight, root.getBoundingClientRect().height, document.body.scrollHeight, maxBottom)) + 8;
      if (h > 0 && Math.abs(h - lastH) >= 1) {
        lastH = h;
        if (window.DomChatHtmlBridge && window.DomChatHtmlBridge.updateHeight) {
          window.DomChatHtmlBridge.updateHeight(h);
        }
      }
    }
    window.__domchatMeasure = measure;
    window.addEventListener('load', measure);
    var imgs = document.querySelectorAll('img');
    for (var j = 0; j < imgs.length; j++) {
      imgs[j].addEventListener('load', measure);
      imgs[j].addEventListener('error', measure);
    }
    if (window.ResizeObserver) {
      new ResizeObserver(measure).observe(document.getElementById('domchat-root'));
    }
    if (window.MutationObserver) {
      new MutationObserver(measure).observe(document.getElementById('domchat-root'), { childList: true, subtree: true, attributes: true });
    }
    document.addEventListener('toggle', measure, true);
    document.addEventListener('click', function() { setTimeout(measure, 40); }, true);
    setTimeout(measure, 30);
    setTimeout(measure, 160);
    setTimeout(measure, 450);
    setTimeout(measure, 1000);
  })();
</script>
</body>
</html>
""".trimIndent()
}
