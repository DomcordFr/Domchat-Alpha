import Foundation
import Observation
import DomChatContracts

/// Live chat state & branching message service backed by GRDB SQLite + UnifiedAIClient.
@MainActor
@Observable
public final class ChatService: ChatServiceProtocol {
    public var conversations: [ConversationSummary] = []
    public var activeConversation: Conversation = Conversation(assistantId: DomChatDefaults.defaultAssistantID)
    public var isGenerating: Bool = false
    public var lastError: String? = nil

    public var currentContextBreakdown: ContextUsageBreakdown {
        let (_, model) = settingsStore.activeModel() ?? (
            AIProviderConfig(kind: .openai, name: "Default", baseURL: ""),
            AIModel(modelId: "default")
        )
        let assistant = settingsStore.activeAssistant(for: activeConversation)
        let presetId = activeConversation.activeChatPresetId ?? settingsStore.displaySetting.activeChatPresetId
        let activePreset = presetId.flatMap { id in
            settingsStore.chatPresets.first(where: { $0.id == id })
        }
        return ContextBudgetCalculator.calculate(
            model: model,
            conversation: activeConversation,
            assistant: assistant,
            displaySetting: settingsStore.displaySetting,
            activePreset: activePreset
        )
    }

    private let database: AppDatabase
    private let settingsStore: any SettingsStoring
    private let keychain: any KeychainStoring
    private let aiClient: any AIStreamingClientProtocol
    private let haptics: any HapticPerforming
    private let regexCodec: (any RegexCodecProtocol)?
    private let memoryManager: (any MemoryManaging)?
    private var generationTask: Task<Void, Never>?

    public init(
        database: AppDatabase,
        settingsStore: any SettingsStoring,
        keychain: any KeychainStoring,
        aiClient: any AIStreamingClientProtocol = UnifiedAIClient(),
        haptics: any HapticPerforming,
        regexCodec: (any RegexCodecProtocol)? = nil,
        memoryManager: (any MemoryManaging)? = nil
    ) {
        self.database = database
        self.settingsStore = settingsStore
        self.keychain = keychain
        self.aiClient = aiClient
        self.haptics = haptics
        self.regexCodec = regexCodec
        self.memoryManager = memoryManager
    }

    public func loadInitialConversation(createNewOnStart: Bool) async {
        refreshSummaries()
        if !createNewOnStart, let latest = conversations.first,
           let loaded = try? database.fetchConversation(id: latest.id) {
            activeConversation = loaded
            return
        }
        // Cold-start generic assistant fix: always prime and bind fresh startup chat to Generical
        settingsStore.primeColdStartDefaultAssistant()
        let fresh = Conversation(assistantId: DomChatDefaults.defaultAssistantID)
        activeConversation = fresh
    }

