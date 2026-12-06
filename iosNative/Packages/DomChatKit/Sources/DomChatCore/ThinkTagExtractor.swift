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

        while !buffer.isEmpty {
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
                if let closeRange = buffer.range(of: closingTag, options: .caseInsensitive) {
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
        let tags = [
            ("<think>", "</think>"),
            ("<thinking>", "</thinking>")
        ]
        var earliest: (Range<String.Index>, String)?
        for (open, close) in tags {
            if let r = text.range(of: open, options: .caseInsensitive) {
                if earliest == nil || r.lowerBound < earliest!.0.lowerBound {
                    earliest = (r, close)
                }
            }
        }
        return earliest
    }

    private func safeEmitCount(in text: String, candidates: [String]) -> Int {
        let maxLen = candidates.map(\.count).max() ?? 10
        let tailLen = min(text.count, maxLen - 1)
        let suffixStart = text.index(text.endIndex, offsetBy: -tailLen)
        // If suffix contains `<`, hold from `<` onward in case a partial tag just started
        if let ltIndex = text[suffixStart...].firstIndex(of: "<") {
            return text.distance(from: text.startIndex, to: ltIndex)
        }
        return text.count
    }
}
