import Foundation
import DomChatContracts

/// SillyTavern-grade Roleplay Prompt & Macro Assembler ported directly from Android `RoleplayPromptAssembler.kt`.
/// Supports:
/// - Brace-counting comment stripping (`{{// ...}}`) and `{{noop}}`/`{{trim}}`
/// - Stateful variables (`setvar`/`getvar`/`addvar`/`incvar`/`decvar` and global equivalents)
/// - Single-pass macro expansion (`{{char}}`, `{{user}}`, pronouns, `{{random::...}}`, `{{roll::NdM}}`, etc.)
/// - Full ordered `ChatPreset` block compilation with `chatHistory` marker splitting & In-Chat `@ Depth` injection
/// - Global & per-character `PromptInjection`s, assistant prefill, and `PromptPostProcessingMode`
public enum RoleplayPromptAssembler {

    private final class GlobalVarStore: @unchecked Sendable {
        private let lock = NSLock()
        private var vars: [String: String] = [:]

        func snapshot() -> [String: String] {
            lock.lock()
            defer { lock.unlock() }
            return vars
        }

        func get(_ key: String) -> String? {
            lock.lock()
            defer { lock.unlock() }
            return vars[key]
        }

        func set(_ key: String, value: String) {
            lock.lock()
            defer { lock.unlock() }
            vars[key] = value
        }
    }

    private static let cachedTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()

