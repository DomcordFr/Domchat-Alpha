import Foundation
import DomChatContracts

/// Lossless SillyTavern Chat Completion Preset JSON importer and exporter.
public final class SillyTavernPresetCodec: PresetCodecProtocol, Sendable {
    private let regexCodec = SillyTavernRegexCodec()

    private static let knownRootKeys: Set<String> = [
        "name", "description", "prompts", "prompt_order",
        "temperature", "top_p", "top_k", "min_p", "top_a",
        "frequency_penalty", "presence_penalty", "repetition_penalty",
        "openai_max_tokens", "openai_max_context", "max_tokens",
        "wi_format", "scenario_format", "personality_format",
        "assistant_prefill", "squash_system_messages", "prompt_post_processing",
        "stop", "custom_stopping_strings",
    ]

    private static let standardMarkers: [String: String] = [
        "worldInfoBefore": "World Info (Before)",
        "worldInfoAfter": "World Info (After)",
        "personaDescription": "Persona Description",
        "charDescription": "Char Description",
        "charPersonality": "Char Personality",
        "scenario": "Scenario",
        "dialogueExamples": "Chat Examples",
        "chatHistory": "Chat History",
    ]

    private static let builtInSystemSlots: [String: String] = [
        "main": "Main Prompt",
        "nsfw": "Auxiliary Prompt",
        "jailbreak": "Post-History Instructions",
        "enhanceDefinitions": "Enhance Definitions",
    ]

    public init() {}

    public func parseSillyTavernPreset(rawJSON: String, fileName: String? = nil) throws -> ChatPreset {
        let cleaned = rawJSON.hasPrefix("\u{FEFF}") ? String(rawJSON.dropFirst()) : rawJSON
        guard let data = cleaned.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CodecError.invalidJSON("Preset file must be a valid JSON object.")
        }

        if let spec = root["spec"] as? String, spec.hasPrefix("chara_card") {
            throw CodecError.invalidJSON("This file looks like a Character Card, not a SillyTavern preset.")
        }
        if root["entries"] != nil && root["prompts"] == nil && root["temperature"] == nil {
            throw CodecError.invalidJSON("This file looks like a Lorebook, not a Chat Completion preset.")
        }

        let hasPrompts = root["prompts"] is [[String: Any]]
        let hasOrder = root["prompt_order"] is [[String: Any]]
        let hasSampler = ["temperature", "top_p", "openai_max_tokens", "max_tokens"].contains { root[$0] != nil }
        guard hasPrompts || hasOrder || hasSampler else {
            throw CodecError.invalidJSON("Unrecognized JSON format. Expected SillyTavern Chat Completion preset.")
        }

