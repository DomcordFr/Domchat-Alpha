import Foundation
import ZIPFoundation
import DomChatContracts

public enum CodecError: LocalizedError, Sendable {
    case invalidJSON(String)
    case emptyArchive(String)
    case sizeLimitExceeded(String)

    public var errorDescription: String? {
        switch self {
        case .invalidJSON(let msg), .emptyArchive(let msg), .sizeLimitExceeded(let msg):
            return msg
        }
    }
}

/// Full SillyTavern & Tavo Regex codec + execution engine:
/// - Supports single regex `.json`, JSON array, `extensions.regex_scripts`, Tavo `.zip` packs (`0001.json`..`0143.json`), and multi-file bundles.
/// - Handles UTF-8 BOM stripping, `__MACOSX/` & `._*` junk filtering, natural filename sorting.
/// - Upserts rules by `id` then normalized `scriptName` to avoid duplicates.
/// - Converts JS `/pattern/flags` + `[^]` + unbounded lookbehinds into `NSRegularExpression`.
public final class SillyTavernRegexCodec: RegexCodecProtocol, @unchecked Sendable {
    private let cacheLock = NSLock()
    private var compiledCache: [String: (regex: NSRegularExpression, isGlobal: Bool)] = [:]

    public init() {}

    // MARK: - ZIP & Multi-File Parsing

    public func isZipPayload(_ data: Data, fileName: String? = nil) -> Bool {
        Self.isZipPayload(data, fileName: fileName)
    }

    public static func isZipPayload(_ data: Data, fileName: String? = nil) -> Bool {
        if data.count >= 4 {
            let b0 = data[data.startIndex]
            let b1 = data[data.startIndex + 1]
            let b2 = data[data.startIndex + 2]
            let b3 = data[data.startIndex + 3]
            let hasPkHeader = b0 == 0x50 && b1 == 0x4B &&
                (b2 == 0x03 || b2 == 0x05 || b2 == 0x07) &&
                (b3 == 0x04 || b3 == 0x06 || b3 == 0x08)
            if hasPkHeader { return true }
        }
        if let name = fileName?.lowercased(), name.hasSuffix(".zip"), data.count >= 2 {
            return data[data.startIndex] == 0x50 && data[data.startIndex + 1] == 0x4B
        }
        return false
    }

    public static func naturalSortCompare(_ lhs: String, _ rhs: String) -> Bool {
        lhs.localizedStandardCompare(rhs) == .orderedAscending
    }

    public static func extractJsonEntriesFromZip(_ zipData: Data) throws -> [(name: String, text: String)] {
        let archive = try Archive(data: zipData, accessMode: .read)
        var entries: [(name: String, text: String)] = []
        var totalBytes: Int64 = 0
        let maxTotalBytes: Int64 = 25 * 1024 * 1024
        let maxEntries = 500

        for entry in archive {
            if entries.count >= maxEntries { break }
            guard entry.type == .file else { continue }
            let path = entry.path
            let baseName = URL(fileURLWithPath: path).lastPathComponent
            let lowerPath = path.lowercased()
            let isJunk = lowerPath.hasPrefix("__macosx/") ||
                lowerPath.contains("/__macosx/") ||
                baseName.hasPrefix("._") ||
                !baseName.lowercased().hasSuffix(".json")
            if isJunk { continue }

            let declaredSize = Int64(entry.uncompressedSize)
            if totalBytes + declaredSize > maxTotalBytes {
                throw CodecError.sizeLimitExceeded("ZIP archive exceeds 25 MB uncompressed limit.")
            }

            var buffer = Data()
            var exceeded = false
            _ = try archive.extract(entry) { chunk in
                if totalBytes + Int64(buffer.count) + Int64(chunk.count) > maxTotalBytes {
                    exceeded = true
                    return
                }
                buffer.append(chunk)
            }
            if exceeded {
                throw CodecError.sizeLimitExceeded("ZIP archive exceeds 25 MB uncompressed limit.")
            }
            totalBytes += Int64(buffer.count)
            let rawText = (String(data: buffer, encoding: .utf8) ?? "").strippingUTF8BOM()
            if !rawText.isEmpty {
                entries.append((path, rawText))
            }
        }

        return entries.sorted { naturalSortCompare($0.name, $1.name) }
    }

