import Foundation
import DomChatContracts

/// Supports DomChat Lorebook JSON, Tavern CharacterBook, Chub V2 character_book,
/// and SillyTavern World Info JSON formats, plus live keyword/selective-logic scanning.
public final class LorebookEngine: LorebookCodecProtocol, Sendable {
    public init() {}

    public func parseLorebook(data: Data, fileName: String? = nil) throws -> Lorebook {
        let raw = (String(data: data, encoding: .utf8) ?? "").removingBOM()
        guard let cleanData = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: cleanData) as? [String: Any] else {
            throw CodecError.invalidJSON("Lorebook file must be valid JSON.")
        }

        // 1. DomChat native format: { format: "domchat"|"lastchat", lorebook: { ... } }
        if let inner = obj["lorebook"] as? [String: Any] {
            return parseDomChatLorebookDict(inner, fallbackName: fallbackName(from: fileName))
        }

        // 2. Chub/Tavern V2 character card containing character_book
        if let dataObj = obj["data"] as? [String: Any], let charBook = dataObj["character_book"] as? [String: Any] {
            return parseTavernBookDict(charBook, fallbackName: (dataObj["name"] as? String) ?? fallbackName(from: fileName))
        }
        if let charBook = obj["character_book"] as? [String: Any] {
            return parseTavernBookDict(charBook, fallbackName: (obj["name"] as? String) ?? fallbackName(from: fileName))
        }

        // 3. Tavern CharacterBook (entries is array)
        if let entriesArr = obj["entries"] as? [[String: Any]] {
            return parseTavernEntriesArray(
                entriesArr,
                name: (obj["name"] as? String) ?? fallbackName(from: fileName),
                description: (obj["description"] as? String) ?? ""
            )
        }

        // 4. SillyTavern World Info (entries is dictionary keyed by string IDs "0", "1", ...)
        if let entriesMap = obj["entries"] as? [String: Any] {
            let entryList = entriesMap
                .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
                .compactMap { $0.value as? [String: Any] }
            return parseSillyTavernWorldInfo(
                entryList,
                name: (obj["name"] as? String) ?? fallbackName(from: fileName),
                description: (obj["description"] as? String) ?? ""
            )
        }