        let cleanFile = fileName
            .map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces) }
            .flatMap { $0.isEmpty ? nil : $0 }
        let rawName = (root["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = (rawName?.isEmpty == false ? rawName! : nil) ?? cleanFile ?? "Imported Preset"
        let description = (root["description"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        // 1. Parse prompts[]
        var promptById: [String: PresetPromptBlock] = [:]
        var orderedPromptList: [PresetPromptBlock] = []
        if let rawPrompts = root["prompts"] as? [[String: Any]] {
            for (idx, obj) in rawPrompts.enumerated() {
                let id = (obj["identifier"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "block_\(idx)"
                let bName = (obj["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let role = PresetBlockRole(rawValue: ((obj["role"] as? String) ?? "system").lowercased()) ?? .system
                let posInt = (obj["injection_position"] as? NSNumber)?.intValue ?? 0
                let block = PresetPromptBlock(
                    identifier: id,
                    name: (bName?.isEmpty == false ? bName! : nil) ?? Self.standardMarkers[id] ?? Self.builtInSystemSlots[id] ?? id,
                    role: role,
                    content: (obj["content"] as? String) ?? "",
                    enabled: (obj["enabled"] as? Bool) ?? true,
                    marker: (obj["marker"] as? Bool) ?? (Self.standardMarkers[id] != nil),
                    systemPrompt: (obj["system_prompt"] as? Bool) ?? (Self.standardMarkers[id] != nil || Self.builtInSystemSlots[id] != nil),
                    injectionPosition: posInt == 1 ? .depth : .relative,
                    injectionDepth: (obj["injection_depth"] as? NSNumber)?.intValue ?? 4,
                    injectionOrder: (obj["injection_order"] as? NSNumber)?.intValue ?? 100
                )
                promptById[id] = block
                orderedPromptList.append(block)
            }
        }

        // 2. Apply prompt_order[] preferring character_id == 100001 then 100000
        var finalBlocks: [PresetPromptBlock] = []
        var seen = Set<String>()
        if let selectedOrder = selectPromptOrder(root["prompt_order"] as? [[String: Any]]) {
            for item in selectedOrder {
                guard seen.insert(item.identifier).inserted else { continue }
                if var existing = promptById[item.identifier] {
                    existing.enabled = item.enabled
                    finalBlocks.append(existing)
                } else if let markerName = Self.standardMarkers[item.identifier] {
                    finalBlocks.append(PresetPromptBlock(
                        identifier: item.identifier,
                        name: markerName,
                        role: .system,
                        content: "",
                        enabled: item.enabled,
                        marker: true,
                        systemPrompt: true
                    ))
                } else if let slotName = Self.builtInSystemSlots[item.identifier] {
                    finalBlocks.append(PresetPromptBlock(
                        identifier: item.identifier,
                        name: slotName,
                        role: .system,
                        content: "",
                        enabled: item.enabled,
                        marker: false,
                        systemPrompt: true
                    ))
                }
            }
            for block in orderedPromptList where seen.insert(block.identifier).inserted {
                var disabled = block
                disabled.enabled = false
                finalBlocks.append(disabled)
            }
        } else if !orderedPromptList.isEmpty {
            finalBlocks = orderedPromptList
        } else {
            // Sampler-only preset: add default standard marker stack
            finalBlocks = [
                PresetPromptBlock(identifier: "main", name: "Main Prompt", role: .system, systemPrompt: true),
                PresetPromptBlock(identifier: "worldInfoBefore", name: "World Info (Before)", role: .system, marker: true, systemPrompt: true),
                PresetPromptBlock(identifier: "personaDescription", name: "Persona Description", role: .system, marker: true, systemPrompt: true),
                PresetPromptBlock(identifier: "charDescription", name: "Char Description", role: .system, marker: true, systemPrompt: true),
                PresetPromptBlock(identifier: "charPersonality", name: "Char Personality", role: .system, marker: true, systemPrompt: true),
                PresetPromptBlock(identifier: "scenario", name: "Scenario", role: .system, marker: true, systemPrompt: true),
                PresetPromptBlock(identifier: "worldInfoAfter", name: "World Info (After)", role: .system, marker: true, systemPrompt: true),
                PresetPromptBlock(identifier: "dialogueExamples", name: "Chat Examples", role: .system, marker: true, systemPrompt: true),
                PresetPromptBlock(identifier: "chatHistory", name: "Chat History", role: .system, marker: true, systemPrompt: true),
            ]
        }

        // Always ensure chatHistory marker exists
        if !finalBlocks.contains(where: { $0.identifier == "chatHistory" }) {
            finalBlocks.append(PresetPromptBlock(
                identifier: "chatHistory",
                name: "Chat History",
                role: .system,
                enabled: true,
                marker: true,
                systemPrompt: true
            ))
        }

        // 3. Samplers (ignoring ST disabled sentinel values)
        var samplers = PresetSamplers()
        samplers.temperature = (root["temperature"] as? NSNumber)?.doubleValue
        samplers.topP = (root["top_p"] as? NSNumber)?.doubleValue
        if let tk = (root["top_k"] as? NSNumber)?.intValue, tk > 0 { samplers.topK = tk }
        if let mp = (root["min_p"] as? NSNumber)?.doubleValue, mp > 0 { samplers.minP = mp }
        if let ta = (root["top_a"] as? NSNumber)?.doubleValue, ta > 0 { samplers.topA = ta }
        if let fp = (root["frequency_penalty"] as? NSNumber)?.doubleValue, fp != 0 { samplers.frequencyPenalty = fp }
        if let pp = (root["presence_penalty"] as? NSNumber)?.doubleValue, pp != 0 { samplers.presencePenalty = pp }
        if let rp = (root["repetition_penalty"] as? NSNumber)?.doubleValue, rp != 1, rp > 0 { samplers.repetitionPenalty = rp }
        if let mt = ((root["openai_max_tokens"] as? NSNumber) ?? (root["max_tokens"] as? NSNumber))?.intValue, mt > 0 {
            samplers.maxResponseTokens = mt
        }
        if let mc = (root["openai_max_context"] as? NSNumber)?.intValue, mc > 0 {
            samplers.maxContextTokens = mc
        }
        samplers.stopSequences = Self.parseStopSequences(root["stop"] ?? root["custom_stopping_strings"])

        // 4. Formatting config (prefill, legacy numeric/tools postProcessing, formats)
        var formatting = PresetFormattingConfig()
        if let wi = root["wi_format"] as? String, !wi.isEmpty { formatting.wiFormat = wi }
        if let sf = root["scenario_format"] as? String, !sf.isEmpty { formatting.scenarioFormat = sf }
        if let pf = root["personality_format"] as? String, !pf.isEmpty { formatting.personalityFormat = pf }
        if let prefill = root["assistant_prefill"] as? String { formatting.assistantPrefill = prefill }
        let squash = (root["squash_system_messages"] as? Bool) ?? false
        formatting.squashSystemMessages = squash
        formatting.postProcessing = Self.parsePostProcessingMode(root["prompt_post_processing"], squashFallback: squash)

        // 5. Embedded regex scripts (extracted directly, never duplicated in preservedExtraJson)
        let regexRules = (try? regexCodec.parseSingleJSON(cleaned, fileName: fileName)) ?? []

        // 6. Preserve unrecognized root JSON keys losslessly (without duplicating regex_scripts)
        var preserved: [String: String] = [:]
        for (key, value) in root {
            if Self.knownRootKeys.contains(key) || key == "regex_scripts" { continue }
            if key == "extensions", var extDict = value as? [String: Any] {
                extDict.removeValue(forKey: "regex_scripts")
                if !extDict.isEmpty,
                   let d = try? JSONSerialization.data(withJSONObject: extDict, options: [.sortedKeys]),
                   let s = String(data: d, encoding: .utf8) {
                    preserved[key] = s
                }
                continue
            }
            if let s = Self.encodeJSONFragment(value) {
                preserved[key] = s
            }
        }

        return ChatPreset(
            id: UUID().uuidString,
            name: name,
            description: description,
            isImportedFromST: true,
            prompts: finalBlocks,
            samplers: samplers,
            formatting: formatting,
            regexes: regexRules,
            preservedExtraJson: preserved,
            updatedAt: Date()
        )
    }

    public func exportToSillyTavernJSON(preset: ChatPreset) throws -> String {
        var root: [String: Any] = [
            "name": preset.name,
            "description": preset.description,
            "temperature": preset.samplers.temperature ?? 1.0,
            "top_p": preset.samplers.topP ?? 1.0,
            "top_k": preset.samplers.topK ?? 0,
            "min_p": preset.samplers.minP ?? 0.0,
            "top_a": preset.samplers.topA ?? 0.0,
            "frequency_penalty": preset.samplers.frequencyPenalty ?? 0.0,
            "presence_penalty": preset.samplers.presencePenalty ?? 0.0,
            "repetition_penalty": preset.samplers.repetitionPenalty ?? 1.0,
            "wi_format": preset.formatting.wiFormat,
            "scenario_format": preset.formatting.scenarioFormat,
            "personality_format": preset.formatting.personalityFormat,
            "assistant_prefill": preset.formatting.assistantPrefill,
            "squash_system_messages": preset.formatting.squashSystemMessages,
            "prompt_post_processing": Self.encodePostProcessingMode(preset.formatting.postProcessing),
        ]
        if let mc = preset.samplers.maxContextTokens { root["openai_max_context"] = mc }
        if let mt = preset.samplers.maxResponseTokens { root["openai_max_tokens"] = mt }
        if !preset.samplers.stopSequences.isEmpty {
            root["custom_stopping_strings"] = preset.samplers.stopSequences
        }

        // Restore preserved extra keys first so current fields always win
        for (k, rawVal) in preset.preservedExtraJson {
            guard !Self.knownRootKeys.contains(k),
                  let d = rawVal.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed]) else {
                continue
            }
            root[k] = parsed
        }

        let promptsArr: [[String: Any]] = preset.prompts.map { block in
            var dict: [String: Any] = [
                "identifier": block.identifier,
                "name": block.name,
                "system_prompt": block.systemPrompt || block.marker,
                "enabled": block.enabled,
                "marker": block.marker,
            ]
            if !block.marker {
                dict["role"] = block.role.rawValue
                dict["content"] = block.content
                dict["injection_position"] = block.injectionPosition == .depth ? 1 : 0
                dict["injection_depth"] = block.injectionDepth
                dict["injection_order"] = block.injectionOrder
            }
            return dict
        }
        root["prompts"] = promptsArr

        let orderItems = preset.prompts.map { ["identifier": $0.identifier, "enabled": $0.enabled] as [String: Any] }
        root["prompt_order"] = [
            ["character_id": 100000, "order": orderItems],
            ["character_id": 100001, "order": orderItems],
        ]

        if !preset.regexes.isEmpty {
            var extDict = (root["extensions"] as? [String: Any]) ?? [:]
            extDict["regex_scripts"] = preset.regexes.map { rule -> [String: Any] in
                [
                    "id": rule.id,
                    "scriptName": rule.scriptName,
                    "findRegex": rule.findRegex,
                    "replaceString": rule.replaceString,
                    "trimStrings": rule.trimStrings,
                    "placement": rule.placement,
                    "disabled": !rule.enabled,
                    "markdownOnly": rule.markdownOnly,
                    "promptOnly": rule.promptOnly,
                    "runOnEdit": rule.runOnEdit,
                    "substituteRegex": rule.substituteRegex,
                    "minDepth": rule.minDepth ?? NSNull(),
                    "maxDepth": rule.maxDepth ?? NSNull(),
                ]
            }
            root["extensions"] = extDict
        }

        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    static func parsePostProcessingMode(_ raw: Any?, squashFallback: Bool) -> PromptPostProcessingMode {
        let str = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let intVal = (raw as? NSNumber)?.intValue
        // Distinguish Boolean false from numeric 0 in NSNumber
        let safeInt: Int? = (raw is Bool) ? nil : intVal

        switch str {
        case "merge", "merge_tools": return .mergeConsecutive
        case "semi", "semi_tools": return .semiStrict
        case "strict", "strict_tools": return .strict
        case "single": return .singleUser
        case "none", "": return squashFallback ? .mergeConsecutive : .none
        default: break
        }
        if let safeInt {
            switch safeInt {
            case 0: return squashFallback ? .mergeConsecutive : .none
            case 1: return .mergeConsecutive
            case 2: return .semiStrict
            case 3: return .strict
            case 4: return .singleUser
            default: break
            }
        }
        return squashFallback ? .mergeConsecutive : .semiStrict
    }

    static func encodePostProcessingMode(_ mode: PromptPostProcessingMode) -> String {
        switch mode {
        case .none: return ""
        case .mergeConsecutive: return "merge"
        case .semiStrict: return "semi"
        case .strict: return "strict"
        case .singleUser: return "single"
        }
    }

    static func encodeJSONFragment(_ value: Any) -> String? {
        if value is NSNull { return "null" }
        if JSONSerialization.isValidJSONObject(value),
           let d = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
           let s = String(data: d, encoding: .utf8) {
            return s
        }
        if let wrapped = try? JSONSerialization.data(withJSONObject: [value]),
           let s = String(data: wrapped, encoding: .utf8),
           s.hasPrefix("["), s.hasSuffix("]") {
            return String(s.dropFirst().dropLast())
        }
        return nil
    }

    static func parseStopSequences(_ raw: Any?) -> [String] {
        if let arr = raw as? [String] {
            return arr.filter { !$0.isEmpty }
        }
        if let str = raw as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return [] }
            if trimmed.hasPrefix("["),
               let d = trimmed.data(using: .utf8),
               let arr = try? JSONSerialization.jsonObject(with: d) as? [String] {
                return arr.filter { !$0.isEmpty }
            }
            return trimmed.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
        }
        return []
    }

    private func selectPromptOrder(_ rawOrder: [[String: Any]]?) -> [(identifier: String, enabled: Bool)]? {
        guard let rawOrder, !rawOrder.isEmpty else { return nil }
        var groups: [(charId: Int?, items: [(String, Bool)])] = []
        for group in rawOrder {
            guard let arr = group["order"] as? [[String: Any]] else { continue }
            let items: [(String, Bool)] = arr.compactMap { item in
                guard let id = item["identifier"] as? String, !id.isEmpty else { return nil }
                return (id, (item["enabled"] as? Bool) ?? true)
            }
            if !items.isEmpty {
                groups.append(((group["character_id"] as? NSNumber)?.intValue, items))
            }
        }
        guard !groups.isEmpty else { return nil }
        return groups.last(where: { $0.charId == 100001 })?.items
            ?? groups.last(where: { $0.charId == 100000 })?.items
            ?? groups.last?.items
    }
}
