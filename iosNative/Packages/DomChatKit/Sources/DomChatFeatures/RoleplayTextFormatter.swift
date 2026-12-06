import SwiftUI
import DomChatContracts
import DomChatDesignSystem

public enum TextStyleQuickMode: String, CaseIterable, Identifiable, Sendable {
    case plain = "plain"
    case dialogue = "dialogue"
    case action = "action"
    case code = "code"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .plain: "Plain Text"
        case .dialogue: "Dialogue \"...\""
        case .action: "Action *...*"
        case .code: "Code `...`"
        }
    }

    public var prefix: String {
        switch self {
        case .plain: ""
        case .dialogue: "\""
        case .action: "*"
        case .code: "`"
        }
    }

    public var suffix: String {
        switch self {
        case .plain: ""
        case .dialogue: "\""
        case .action: "*"
        case .code: "`"
        }
    }
}

public struct RoleplayRichTextView: View {
    private let text: String
    private let display: DisplaySetting
    private let palette: DomChatThemePalette
    private let isUser: Bool

    public init(
        text: String,
        display: DisplaySetting,
        palette: DomChatThemePalette,
        isUser: Bool = false
    ) {
        self.text = text
        self.display = display
        self.palette = palette
        self.isUser = isUser
    }

    private var resolvedFont: Font {
        let fontSize = 15.5 * display.fontSizeRatio
        if let name = display.customFontName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .custom(name, size: fontSize)
        }
        return .system(size: fontSize)
    }

    public var body: some View {
        let baseColor: Color = {
            if isUser, let hex = display.customUserTextColorHex, let c = Color(cssHex: hex) {
                return c
            }
            return palette.onSurface
        }()

        if let attributed = try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            Text(applyRoleplayStyling(to: attributed, baseColor: baseColor))
                .font(resolvedFont)
                .lineSpacing(3)
                .textSelection(.enabled)
        } else {
            Text(text)
                .font(resolvedFont)
                .foregroundStyle(baseColor)
                .lineSpacing(3)
                .textSelection(.enabled)
        }
    }

    private func applyRoleplayStyling(to input: AttributedString, baseColor: Color) -> AttributedString {
        var out = input
        out.foregroundColor = baseColor

        let actionColor = display.customActionColorHex.flatMap(Color.init(cssHex:))
            ?? baseColor.opacity(0.68)
        let dialogueColor = display.customDialogueColorHex.flatMap(Color.init(cssHex:))
            ?? palette.primary

        for run in out.runs {
            if let intent = run.inlinePresentationIntent, intent.contains(.emphasized) {
                out[run.range].foregroundColor = actionColor
            }
        }

        // Apply custom RP style delimiter rules safely using character offset bridging
        let plain = String(out.characters)
        for rule in display.rpStyleRules where rule.enabled && !rule.pattern.isEmpty {
            guard let ruleColor = Color(cssHex: rule.colorHex) else { continue }
            let delim = NSRegularExpression.escapedPattern(for: rule.pattern)
            if let regex = try? NSRegularExpression(pattern: "\(delim)([^\\n]+?)\(delim)") {
                let ns = plain as NSString
                for match in regex.matches(in: plain, range: NSRange(location: 0, length: ns.length)) {
                    if let r = Range(match.range, in: plain) {
                        let startOffset = plain.distance(from: plain.startIndex, to: r.lowerBound)
                        let endOffset = plain.distance(from: plain.startIndex, to: r.upperBound)
                        let attrStart = out.characters.index(out.characters.startIndex, offsetBy: startOffset)
                        let attrEnd = out.characters.index(out.characters.startIndex, offsetBy: endOffset)
                        out[attrStart..<attrEnd].foregroundColor = ruleColor
                    }
                }
            }
        }

        // Highlight quoted dialogue spans by iterating AttributedString characters directly (type-safe Swift 6 indices)
        var inQuote = false
        var quoteStart: AttributedString.Index? = nil
        var idx = out.characters.startIndex
        while idx < out.characters.endIndex {
            let ch = out.characters[idx]
            let nextIdx = out.characters.index(after: idx)
            if ch == "\"" || ch == "“" || ch == "”" {
                if !inQuote {
                    inQuote = true
                    quoteStart = idx
                } else if let start = quoteStart {
                    out[start..<nextIdx].foregroundColor = dialogueColor
                    inQuote = false
                    quoteStart = nil
                }
            }
            idx = nextIdx
        }
        return out
    }
}
