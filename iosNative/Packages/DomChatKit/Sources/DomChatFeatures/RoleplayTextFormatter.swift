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

    public var body: some View {
        let baseColor: Color = {
            if isUser, let hex = display.customUserTextColorHex, let c = Color(cssHex: hex) {
                return c
            }
            return palette.onSurface
        }()

        let fontSize = 15.5 * display.fontSizeRatio
        if let attributed = try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            Text(applyRoleplayStyling(to: attributed, baseColor: baseColor))
                .font(.system(size: fontSize))
                .lineSpacing(3)
                .textSelection(.enabled)
        } else {
            Text(text)
                .font(.system(size: fontSize))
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

        // Highlight quoted dialogue spans outside code spans
        let plain = String(out.characters)
        var inQuote = false
        var quoteStart: String.Index? = nil
        var idx = plain.startIndex
        while idx < plain.endIndex {
            let ch = plain[idx]
            if ch == "\"" || ch == "“" || ch == "”" {
                if !inQuote {
                    inQuote = true
                    quoteStart = idx
                } else if let start = quoteStart {
                    let end = plain.index(after: idx)
                    if let attrStart = AttributedString.Index(start, within: out),
                       let attrEnd = AttributedString.Index(end, within: out) {
                        out[attrStart..<attrEnd].foregroundColor = dialogueColor
                    }
                    inQuote = false
                    quoteStart = nil
                }
            }
            idx = plain.index(after: idx)
        }
        return out
    }
}
