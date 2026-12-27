import Foundation
import DomChatContracts

/// Computes accurate context-window token breakdowns matching Android `ContextBudgetCalculator` & `ContextTokenEstimator`.
public enum ContextBudgetCalculator {
    /// CJK, emoji, and punctuation-aware token estimate (~1.5 chars/tok CJK, ~2 tokens/emoji, ~3.7 chars/tok ASCII/Latin).
    public static func estimateTokens(_ text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        var cjkCount = 0
        var emojiCount = 0
        var latinCount = 0
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v) || (0x3040...0x30FF).contains(v) || (0xAC00...0xD7AF).contains(v) || (0x3400...0x4DBF).contains(v) {
                cjkCount += 1
            } else if (0x1F300...0x1FAFF).contains(v) || (0x2600...0x27BF).contains(v) {
                emojiCount += 1
            } else {
                latinCount += 1
            }
        }
        let est = (Double(latinCount) / 3.7) + (Double(cjkCount) / 1.5) + (Double(emojiCount) * 2.0)
        return max(1, Int(ceil(est)))
    }

    public static func calculate(
        model: AIModel?,
        conversation: Conversation,
        assistant: AssistantProfile,
        displaySetting: DisplaySetting,
        activePreset: ChatPreset?,
        lorebooks: [Lorebook] = [],
        persona: UserPersona? = nil,
        memories: [AssistantMemory] = [],
        promptInjections: [PromptInjection] = [],
        pendingDraftText: String = "",
        pendingAttachmentCount: Int = 0,
        rollProbability: Bool = false
    ) -> ContextUsageBreakdown {
        let budgetConfig = conversation.perChatContextBudget ?? displaySetting.contextBudgetConfig
        let modelCap = model?.contextWindowTokens ?? 131_072
        let presetCap = activePreset?.samplers.maxContextTokens
        let budgetCap = budgetConfig.maxContextTokens > 0 ? budgetConfig.maxContextTokens : modelCap
        let effectiveCap = [modelCap, budgetCap, presetCap].compactMap { $0 }.filter { $0 > 0 }.min() ?? 131_072

        let reservedResponse = activePreset?.samplers.maxResponseTokens ?? budgetConfig.maxResponseTokens

        let charBioParts = [
            assistant.systemPrompt,
            assistant.scenario ?? "",
            assistant.personality ?? "",
            assistant.exampleDialogue ?? "",
            persona?.description ?? "",
            persona?.pronouns ?? "",
        ].filter { !$0.isEmpty }.joined(separator: "\n")
        let systemAndCharTokens = estimateTokens(charBioParts)

        let presetBlocksTokens: Int
        if let preset = activePreset {
            let enabledContent = preset.prompts
                .filter { $0.enabled && !$0.marker }
                .map(\.content)
                .joined(separator: "\n")
            presetBlocksTokens = estimateTokens(enabledContent)
        } else {
            presetBlocksTokens = 0
        }

        let messages = conversation.currentMessages

        // Triggered lorebooks (including persona lorebooks)
        let personaLoreIds = Set((persona?.enabledLorebookIds ?? []).compactMap(UUID.init(uuidString:)))
        let activeLoreIds = (conversation.enabledLorebookIds ?? assistant.enabledLorebookIds).union(personaLoreIds)
        let activeLorebooks = lorebooks.filter { $0.enabled && activeLoreIds.contains($0.id) }
        let triggeredLore = LorebookEngine.selectTriggeredEntries(
            lorebooks: activeLorebooks,
            messages: messages,
            tokenBudget: budgetConfig.memoryLorebookTokenBudget,
            rollProbability: rollProbability
        )
        let lorebookTokens = triggeredLore.reduce(0) { $0 + estimateTokens($1.prompt) }

        // Author's note & injections
        let authorNoteTokens = estimateTokens(conversation.authorNote)
        let injectionTokens = (promptInjections + assistant.promptInjections)
            .filter(\.enabled)
            .reduce(0) { $0 + estimateTokens($1.content) }

        // Compacted summary tokens
        let summaryTokens = estimateTokens(conversation.compactedSummary ?? "")

        // Memory tokens (cap to memory budget when available)
        let memoryTokens: Int
        if assistant.enableMemory && assistant.memoryMode != .off && !memories.isEmpty {
            let rawMem = memories.reduce(0) { $0 + estimateTokens($1.content) }
            memoryTokens = budgetConfig.memoryLorebookTokenBudget > 0
                ? min(rawMem, budgetConfig.memoryLorebookTokenBudget)
                : rawMem
        } else {
            memoryTokens = 0
        }

        var historyTokens = summaryTokens
        var attachmentTokens = 0
        for msg in messages {
            historyTokens += 4 // message envelope overhead
            for part in msg.parts {
                switch part {
                case .text(_, let text):
                    historyTokens += estimateTokens(text)
                case .reasoning(_, let text, _, _):
                    historyTokens += estimateTokens(text)
                case .image:
                    attachmentTokens += 1_024
                case .document(_, let name, _, _):
                    attachmentTokens += 512 + estimateTokens(name)
                case .audio:
                    attachmentTokens += 2_000
                case .toolCall(_, _, let name, let args):
                    historyTokens += estimateTokens(name + args)
                case .toolResult(_, _, let name, let out, _):
                    historyTokens += estimateTokens(name + out)
                }
            }
        }

        if !pendingDraftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            historyTokens += estimateTokens(pendingDraftText)
        }
        attachmentTokens += pendingAttachmentCount * 1_024

        let lastAssistantUsage = messages.last(where: { $0.role == .assistant && $0.usage != nil })?.usage

        return ContextUsageBreakdown(
            totalCapacityTokens: effectiveCap,
            systemAndCharacterTokens: systemAndCharTokens,
            lorebookAndPresetTokens: presetBlocksTokens + lorebookTokens + authorNoteTokens + injectionTokens,
            memoryTokens: memoryTokens,
            historyTokens: historyTokens,
            attachmentTokens: attachmentTokens,
            reservedResponseTokens: reservedResponse,
            lastObservedPromptTokens: lastAssistantUsage?.promptTokens,
            lastObservedCompletionTokens: lastAssistantUsage?.completionTokens,
            lastObservedCachedTokens: lastAssistantUsage?.cachedTokens,
            visibleMessageCount: messages.count,
            totalMessageCount: conversation.messageNodes.count
        )
    }
}
