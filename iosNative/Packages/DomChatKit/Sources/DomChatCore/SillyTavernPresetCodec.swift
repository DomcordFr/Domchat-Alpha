import Foundation
import DomChatContracts

/// Lossless SillyTavern Chat Completion Preset JSON importer and exporter.
public final class SillyTavernPresetCodec: PresetCodecProtocol, Sendable {
    private let regexCodec = SillyTavernRegexCodec()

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
                    name: (bName?.isEmpty == false ? bName! : nil) ?? id,
                    role: role,
                    content: (obj["content"] as? String) ?? "",
                    enabled: (obj["enabled"] as? Bool) ?? true,
                    marker: (obj["marker"] as? Bool) ?? false,
                    systemPrompt: (obj["system_prompt"] as? Bool) ?? false,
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
                }
            }
            for block in orderedPromptList where seen.insert(block.identifier).inserted {
                var disabled = block
                disabled.enabled = false
                finalBlocks.append(disabled)
            }
        } else {
            finalBlocks = orderedPromptList
        }

        // 3. Samplers
        var samplers = PresetSamplers()
        samplers.temperature = (root["temperature"] as? NSNumber)?.doubleValue
        samplers.topP = (root["top_p"] as? NSNumber)?.doubleValue
        if let tk = (root["top_k"] as? NSNumber)?.intValue, tk > 0 { samplers.topK = tk }
        if let mp = (root["min_p"] as? NSNumber)?.doubleValue, mp > 0 { samplers.minP = mp }
        if let fp = (root["frequency_penalty"] as? NSNumber)?.doubleValue, fp != 0 { samplers.frequencyPenalty = fp }
        if let pp = (root["presence_penalty"] as? NSNumber)?.doubleValue, pp != 0 { samplers.presencePenalty = pp }
        if let rp = (root["repetition_penalty"] as? NSNumber)?.doubleValue, rp != 1, rp > 0 { samplers.repetitionPenalty = rp }
        if let mt = ((root["openai_max_tokens"] as? NSNumber) ?? (root["max_tokens"] as? NSNumber))?.intValue, mt > 0 {
            samplers.maxResponseTokens = mt
        }
        if let mc = (root["openai_max_context"] as? NSNumber)?.intValue, mc > 0 {
            samplers.maxContextTokens = mc
        }

        // 4. Formatting config (prefill, postProcessing, scenario/personality/wi formats)
        var formatting = PresetFormattingConfig()
        if let wi = root["wi_format"] as? String, !wi.isEmpty { formatting.wiFormat = wi }
        if let sf = root["scenario_format"] as? String, !sf.isEmpty { formatting.scenarioFormat = sf }
        if let pf = root["personality_format"] as? String, !pf.isEmpty { formatting.personalityFormat = pf }
        if let prefill = root["assistant_prefill"] as? String { formatting.assistantPrefill = prefill }
        if let squash = root["squash_system_messages"] as? Bool { formatting.squashSystemMessages = squash }
        if let pp = (root["prompt_post_processing"] as? String)?.lowercased(),
           let mode = PromptPostProcessingMode(rawValue: pp) {
            formatting.postProcessing = mode
        }

        // 5. Embedded regex scripts (extracted directly, never duplicated in extra storage)
        let regexRules = (try? regexCodec.parseSingleJSON(cleaned, fileName: fileName)) ?? []

        return ChatPreset(
            id: UUID().uuidString,
            name: name,
            description: description,
            isImportedFromST: true,
            prompts: finalBlocks,
            samplers: samplers,
            formatting: formatting,
            regexes: regexRules,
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
            "frequency_penalty": preset.samplers.frequencyPenalty ?? 0.0,
            "presence_penalty": preset.samplers.presencePenalty ?? 0.0,
            "repetition_penalty": preset.samplers.repetitionPenalty ?? 1.0,
            "wi_format": preset.formatting.wiFormat,
            "scenario_format": preset.formatting.scenarioFormat,
            "personality_format": preset.formatting.personalityFormat,
            "assistant_prefill": preset.formatting.assistantPrefill,
            "squash_system_messages": preset.formatting.squashSystemMessages,
            "prompt_post_processing": preset.formatting.postProcessing.rawValue,
        ]
        if let mc = preset.samplers.maxContextTokens { root["openai_max_context"] = mc }
        if let mt = preset.samplers.maxResponseTokens { root["openai_max_tokens"] = mt }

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
            root["extensions"] = [
                "regex_scripts": preset.regexes.map { rule -> [String: Any] in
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
            ]
        }

        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        return String(data: data, encoding: .utf8) ?? "{}"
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