    private static let cachedDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .long
        f.timeStyle = .none
        return f
    }()

    private static let sharedGlobals = GlobalVarStore()

    public final class MacroContext: @unchecked Sendable {
        public let charName: String
        public let userName: String
        public let modelName: String
        public let lastMessage: String
        public let lastUserMessage: String
        public let lastCharMessage: String
        public let userPronouns: String
        public let personaDescription: String
        public let charDescription: String
        public let charPersonality: String
        public let scenario: String
        public let original: String
        public var variables: [String: String]

        public init(
            charName: String,
            userName: String,
            modelName: String = "",
            lastMessage: String = "",
            lastUserMessage: String = "",
            lastCharMessage: String = "",
            userPronouns: String = "",
            personaDescription: String = "",
            charDescription: String = "",
            charPersonality: String = "",
            scenario: String = "",
            original: String = "",
            variables: [String: String]? = nil
        ) {
            self.charName = charName
            self.userName = userName
            self.modelName = modelName
            self.lastMessage = lastMessage
            self.lastUserMessage = lastUserMessage
            self.lastCharMessage = lastCharMessage
            self.userPronouns = userPronouns
            self.personaDescription = personaDescription
            self.charDescription = charDescription
            self.charPersonality = charPersonality
            self.scenario = scenario
            self.original = original
            self.variables = variables ?? RoleplayPromptAssembler.sharedGlobals.snapshot()
        }
    }

    public struct PresetCompilationInput: Sendable {
        public let preset: ChatPreset
        public let worldInfoBefore: String
        public let worldInfoAfter: String
        public let personaBlock: String
        public let charDescriptionBlock: String
        public let charPersonalityBlock: String
        public let scenarioBlock: String
        public let exampleDialogueBlock: String
        public let extraSystemPreamble: String
        public let extraSystemPostamble: String
        public let promptInjections: [PromptInjection]
        public let historyMessages: [ChatMessage]
        public let rpPrefill: String

        public init(
            preset: ChatPreset,
            worldInfoBefore: String = "",
            worldInfoAfter: String = "",
            personaBlock: String = "",
            charDescriptionBlock: String = "",
            charPersonalityBlock: String = "",
            scenarioBlock: String = "",
            exampleDialogueBlock: String = "",
            extraSystemPreamble: String = "",
            extraSystemPostamble: String = "",
            promptInjections: [PromptInjection] = [],
            historyMessages: [ChatMessage],
            rpPrefill: String = ""
        ) {
            self.preset = preset
            self.worldInfoBefore = worldInfoBefore
            self.worldInfoAfter = worldInfoAfter
            self.personaBlock = personaBlock
            self.charDescriptionBlock = charDescriptionBlock
            self.charPersonalityBlock = charPersonalityBlock
            self.scenarioBlock = scenarioBlock
            self.exampleDialogueBlock = exampleDialogueBlock
            self.extraSystemPreamble = extraSystemPreamble
            self.extraSystemPostamble = extraSystemPostamble
            self.promptInjections = promptInjections
            self.historyMessages = historyMessages
            self.rpPrefill = rpPrefill
        }
    }

    // MARK: - Macro Evaluation

    public static func evaluatePresetMacros(_ text: String, ctx: MacroContext) -> String {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "" }

        var working = stripCommentMacros(text)
        if working.range(of: "{{noop}}", options: .caseInsensitive) != nil {
            working = working.replacingOccurrences(of: "{{noop}}", with: "", options: .caseInsensitive)
        }
        if working.range(of: "var::", options: .caseInsensitive) != nil {
            working = processVariableMacros(working, ctx: ctx)
        }

        let now = Date()
        let timeStr = cachedTimeFormatter.string(from: now)
        let dateStr = cachedDateFormatter.string(from: now)

        let pat = #"\{\{(char|char_name|user|user_name|user_pronouns|user_pronoun|pronouns|sub|obj|poss|poss_p|ref|bot|model|model_name|time|date|cur_date|newline|noop|persona|description|personality|scenario|original|lastMessage|lastUserMessage|lastCharMessage|random::[^}]+|roll::[^}]+)\}\}|\{(char|char_name|user|user_name|bot)\}|<(?i:char|user|bot)>"#
        guard let regex = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) else {
            return working
        }

        let nsText = working as NSString
        let matches = regex.matches(in: working, range: NSRange(location: 0, length: nsText.length))
        if !matches.isEmpty {
            let result = NSMutableString(string: working)
            let pronouns = parsePronouns(ctx.userPronouns)
            for m in matches.reversed() {
                let raw = nsText.substring(with: m.range)
                let inner: String
                if raw.hasPrefix("{{") && raw.hasSuffix("}}") {
                    inner = String(raw.dropFirst(2).dropLast(2))
                } else if raw.hasPrefix("{") && raw.hasSuffix("}") {
                    inner = String(raw.dropFirst().dropLast())
                } else if raw.hasPrefix("<") && raw.hasSuffix(">") {
                    inner = String(raw.dropFirst().dropLast())
                } else {
                    inner = raw
                }
                let lower = inner.lowercased()
                let replacement: String
                switch lower {
                case "char", "char_name", "bot": replacement = ctx.charName
                case "user", "user_name": replacement = ctx.userName
                case "user_pronouns", "user_pronoun", "pronouns": replacement = ctx.userPronouns
                case "sub": replacement = pronouns.sub
                case "obj": replacement = pronouns.obj
                case "poss": replacement = pronouns.poss
                case "poss_p": replacement = pronouns.possP
                case "ref": replacement = pronouns.ref
                case "model", "model_name": replacement = ctx.modelName
                case "time": replacement = timeStr
                case "date", "cur_date": replacement = dateStr
                case "newline": replacement = "\n"
                case "noop": replacement = ""
                case "persona": replacement = ctx.personaDescription
                case "description": replacement = ctx.charDescription
                case "personality": replacement = ctx.charPersonality
                case "scenario": replacement = ctx.scenario
                case "original": replacement = ctx.original
                case "lastmessage": replacement = ctx.lastMessage
                case "lastusermessage": replacement = ctx.lastUserMessage
                case "lastcharmessage": replacement = ctx.lastCharMessage
                default:
                    if lower.hasPrefix("random::") {
                        let rawOpts = String(inner.dropFirst("random::".count))
                        let parts = rawOpts.contains("::")
                            ? rawOpts.components(separatedBy: "::")
                            : rawOpts.components(separatedBy: ",")
                        let cleaned = parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                        replacement = cleaned.randomElement() ?? ""
                    } else if lower.hasPrefix("roll::") {
                        let expr = String(inner.dropFirst("roll::".count)).trimmingCharacters(in: .whitespacesAndNewlines)
                        replacement = evaluateDiceRoll(expr)
                    } else {
                        replacement = raw
                    }
                }
                result.replaceCharacters(in: m.range, with: replacement)
            }
            working = result as String
        }

        if working.range(of: "{{trim}}", options: .caseInsensitive) != nil,
           let trimRx = try? NSRegularExpression(pattern: #"[ \t\r\n]*\{\{trim\}\}[ \t\r\n]*"#, options: .caseInsensitive) {
            working = trimRx.stringByReplacingMatches(in: working, range: NSRange(working.startIndex..., in: working), withTemplate: "")
        }
        return working
    }

    // MARK: - Full Ordered Preset Compilation

    public static func compilePresetMessages(
        input: PresetCompilationInput,
        ctx: MacroContext
    ) -> (systemPrompt: String?, messages: [ChatMessage]) {
        let preset = input.preset
        let fmt = preset.formatting

        func formatTemplate(_ template: String, token: String, payload: String) -> String {
            let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return "" }
            let replaced: String
            if template.contains(token) {
                replaced = template.replacingOccurrences(of: token, with: trimmed)
            } else if template.contains("{0}") {
                replaced = template.replacingOccurrences(of: "{0}", with: trimmed)
            } else if template.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                replaced = trimmed
            } else {
                replaced = "\(template)\n\(trimmed)"
            }
            return evaluatePresetMacros(replaced, ctx: ctx).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let enabledBlocks = preset.prompts.filter(\.enabled)
        var depthBlocks = enabledBlocks
            .filter { !$0.marker && $0.injectionPosition == .depth }
            .sorted { $0.injectionOrder < $1.injectionOrder }

        for (idx, inj) in input.promptInjections.enumerated() where inj.enabled && !inj.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            depthBlocks.append(
                PresetPromptBlock(
                    identifier: "inj_\(inj.id)",
                    name: inj.name,
                    role: inj.role,
                    content: inj.content,
                    enabled: true,
                    marker: false,
                    systemPrompt: false,
                    injectionPosition: .depth,
                    injectionDepth: inj.depth,
                    injectionOrder: 500 + idx
                )
            )
        }

        var compiled: [ChatMessage] = []
        if !input.extraSystemPreamble.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let evaluated = evaluatePresetMacros(input.extraSystemPreamble, ctx: ctx).trimmingCharacters(in: .whitespacesAndNewlines)
            if !evaluated.isEmpty {
                compiled.append(ChatMessage(role: .system, parts: [.text(id: UUID(), text: evaluated)]))
            }
        }

        var chatHistoryEmitted = false
        let relativeBlocks = enabledBlocks.filter { $0.marker || $0.injectionPosition == .relative }

        for block in relativeBlocks {
            if block.marker {
                switch block.identifier {
                case "worldInfoBefore":
                    let txt = formatTemplate(fmt.wiFormat, token: "{0}", payload: input.worldInfoBefore)
                    if !txt.isEmpty { compiled.append(ChatMessage(role: .system, parts: [.text(id: UUID(), text: txt)])) }
                case "worldInfoAfter":
                    let txt = formatTemplate(fmt.wiFormat, token: "{0}", payload: input.worldInfoAfter)
                    if !txt.isEmpty { compiled.append(ChatMessage(role: .system, parts: [.text(id: UUID(), text: txt)])) }
                case "personaDescription":
                    let txt = evaluatePresetMacros(input.personaBlock, ctx: ctx).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !txt.isEmpty { compiled.append(ChatMessage(role: .system, parts: [.text(id: UUID(), text: txt)])) }
                case "charDescription":
                    let txt = evaluatePresetMacros(input.charDescriptionBlock, ctx: ctx).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !txt.isEmpty { compiled.append(ChatMessage(role: .system, parts: [.text(id: UUID(), text: txt)])) }
                case "charPersonality":
                    let txt = formatTemplate(fmt.personalityFormat, token: "{{personality}}", payload: input.charPersonalityBlock)
                    if !txt.isEmpty { compiled.append(ChatMessage(role: .system, parts: [.text(id: UUID(), text: txt)])) }
                case "scenario":
                    let txt = formatTemplate(fmt.scenarioFormat, token: "{{scenario}}", payload: input.scenarioBlock)
                    if !txt.isEmpty { compiled.append(ChatMessage(role: .system, parts: [.text(id: UUID(), text: txt)])) }
                case "dialogueExamples":
                    let txt = evaluatePresetMacros(input.exampleDialogueBlock, ctx: ctx).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !txt.isEmpty { compiled.append(ChatMessage(role: .system, parts: [.text(id: UUID(), text: txt)])) }
                case "chatHistory":
                    let post = evaluatePresetMacros(input.extraSystemPostamble, ctx: ctx).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !post.isEmpty {
                        compiled.append(ChatMessage(role: .system, parts: [.text(id: UUID(), text: post)]))
                    }
                    compiled.append(contentsOf: injectDepthBlocks(history: input.historyMessages, depthBlocks: depthBlocks, ctx: ctx))
                    chatHistoryEmitted = true
                default:
                    break
                }
            } else {
                let evaluated = evaluatePresetMacros(block.content, ctx: ctx).trimmingCharacters(in: .whitespacesAndNewlines)
                if !evaluated.isEmpty {
                    let role: MessageRole = switch block.role {
                    case .system: .system
                    case .user: .user
                    case .assistant: .assistant
                    }
                    compiled.append(ChatMessage(role: role, parts: [.text(id: UUID(), text: evaluated)]))
                }
            }
        }

        if !chatHistoryEmitted {
            let post = evaluatePresetMacros(input.extraSystemPostamble, ctx: ctx).trimmingCharacters(in: .whitespacesAndNewlines)
            if !post.isEmpty {
                compiled.append(ChatMessage(role: .system, parts: [.text(id: UUID(), text: post)]))
            }
            compiled.append(contentsOf: injectDepthBlocks(history: input.historyMessages, depthBlocks: depthBlocks, ctx: ctx))
        }

        let effectivePrefillRaw = !input.rpPrefill.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? input.rpPrefill
            : fmt.assistantPrefill
        let prefill = evaluatePresetMacros(effectivePrefillRaw, ctx: ctx)
        if !prefill.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            compiled.append(ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: prefill)]))
        }

        let mode: PromptPostProcessingMode = (fmt.postProcessing == .none && fmt.squashSystemMessages)
            ? .mergeConsecutive
            : fmt.postProcessing
        let processed = applyPostProcessing(compiled, mode: mode)

        // Separate leading system messages cleanly for API clients that accept `systemPrompt` + `messages`,
        // while keeping interleaved mid-chat system/depth injections intact in `messages`.
        var leadingSystemParts: [String] = []
        var remainder: [ChatMessage] = []
        var sawNonSystem = false
        for msg in processed {
            if !sawNonSystem && msg.role == .system {
                let txt = msg.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !txt.isEmpty { leadingSystemParts.append(txt) }
            } else {
                sawNonSystem = true
                remainder.append(msg)
            }
        }
        let sysJoined = leadingSystemParts.joined(separator: "\n\n")
        return (sysJoined.isEmpty ? nil : sysJoined, remainder)
    }

    public static func injectDepthBlocks(
        history: [ChatMessage],
        depthBlocks: [PresetPromptBlock],
        ctx: MacroContext
    ) -> [ChatMessage] {
        guard !depthBlocks.isEmpty else { return history }
        var result = history
        let grouped = Dictionary(grouping: depthBlocks) { max(0, $0.injectionDepth) }
        for depth in grouped.keys.sorted(by: >) {
            let blocks = grouped[depth] ?? []
            let toInsert: [ChatMessage] = blocks.compactMap { block in
                let evaluated = evaluatePresetMacros(block.content, ctx: ctx).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !evaluated.isEmpty else { return nil }
                let role: MessageRole = switch block.role {
                case .system: .system
                case .user: .user
                case .assistant: .assistant
                }
                return ChatMessage(role: role, parts: [.text(id: UUID(), text: evaluated)])
            }
            guard !toInsert.isEmpty else { continue }
            var targetIdx = max(0, min(result.count, result.count - depth))
            while targetIdx > 0 && targetIdx < result.count && result[targetIdx].role == .tool {
                targetIdx -= 1
            }
            result.insert(contentsOf: toInsert, at: targetIdx)
        }
        return result
    }

    public static func applyPostProcessing(_ messages: [ChatMessage], mode: PromptPostProcessingMode) -> [ChatMessage] {
        guard !messages.isEmpty, mode != .none else { return messages }

        func isPureText(_ msg: ChatMessage) -> Bool {
            !msg.parts.isEmpty && msg.parts.allSatisfy {
                if case .text = $0 { return true }
                return false
            }
        }

        func mergeConsecutive(_ input: [ChatMessage]) -> [ChatMessage] {
            var merged: [ChatMessage] = []
            for msg in input {
                if let prev = merged.last, prev.role == msg.role, isPureText(prev), isPureText(msg) {
                    let prevTxt = prev.plainText
                    let curTxt = msg.plainText
                    let combined = prevTxt.isEmpty ? curTxt : (curTxt.isEmpty ? prevTxt : "\(prevTxt)\n\n\(curTxt)")
                    var updated = prev
                    updated.parts = [.text(id: prev.parts.first?.id ?? UUID(), text: combined)]
                    merged[merged.count - 1] = updated
                } else {
                    merged.append(msg)
                }
            }
            return merged
        }

        func demoteNonLeadingSystem(_ input: [ChatMessage]) -> [ChatMessage] {
            var seenNonSystem = false
            return input.map { msg in
                if msg.role != .system {
                    seenNonSystem = true
                    return msg
                } else if seenNonSystem {
                    var copy = msg
                    copy.role = .user
                    return copy
                } else {
                    return msg
                }
            }
        }

        switch mode {
        case .none:
            return messages
        case .mergeConsecutive:
            return mergeConsecutive(messages)
        case .semiStrict:
            return mergeConsecutive(demoteNonLeadingSystem(messages))
        case .strict:
            var semi = mergeConsecutive(demoteNonLeadingSystem(messages))
            if let firstNonSystemIdx = semi.firstIndex(where: { $0.role != .system }),
               semi[firstNonSystemIdx].role == .assistant {
                semi.insert(
                    ChatMessage(role: .user, parts: [.text(id: UUID(), text: "[Start a new chat]")]),
                    at: firstNonSystemIdx
                )
            }
            return mergeConsecutive(semi)
        case .singleUser:
            let hasNonText = messages.contains { !isPureText($0) }
            if hasNonText {
                return applyPostProcessing(messages, mode: .strict)
            }
            let combined = messages
                .map { $0.plainText.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n\n")
            return combined.isEmpty ? [] : [ChatMessage(role: .user, parts: [.text(id: UUID(), text: combined)])]
        }
    }

    // MARK: - Helpers

    private static func stripCommentMacros(_ text: String) -> String {
        guard text.contains("{{//") else { return text }
        let chars = Array(text)
        var out: [Character] = []
        out.reserveCapacity(chars.count)
        var i = 0
        while i < chars.count {
            if i + 3 < chars.count && chars[i] == "{" && chars[i + 1] == "{" && chars[i + 2] == "/" && chars[i + 3] == "/" {
                var depth = 1
                var j = i + 4
                while j + 1 < chars.count && depth > 0 {
                    if chars[j] == "{" && chars[j + 1] == "{" {
                        depth += 1
                        j += 2
                    } else if chars[j] == "}" && chars[j + 1] == "}" {
                        depth -= 1
                        j += 2
                    } else {
                        j += 1
                    }
                }
                i = depth == 0 ? j : chars.count
            } else {
                out.append(chars[i])
                i += 1
            }
        }
        return String(out)
    }

    private static func processVariableMacros(_ text: String, ctx: MacroContext) -> String {
        let prefixes = [
            "setglobalvar::", "getglobalvar::", "addglobalvar::",
            "setvar::", "getvar::", "addvar::", "incvar::", "decvar::",
        ]
        let working = text
        var cursor = working.startIndex
        var out = ""
        while cursor < working.endIndex {
            if working[cursor...].hasPrefix("{{") {
                let afterOpen = working.index(cursor, offsetBy: 2)
                if let matchedPrefix = prefixes.first(where: {
                    working.range(of: $0, options: [.anchored, .caseInsensitive], range: afterOpen..<working.endIndex) != nil
                }) {
                    var depth = 1
                    var scan = afterOpen
                    while scan < working.endIndex && depth > 0 {
                        if working[scan...].hasPrefix("{{") {
                            depth += 1
                            scan = working.index(scan, offsetBy: 2, limitedBy: working.endIndex) ?? working.endIndex
                        } else if working[scan...].hasPrefix("}}") {
                            depth -= 1
                            scan = working.index(scan, offsetBy: 2, limitedBy: working.endIndex) ?? working.endIndex
                        } else {
                            scan = working.index(after: scan)
                        }
                    }
                    if depth == 0 {
                        let contentEnd = working.index(scan, offsetBy: -2)
                        let inner = String(working[afterOpen..<contentEnd])
                        let op = matchedPrefix.replacingOccurrences(of: "::", with: "")
                        let rest = String(inner.dropFirst(matchedPrefix.count))
                        let key: String
                        let arg: String
                        if let sepRange = rest.range(of: "::") {
                            key = String(rest[..<sepRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                            arg = String(rest[sepRange.upperBound...])
                        } else {
                            key = rest.trimmingCharacters(in: .whitespacesAndNewlines)
                            arg = ""
                        }
                        let isGlobal = op.contains("global")
                        switch op {
                        case "setvar", "setglobalvar":
                            ctx.variables[key] = arg
                            if isGlobal { sharedGlobals.set(key, value: arg) }
                        case "getvar", "getglobalvar":
                            out += ctx.variables[key] ?? (isGlobal ? sharedGlobals.get(key) : nil) ?? ""
                        case "addvar", "addglobalvar":
                            let cur = ctx.variables[key] ?? (isGlobal ? sharedGlobals.get(key) : nil) ?? ""
                            let nextVal: String
                            if let a = Double(cur), let b = Double(arg) {
                                let s = a + b
                                nextVal = s.truncatingRemainder(dividingBy: 1) == 0 ? String(Int64(s)) : String(s)
                            } else {
                                nextVal = cur + arg
                            }
                            ctx.variables[key] = nextVal
                            if isGlobal { sharedGlobals.set(key, value: nextVal) }
                        case "incvar", "decvar":
                            let cur = Double(ctx.variables[key] ?? "") ?? 0
                            let next = op == "incvar" ? cur + 1 : cur - 1
                            let formatted = next.truncatingRemainder(dividingBy: 1) == 0 ? String(Int64(next)) : String(next)
                            ctx.variables[key] = formatted
                            out += formatted
                        default:
                            break
                        }
                        cursor = scan
                        continue
                    }
                }
            }
            out.append(working[cursor])
            cursor = working.index(after: cursor)
        }
        return out
    }

    private static func evaluateDiceRoll(_ expr: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"^(\d{0,3})d(\d{1,6})([+-]\d{1,6})?$"#, options: .caseInsensitive),
              let match = regex.firstMatch(in: expr, range: NSRange(expr.startIndex..., in: expr)) else {
            return expr
        }
        let ns = expr as NSString
        let countStr = match.range(at: 1).location != NSNotFound ? ns.substring(with: match.range(at: 1)) : ""
        let sidesStr = match.range(at: 2).location != NSNotFound ? ns.substring(with: match.range(at: 2)) : "20"
        let modStr = match.range(at: 3).location != NSNotFound ? ns.substring(with: match.range(at: 3)) : "0"
        let count = max(1, min(100, Int(countStr) ?? 1))
        let sides = max(1, min(1_000_000, Int(sidesStr) ?? 20))
        let mod = Int(modStr) ?? 0
        var total = mod
        for _ in 0..<count { total += Int.random(in: 1...sides) }
        return String(total)
    }

    private static func parsePronouns(_ raw: String) -> (sub: String, obj: String, poss: String, possP: String, ref: String) {
        let parts = raw.split(separator: "/").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let sub = parts.indices.contains(0) ? parts[0] : ""
        let obj = parts.indices.contains(1) ? parts[1] : ""
        let poss = parts.indices.contains(2) ? parts[2] : obj
        let possP = parts.indices.contains(3) ? parts[3] : poss
        let ref: String
        if parts.indices.contains(4) {
            ref = parts[4]
        } else if obj.lowercased() == "them" {
            ref = "themselves"
        } else if !obj.isEmpty {
            ref = "\(obj)self"
        } else {
            ref = ""
        }
        return (sub, obj, poss, possP, ref)
    }
}
