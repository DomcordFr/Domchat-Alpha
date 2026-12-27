import SwiftUI
import UIKit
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

// MARK: - Block-Level Markdown Parser

public enum MarkdownBlock: Equatable, Sendable {
    case paragraph(String)
    case heading(level: Int, text: String)
    case codeBlock(language: String, code: String)
    case blockquote(String)
    case unorderedList([String])
    case orderedList([(Int, String)])
    case table(headers: [String], rows: [[String]])
    case image(alt: String, url: String)
    case horizontalRule

    public static func == (lhs: MarkdownBlock, rhs: MarkdownBlock) -> Bool {
        switch (lhs, rhs) {
        case (.paragraph(let a), .paragraph(let b)): return a == b
        case (.heading(let l1, let t1), .heading(let l2, let t2)): return l1 == l2 && t1 == t2
        case (.codeBlock(let la1, let c1), .codeBlock(let la2, let c2)): return la1 == la2 && c1 == c2
        case (.blockquote(let a), .blockquote(let b)): return a == b
        case (.unorderedList(let a), .unorderedList(let b)): return a == b
        case (.orderedList(let a), .orderedList(let b)):
            return a.count == b.count && zip(a, b).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        case (.table(let h1, let r1), .table(let h2, let r2)): return h1 == h2 && r1 == r2
        case (.image(let a1, let u1), .image(let a2, let u2)): return a1 == a2 && u1 == u2
        case (.horizontalRule, .horizontalRule): return true
        default: return false
        }
    }
}