        throw CodecError.invalidJSON("Unrecognized Lorebook / World Info format.")
    }

    public func exportLorebookJSON(_ lorebook: Lorebook) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let wrapper: [String: Lorebook] = ["lorebook": lorebook]
        let data = try encoder.encode(wrapper)
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    public func parseTavernBookDict(_ dict: [String: Any], fallbackName: String) -> Lorebook {
        let name = ((dict["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? fallbackName
        let desc = (dict["description"] as? String) ?? ""
        if let arr = dict["entries"] as? [[String: Any]] {
            return parseTavernEntriesArray(arr, name: name, description: desc)
        }
        if let map = dict["entries"] as? [String: Any] {
            let list = map.sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }.compactMap { $0.value as? [String: Any] }
            return parseSillyTavernWorldInfo(list, name: name, description: desc)
        }
        return Lorebook(name: name, description: desc)
    }

    // MARK: - Live Context Scanning

    public static func selectTriggeredEntries(
        lorebooks: [Lorebook],
        messages: [ChatMessage],
        tokenBudget: Int
    ) -> [LorebookEntry] {
        let activeEntries = lorebooks
            .filter(\.enabled)
            .flatMap { $0.entries.filter(\.enabled) }
        guard !activeEntries.isEmpty else { return [] }

        var triggered: [LorebookEntry] = []
        for entry in activeEntries {
            if entry.delay > 0 && messages.count < entry.delay { continue }
            if entry.probability < 100 && Int.random(in: 1...100) > entry.probability { continue }

            let depth = max(1, entry.scanDepth)
            let scanWindow = messages.suffix(depth).map(\.plainText).joined(separator: "\n")

            let matches: Bool = switch entry.activationType {
            case .always:
                true
            case .rag:
                matchesPrimaryAndSecondary(entry: entry, text: scanWindow)
            case .keywords:
                matchesPrimaryAndSecondary(entry: entry, text: scanWindow)
            }

            if matches {
                triggered.append(entry)
            }
        }

        let sorted = triggered.sorted { $0.insertionOrder < $1.insertionOrder }
        var usedTokens = 0
        var budgeted: [LorebookEntry] = []
        for entry in sorted {
            let cost = ContextBudgetCalculator.estimateTokens(entry.prompt)
            if tokenBudget > 0 && usedTokens + cost > tokenBudget && !budgeted.isEmpty {
                break
            }
            usedTokens += cost
            budgeted.append(entry)
        }
        return budgeted
    }

    private static func matchesPrimaryAndSecondary(entry: LorebookEntry, text: String) -> Bool {
        let primaryHit = entry.keywords.contains { kw in
            matchesSingleKeyword(kw, in: text, entry: entry)
        }
        guard primaryHit else { return false }

        let secondary = entry.secondaryKeywords.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !secondary.isEmpty else { return true }

        let hits = secondary.filter { matchesSingleKeyword($0, in: text, entry: entry) }.count
        switch entry.selectiveLogic {
        case .andAny: return hits >= 1
        case .andAll: return hits == secondary.count
        case .notAll: return hits < secondary.count
        case .notAny: return hits == 0
        }
    }

    private static func matchesSingleKeyword(_ raw: String, in text: String, entry: LorebookEntry) -> Bool {
        let kw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kw.isEmpty else { return false }
        if entry.useRegex {
            let opts: NSRegularExpression.Options = entry.caseSensitive ? [] : [.caseInsensitive]
            guard let regex = try? NSRegularExpression(pattern: kw, options: opts) else { return false }
            let range = NSRange(text.startIndex..., in: text)
            return regex.firstMatch(in: text, range: range) != nil
        }
        if entry.matchWholeWords {
            let opts: NSRegularExpression.Options = entry.caseSensitive ? [] : [.caseInsensitive]
            let escaped = NSRegularExpression.escapedPattern(for: kw)
            guard let regex = try? NSRegularExpression(pattern: "\\b\(escaped)\\b", options: opts) else { return false }
            let range = NSRange(text.startIndex..., in: text)
            return regex.firstMatch(in: text, range: range) != nil
        }
        return entry.caseSensitive ? text.contains(kw) : text.localizedCaseInsensitiveContains(kw)
    }

    // MARK: - Format Parsers

    private func parseDomChatLorebookDict(_ dict: [String: Any], fallbackName: String) -> Lorebook {
        if let data = try? JSONSerialization.data(withJSONObject: dict) {
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .millisecondsSince1970
            if let decoded = try? dec.decode(Lorebook.self, from: data) {
                return decoded
            }
        }
        return parseTavernBookDict(dict, fallbackName: fallbackName)
    }

    private func parseTavernEntriesArray(_ arr: [[String: Any]], name: String, description: String) -> Lorebook {
        let entries = arr.map { parseEntryDict($0) }
        return Lorebook(name: name, description: description, entries: entries)
    }

    private func parseSillyTavernWorldInfo(_ arr: [[String: Any]], name: String, description: String) -> Lorebook {
        let entries = arr.map { parseEntryDict($0) }
        return Lorebook(name: name, description: description, entries: entries)
    }

    private func parseEntryDict(_ obj: [String: Any]) -> LorebookEntry {
        let name = (obj["comment"] as? String) ?? (obj["name"] as? String) ?? ""
        let prompt = (obj["content"] as? String) ?? (obj["prompt"] as? String) ?? ""
        let disabled = (obj["disable"] as? Bool) ?? (obj["disabled"] as? Bool) ?? false
        let enabled = (obj["enabled"] as? Bool) ?? !disabled
        let isConstant = (obj["constant"] as? Bool) ?? false
        let keywords = parseKeywords(obj["key"] ?? obj["keys"] ?? obj["keywords"])
        let secondary = parseKeywords(obj["keysecondary"] ?? obj["secondary_keys"] ?? obj["secondaryKeywords"])
        let selRaw = (obj["selectiveLogic"] as? NSNumber)?.intValue ?? 0
        let logic: LorebookSelectiveLogic = switch selRaw {
        case 1: .notAll
        case 2: .notAny
        case 3: .andAll
        default: .andAny
        }
        let posVal = (obj["position"] as? NSNumber)?.intValue ?? (obj["position"] as? String == "before_char" ? 0 : 1)
        let pos: LorebookInjectionPosition = posVal == 0 ? .beforeSystem : (posVal == 4 ? .atDepth : .afterSystem)

        return LorebookEntry(
            name: name.isEmpty ? (keywords.first ?? "Entry") : name,
            prompt: prompt,
            enabled: enabled,
            activationType: isConstant ? .always : .keywords,
            keywords: keywords,
            secondaryKeywords: secondary,
            selectiveLogic: logic,
            caseSensitive: (obj["caseSensitive"] as? Bool) ?? (obj["case_sensitive"] as? Bool) ?? false,
            matchWholeWords: (obj["matchWholeWords"] as? Bool) ?? false,
            useRegex: (obj["useRegex"] as? Bool) ?? false,
            scanDepth: (obj["scanDepth"] as? NSNumber)?.intValue ?? 10,
            insertionOrder: (obj["order"] as? NSNumber)?.intValue ?? (obj["insertion_order"] as? NSNumber)?.intValue ?? 100,
            injectionPosition: pos,
            depth: (obj["depth"] as? NSNumber)?.intValue ?? 4,
            probability: (obj["probability"] as? NSNumber)?.intValue ?? 100,
            delay: (obj["delay"] as? NSNumber)?.intValue ?? 0
        )
    }

    private func parseKeywords(_ raw: Any?) -> [String] {
        if let arr = raw as? [String] {
            return arr.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        }
        if let str = raw as? String {
            return str.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        }
        return []
    }

    private func fallbackName(from fileName: String?) -> String {
        guard let fileName else { return "Imported Lorebook" }
        let base = URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
        return base.isEmpty ? "Imported Lorebook" : base
    }
}

private extension String {
    func removingBOM() -> String {
        hasPrefix("\u{FEFF}") ? String(dropFirst()) : self
    }
}
