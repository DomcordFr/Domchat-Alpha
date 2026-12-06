import Foundation
import DomChatContracts

/// Computes accurate context-window token breakdowns matching Android `ContextBudgetCalculator`.
public enum ContextBudgetCalculator {
    public static func estimateTokens(_ text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        // Fast UTF-8 byte + word aware heuristic (~3.7 chars/token for English/RP prose)
        return max(1, Int(ceil(Double(text.count) / 3.7)))
    }

    public static func calculate(
        model: AIModel?,
        conversation: Conversation,
        assistant: AssistantProfile,
        displaySetting: DisplaySetting,
        activePreset: ChatPreset?,
        pendingDraftText: String = "",
        pendingAttachmentCount: Int = 0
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
        var historyTokens = 0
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
                    attachmentTokens += 1_000
                case .document(_, let name, _, _):
                    attachmentTokens += 256 + estimateTokens(name)
                case .audio:
                    attachmentTokens += 400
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
        attachmentTokens += pendingAttachmentCount * 1_000

        let lastAssistantUsage = messages.last(where: { $0.role == .assistant && $0.usage != nil })?.usage

        return ContextUsageBreakdown(
            totalCapacityTokens: effectiveCap,
            systemAndCharacterTokens: systemAndCharTokens,
            lorebookAndPresetTokens: presetBlocksTokens,
            memoryTokens: 0,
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