public enum MarkdownBlockParser {
    /// Strips inline `<think>...</think>` and `<thinking>...</thinking>` tags before display.
    public static func stripThinkTags(_ input: String) -> String {
        guard input.localizedCaseInsensitiveContains("<think") else { return input }
        var output = input
        for tag in ["thinking", "think"] {
            let pattern = "<\(tag)\\b[^>]*>[\\s\\S]*?</\(tag)>"
            if let rx = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                output = rx.stringByReplacingMatches(in: output, range: NSRange(output.startIndex..., in: output), withTemplate: "")
            }
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func parse(_ raw: String) -> [MarkdownBlock] {
        let cleaned = stripThinkTags(raw)
        guard !cleaned.isEmpty else { return [] }

        let lines = cleaned.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var blocks: [MarkdownBlock] = []
        var i = 0
        var paraBuf: [String] = []

        func flushParagraph() {
            let joined = paraBuf.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                blocks.append(.paragraph(joined))
            }
            paraBuf.removeAll()
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // 1. Fenced code block
            if trimmed.hasPrefix("```") {
                flushParagraph()
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                if i < lines.count { i += 1 }
                blocks.append(.codeBlock(language: lang, code: codeLines.joined(separator: "\n")))
                continue
            }

            // 2. Blank line
            if trimmed.isEmpty {
                flushParagraph()
                i += 1
                continue
            }

            // 3. Horizontal rule
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                flushParagraph()
                blocks.append(.horizontalRule)
                i += 1
                continue
            }

            // 4. Standalone image ![alt](url)
            if let imgMatch = parseStandaloneImage(trimmed) {
                flushParagraph()
                blocks.append(.image(alt: imgMatch.alt, url: imgMatch.url))
                i += 1
                continue
            }

            // 5. Heading (# .. ####)
            if let heading = parseHeading(trimmed) {
                flushParagraph()
                blocks.append(.heading(level: heading.level, text: heading.text))
                i += 1
                continue
            }

            // 6. GFM Table (header + separator row)
            if trimmed.contains("|"), i + 1 < lines.count, isTableSeparator(lines[i + 1]) {
                flushParagraph()
                let headers = splitTableRow(trimmed)
                i += 2
                var rows: [[String]] = []
                while i < lines.count {
                    let rowLine = lines[i].trimmingCharacters(in: .whitespaces)
                    if rowLine.isEmpty || !rowLine.contains("|") { break }
                    rows.append(splitTableRow(rowLine))
                    i += 1
                }
                blocks.append(.table(headers: headers, rows: rows))
                continue
            }

            // 7. Blockquote
            if trimmed.hasPrefix(">") {
                flushParagraph()
                var qLines: [String] = []
                while i < lines.count {
                    let ql = lines[i].trimmingCharacters(in: .whitespaces)
                    guard ql.hasPrefix(">") else { break }
                    qLines.append(String(ql.dropFirst()).trimmingCharacters(in: .whitespaces))
                    i += 1
                }
                blocks.append(.blockquote(qLines.joined(separator: "\n")))
                continue
            }

            // 8. Unordered list
            if isUnorderedListItem(trimmed) {
                flushParagraph()
                var items: [String] = []
                while i < lines.count {
                    let ul = lines[i].trimmingCharacters(in: .whitespaces)
                    guard isUnorderedListItem(ul) else { break }
                    items.append(String(ul.dropFirst(2)).trimmingCharacters(in: .whitespaces))
                    i += 1
                }
                blocks.append(.unorderedList(items))
                continue
            }

            // 9. Ordered list
            if let firstOrd = parseOrderedListItem(trimmed) {
                flushParagraph()
                var items: [(Int, String)] = [firstOrd]
                i += 1
                while i < lines.count {
                    let ol = lines[i].trimmingCharacters(in: .whitespaces)
                    guard let nextOrd = parseOrderedListItem(ol) else { break }
                    items.append(nextOrd)
                    i += 1
                }
                blocks.append(.orderedList(items))
                continue
            }

            paraBuf.append(line)
            i += 1
        }
        flushParagraph()
        return blocks
    }

    private static func parseHeading(_ line: String) -> (level: Int, text: String)? {
        var level = 0
        for ch in line {
            if ch == "#" { level += 1 } else { break }
        }
        guard (1...6).contains(level), line.count > level else { return nil }
        let after = line.index(line.startIndex, offsetBy: level)
        guard line[after] == " " else { return nil }
        return (level, String(line[after...]).trimmingCharacters(in: .whitespaces))
    }

    private static func isUnorderedListItem(_ line: String) -> Bool {
        line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ")
    }

    private static func parseOrderedListItem(_ line: String) -> (Int, String)? {
        guard let dot = line.firstIndex(of: "."),
              let num = Int(line[..<dot]),
              dot < line.endIndex else { return nil }
        let after = line.index(after: dot)
        guard after < line.endIndex, line[after] == " " else { return nil }
        return (num, String(line[after...]).trimmingCharacters(in: .whitespaces))
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.contains("-") && t.contains("|") else { return false }
        let allowed = CharacterSet(charactersIn: "|-: ")
        return t.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") { s.removeLast() }
        return s.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func parseStandaloneImage(_ line: String) -> (alt: String, url: String)? {
        guard line.hasPrefix("!["),
              let closeBracket = line.firstIndex(of: "]"),
              closeBracket < line.endIndex else { return nil }
        let afterBracket = line.index(after: closeBracket)
        guard afterBracket < line.endIndex, line[afterBracket] == "(", line.hasSuffix(")") else { return nil }
        let alt = String(line[line.index(line.startIndex, offsetBy: 2)..<closeBracket])
        let urlStart = line.index(after: afterBracket)
        let urlEnd = line.index(before: line.endIndex)
        guard urlStart <= urlEnd else { return nil }
        let url = String(line[urlStart..<urlEnd]).trimmingCharacters(in: .whitespaces)
        return url.isEmpty ? nil : (alt, url)
    }
}