    public static func createZipArchive(entries: [(path: String, data: Data)]) throws -> Data {
        let archive = try Archive(accessMode: .create)
        for (path, data) in entries {
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count)) { pos, size in
                let start = Int(pos)
                let end = min(data.count, start + size)
                return data.subdata(in: start..<end)
            }
        }
        return archive.data ?? Data()
    }

    public func parseRegexes(from files: [(name: String?, data: Data)]) throws -> [PresetRegexRule] {
        guard !files.isEmpty else {
            throw CodecError.invalidJSON("No files selected.")
        }
        let sorted = files.sorted { Self.naturalSortCompare($0.name ?? "", $1.name ?? "") }
        var collected: [PresetRegexRule] = []
        var lastError: Error?

        for (name, data) in sorted {
            do {
                if Self.isZipPayload(data, fileName: name) {
                    let jsonEntries = try Self.extractJsonEntriesFromZip(data)
                    guard !jsonEntries.isEmpty else {
                        throw CodecError.emptyArchive("No .json files found inside \(name ?? "ZIP archive").")
                    }
                    for (entryName, text) in jsonEntries {
                        if let parsed = try? parseSingleJSON(text, fileName: entryName) {
                            collected.append(contentsOf: parsed)
                        }
                    }
                } else {
                    let text = (String(data: data, encoding: .utf8) ?? "").strippingUTF8BOM()
                    let parsed = try parseSingleJSON(text, fileName: name)
                    collected.append(contentsOf: parsed)
                }
            } catch {
                lastError = error
            }
        }

        if collected.isEmpty {
            throw lastError ?? CodecError.invalidJSON("No SillyTavern or Tavo regex scripts found.")
        }
        return mergeRegexRules(existing: [], incoming: collected).merged
    }

    public func parseSingleJSON(_ rawJSON: String, fileName: String? = nil) throws -> [PresetRegexRule] {
        let cleaned = rawJSON.strippingUTF8BOM()
        guard let data = cleaned.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) else {
            throw CodecError.invalidJSON("Invalid JSON in \(fileName ?? "regex file").")
        }

        let rawObjects = extractRawRegexObjects(root)
        guard !rawObjects.isEmpty else {
            throw CodecError.invalidJSON("No SillyTavern regex scripts found in JSON.")
        }

        let cleanBase = fileName
            .map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces) }
            .flatMap { $0.isEmpty ? nil : $0 }

        return rawObjects.enumerated().map { idx, obj in
            let fallback: String
            if let base = cleanBase {
                fallback = rawObjects.count == 1 ? base : "\(base) #\(idx + 1)"
            } else {
                fallback = "Regex Script #\(idx + 1)"
            }
            return parseRegexDictionary(obj, fallbackName: fallback)
        }
    }

    public func mergeRegexRules(existing: [PresetRegexRule], incoming: [PresetRegexRule]) -> RegexMergeResult {
        var result: [PresetRegexRule] = []
        result.reserveCapacity(existing.count + incoming.count)
        var indexById: [String: Int] = [:]
        var indexByName: [String: Int] = [:]

        func normName(_ s: String) -> String {
            s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }

        for rule in existing {
            if let idx = indexById[rule.id] {
                result[idx] = rule
            } else {
                let newIdx = result.count
                result.append(rule)
                indexById[rule.id] = newIdx
                let key = normName(rule.scriptName)
                if !key.isEmpty && indexByName[key] == nil {
                    indexByName[key] = newIdx
                }
            }
        }

        let initialCount = result.count
        var updatedIndices = Set<Int>()

        for rule in incoming {
            let key = normName(rule.scriptName)
            let matchIdx = indexById[rule.id] ?? (key.isEmpty ? nil : indexByName[key])
            if let matchIdx {
                let previous = result[matchIdx]
                var replacement = rule
                if previous.id != rule.id && indexById[rule.id] == nil {
                    replacement.id = previous.id
                }
                result[matchIdx] = replacement
                indexById[replacement.id] = matchIdx
                if !key.isEmpty { indexByName[key] = matchIdx }
                if matchIdx < initialCount {
                    updatedIndices.insert(matchIdx)
                }
            } else {
                let newIdx = result.count
                result.append(rule)
                indexById[rule.id] = newIdx
                if !key.isEmpty { indexByName[key] = newIdx }
            }
        }

        return RegexMergeResult(
            merged: result,
            addedCount: result.count - initialCount,
            updatedCount: updatedIndices.count
        )
    }

    // MARK: - Execution

    public func applyRegexRules(
        text: String,
        rules: [PresetRegexRule],
        placement: Int,
        stage: RegexApplyStage,
        depth: Int?,
        charName: String,
        userName: String
    ) -> String {
        guard !text.isEmpty && !rules.isEmpty else { return text }
        var current = text
        for rule in rules {
            guard rule.enabled, !rule.findRegex.isEmpty else { continue }
            guard matchesStage(rule: rule, stage: stage) else { continue }
            guard matchesPlacement(rulePlacements: rule.placement, target: placement) else { continue }
            if let depth {
                if let minD = rule.minDepth, depth < minD { continue }
                if let maxD = rule.maxDepth, depth > maxD { continue }
            }
            current = applySingleRule(
                text: current,
                findRegex: rule.findRegex,
                replaceString: rule.replaceString,
                trimStrings: rule.trimStrings,
                substituteRegex: rule.substituteRegex,
                charName: charName,
                userName: userName
            )
        }
        return current
    }

    public func applySingleRule(
        text: String,
        findRegex: String,
        replaceString: String,
        trimStrings: [String] = [],
        substituteRegex: Int = 0,
        charName: String = "",
        userName: String = ""
    ) -> String {
        guard !text.isEmpty, !findRegex.isEmpty else { return text }
        let effectiveFind: String
        if substituteRegex > 0 && findRegex.contains("{{") {
            let safeChar = substituteRegex == 2 ? NSRegularExpression.escapedPattern(for: charName) : charName
            let safeUser = substituteRegex == 2 ? NSRegularExpression.escapedPattern(for: userName) : userName
            effectiveFind = findRegex
                .replacingOccurrences(of: "{{char}}", with: safeChar, options: .caseInsensitive)
                .replacingOccurrences(of: "{{user}}", with: safeUser, options: .caseInsensitive)
        } else {
            effectiveFind = findRegex
        }

        guard let compiled = compileRegex(effectiveFind) else { return text }
        let effectiveReplace = replaceString
            .replacingOccurrences(of: "{{char}}", with: charName, options: .caseInsensitive)
            .replacingOccurrences(of: "{{user}}", with: userName, options: .caseInsensitive)

        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        let matches: [NSTextCheckingResult]
        if compiled.isGlobal {
            matches = compiled.regex.matches(in: text, range: fullRange)
        } else if let first = compiled.regex.firstMatch(in: text, range: fullRange) {
            matches = [first]
        } else {
            matches = []
        }
        guard !matches.isEmpty else { return text }

        let result = NSMutableString(string: text)
        for match in matches.reversed() {
            var matched = nsText.substring(with: match.range)
            for trim in trimStrings where !trim.isEmpty {
                matched = matched.replacingOccurrences(of: trim, with: "", options: .caseInsensitive)
            }
            let replacement = expandReplacement(
                template: effectiveReplace,
                match: match,
                source: nsText,
                trimmedMatch: matched
            )
            result.replaceCharacters(in: match.range, with: replacement)
        }
        return result as String
    }

    private func compileRegex(_ rawPattern: String) -> (regex: NSRegularExpression, isGlobal: Bool)? {
        // Basic anti-ReDoS guard: reject excessively long patterns or obvious catastrophic nested quantifiers
        guard rawPattern.count <= 800 else { return nil }
        cacheLock.lock()
        if let hit = compiledCache[rawPattern] {
            cacheLock.unlock()
            return hit
        }
        cacheLock.unlock()

        let (body, options, isGlobal) = Self.splitJsRegexLiteral(rawPattern)
        if Self.looksCatastrophic(body) { return nil }
        guard let regex = try? NSRegularExpression(pattern: body, options: options) else {
            return nil
        }

        cacheLock.lock()
        if compiledCache.count > 512 { compiledCache.removeAll() }
        compiledCache[rawPattern] = (regex, isGlobal)
        cacheLock.unlock()
        return (regex, isGlobal)
    }

    private static func looksCatastrophic(_ pattern: String) -> Bool {
        // Reject common ReDoS bombs such as `(a+)+`, `(.*)*`, `([^x]+)+`
        let danger = try? NSRegularExpression(pattern: #"\((?:[^()\\]|\\.)*[+*](?:[^()\\]|\\.)*\)[+*]"#)
        guard let danger else { return false }
        let range = NSRange(pattern.startIndex..., in: pattern)
        return danger.firstMatch(in: pattern, range: range) != nil
    }

    public static func splitJsRegexLiteral(_ raw: String) -> (body: String, options: NSRegularExpression.Options, isGlobal: Bool) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("/"), trimmed.count >= 2,
           let lastSlash = trimmed.lastIndex(of: "/"), lastSlash > trimmed.startIndex {
            let flags = String(trimmed[trimmed.index(after: lastSlash)...])
            if flags.allSatisfy({ "gimsuyd".contains($0) }) {
                let rawBody = String(trimmed[trimmed.index(after: trimmed.startIndex)..<lastSlash])
                    .replacingOccurrences(of: "\\/", with: "/")
                var opts: NSRegularExpression.Options = []
                if flags.contains("i") { opts.insert(.caseInsensitive) }
                if flags.contains("m") { opts.insert(.anchorsMatchLines) }
                if flags.contains("s") { opts.insert(.dotMatchesLineSeparators) }
                return (normalizeJsRegexBody(rawBody), opts, flags.contains("g"))
            }
        }
        return (normalizeJsRegexBody(raw), [], true)
    }

    /// Converts JS `[^]` empty negated class and unbounded lookbehind quantifiers into ICU-compatible syntax.
    public static func normalizeJsRegexBody(_ pattern: String) -> String {
        let fixedEmpty = pattern.replacingOccurrences(of: "[^]", with: "[\\s\\S]")
        guard fixedEmpty.contains("(?<=") || fixedEmpty.contains("(?<!") else {
            return fixedEmpty
        }
        var out = ""
        out.reserveCapacity(fixedEmpty.count + 32)
        let chars = Array(fixedEmpty)
        var i = 0
        var lookbehindDepth = 0
        var groupStack: [Bool] = []
        var inCharClass = false

        while i < chars.count {
            let c = chars[i]
            if c == "\\" && i + 1 < chars.count {
                out.append(c)
                out.append(chars[i + 1])
                i += 2
                continue
            }
            if !inCharClass {
                if c == "[" {
                    inCharClass = true
                    out.append(c)
                    i += 1
                    continue
                }
                if c == "(" {
                    let slice = String(chars[i..<min(i + 4, chars.count)])
                    let isLB = slice == "(?<=" || slice == "(?<!"
                    groupStack.append(isLB)
                    if isLB { lookbehindDepth += 1 }
                    out.append(c)
                    i += 1
                    continue
                }
                if c == ")" {
                    if let popped = groupStack.popLast(), popped && lookbehindDepth > 0 {
                        lookbehindDepth -= 1
                    }
                    out.append(c)
                    i += 1
                    continue
                }
                if lookbehindDepth > 0 && (c == "*" || c == "+") {
                    if let prev = out.last, prev != "(" && prev != "|" && prev != "^" {
                        out.append(c == "*" ? "{0,10000}" : "{1,10000}")
                        i += 1
                        continue
                    }
                }
            } else if c == "]" {
                inCharClass = false
            }
            out.append(c)
            i += 1
        }
        return out
    }

    private func expandReplacement(
        template: String,
        match: NSTextCheckingResult,
        source: NSString,
        trimmedMatch: String
    ) -> String {
        guard !template.isEmpty else { return "" }
        var expanded = ""
        let chars = Array(template)
        var i = 0
        while i < chars.count {
            if chars[i] == "$" && i + 1 < chars.count {
                let next = chars[i + 1]
                if next == "$" {
                    expanded.append("$")
                    i += 2
                    continue
                } else if next == "&" {
                    expanded.append(trimmedMatch)
                    i += 2
                    continue
                } else if next.isNumber {
                    var j = i + 1
                    while j < chars.count && chars[j].isNumber { j += 1 }
                    if let groupIdx = Int(String(chars[(i + 1)..<j])), groupIdx < match.numberOfRanges {
                        let r = match.range(at: groupIdx)
                        if r.location != NSNotFound {
                            expanded.append(source.substring(with: r))
                        }
                        i = j
                        continue
                    }
                }
            }
            expanded.append(chars[i])
            i += 1
        }
        return expanded.replacingOccurrences(of: "{{match}}", with: trimmedMatch, options: .caseInsensitive)
    }

    private func matchesStage(rule: PresetRegexRule, stage: RegexApplyStage) -> Bool {
        switch stage {
        case .persist: return !rule.markdownOnly && !rule.promptOnly
        case .display: return rule.markdownOnly
        case .prompt: return rule.promptOnly
        }
    }

    private func matchesPlacement(rulePlacements: [Int], target: Int) -> Bool {
        if rulePlacements.isEmpty { return target == 2 }
        if target == 1 {
            return rulePlacements.contains(1) || rulePlacements.contains(0)
        }
        return rulePlacements.contains(target)
    }

    private func extractRawRegexObjects(_ root: Any) -> [[String: Any]] {
        if let arr = root as? [[String: Any]] { return arr }
        if let dict = root as? [String: Any] {
            if let ext = dict["extensions"] as? [String: Any],
               let arr = ext["regex_scripts"] as? [[String: Any]] {
                return arr
            }
            if let arr = (dict["regex_scripts"] as? [[String: Any]]) ?? (dict["regexes"] as? [[String: Any]]) {
                return arr
            }
            if dict["findRegex"] != nil || dict["scriptName"] != nil {
                return [dict]
            }
        }
        return []
    }

    private func parseRegexDictionary(_ obj: [String: Any], fallbackName: String) -> PresetRegexRule {
        let id = (obj["id"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        let rawName = (obj["scriptName"] as? String) ?? (obj["name"] as? String) ?? ""
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? fallbackName : rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let findRegex = (obj["findRegex"] as? String) ?? ""
        let replaceString = (obj["replaceString"] as? String) ?? ""
        let trimStrings: [String]
        if let arr = obj["trimStrings"] as? [String] {
            trimStrings = arr.filter { !$0.isEmpty }
        } else if let str = obj["trimStrings"] as? String {
            trimStrings = str.components(separatedBy: .newlines).filter { !$0.isEmpty }
        } else {
            trimStrings = []
        }
        let placement = (obj["placement"] as? [NSNumber])?.map(\.intValue).nonEmpty ?? [2]
        let disabled = (obj["disabled"] as? Bool) ?? false
        let enabled = (obj["enabled"] as? Bool) ?? !disabled
        let markdownOnly = (obj["markdownOnly"] as? Bool) ?? false
        let promptOnly = (obj["promptOnly"] as? Bool) ?? false
        let runOnEdit = (obj["runOnEdit"] as? Bool) ?? false
        let substituteRegex = max(0, min(2, (obj["substituteRegex"] as? NSNumber)?.intValue ?? 0))
        let minDepth = (obj["minDepth"] as? NSNumber)?.intValue
        let maxDepth = (obj["maxDepth"] as? NSNumber)?.intValue

        return PresetRegexRule(
            id: id,
            scriptName: name,
            enabled: enabled,
            findRegex: findRegex,
            replaceString: replaceString,
            trimStrings: trimStrings,
            placement: placement,
            markdownOnly: markdownOnly,
            promptOnly: promptOnly,
            runOnEdit: runOnEdit,
            substituteRegex: substituteRegex,
            minDepth: minDepth,
            maxDepth: maxDepth
        )
    }
}

private extension String {
    func strippingUTF8BOM() -> String {
        hasPrefix("\u{FEFF}") ? String(dropFirst()) : self
    }
}

private extension Array {
    var nonEmpty: [Element]? {
        isEmpty ? nil : self
    }
}
