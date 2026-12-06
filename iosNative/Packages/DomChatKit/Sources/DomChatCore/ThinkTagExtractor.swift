import Foundation
import DomChatContracts

/// Incremental state machine extracting `<think>...</think>` or `<thinking>...</thinking>` tags
/// cleanly even when opening/closing tags are split across SSE token chunks.
public struct ThinkTagStreamExtractor: Sendable {
    private enum Mode: Sendable {
        case text
        case thinking(closingTag: String)
    }

    private var buffer: String = ""
    private var mode: Mode = .text

    public init() {}

    public mutating func feed(_ chunk: String) -> [StreamDelta] {
        guard !chunk.isEmpty else { return [] }
        buffer.append(chunk)
        var deltas: [StreamDelta] = []
        var iterations = 0

        while !buffer.isEmpty && iterations < 10_000 {
            iterations += 1
            switch mode {
            case .text:
                if let match = findEarliestOpenTag(in: buffer) {
                    let before = String(buffer[..<match.range.lowerBound])
                    if !before.isEmpty {
                        deltas.append(.text(before))
                    }
                    buffer.removeSubrange(..<match.range.upperBound)
                    mode = .thinking(closingTag: match.closingTag)
                } else {
                    let safeCut = safeEmitCount(in: buffer, candidates: ["<think>", "<thinking>"])
                    if safeCut > 0 {
                        let idx = buffer.index(buffer.startIndex, offsetBy: safeCut)
                        deltas.append(.text(String(buffer[..<idx])))
                        buffer.removeSubrange(..<idx)
                    } else {
                        break
                    }
                }

            case .thinking(let closingTag):
                if let closeRange = findCloseTag(closingTag, in: buffer) {
                    let thought = String(buffer[..<closeRange.lowerBound])
                    if !thought.isEmpty {
                        deltas.append(.reasoning(thought))
                    }
                    buffer.removeSubrange(..<closeRange.upperBound)
                    mode = .text
                } else {
                    let safeCut = safeEmitCount(in: buffer, candidates: [closingTag])
                    if safeCut > 0 {
                        let idx = buffer.index(buffer.startIndex, offsetBy: safeCut)
                        deltas.append(.reasoning(String(buffer[..<idx])))
                        buffer.removeSubrange(..<idx)
                    } else {
                        break
                    }
                }
            }
        }
        return deltas
    }

    public mutating func flush() -> [StreamDelta] {
        guard !buffer.isEmpty else { return [] }
        let trailing = buffer
        buffer.removeAll()
        switch mode {
        case .text:
            return [.text(trailing)]
        case .thinking:
            return [.reasoning(trailing)]
        }
    }

    private func findEarliestOpenTag(in text: String) -> (range: Range<String.Index>, closingTag: String)? {
        let lower = text.lowercased()
        let tags = [
            ("<think>", "</think>"),
            ("<thinking>", "</thinking>")
        ]
        var earliest: (Int, Int, String)?
        for (open, close) in tags {
            if let r = lower.range(of: open) {
                let startOff = lower.distance(from: lower.startIndex, to: r.lowerBound)
                if earliest == nil || startOff < earliest!.0 {
                    earliest = (startOff, open.count, close)
                }
            }
        }
        guard let (startOff, len, close) = earliest,
              let s = text.index(text.startIndex, offsetBy: startOff, limitedBy: text.endIndex),
              let e = text.index(s, offsetBy: len, limitedBy: text.endIndex) else {
            return nil
        }
        return (s..<e, close)
    }

    private func findCloseTag(_ closingTag: String, in text: String) -> Range<String.Index>? {
        let lower = text.lowercased()
        let target = closingTag.lowercased()
        guard let r = lower.range(of: target) else { return nil }
        let startOff = lower.distance(from: lower.startIndex, to: r.lowerBound)
        guard let s = text.index(text.startIndex, offsetBy: startOff, limitedBy: text.endIndex),
              let e = text.index(s, offsetBy: target.count, limitedBy: text.endIndex) else {
            return nil
        }
        return s..<e
    }

    private func safeEmitCount(in text: String, candidates: [String]) -> Int {
        let maxLen = candidates.map(\.count).max() ?? 10
        let count = text.count
        guard count > 0 else { return 0 }
        let tailLen = min(count, max(1, maxLen - 1))
        let dropPrefixCount = count - tailLen
        let suffixStart = text.index(text.startIndex, offsetBy: dropPrefixCount)
        if let ltIndex = text[suffixStart...].firstIndex(of: "<") {
            return text.distance(from: text.startIndex, to: ltIndex)
        }
        return count
    }
}