// MARK: - Rich Roleplay Attributed Cache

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
            palette.isDark ? "D" : "L",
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

        var emphasizedRanges: [Range<AttributedString.Index>] = []
        for run in out.runs {
            if let intent = run.inlinePresentationIntent, intent.contains(.emphasized) {
                out[run.range].foregroundColor = actionColor
                emphasizedRanges.append(run.range)
            }
            if let intent = run.inlinePresentationIntent, intent.contains(.code) {
                out[run.range].backgroundColor = (palette.isDark ? Color.white : Color.black).opacity(0.10)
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

        // Apply dialogue quote highlight without clobbering inner italicized *action* spans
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
        // Re-apply inner emphasized action color so nested *action* inside quotes keeps crisp contrast
        for r in emphasizedRanges {
            out[r].foregroundColor = actionColor
        }
        return out
    }
}

// MARK: - Block Markdown + Code Block View

public struct RoleplayRichTextView: View, Equatable {
    private let text: String
    private let display: DisplaySetting
    private let palette: DomChatThemePalette
    private let isUser: Bool
    private let isStreaming: Bool
    private let messageId: String?

    public nonisolated static func == (lhs: RoleplayRichTextView, rhs: RoleplayRichTextView) -> Bool {
        lhs.text == rhs.text
            && lhs.isUser == rhs.isUser
            && lhs.isStreaming == rhs.isStreaming
            && lhs.messageId == rhs.messageId
            && lhs.display.fontSizeRatio == rhs.display.fontSizeRatio
            && lhs.display.useSystemFont == rhs.display.useSystemFont
            && lhs.display.customFontName == rhs.display.customFontName
            && lhs.display.customActionColorHex == rhs.display.customActionColorHex
            && lhs.display.customDialogueColorHex == rhs.display.customDialogueColorHex
            && lhs.display.customUserTextColorHex == rhs.display.customUserTextColorHex
            && lhs.display.typographyLineSpacing == rhs.display.typographyLineSpacing
            && lhs.display.typographyLetterSpacing == rhs.display.typographyLetterSpacing
            && lhs.display.codeBlockWordWrap == rhs.display.codeBlockWordWrap
            && lhs.display.codeBlockAutoCollapse == rhs.display.codeBlockAutoCollapse
            && lhs.display.streamingContinuousFluid == rhs.display.streamingContinuousFluid
            && lhs.display.streamingFadeDurationMs == rhs.display.streamingFadeDurationMs
            && lhs.display.streamingFadeOpacity == rhs.display.streamingFadeOpacity
            && lhs.display.rpStyleRules == rhs.display.rpStyleRules
            && lhs.palette.id == rhs.palette.id
            && lhs.palette.isDark == rhs.palette.isDark
    }

    public init(
        text: String,
        display: DisplaySetting,
        palette: DomChatThemePalette,
        isUser: Bool = false,
        isStreaming: Bool = false,
        messageId: String? = nil
    ) {
        self.text = text
        self.display = display
        self.palette = palette
        self.isUser = isUser
        self.isStreaming = isStreaming
        self.messageId = messageId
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
        if let messageId, (isStreaming || !display.streamingContinuousFluid) {
            StreamingRoleplayRevealView(
                messageId: messageId,
                rawText: text,
                isStreaming: isStreaming,
                display: display,
                palette: palette,
                isUser: isUser
            ) { visibleText, settleAlpha in
                renderBlocks(visibleText, settleAlpha: settleAlpha)
            }
        } else {
            renderBlocks(text, settleAlpha: 1.0)
        }
    }

    private func renderBlocks(_ content: String, settleAlpha: Double) -> some View {
        let blocks = MarkdownBlockParser.parse(content)
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { idx, block in
                let isLast = idx == blocks.count - 1
                blockView(block)
                    .opacity(isLast ? settleAlpha : 1.0)
            }
        }
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .paragraph(let para):
            inlineText(para)

