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

/// Caches pre-compiled `NSRegularExpression` instances and styled `AttributedString` results
/// so historical chat turns scroll cleanly at 120fps without per-keystroke regex recompilation.
@MainActor
public final class RoleplayAttributedCache {
    public static let shared = RoleplayAttributedCache()

    private final class Box: NSObject {
        let attributed: AttributedString
        init(_ attributed: AttributedString) { self.attributed = attributed }
    }

    private let cache: NSCache<NSString, Box> = {
        let c = NSCache<NSString, Box>()
        c.countLimit = 400
        return c
    }()

    private var compiledRegexes: [String: NSRegularExpression] = [:]

    private init() {}

    public func regex(forDelimiter delimiter: String) -> NSRegularExpression? {
        if let hit = compiledRegexes[delimiter] {
            return hit
        }
        let escaped = NSRegularExpression.escapedPattern(for: delimiter)
        guard let compiled = try? NSRegularExpression(pattern: "\(escaped)([^\\n]+?)\(escaped)") else {
            return nil
        }
        if compiledRegexes.count > 64 {
            compiledRegexes.removeAll()
        }
        compiledRegexes[delimiter] = compiled
        return compiled
    }

    public func styledText(
        for text: String,
        display: DisplaySetting,
        palette: DomChatThemePalette,
        isUser: Bool
    ) -> AttributedString {
        let rulesSig = display.rpStyleRules
            .filter { $0.enabled && !$0.pattern.isEmpty }
            .map { "\($0.pattern):\($0.colorHex)" }
            .joined(separator: "|")
        let key = [
            "\(text.hashValue)",
            "\(text.count)",
            palette.id.rawValue,
            isUser ? "U" : "A",
            display.useSystemFont ? "sys" : (display.customFontName ?? "cus"),
            display.customActionColorHex ?? "",
            display.customDialogueColorHex ?? "",
            display.customUserTextColorHex ?? "",
            rulesSig,
        ].joined(separator: "#")

        if let cached = cache.object(forKey: key as NSString) {
            return cached.attributed
        }

        let plainTextOverrideColor = display.rpStyleRules
            .first(where: { $0.enabled && $0.pattern.trimmingCharacters(in: .whitespaces).lowercased() == "plain" })
            .flatMap { Color(cssHex: $0.colorHex) }

        let baseColor: Color = {
            if isUser, let hex = display.customUserTextColorHex, let c = Color(cssHex: hex) {
                return c
            }
            if let plainTextOverrideColor {
                return plainTextOverrideColor
            }
            return palette.onSurface
        }()

        let parsed: AttributedString
        if let attr = try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            parsed = applyRoleplayStyling(to: attr, baseColor: baseColor, display: display, palette: palette)
        } else {
            var plainAttr = AttributedString(text)
            plainAttr.foregroundColor = baseColor
            parsed = plainAttr
        }

        cache.setObject(Box(parsed), forKey: key as NSString)
        return parsed
    }

    private func applyRoleplayStyling(
        to input: AttributedString,
        baseColor: Color,
        display: DisplaySetting,
        palette: DomChatThemePalette
    ) -> AttributedString {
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

        let plain = String(out.characters)
        for rule in display.rpStyleRules where rule.enabled && !rule.pattern.isEmpty {
            if rule.pattern.trimmingCharacters(in: .whitespaces).lowercased() == "plain" { continue }
            guard let ruleColor = Color(cssHex: rule.colorHex),
                  let regex = regex(forDelimiter: rule.pattern) else { continue }
            let ns = plain as NSString
            for match in regex.matches(in: plain, range: NSRange(location: 0, length: ns.length)) {
                if let r = Range(match.range, in: plain) {
                    let startOffset = plain.distance(from: plain.startIndex, to: r.lowerBound)
                    let endOffset = plain.distance(from: plain.startIndex, to: r.upperBound)
                    if startOffset >= 0 && endOffset <= out.characters.count && startOffset < endOffset {
                        let attrStart = out.characters.index(out.characters.startIndex, offsetBy: startOffset)
                        let attrEnd = out.characters.index(out.characters.startIndex, offsetBy: endOffset)
                        out[attrStart..<attrEnd].foregroundColor = ruleColor
                    }
                }
            }
        }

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

public struct RoleplayRichTextView: View, Equatable {
    private let text: String
    private let display: DisplaySetting
    private let palette: DomChatThemePalette
    private let isUser: Bool

    public nonisolated static func == (lhs: RoleplayRichTextView, rhs: RoleplayRichTextView) -> Bool {
        lhs.text == rhs.text
            && lhs.isUser == rhs.isUser
            && lhs.display.fontSizeRatio == rhs.display.fontSizeRatio
            && lhs.display.useSystemFont == rhs.display.useSystemFont
            && lhs.display.customFontName == rhs.display.customFontName
            && lhs.display.customActionColorHex == rhs.display.customActionColorHex
            && lhs.display.customDialogueColorHex == rhs.display.customDialogueColorHex
            && lhs.display.customUserTextColorHex == rhs.display.customUserTextColorHex
            && lhs.display.typographyLineSpacing == rhs.display.typographyLineSpacing
            && lhs.display.typographyLetterSpacing == rhs.display.typographyLetterSpacing
            && lhs.display.rpStyleRules == rhs.display.rpStyleRules
            && lhs.palette.id == rhs.palette.id
    }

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
        if !display.useSystemFont,
           let name = display.customFontName,
           !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .custom(name, size: fontSize)
        }
        return .system(size: fontSize)
    }

    public var body: some View {
        let styled = RoleplayAttributedCache.shared.styledText(
            for: text,
            display: display,
            palette: palette,
            isUser: isUser
        )
        Text(styled)
            .font(resolvedFont)
            .tracking(display.typographyLetterSpacing * 2.0)
            .lineSpacing(max(0, (display.typographyLineSpacing - 0.85) * 14.0))
            .textSelection(.enabled)
    }
}