    public func createNewConversation(assistantId: UUID) async -> Conversation {
        stopGeneration()
        settingsStore.selectedAssistantId = assistantId
        let assistant = settingsStore.assistants.first(where: { $0.id == assistantId })
        var nodes: [MessageNode] = []
        if let greeting = assistant?.firstMessage.trimmingCharacters(in: .whitespacesAndNewlines),
           !greeting.isEmpty {
            let expanded = expandMacros(greeting, assistant: assistant!)
            var greetingVersions = [ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: expanded)], versionTag: "v0")]
            for (idx, alt) in (assistant?.alternateGreetings ?? []).enumerated() where !alt.isEmpty {
                greetingVersions.append(ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: expandMacros(alt, assistant: assistant!))], versionTag: "v\(idx + 1)"))
            }
            nodes.append(MessageNode(messages: greetingVersions, selectIndex: 0))
        }
        let conv = Conversation(
            id: UUID(),
            assistantId: assistantId,
            messageNodes: nodes
        )
        activeConversation = conv
        if !nodes.isEmpty {
            persistActiveConversation()
        }
        return conv
    }

    public func selectConversation(id: UUID) async {
        stopGeneration()
        if let loaded = try? database.fetchConversation(id: id) {
            activeConversation = loaded
            settingsStore.selectedAssistantId = loaded.assistantId
        }
    }

    public func togglePin(id: UUID) async {
        if activeConversation.id == id {
            activeConversation.isPinned.toggle()
            persistActiveConversation()
        } else if var conv = try? database.fetchConversation(id: id) {
            conv.isPinned.toggle()
            try? database.saveConversation(conv)
            refreshSummaries()
        }
    }

    public func renameConversation(id: UUID, title: String) async {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if activeConversation.id == id {
            activeConversation.title = trimmed
            persistActiveConversation()
        } else if var conv = try? database.fetchConversation(id: id) {
            conv.title = trimmed
            conv.updatedAt = Date()
            try? database.saveConversation(conv)
            refreshSummaries()
        }
    }

    public func deleteConversation(id: UUID) async {
        if activeConversation.id == id {
            stopGeneration()
        }
        try? database.deleteConversation(id: id)
        refreshSummaries()
        if activeConversation.id == id {
            if let next = conversations.first, let loaded = try? database.fetchConversation(id: next.id) {
                activeConversation = loaded
            } else {
                _ = await createNewConversation(assistantId: DomChatDefaults.defaultAssistantID)
            }
        }
    }

    public func forkConversation(upToMessageId: UUID) async -> Conversation {
        stopGeneration()
        var clonedNodes: [MessageNode] = []
        for node in activeConversation.messageNodes {
            clonedNodes.append(node)
            if node.messages.contains(where: { $0.id == upToMessageId }) {
                break
            }
        }
        let forkTitle = activeConversation.title.isEmpty ? "Forked Chat" : "\(activeConversation.title) (Fork)"
        let forked = Conversation(
            id: UUID(),
            assistantId: activeConversation.assistantId,
            title: forkTitle,
            messageNodes: clonedNodes,
            truncateIndex: activeConversation.truncateIndex,
            isPinned: false,
            enabledLorebookIds: activeConversation.enabledLorebookIds,
            activeChatPresetId: activeConversation.activeChatPresetId,
            perChatContextBudget: activeConversation.perChatContextBudget,
            createdAt: Date(),
            updatedAt: Date(),
            isFork: true
        )
        activeConversation = forked
        persistActiveConversation()
        return forked
    }

    public func sendUserMessage(_ text: String, attachments: [ChatMessagePart]) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !attachments.isEmpty else { return }
        stopGeneration()

        var parts: [ChatMessagePart] = []
        if !trimmed.isEmpty {
            parts.append(.text(id: UUID(), text: trimmed))
        }
        parts.append(contentsOf: attachments)

        let userMsg = ChatMessage(role: .user, parts: parts, createdAt: Date())
        activeConversation.messageNodes.append(MessageNode(messages: [userMsg], selectIndex: 0))
        if activeConversation.title.isEmpty && !trimmed.isEmpty {
            activeConversation.title = String(trimmed.prefix(48))
        }
        activeConversation.updatedAt = Date()
        persistActiveConversation()

        await runAssistantGeneration(replacingNodeIndex: nil)
    }

    public func stopGeneration() {
        generationTask?.cancel()
        generationTask = nil
        isGenerating = false
    }

    public func regenerateLastResponse() async {
        guard let lastNodeIndex = activeConversation.messageNodes.indices.last else { return }
        if activeConversation.messageNodes[lastNodeIndex].role == .assistant {
            await runAssistantGeneration(replacingNodeIndex: lastNodeIndex)
        } else {
            await runAssistantGeneration(replacingNodeIndex: nil)
        }
    }

    public func switchVersion(nodeId: UUID, delta: Int) async {
        guard let idx = activeConversation.messageNodes.firstIndex(where: { $0.id == nodeId }) else { return }
        let count = activeConversation.messageNodes[idx].messages.count
        guard count > 1 else { return }
        let next = (activeConversation.messageNodes[idx].selectIndex + delta + count) % count
        activeConversation.messageNodes[idx].selectIndex = next
        activeConversation.updatedAt = Date()
        persistActiveConversation()
        haptics.perform(.tick, enabled: settingsStore.displaySetting.enableUIHaptics)
    }

    public func deleteMessage(nodeId: UUID) async {
        activeConversation.messageNodes.removeAll { $0.id == nodeId }
        activeConversation.updatedAt = Date()
        persistActiveConversation()
        haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
    }

    public func editMessage(nodeId: UUID, newText: String) async {
        guard let idx = activeConversation.messageNodes.firstIndex(where: { $0.id == nodeId }) else { return }
        let sel = activeConversation.messageNodes[idx].selectIndex
        guard sel < activeConversation.messageNodes[idx].messages.count else { return }
        var msg = activeConversation.messageNodes[idx].messages[sel]
        var otherParts = msg.parts.filter {
            if case .text = $0 { return false }
            return true
        }
        otherParts.insert(.text(id: UUID(), text: newText), at: 0)
        msg.parts = otherParts
        activeConversation.messageNodes[idx].messages[sel] = msg
        activeConversation.updatedAt = Date()
        persistActiveConversation()
    }

    // MARK: - Streaming Execution

    private func runAssistantGeneration(replacingNodeIndex: Int?) async {
        lastError = nil
        guard let (provider, model) = settingsStore.activeModel() else {
            lastError = "No active AI model configured. Open Settings → Providers to add one."
            haptics.perform(.error, enabled: settingsStore.displaySetting.enableUIHaptics)
            return
        }

        let apiKey = resolveApiKey(for: provider)
        let assistant = settingsStore.activeAssistant(for: activeConversation)

        let targetNodeIndex: Int
        let versionIndex: Int
        let versionTag: String
        let assistantMsgId = UUID()

        if let replaceIdx = replacingNodeIndex, replaceIdx < activeConversation.messageNodes.count {
            targetNodeIndex = replaceIdx
            versionIndex = activeConversation.messageNodes[replaceIdx].messages.count
            versionTag = "v\(versionIndex)"
            let placeholder = ChatMessage(
                id: assistantMsgId,
                role: .assistant,
                parts: [],
                createdAt: Date(),
                modelId: model.id,
                modelDisplayName: model.displayName,
                versionTag: versionTag
            )
            activeConversation.messageNodes[replaceIdx].messages.append(placeholder)
            activeConversation.messageNodes[replaceIdx].selectIndex = versionIndex
        } else {
            versionIndex = 0
            versionTag = "v0"
            let placeholder = ChatMessage(
                id: assistantMsgId,
                role: .assistant,
                parts: [],
                createdAt: Date(),
                modelId: model.id,
                modelDisplayName: model.displayName,
                versionTag: versionTag
            )
            activeConversation.messageNodes.append(MessageNode(messages: [placeholder], selectIndex: 0))
            targetNodeIndex = activeConversation.messageNodes.count - 1
        }

        let contextMessages = Array(activeConversation.currentMessages.dropLast())
        let systemPrompt = buildSystemPrompt(assistant: assistant, model: model)
        let startTime = Date()
        isGenerating = true

        generationTask = Task { [weak self] in
            guard let self else { return }
            var accText = ""
            var accReasoning = ""
            var accUsage: TokenUsage? = nil

            do {
                let stream = aiClient.streamCompletion(
                    provider: provider,
                    model: model,
                    apiKey: apiKey,
                    messages: contextMessages,
                    systemPrompt: systemPrompt,
                    temperature: assistant.temperature,
                    topP: assistant.topP,
                    maxTokens: assistant.maxTokens
                )
                for try await delta in stream {
                    try Task.checkCancellation()
                    switch delta {
                    case .text(let chunk):
                        accText.append(chunk)
                    case .reasoning(let chunk):
                        accReasoning.append(chunk)
                    case .usage(let usage):
                        accUsage = usage
                    case .finished:
                        break
                    }
                    updateStreamingMessage(
                        nodeIndex: targetNodeIndex,
                        messageIndex: versionIndex,
                        text: accText,
                        reasoning: accReasoning,
                        usage: accUsage,
                        finished: false,
                        durationMs: nil
                    )
                }

                let elapsedMs = Int64(Date().timeIntervalSince(startTime) * 1000.0)
                let finalRules = activeRegexRules(for: activeConversation)
                let finalText: String
                if let codec = regexCodec, !finalRules.isEmpty {
                    let persona = activePersonaName()
                    finalText = codec.applyRegexRules(
                        text: accText,
                        rules: finalRules,
                        placement: 2,
                        stage: .persist,
                        depth: 0,
                        charName: assistant.effectiveChatName,
                        userName: persona
                    )
                } else {
                    finalText = accText
                }

                updateStreamingMessage(
                    nodeIndex: targetNodeIndex,
                    messageIndex: versionIndex,
                    text: finalText,
                    reasoning: accReasoning,
                    usage: accUsage,
                    finished: true,
                    durationMs: elapsedMs
                )
                activeConversation.updatedAt = Date()
                persistActiveConversation()
                isGenerating = false
                if settingsStore.displaySetting.enableMessageGenerationHapticEffect {
                    haptics.perform(.success, enabled: settingsStore.displaySetting.enableUIHaptics)
                }
            } catch is CancellationError {
                isGenerating = false
                persistActiveConversation()
            } catch {
                isGenerating = false
                lastError = error.localizedDescription
                haptics.perform(.error, enabled: settingsStore.displaySetting.enableUIHaptics)
                if accText.isEmpty && accReasoning.isEmpty {
                    // Remove empty failed placeholder or leave error visible in message
                    if targetNodeIndex < activeConversation.messageNodes.count {
                        var node = activeConversation.messageNodes[targetNodeIndex]
                        if versionIndex < node.messages.count {
                            node.messages[versionIndex].parts = [.text(id: UUID(), text: "Error: \(error.localizedDescription)")]
                            activeConversation.messageNodes[targetNodeIndex] = node
                        }
                    }
                }
                persistActiveConversation()
            }
        }
        await generationTask?.value
    }

    private func updateStreamingMessage(
        nodeIndex: Int,
        messageIndex: Int,
        text: String,
        reasoning: String,
        usage: TokenUsage?,
        finished: Bool,
        durationMs: Int64?
    ) {
        guard nodeIndex < activeConversation.messageNodes.count else { return }
        var node = activeConversation.messageNodes[nodeIndex]
        guard messageIndex < node.messages.count else { return }
        var msg = node.messages[messageIndex]

        var parts: [ChatMessagePart] = []
        if !reasoning.isEmpty {
            parts.append(.reasoning(id: UUID(), text: reasoning, title: "Reasoning", finished: finished))
        }
        if !text.isEmpty {
            parts.append(.text(id: UUID(), text: text))
        }
        msg.parts = parts
        if let usage { msg.usage = usage }
        if let durationMs { msg.generationDurationMs = durationMs }
        node.messages[messageIndex] = msg
        activeConversation.messageNodes[nodeIndex] = node
    }

    private func resolveApiKey(for provider: AIProviderConfig) -> String {
        for keyId in provider.keyPool {
            if let secret = keychain.loadSecret(forKey: keyId), !secret.isEmpty {
                return secret
            }
        }
        return keychain.loadSecret(forKey: "provider.\(provider.id.uuidString)") ?? ""
    }

    private func activePersonaName() -> String {
        let activeId = settingsStore.displaySetting.activePersonaId
        return settingsStore.personas.first(where: { $0.id == activeId })?.name
            ?? settingsStore.personas.first?.name
            ?? "User"
    }

    private func buildSystemPrompt(assistant: AssistantProfile, model: AIModel) -> String? {
        let activePresetId = activeConversation.activeChatPresetId ?? settingsStore.displaySetting.activeChatPresetId
        let preset = activePresetId.flatMap { id in settingsStore.chatPresets.first(where: { $0.id == id }) }

        // Gather active Lorebooks (conversation override or assistant default + persona)
        let activeLoreIds = activeConversation.enabledLorebookIds ?? assistant.enabledLorebookIds
        let activeLorebooks = settingsStore.lorebooks.filter { $0.enabled && activeLoreIds.contains($0.id) }
        let triggeredLore = LorebookEngine.selectTriggeredEntries(
            lorebooks: activeLorebooks,
            messages: activeConversation.currentMessages,
            tokenBudget: settingsStore.displaySetting.contextBudgetConfig.memoryLorebookTokenBudget
        )
        let loreBefore = triggeredLore.filter { $0.injectionPosition == .beforeSystem }.map(\.prompt).joined(separator: "\n\n")
        let loreAfter = triggeredLore.filter { $0.injectionPosition != .beforeSystem }.map(\.prompt).joined(separator: "\n\n")

        // Gather Memories if enabled on assistant
        let memoryPrompt: String
        if assistant.enableMemory, let mm = memoryManager {
            let query = activeConversation.currentMessages.last?.plainText ?? ""
            let retrieved = (try? mm.searchRelevantMemories(assistantId: assistant.id, query: query, limit: 10)) ?? []
            memoryPrompt = MemoryEngine.renderMemoryPrompt(memories: retrieved)
        } else {
            memoryPrompt = ""
        }

        var blocks: [String] = []
        if let preset {
            for block in preset.prompts where block.enabled {
                if block.marker {
                    switch block.identifier {
                    case "worldInfoBefore":
                        if !loreBefore.isEmpty { blocks.append(loreBefore) }
                    case "worldInfoAfter":
                        if !loreAfter.isEmpty { blocks.append(loreAfter) }
                    case "charDescription":
                        if !assistant.systemPrompt.isEmpty { blocks.append(assistant.systemPrompt) }
                    case "charPersonality":
                        if let p = assistant.personality, !p.isEmpty { blocks.append(p) }
                    case "scenario":
                        if let s = assistant.scenario, !s.isEmpty { blocks.append(s) }
                    case "dialogueExamples":
                        if let d = assistant.exampleDialogue, !d.isEmpty { blocks.append(d) }
                    case "personaDescription":
                        let activeId = settingsStore.displaySetting.activePersonaId
                        if let persona = settingsStore.personas.first(where: { $0.id == activeId }) ?? settingsStore.personas.first,
                           !persona.description.isEmpty {
                            blocks.append(persona.description)
                        }
                    default:
                        break
                    }
                } else if block.role == .system && !block.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    blocks.append(block.content)
                }
            }
            if !memoryPrompt.isEmpty { blocks.append(memoryPrompt) }
        } else {
            if !loreBefore.isEmpty { blocks.append(loreBefore) }
            if !assistant.systemPrompt.isEmpty { blocks.append(assistant.systemPrompt) }
            if let p = assistant.personality, !p.isEmpty { blocks.append(p) }
            if let s = assistant.scenario, !s.isEmpty { blocks.append("<Scenario>\n\(s)\n</Scenario>") }
            if !loreAfter.isEmpty { blocks.append(loreAfter) }
            if !memoryPrompt.isEmpty { blocks.append(memoryPrompt) }
        }

        let rawJoined = blocks.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawJoined.isEmpty else { return nil }
        return expandMacros(rawJoined, assistant: assistant, modelName: model.displayName)
    }

    private func expandMacros(_ text: String, assistant: AssistantProfile, modelName: String = "") -> String {
        let userName = activePersonaName()
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        let dateStr = formatter.string(from: Date())
        return text
            .replacingOccurrences(of: "{{char}}", with: assistant.effectiveChatName, options: .caseInsensitive)
            .replacingOccurrences(of: "{{user}}", with: userName, options: .caseInsensitive)
            .replacingOccurrences(of: "{{model_name}}", with: modelName, options: .caseInsensitive)
            .replacingOccurrences(of: "{{cur_date}}", with: dateStr, options: .caseInsensitive)
    }

    private func activeRegexRules(for conv: Conversation) -> [PresetRegexRule] {
        let presetId = conv.activeChatPresetId ?? settingsStore.displaySetting.activeChatPresetId
        let presetRules = presetId.flatMap { id in settingsStore.chatPresets.first(where: { $0.id == id })?.regexes } ?? []
        return settingsStore.globalRegexes + presetRules
    }

    private func persistActiveConversation() {
        try? database.saveConversation(activeConversation)
        refreshSummaries()
    }

    private func refreshSummaries() {
        conversations = (try? database.fetchConversationSummaries()) ?? []
    }
}