        case .heading(let level, let headingText):
            let baseSize: CGFloat = switch level {
            case 1: 22
            case 2: 19
            case 3: 17
            default: 15.5
            }
            Text(RoleplayAttributedCache.shared.styledText(for: headingText, display: display, palette: palette, isUser: isUser))
                .font(.system(size: baseSize * display.fontSizeRatio, weight: .bold))
                .foregroundStyle(palette.onSurface)
                .padding(.top, level <= 2 ? 4 : 2)
                .textSelection(.enabled)

        case .codeBlock(let lang, let code):
            DomChatCodeBlockCard(
                language: lang,
                code: code,
                display: display,
                palette: palette
            )

        case .blockquote(let quote):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(palette.primary.opacity(0.65))
                    .frame(width: 3)
                inlineText(quote)
                    .opacity(0.88)
            }
            .padding(.vertical, 2)

        case .unorderedList(let items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: 7) {
                        Text("•")
                            .font(resolvedFont.weight(.bold))
                            .foregroundStyle(palette.onSurfaceVariant)
                        inlineText(item)
                    }
                }
            }

        case .orderedList(let items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, pair in
                    HStack(alignment: .top, spacing: 7) {
                        Text("\(pair.0).")
                            .font(resolvedFont.monospacedDigit().weight(.semibold))
                            .foregroundStyle(palette.onSurfaceVariant)
                        inlineText(pair.1)
                    }
                }
            }

        case .table(let headers, let rows):
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        ForEach(Array(headers.enumerated()), id: \.offset) { _, h in
                            Text(h)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(palette.onSurface)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .frame(minWidth: 84, alignment: .leading)
                        }
                    }
                    .background(palette.surfaceContainerHigh)

                    ForEach(Array(rows.enumerated()), id: \.offset) { rIdx, row in
                        Rectangle().fill(palette.outlineVariant.opacity(0.5)).frame(height: 0.5)
                        HStack(spacing: 0) {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                Text(cell)
                                    .font(.caption)
                                    .foregroundStyle(palette.onSurface.opacity(0.9))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .frame(minWidth: 84, alignment: .leading)
                            }
                        }
                        .background(rIdx % 2 == 1 ? palette.surfaceContainerHigh.opacity(0.35) : Color.clear)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(palette.outlineVariant.opacity(0.7), lineWidth: 0.6)
                )
            }

        case .image(let alt, let url):
            VStack(alignment: .leading, spacing: 4) {
                DomChatLocalImageView(pathOrURL: url, maxPixelDimension: 840, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                if !alt.isEmpty {
                    Text(alt)
                        .font(.caption2)
                        .foregroundStyle(palette.onSurfaceVariant)
                }
            }

        case .horizontalRule:
            Rectangle()
                .fill(palette.outlineVariant.opacity(0.7))
                .frame(height: 0.8)
                .padding(.vertical, 4)
        }
    }

    private func inlineText(_ value: String) -> some View {
        let styled = RoleplayAttributedCache.shared.styledText(
            for: value,
            display: display,
            palette: palette,
            isUser: isUser
        )
        return Text(styled)
            .font(resolvedFont)
            .tracking(display.typographyLetterSpacing * 2.0)
            .lineSpacing(max(0, (display.typographyLineSpacing - 0.85) * 14.0))
            .textSelection(.enabled)
    }
}

// MARK: - Streaming Text Presentation Engine (Matches Android `Markdown.kt:1340-1718`)

private enum StreamingRevealConstants {
    static let initialBufferMs: Double = 64
    static let smoothingWindowMs: Double = 220
    static let catchUpAfterMs: Double = 420
    static let settleMaxMs: Double = 360
    static let starvedRevealMs: Double = 180
    static let minCharsPerSec: Double = 18
    static let defaultCharsPerSec: Double = 44
    static let maxCharsPerSec: Double = 220
    static let rateKeepWeight: Double = 0.82
    static let accelTimeConstantMs: Double = 140
    static let decelTimeConstantMs: Double = 620
    static let stallGraceMs: Double = 140
    static let stallDecelMs: Double = 900
    static let stallMinMultiplier: Double = 0.18
    static let tinyPendingLength: Int = 6
    static let shortWordLength: Int = 7
    static let mediumWordLength: Int = 10
    static let longWordLength: Int = 12
    static let boundaryLookahead: Int = 3
    static let boundaryBacktrack: Int = 2
}

private final class StreamingPresentationEngine {
    var speedScale: Double
    var continuousFlow: Bool
    var maxSettleDurationMs: Double
    private(set) var rawContent: String
    private(set) var displayContent: String
    private(set) var isDrainingFinish = false
    private(set) var smoothedCharsPerSecond: Double
    private var currentRevealCharsPerSecond: Double
    private var lastRawUpdateMs: Double
    private var firstPendingSinceMs: Double = 0
    private var revealCarry: Double = 0
    private var lastRevealMs: Double
    private var lastStepMs: Double

    init(
        initialContent: String,
        startEmpty: Bool,
        nowMs: Double,
        speedScale: Double,
        continuousFlow: Bool,
        maxSettleDurationMs: Double
    ) {
        let clampedSpeed = max(0.35, min(3.0, speedScale))
        self.speedScale = clampedSpeed
        self.continuousFlow = continuousFlow
        self.maxSettleDurationMs = max(120, min(900, maxSettleDurationMs))
        self.rawContent = initialContent
        self.displayContent = startEmpty ? "" : initialContent
        let baseRate = StreamingRevealConstants.defaultCharsPerSec * clampedSpeed
        self.smoothedCharsPerSecond = baseRate
        self.currentRevealCharsPerSecond = baseRate
        self.lastRawUpdateMs = nowMs
        self.lastRevealMs = nowMs
        self.lastStepMs = nowMs
        if startEmpty && !initialContent.isEmpty {
            self.firstPendingSinceMs = nowMs
        }
    }

    var isCaughtUp: Bool { displayContent == rawContent }

    var settleAlpha: Double {
        guard !isCaughtUp || (lastStepMs - lastRevealMs) < maxSettleDurationMs else { return 1.0 }
        let elapsed = max(0, lastStepMs - lastRevealMs)
        let progress = min(1.0, elapsed / maxSettleDurationMs)
        let eased = progress * progress * (3.0 - 2.0 * progress)
        return 0.62 + 0.38 * eased
    }

    func acceptRaw(_ nextRaw: String, nowMs: Double, isStreaming: Bool) {
        isDrainingFinish = !isStreaming && displayContent.count < nextRaw.count
        guard nextRaw != rawContent else { return }

        if !nextRaw.hasPrefix(displayContent) {
            snap(to: nextRaw, nowMs: nowMs)
            return
        }

        if nextRaw.count > rawContent.count && nextRaw.hasPrefix(rawContent) {
            let elapsedMs = max(1.0, nowMs - lastRawUpdateMs)
            let appended = nextRaw.count - rawContent.count
            let instantRate = Double(appended) * 1000.0 / elapsedMs
            let target = min(StreamingRevealConstants.maxCharsPerSec, max(StreamingRevealConstants.minCharsPerSec, instantRate))
            smoothedCharsPerSecond = min(
                StreamingRevealConstants.maxCharsPerSec,
                max(
                    StreamingRevealConstants.minCharsPerSec,
                    smoothedCharsPerSecond * StreamingRevealConstants.rateKeepWeight + target * (1.0 - StreamingRevealConstants.rateKeepWeight)
                )
            )
            if firstPendingSinceMs == 0 && displayContent.count < nextRaw.count {
                firstPendingSinceMs = nowMs
            }
        }
        rawContent = nextRaw
        lastRawUpdateMs = nowMs
    }

    func step(nowMs: Double, isStreaming: Bool) -> Bool {
        let elapsedMs = max(1.0, min(64.0, nowMs - lastStepMs))
        lastStepMs = nowMs
        isDrainingFinish = !isStreaming && displayContent.count < rawContent.count

        if displayContent == rawContent {
            firstPendingSinceMs = 0
            revealCarry = 0
            currentRevealCharsPerSecond = approach(
                currentRevealCharsPerSecond,
                target: 0,
                elapsedMs: elapsedMs,
                timeConstantMs: StreamingRevealConstants.decelTimeConstantMs
            )
            return false
        }

        let pendingLength = rawContent.count - displayContent.count
        let pendingAgeMs = firstPendingSinceMs == 0 ? 0 : (nowMs - firstPendingSinceMs)
        if !isDrainingFinish && pendingAgeMs < StreamingRevealConstants.initialBufferMs && pendingLength < StreamingRevealConstants.tinyPendingLength {
            return false
        }

        let minChars = max(2.5, StreamingRevealConstants.minCharsPerSec * speedScale)
        let maxChars = max(minChars * 1.5, StreamingRevealConstants.maxCharsPerSec * speedScale)
        let pacedRate = min(maxChars, max(minChars, smoothedCharsPerSecond * speedScale))
        let backlogMs = Double(pendingLength) * 1000.0 / max(1.0, pacedRate)
        let catchUpMultiplier: Double
        if isDrainingFinish {
            catchUpMultiplier = max(1.4, min(3.2, Double(pendingLength) / (2.2 * minChars)))
        } else if speedScale < 0.65 {
            catchUpMultiplier = 1.0
        } else if pendingLength > 250 {
            catchUpMultiplier = max(1.0, min(2.0, Double(pendingLength) / (3.5 * minChars)))
        } else if backlogMs <= StreamingRevealConstants.catchUpAfterMs {
            catchUpMultiplier = 1.0
        } else {
            catchUpMultiplier = max(1.0, min(1.35, backlogMs / StreamingRevealConstants.smoothingWindowMs))
        }
        let baseRevealChars = min(maxChars * 1.2, max(minChars, pacedRate * catchUpMultiplier))

        let stalledMs = isDrainingFinish ? 0 : max(0, nowMs - lastRawUpdateMs - StreamingRevealConstants.stallGraceMs)
        let stallProgress = min(1.0, stalledMs / StreamingRevealConstants.stallDecelMs)
        let stallEase = stallProgress * stallProgress * (3.0 - 2.0 * stallProgress)
        let targetRate = baseRevealChars * (1.0 - (1.0 - StreamingRevealConstants.stallMinMultiplier) * stallEase)
        currentRevealCharsPerSecond = min(
            maxChars * 1.5,
            max(
                minChars * StreamingRevealConstants.stallMinMultiplier,
                approach(
                    currentRevealCharsPerSecond,
                    target: targetRate,
                    elapsedMs: elapsedMs,
                    timeConstantMs: targetRate > currentRevealCharsPerSecond
                        ? StreamingRevealConstants.accelTimeConstantMs
                        : StreamingRevealConstants.decelTimeConstantMs
                )
            )
        )

        revealCarry += currentRevealCharsPerSecond * elapsedMs / 1000.0
        let budget = min(pendingLength, Int(floor(revealCarry)))
        let starvedTimeout = min(1000.0, max(180.0, StreamingRevealConstants.starvedRevealMs / max(0.35, speedScale)))
        let starved = (nowMs - lastRevealMs) >= starvedTimeout
        if budget <= 0 && !starved { return false }

        let startIdx = rawContent.index(rawContent.startIndex, offsetBy: displayContent.count)
        let pending = String(rawContent[startIdx...])
        let count = chooseRevealCount(pending: pending, budget: max(starved ? 1 : 0, budget), starved: starved)
        if count <= 0 { return false }

        let newEnd = rawContent.index(startIdx, offsetBy: min(pending.count, count))
        displayContent = String(rawContent[..<newEnd])
        revealCarry = max(0, revealCarry - Double(count))
        lastRevealMs = nowMs
        if displayContent == rawContent {
            firstPendingSinceMs = 0
        }
        return true
    }

    func snap(to content: String, nowMs: Double) {
        rawContent = content
        displayContent = content
        firstPendingSinceMs = 0
        revealCarry = 0
        isDrainingFinish = false
        lastRawUpdateMs = nowMs
        lastRevealMs = nowMs
        lastStepMs = nowMs
        currentRevealCharsPerSecond = StreamingRevealConstants.defaultCharsPerSec * speedScale
    }

    private func approach(_ current: Double, target: Double, elapsedMs: Double, timeConstantMs: Double) -> Double {
        guard timeConstantMs > 0 else { return target }
        let progress = min(1.0, max(1.0, elapsedMs) / timeConstantMs)
        return current + (target - current) * progress
    }

    private func chooseRevealCount(pending: String, budget: Int, starved: Bool) -> Int {
        guard !pending.isEmpty && budget > 0 else { return 0 }
        if budget >= pending.count { return pending.count }
        if continuousFlow { return max(1, min(pending.count, budget)) }

        let chars = Array(pending)
        let capped = max(1, min(chars.count, budget))
        if chars[capped - 1].isWhitespace { return capped }

        let prevBoundary = (1...capped).reversed().first(where: { isBoundary(chars[$0 - 1]) }) ?? 0
        if prevBoundary > 0 && prevBoundary >= capped - StreamingRevealConstants.boundaryBacktrack {
            return prevBoundary
        }

        let nextBoundary = (capped...chars.count).first(where: { isBoundary(chars[$0 - 1]) }) ?? 0
        if nextBoundary >= 1 && nextBoundary <= capped + StreamingRevealConstants.boundaryLookahead && nextBoundary <= chars.count {
            return nextBoundary
        }

        let firstWordEnd = chars.firstIndex(where: { !isWordChar($0) }) ?? chars.count
        if firstWordEnd <= StreamingRevealConstants.shortWordLength && !starved { return 0 }
        if firstWordEnd <= StreamingRevealConstants.mediumWordLength && capped >= firstWordEnd - StreamingRevealConstants.boundaryLookahead {
            return firstWordEnd
        }
        if firstWordEnd > StreamingRevealConstants.longWordLength || starved { return capped }
        return 0
    }

    private func isWordChar(_ ch: Character) -> Bool {
        ch.isLetter || ch.isNumber || ch == "_" || ch == "-" || ch == "'"
    }

    private func isBoundary(_ ch: Character) -> Bool {
        ch.isWhitespace || ".,;:!?)]}\"'" .contains(ch)
    }
}

private struct StreamingRoleplayRevealView<Content: View>: View {
    let messageId: String
    let rawText: String
    let isStreaming: Bool
    let display: DisplaySetting
    let palette: DomChatThemePalette
    let isUser: Bool
    @ViewBuilder let content: (String, Double) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var engine: StreamingPresentationEngine
    @State private var tick: Int = 0

    init(
        messageId: String,
        rawText: String,
        isStreaming: Bool,
        display: DisplaySetting,
        palette: DomChatThemePalette,
        isUser: Bool,
        @ViewBuilder content: @escaping (String, Double) -> Content
    ) {
        self.messageId = messageId
        self.rawText = rawText
        self.isStreaming = isStreaming
        self.display = display
        self.palette = palette
        self.isUser = isUser
        self.content = content
        let nowMs = ProcessInfo.processInfo.systemUptime * 1000.0
        let shouldStartEmpty = isStreaming && !DomChatMessageRevealPlayed.hasPlayed(messageId)
        self._engine = State(
            initialValue: StreamingPresentationEngine(
                initialContent: rawText,
                startEmpty: shouldStartEmpty,
                nowMs: nowMs,
                speedScale: display.animationSpeedMultiplier,
                continuousFlow: display.streamingContinuousFluid,
                maxSettleDurationMs: Double(max(180, display.streamingFadeDurationMs))
            )
        )
    }

    var body: some View {
        let shouldAnimate = !reduceMotion && (isStreaming || !engine.isCaughtUp)
        Group {
            if shouldAnimate {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                    let _ = tick
                    let _ = context.date
                    content(engine.displayContent, engine.settleAlpha)
                        .onChange(of: context.date) { _, _ in
                            let nowMs = ProcessInfo.processInfo.systemUptime * 1000.0
                            engine.speedScale = display.animationSpeedMultiplier
                            engine.continuousFlow = display.streamingContinuousFluid
                            engine.acceptRaw(rawText, nowMs: nowMs, isStreaming: isStreaming)
                            if engine.step(nowMs: nowMs, isStreaming: isStreaming) {
                                tick &+= 1
                            }
                            if !isStreaming && engine.isCaughtUp {
                                _ = DomChatMessageRevealPlayed.markIfNew(messageId)
                            }
                        }
                }
            } else {
                content(rawText, 1.0)
            }
        }
        .onChange(of: rawText) { _, next in
            let nowMs = ProcessInfo.processInfo.systemUptime * 1000.0
            if reduceMotion {
                engine.snap(to: next, nowMs: nowMs)
            } else {
                engine.acceptRaw(next, nowMs: nowMs, isStreaming: isStreaming)
            }
            tick &+= 1
        }
        .onChange(of: isStreaming) { _, streaming in
            if !streaming && engine.isCaughtUp {
                _ = DomChatMessageRevealPlayed.markIfNew(messageId)
            }
            tick &+= 1
        }
    }
}

private struct DomChatCodeBlockCard: View {
    let language: String
    let code: String
    let display: DisplaySetting
    let palette: DomChatThemePalette

    @State private var collapsed: Bool
    @State private var copied = false

    init(language: String, code: String, display: DisplaySetting, palette: DomChatThemePalette) {
        self.language = language
        self.code = code
        self.display = display
        self.palette = palette
        self._collapsed = State(initialValue: display.codeBlockAutoCollapse)
    }

    private var monoFont: Font {
        let size = max(11.5, 13.0 * display.fontSizeRatio)
        for candidate in ["GeistMono-Regular", "SFMono-Regular", "GoogleSansCode-Regular"] {
            if UIFont(name: candidate, size: size) != nil {
                return .custom(candidate, size: size)
            }
        }
        return .system(size: size, design: .monospaced)
    }

    var body: some View {
        let dark = palette.isDark
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(language.isEmpty ? "text" : language.lowercased())
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.onSurfaceVariant)

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                        collapsed.toggle()
                    }
                } label: {
                    Image(systemName: collapsed ? "chevron.down" : "chevron.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.onSurfaceVariant)
                }
                .buttonStyle(.plain)

                Button {
                    UIPasteboard.general.string = code
                    copied = true
                    DomChatToastCenter.shared.show("Copied code", style: .success, duration: .seconds(2.0))
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.5))
                        copied = false
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        Text(copied ? "Copied" : "Copy")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(copied ? Color(rgbHex: 0x34D399) : palette.onSurfaceVariant)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(dark ? Color.black : Color.black.opacity(0.05))
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08))
                    .frame(height: 0.5)
            }

            if !collapsed {
                let codeText = Text(code)
                    .font(monoFont)
                    .foregroundStyle(dark ? Color(rgbHex: 0xE6EDF3) : Color(rgbHex: 0x24292F))
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if display.codeBlockWordWrap {
                    codeText
                } else {
                    ScrollView(.horizontal, showsIndicators: true) {
                        codeText
                    }
                }
            }
        }
        .background(dark ? Color(rgbHex: 0x090A0E) : Color(rgbHex: 0xF6F8FA))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(dark ? Color.white.opacity(0.09) : Color.black.opacity(0.10), lineWidth: 0.5)
        )
    }
}
