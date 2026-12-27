import Foundation
import Observation
import DomChatContracts

/// Live chat state, roleplay prompt assembly, display-regex rendering, and branching service backed by GRDB SQLite + UnifiedAIClient.
@MainActor
@Observable
public final class ChatService: ChatServiceProtocol {
    public var conversations: [ConversationSummary] = []
    public var activeConversation: Conversation = Conversation(assistantId: DomChatDefaults.defaultAssistantID)
    public var isGenerating: Bool = false
    public var lastError: String? = nil
    public var deletedHistory: [Conversation] = []

    public var currentContextBreakdown: ContextUsageBreakdown {
        let now = Date()
        let key = "\(activeConversation.id.uuidString)|\(activeConversation.messageNodes.count)|\(activeConversation.messageNodes.last?.currentMessage.plainText.count ?? 0)|\(activeConversation.activeChatPresetId ?? "")|\(settingsStore.displaySetting.activePersonaId ?? "")|\(settingsStore.selectedChatModelId?.uuidString ?? "")"
        if key == lastContextCacheKey, let cached = cachedContextBreakdown, now.timeIntervalSince(lastContextCacheTime) < 0.6 {
            return cached
        }
        let assistant = settingsStore.activeAssistant(for: activeConversation)
        let (_, model) = resolveActiveModel(for: assistant) ?? (
            AIProviderConfig(kind: .openai, name: "Default", baseURL: ""),
            AIModel(modelId: "default")
        )
        let activePreset = resolveActivePreset(for: activeConversation)
        let persona = activePersona()
        let mems: [AssistantMemory]
        if assistant.enableMemory && assistant.memoryMode != .off, let mm = memoryManager {
            mems = (try? mm.searchRelevantMemories(
                assistantId: assistant.id,
                query: activeConversation.currentMessages.last?.plainText ?? "",
                queryEmbedding: nil,
                limit: min(50, settingsStore.displaySetting.memoryRagLimit),
                minScore: settingsStore.displaySetting.memorySimilarityThreshold
            )) ?? []
        } else {
            mems = []
        }
        let computed = ContextBudgetCalculator.calculate(
            model: model,
            conversation: activeConversation,
            assistant: assistant,
            displaySetting: settingsStore.displaySetting,
            activePreset: activePreset,
            lorebooks: settingsStore.lorebooks,
            persona: persona,
            memories: mems,
            promptInjections: settingsStore.globalPromptInjections,
            rollProbability: false
        )
        cachedContextBreakdown = computed
        lastContextCacheKey = key
        lastContextCacheTime = now
        return computed
    }

    private var cachedContextBreakdown: ContextUsageBreakdown?
    private var lastContextCacheKey: String = ""
    private var lastContextCacheTime: Date = .distantPast

    private let database: AppDatabase
    private let settingsStore: any SettingsStoring
    private let keychain: any KeychainStoring
    private let aiClient: any AIStreamingClientProtocol
    private let haptics: any HapticPerforming
    private let regexCodec: (any RegexCodecProtocol)?
    private let memoryManager: (any MemoryManaging)?
    private var generationTask: Task<Void, Never>?
    private var activeGenerationId: UUID?
    private var autoTitledConversationIds: Set<UUID> = []
    private var initialPrefixTitleByConv: [UUID: String] = [:]
    private var displayCache: [String: String] = [:]
    private var isEphemeralConversation: Bool = false
    private var roundRobinKeyCursor: [UUID: Int] = [:]
    private var greetingCycleCursor: [UUID: Int] = [:]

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

    // MARK: - Conversation Lifecycle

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
           !greeting.isEmpty, let assistant {
            let expanded = expandSimpleMacros(greeting, assistant: assistant)
            var greetingVersions = [ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: expanded)], versionTag: "v0")]
            for (idx, alt) in assistant.alternateGreetings.enumerated() where !alt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                greetingVersions.append(ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: expandSimpleMacros(alt, assistant: assistant))], versionTag: "v\(idx + 1)"))
            }
            let initialIdx: Int
            if assistant.cycleGreetingsOnNewChat && greetingVersions.count > 1 {
                let cursor = (greetingCycleCursor[assistantId] ?? 0) % greetingVersions.count
                greetingCycleCursor[assistantId] = (cursor + 1) % greetingVersions.count
                initialIdx = cursor
            } else {
                initialIdx = 0
            }
            nodes.append(MessageNode(messages: greetingVersions, selectIndex: initialIdx))
        }
        let conv = Conversation(
            id: UUID(),
            assistantId: assistantId,
            messageNodes: nodes
        )
        activeConversation = conv
        isEphemeralConversation = false
        displayCache.removeAll()
        if !nodes.isEmpty {
            persistActiveConversation()
        }
        return conv
    }

    public func selectConversation(id: UUID) async {
        stopGeneration()
        if let loaded = try? database.fetchConversation(id: id) {
            activeConversation = loaded
            isEphemeralConversation = false
            displayCache.removeAll()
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
        if let existing = try? database.fetchConversation(id: id) {
            deletedHistory.insert(existing, at: 0)
            if deletedHistory.count > 10 { deletedHistory.removeLast() }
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

    public func restoreDeletedConversation(id: UUID) async {
        guard let idx = deletedHistory.firstIndex(where: { $0.id == id }) else { return }
        let restored = deletedHistory.remove(at: idx)
        try? database.saveConversation(restored)
        refreshSummaries()
        activeConversation = restored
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
            authorNote: activeConversation.authorNote,
            authorNoteDepth: activeConversation.authorNoteDepth,
            overrideWallpaperPath: activeConversation.overrideWallpaperPath,
            overrideWallpaperDim: activeConversation.overrideWallpaperDim,
            overrideWallpaperBlur: activeConversation.overrideWallpaperBlur,
            overrideWallpaperBlurStyle: activeConversation.overrideWallpaperBlurStyle,
            overrideWallpaperBlurHeightFraction: activeConversation.overrideWallpaperBlurHeightFraction,
            overrideTemperature: activeConversation.overrideTemperature,
            overrideTopP: activeConversation.overrideTopP,
            overrideTopK: activeConversation.overrideTopK,
            overrideMinP: activeConversation.overrideMinP,
            overrideFrequencyPenalty: activeConversation.overrideFrequencyPenalty,
            overridePresencePenalty: activeConversation.overridePresencePenalty,
            overrideRepetitionPenalty: activeConversation.overrideRepetitionPenalty,
            compactedSummary: activeConversation.compactedSummary,
            compactedUpToIndex: activeConversation.compactedUpToIndex,
            isCompacting: false,
            createdAt: Date(),
            updatedAt: Date(),
            isFork: true
        )
        activeConversation = forked
        isEphemeralConversation = false
        displayCache.removeAll()
        persistActiveConversation()
        return forked
    }

    // MARK: - Messaging & Roleplay Controls

    public func updateActiveConversation(_ transform: (inout Conversation) -> Void) {
        transform(&activeConversation)
        activeConversation.updatedAt = Date()
        displayCache.removeAll()
        if !isEphemeralConversation {
            persistActiveConversation()
        }
    }

    public func sendUserMessage(_ text: String, attachments: [ChatMessagePart], persist: Bool = true) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !attachments.isEmpty else { return }
        stopGeneration()
        isEphemeralConversation = !persist

        let finalUserText: String
        let assistant = settingsStore.activeAssistant(for: activeConversation)
        if let codec = regexCodec {
            let rules = activeRegexRules(for: activeConversation)
            finalUserText = codec.applyRegexRules(
                text: trimmed,
                rules: rules,
                placement: 1,
                stage: .persist,
                depth: 0,
                charName: assistant.effectiveChatName,
                userName: activePersona().name
            )
        } else {
            finalUserText = trimmed
        }

        var parts: [ChatMessagePart] = []
        if !finalUserText.isEmpty {
            parts.append(.text(id: UUID(), text: finalUserText))
        }
        parts.append(contentsOf: attachments)

        let userMsg = ChatMessage(role: .user, parts: parts, createdAt: Date())
        activeConversation.messageNodes.append(MessageNode(messages: [userMsg], selectIndex: 0))
        if activeConversation.title.isEmpty && !trimmed.isEmpty {
            let initialTitle = String(trimmed.prefix(48))
            activeConversation.title = initialTitle
            initialPrefixTitleByConv[activeConversation.id] = initialTitle
        }
        activeConversation.updatedAt = Date()
        if persist {
            persistActiveConversation()
        }

        await runAssistantGeneration(replacingNodeIndex: nil, extraDirective: nil, persist: persist)
    }

    public func continueLastMessage() async {
        guard !isGenerating else { return }
        let assistant = settingsStore.activeAssistant(for: activeConversation)
        let prompt = settingsStore.displaySetting.rpContinuePrompt
        let msg = ChatMessage(role: .user, parts: [.text(id: UUID(), text: expandSimpleMacros(prompt, assistant: assistant))])
        await runAssistantGeneration(replacingNodeIndex: nil, extraDirective: msg)
    }

    public func impersonateUserDraft() async -> String? {
        guard let (provider, model) = settingsStore.activeModel() else { return nil }
        let keys = resolveApiKeys(for: provider)
        let assistant = settingsStore.activeAssistant(for: activeConversation)
        let activePreset = resolveActivePreset(for: activeConversation)
        let effSamplers = effectiveSamplers(for: activeConversation, preset: activePreset)
        let directive = expandSimpleMacros(settingsStore.displaySetting.rpImpersonatePrompt, assistant: assistant)
        let history = activeConversation.currentMessages + [ChatMessage(role: .user, parts: [.text(id: UUID(), text: directive)])]
        let assembled = assemblePrompt(history: history, assistant: assistant, model: model)
        let persona = activePersona()
        let sys = [
            assembled.systemPrompt ?? "",
            "Write only the user's (\(persona.name)) next in-character response with no meta commentary."
        ].filter { !$0.isEmpty }.joined(separator: "\n\n")
        let candidates = keys.isEmpty ? [""] : keys
        for apiKey in candidates {
            do {
                var draft = ""
                let stream = aiClient.streamCompletion(
                    provider: provider,
                    model: model,
                    apiKey: apiKey,
                    messages: assembled.messages,
                    systemPrompt: sys,
                    temperature: activeConversation.overrideTemperature ?? assistant.temperature ?? 0.85,
                    topP: activeConversation.overrideTopP ?? assistant.topP,
                    maxTokens: 320,
                    samplers: effSamplers
                )
                for try await delta in stream {
                    if case .text(let chunk) = delta { draft.append(chunk) }
                }
                return draft.trimmingCharacters(in: .whitespacesAndNewlines)
            } catch let err as AIProviderError {
                lastError = err.localizedDescription
                if case .httpError(let code, _) = err, [401, 402, 403, 429, 500, 502, 503, 504].contains(code) {
                    continue
                }
                return nil
            } catch {
                lastError = error.localizedDescription
                return nil
            }
        }
        return nil
    }

    public func stopGeneration() {
        generationTask?.cancel()
        generationTask = nil
        isGenerating = false
    }

    public func regenerateLastResponse() async {
        guard let lastNodeIndex = activeConversation.messageNodes.indices.last else { return }
        if activeConversation.messageNodes[lastNodeIndex].role == .assistant {
            await runAssistantGeneration(replacingNodeIndex: lastNodeIndex, extraDirective: nil)
        } else {
            await runAssistantGeneration(replacingNodeIndex: nil, extraDirective: nil)
        }
    }

    public func switchVersion(nodeId: UUID, delta: Int) async {
        guard let idx = activeConversation.messageNodes.firstIndex(where: { $0.id == nodeId }) else { return }
        let count = activeConversation.messageNodes[idx].messages.count
        guard count > 1 else { return }
        let next = (activeConversation.messageNodes[idx].selectIndex + delta + count) % count
        activeConversation.messageNodes[idx].selectIndex = next
        activeConversation.updatedAt = Date()
        displayCache.removeAll()
        persistActiveConversation()
        haptics.perform(.tick, enabled: settingsStore.displaySetting.enableUIHaptics)
    }

    public func deleteMessage(nodeId: UUID) async {
        guard let removedIdx = activeConversation.messageNodes.firstIndex(where: { $0.id == nodeId }) else { return }
        activeConversation.messageNodes.remove(at: removedIdx)
        if activeConversation.truncateIndex >= 0 {
            if removedIdx < activeConversation.truncateIndex {
                activeConversation.truncateIndex -= 1
            } else if removedIdx == activeConversation.truncateIndex {
                activeConversation.truncateIndex = min(activeConversation.truncateIndex, activeConversation.messageNodes.count - 1)
            }
        }
        if activeConversation.compactedUpToIndex > 0 && removedIdx < activeConversation.compactedUpToIndex {
            activeConversation.compactedUpToIndex = max(0, activeConversation.compactedUpToIndex - 1)
        }
        activeConversation.updatedAt = Date()
        displayCache.removeAll()
        cachedContextBreakdown = nil
        if !isEphemeralConversation {
            persistActiveConversation()
        }
        haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
    }

    public func deleteMessageVersion(nodeId: UUID) async {
        guard let idx = activeConversation.messageNodes.firstIndex(where: { $0.id == nodeId }) else { return }
        if activeConversation.messageNodes[idx].messages.count > 1 {
            let sel = max(0, min(activeConversation.messageNodes[idx].selectIndex, activeConversation.messageNodes[idx].messages.count - 1))
            activeConversation.messageNodes[idx].messages.remove(at: sel)
            activeConversation.messageNodes[idx].selectIndex = max(0, min(sel, activeConversation.messageNodes[idx].messages.count - 1))
            activeConversation.updatedAt = Date()
            displayCache.removeAll()
            if !isEphemeralConversation {
                persistActiveConversation()
            }
            haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
        } else {
            await deleteMessage(nodeId: nodeId)
        }
    }

    public func editMessage(nodeId: UUID, newText: String) async {
        guard let idx = activeConversation.messageNodes.firstIndex(where: { $0.id == nodeId }) else { return }
        let sel = activeConversation.messageNodes[idx].selectIndex
        guard sel < activeConversation.messageNodes[idx].messages.count else { return }
        var msg = activeConversation.messageNodes[idx].messages[sel]
        var updatedText = newText
        if let codec = regexCodec {
            let assistant = settingsStore.activeAssistant(for: activeConversation)
            let editRules = activeRegexRules(for: activeConversation).filter(\.runOnEdit)
            if !editRules.isEmpty {
                updatedText = codec.applyRegexRules(
                    text: newText,
                    rules: editRules,
                    placement: msg.role == .user ? 1 : 2,
                    stage: .persist,
                    depth: 0,
                    charName: assistant.effectiveChatName,
                    userName: activePersona().name
                )
            }
        }
        var otherParts = msg.parts.filter {
            if case .text = $0 { return false }
            return true
        }
        let existingTextId = msg.parts.first(where: { if case .text = $0 { return true }; return false })?.id ?? UUID()
        otherParts.insert(.text(id: existingTextId, text: updatedText), at: 0)
        msg.parts = otherParts
        activeConversation.messageNodes[idx].messages[sel] = msg
        activeConversation.updatedAt = Date()
        displayCache.removeAll()
        persistActiveConversation()
    }

    // MARK: - Display Regex Rendering (Vexa/Sola Flightdeck HTML)

    public func displayText(for message: ChatMessage, messageIndexFromEnd: Int) -> String {
        let raw = message.plainText
        guard !raw.isEmpty, let codec = regexCodec else { return raw }
        let rules = activeRegexRules(for: activeConversation)
        guard !rules.isEmpty else { return raw }

        let placement = message.role == .user ? 1 : 2
        let digest = Self.rulesDigest(rules)
        let cacheKey = "\(message.id.uuidString)|\(raw.hashValue)|\(digest)|\(messageIndexFromEnd)|\(placement)"
        if let cached = displayCache[cacheKey] {
            return cached
        }
        let assistant = settingsStore.activeAssistant(for: activeConversation)
        let transformed = codec.applyRegexRules(
            text: raw,
            rules: rules,
            placement: placement,
            stage: .display,
            depth: messageIndexFromEnd,
            charName: assistant.effectiveChatName,
            userName: activePersona().name
        )
        if displayCache.count > 250 { displayCache.removeAll() }
        displayCache[cacheKey] = transformed
        return transformed
    }

    // MARK: - Export & Spontaneous Follow-Ups

    public func exportConversation(_ conversation: Conversation, format: ChatExportFormat) -> String {
        let assistant = settingsStore.activeAssistant(for: conversation)
        let personaName = activePersona().name
        switch format {
        case .markdown:
            var out = ["# \(conversation.title.isEmpty ? assistant.effectiveDisplayName : conversation.title)\n"]
            for msg in conversation.currentMessages {
                let speaker = msg.role == .user ? personaName : assistant.effectiveChatName
                out.append("### \(speaker)\n\(msg.plainText)\n")
            }
            return out.joined(separator: "\n")
        case .plainText:
            return conversation.currentMessages.map { msg in
                let speaker = msg.role == .user ? personaName : assistant.effectiveChatName
                return "\(speaker): \(msg.plainText)"
            }.joined(separator: "\n\n")
        case .json:
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            enc.dateEncodingStrategy = .iso8601
            guard let data = try? enc.encode(conversation),
                  let str = String(data: data, encoding: .utf8) else { return "{}" }
            return str
        }
    }

    public func checkSpontaneousMessages() async {
        let assistant = settingsStore.activeAssistant(for: activeConversation)
        guard assistant.enableSpontaneousMessages, !isGenerating else { return }
        let lastSent = activeConversation.lastSpontaneousAt ?? activeConversation.updatedAt
        let elapsedMins = Date().timeIntervalSince(lastSent) / 60.0
        guard elapsedMins >= Double(max(5, assistant.spontaneousIntervalMinutes)),
              !activeConversation.messageNodes.isEmpty else { return }
        activeConversation.lastSpontaneousAt = Date()
        let nudge = ChatMessage(
            role: .user,
            parts: [.text(id: UUID(), text: "(A moment has passed. Send a natural in-character check-in message to \(activePersona().name).)")]
        )
        await runAssistantGeneration(replacingNodeIndex: nil, extraDirective: nudge)
    }

    // MARK: - Streaming Execution

    private func resolveActiveModel(for assistant: AssistantProfile) -> (AIProviderConfig, AIModel)? {
        if let selectedId = settingsStore.selectedChatModelId {
            for p in settingsStore.providers where p.enabled {
                if let m = p.models.first(where: { $0.id == selectedId }) {
                    return (p, m)
                }
            }
        }
        return settingsStore.activeModel()
    }

    private func runAssistantGeneration(replacingNodeIndex: Int?, extraDirective: ChatMessage?, persist: Bool = true) async {
        lastError = nil
        let assistant = settingsStore.activeAssistant(for: activeConversation)
        guard let (provider, model) = resolveActiveModel(for: assistant) else {
            lastError = "No active AI model configured. Open Settings → Providers to add one."
            haptics.perform(.error, enabled: settingsStore.displaySetting.enableUIHaptics)
            return
        }

        let keysToTry = resolveApiKeys(for: provider)
        let targetNodeIndex: Int
        let versionIndex: Int
        let versionTag: String
        let assistantMsgId = UUID()
        let stableTextPartId = UUID()
        let stableReasoningPartId = UUID()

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

        var rawHistory = Array(activeConversation.currentMessages.dropLast()).filter { msg in
            // Exclude previously failed error placeholders from being sent back to the LLM as real dialogue
            if msg.role == .assistant && msg.plainText.hasPrefix("Error: ") && msg.usage == nil && msg.generationDurationMs == nil {
                return false
            }
            return true
        }
        if let extraDirective { rawHistory.append(extraDirective) }

        // Respect truncateIndex, defaultTruncateWindow & autoPruneOverflow budget
        let budget = activeConversation.perChatContextBudget ?? settingsStore.displaySetting.contextBudgetConfig
        let effectiveTruncate = activeConversation.truncateIndex >= 0
            ? activeConversation.truncateIndex
            : (settingsStore.displaySetting.defaultTruncateWindow > 0 ? max(0, rawHistory.count - settingsStore.displaySetting.defaultTruncateWindow) : -1)
        if effectiveTruncate >= 0 && effectiveTruncate < rawHistory.count {
            rawHistory = Array(rawHistory[effectiveTruncate...])
        }
        if budget.autoPruneOverflow {
            let maxHistTok = max(512, budget.chatHistoryTokenBudget)
            var tok = 0
            var kept: [ChatMessage] = []
            for msg in rawHistory.reversed() {
                let cost = max(8, ContextBudgetCalculator.estimateTokens(msg.plainText))
                if tok + cost > maxHistTok && !kept.isEmpty { break }
                tok += cost
                kept.append(msg)
            }
            rawHistory = kept.reversed()
        }

        let targetConvId = activeConversation.id
        let queryEmbedding = await resolveQueryEmbeddingIfConfigured(for: rawHistory.last?.plainText ?? "")
        let assembled = assemblePrompt(history: rawHistory, assistant: assistant, model: model, queryEmbedding: queryEmbedding)
        let activePreset = resolveActivePreset(for: activeConversation)
        let mergedSamplers = effectiveSamplers(for: activeConversation, preset: activePreset)
        let effTemp = activeConversation.overrideTemperature ?? assistant.temperature
        let effTopP = activeConversation.overrideTopP ?? assistant.topP
        let startTime = Date()
        let runId = UUID()
        activeGenerationId = runId
        isGenerating = true

        generationTask = Task { [weak self] in
            guard let self else { return }
            var accText = ""
            var accReasoning = ""
            var accUsage: TokenUsage? = nil
            var lastUIEmit = Date.distantPast
            var succeeded = false
            var lastStreamError: Error?

            let candidates = keysToTry.isEmpty ? [""] : keysToTry
            for apiKey in candidates {
                accText = ""
                accReasoning = ""
                do {
                    let stream = aiClient.streamCompletion(
                        provider: provider,
                        model: model,
                        apiKey: apiKey,
                        messages: assembled.messages,
                        systemPrompt: assembled.systemPrompt,
                        temperature: effTemp,
                        topP: effTopP,
                        maxTokens: assistant.maxTokens,
                        samplers: mergedSamplers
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
                        let now = Date()
                        if now.timeIntervalSince(lastUIEmit) >= 0.033 {
                            guard activeGenerationId == runId, activeConversation.id == targetConvId else { return }
                            lastUIEmit = now
                            updateStreamingMessage(
                                nodeIndex: targetNodeIndex,
                                messageIndex: versionIndex,
                                textPartId: stableTextPartId,
                                reasoningPartId: stableReasoningPartId,
                                text: accText,
                                reasoning: accReasoning,
                                usage: accUsage,
                                finished: false,
                                durationMs: nil,
                                usedLorebooks: assembled.lorebookNames,
                                usedMemories: assembled.memoryCount
                            )
                        }
                    }
                    succeeded = true
                    break
                } catch is CancellationError {
                    guard activeGenerationId == runId, activeConversation.id == targetConvId else { return }
                    if !accText.isEmpty || !accReasoning.isEmpty {
                        updateStreamingMessage(
                            nodeIndex: targetNodeIndex,
                            messageIndex: versionIndex,
                            textPartId: stableTextPartId,
                            reasoningPartId: stableReasoningPartId,
                            text: accText,
                            reasoning: accReasoning,
                            usage: accUsage,
                            finished: true,
                            durationMs: Int64(Date().timeIntervalSince(startTime) * 1000.0),
                            usedLorebooks: assembled.lorebookNames,
                            usedMemories: assembled.memoryCount
                        )
                    }
                    isGenerating = false
                    if persist && !isEphemeralConversation {
                        persistActiveConversation()
                    }
                    return
                } catch let err as AIProviderError {
                    lastStreamError = err
                    if case .httpError(let code, _) = err, [401, 402, 403, 429, 500, 502, 503, 504].contains(code), accText.isEmpty {
                        continue // Rotate to next key in keyPool
                    }
                    break
                } catch {
                    lastStreamError = error
                    break
                }
            }

            guard activeGenerationId == runId, activeConversation.id == targetConvId else { return }

            if succeeded {
                let elapsedMs = Int64(Date().timeIntervalSince(startTime) * 1000.0)
                let finalRules = activeRegexRules(for: activeConversation)
                let finalText: String
                if let codec = regexCodec, !finalRules.isEmpty {
                    finalText = codec.applyRegexRules(
                        text: accText,
                        rules: finalRules,
                        placement: 2,
                        stage: .persist,
                        depth: 0,
                        charName: assistant.effectiveChatName,
                        userName: activePersona().name
                    )
                } else {
                    finalText = accText
                }

                updateStreamingMessage(
                    nodeIndex: targetNodeIndex,
                    messageIndex: versionIndex,
                    textPartId: stableTextPartId,
                    reasoningPartId: stableReasoningPartId,
                    text: finalText,
                    reasoning: accReasoning,
                    usage: accUsage,
                    finished: true,
                    durationMs: elapsedMs,
                    usedLorebooks: assembled.lorebookNames,
                    usedMemories: assembled.memoryCount
                )
                activeConversation.updatedAt = Date()
                if persist && !isEphemeralConversation {
                    persistActiveConversation()
                }
                isGenerating = false
                if settingsStore.displaySetting.enableMessageGenerationHapticEffect {
                    haptics.perform(.success, enabled: settingsStore.displaySetting.enableUIHaptics)
                }

                // Adaptive memory extraction + Auto-title in detached non-blocking background tasks
                if persist && !isEphemeralConversation,
                   assistant.enableMemory && assistant.memoryMode == .adaptive,
                   let mm = memoryManager,
                   let lastUser = rawHistory.last(where: { $0.role == .user })?.plainText {
                    let aid = assistant.id
                    let capturedFinal = finalText
                    Task.detached(priority: .utility) {
                        _ = try? mm.extractAdaptiveClaims(assistantId: aid, userText: lastUser, assistantText: capturedFinal)
                    }
                }
                if persist && !isEphemeralConversation,
                   settingsStore.displaySetting.autoGenerateChatTitles,
                   !autoTitledConversationIds.contains(targetConvId),
                   activeConversation.messageNodes.count <= 4 {
                    Task { @MainActor [weak self] in
                        await self?.autoGenerateTitleIfNeeded(
                            conversationId: targetConvId,
                            provider: provider,
                            fallbackModel: model,
                            apiKey: keysToTry.first ?? ""
                        )
                    }
                }
            } else {
                isGenerating = false
                let msg = lastStreamError?.localizedDescription ?? "Generation failed"
                lastError = msg
                haptics.perform(.error, enabled: settingsStore.displaySetting.enableUIHaptics)
                if accText.isEmpty && accReasoning.isEmpty, targetNodeIndex < activeConversation.messageNodes.count {
                    var node = activeConversation.messageNodes[targetNodeIndex]
                    if versionIndex < node.messages.count {
                        node.messages[versionIndex].parts = [.text(id: stableTextPartId, text: "Error: \(msg)")]
                        activeConversation.messageNodes[targetNodeIndex] = node
                    }
                } else if !accText.isEmpty || !accReasoning.isEmpty {
                    updateStreamingMessage(
                        nodeIndex: targetNodeIndex,
                        messageIndex: versionIndex,
                        textPartId: stableTextPartId,
                        reasoningPartId: stableReasoningPartId,
                        text: accText,
                        reasoning: accReasoning,
                        usage: accUsage,
                        finished: true,
                        durationMs: Int64(Date().timeIntervalSince(startTime) * 1000.0),
                        usedLorebooks: assembled.lorebookNames,
                        usedMemories: assembled.memoryCount
                    )
                }
                if persist && !isEphemeralConversation {
                    persistActiveConversation()
                }
            }
        }
        await generationTask?.value
    }

    private func updateStreamingMessage(
        nodeIndex: Int,
        messageIndex: Int,
        textPartId: UUID,
        reasoningPartId: UUID,
        text: String,
        reasoning: String,
        usage: TokenUsage?,
        finished: Bool,
        durationMs: Int64?,
        usedLorebooks: [String],
        usedMemories: Int
    ) {
        guard nodeIndex < activeConversation.messageNodes.count else { return }
        var node = activeConversation.messageNodes[nodeIndex]
        guard messageIndex < node.messages.count else { return }
        var msg = node.messages[messageIndex]

        var parts: [ChatMessagePart] = []
        if !reasoning.isEmpty {
            parts.append(.reasoning(id: reasoningPartId, text: reasoning, title: "Reasoning", finished: finished))
        }
        if !text.isEmpty {
            parts.append(.text(id: textPartId, text: text))
        }
        msg.parts = parts
        msg.usedLorebookNames = usedLorebooks
        msg.usedMemoryCount = usedMemories
        if let usage { msg.usage = usage }
        if let durationMs { msg.generationDurationMs = durationMs }
        node.messages[messageIndex] = msg
        activeConversation.messageNodes[nodeIndex] = node
    }

    // MARK: - Full Roleplay Prompt Assembly

    private func resolveQueryEmbeddingIfConfigured(for text: String) async -> [Double]? {
        let assistant = settingsStore.activeAssistant(for: activeConversation)
        guard assistant.enableMemory && assistant.memoryMode != .off else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let embModelId = settingsStore.embeddingModelId else { return nil }
        for prov in settingsStore.providers where prov.enabled {
            if let model = prov.models.first(where: { $0.id == embModelId }) {
                let key = resolveApiKeys(for: prov).first ?? ""
                return try? await aiClient.generateEmbedding(text: trimmed, provider: prov, model: model, apiKey: key)
            }
        }
        return nil
    }

    func effectiveSamplers(for conv: Conversation, preset: ChatPreset?) -> PresetSamplers? {
        let hasOverride = conv.overrideTemperature != nil
            || conv.overrideTopP != nil
            || conv.overrideTopK != nil
            || conv.overrideMinP != nil
            || conv.overrideFrequencyPenalty != nil
            || conv.overridePresencePenalty != nil
            || conv.overrideRepetitionPenalty != nil
        guard preset != nil || hasOverride else { return nil }
        var s = preset?.samplers ?? PresetSamplers()
        if hasOverride { s.enabled = true }
        if let v = conv.overrideTemperature { s.temperature = v }
        if let v = conv.overrideTopP { s.topP = v }
        if let v = conv.overrideTopK { s.topK = v }
        if let v = conv.overrideMinP { s.minP = v }
        if let v = conv.overrideFrequencyPenalty { s.frequencyPenalty = v }
        if let v = conv.overridePresencePenalty { s.presencePenalty = v }
        if let v = conv.overrideRepetitionPenalty { s.repetitionPenalty = v }
        return s
    }

    public static func applyTtsTextFilters(_ text: String, rules: [TtsFilterRule]) -> String {
        var result = text
        for rule in rules where rule.enabled && !rule.pattern.isEmpty {
            if let regex = try? NSRegularExpression(pattern: rule.pattern, options: [.dotMatchesLineSeparators]) {
                let range = NSRange(result.startIndex..., in: result)
                result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: rule.replacement)
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func assemblePrompt(
        history: [ChatMessage],
        assistant: AssistantProfile,
        model: AIModel,
        queryEmbedding: [Double]? = nil
    ) -> (systemPrompt: String?, messages: [ChatMessage], lorebookNames: [String], memoryCount: Int) {
        let persona = activePersona()
        let personaLoreIds = Set(persona.enabledLorebookIds.compactMap(UUID.init(uuidString:)))
        let activeLoreIds = (activeConversation.enabledLorebookIds ?? assistant.enabledLorebookIds).union(personaLoreIds)
        let activeLorebooks = settingsStore.lorebooks.filter { $0.enabled && activeLoreIds.contains($0.id) }
        let budgetCfg = activeConversation.perChatContextBudget ?? settingsStore.displaySetting.contextBudgetConfig
        let triggeredLore = LorebookEngine.selectTriggeredEntries(
            lorebooks: activeLorebooks,
            messages: history,
            tokenBudget: budgetCfg.memoryLorebookTokenBudget
        )
        let loreBefore = triggeredLore.filter { $0.injectionPosition == .beforeSystem }.map(\.prompt).joined(separator: "\n\n")
        let loreAfter = triggeredLore.filter { $0.injectionPosition == .afterSystem }.map(\.prompt).joined(separator: "\n\n")
        let loreTopOfChat = triggeredLore.filter { $0.injectionPosition == .topOfChat }.map(\.prompt).joined(separator: "\n\n")
        let loreBeforeLatestEntries = triggeredLore.filter { $0.injectionPosition == .beforeLatest }
        let loreAtDepthEntries = triggeredLore.filter { $0.injectionPosition == .atDepth }
        let lorebookNames = Array(Set(triggeredLore.map(\.name))).sorted()

        var retrievedMemories: [AssistantMemory] = []
        let memoryPrompt: String
        if assistant.enableMemory && assistant.memoryMode != .off, let mm = memoryManager {
            let query = history.last?.plainText ?? ""
            retrievedMemories = (try? mm.searchRelevantMemories(
                assistantId: assistant.id,
                query: query,
                queryEmbedding: queryEmbedding,
                limit: max(1, settingsStore.displaySetting.memoryRagLimit),
                minScore: settingsStore.displaySetting.memorySimilarityThreshold
            )) ?? []
            memoryPrompt = MemoryEngine.renderMemoryPrompt(memories: retrievedMemories)
        } else {
            memoryPrompt = ""
        }

        // Apply prompt-only regex rules to history before assembly
        let rules = activeRegexRules(for: activeConversation)
        var promptHistory: [ChatMessage] = history.enumerated().map { idx, msg in
            guard let codec = regexCodec, !rules.isEmpty else { return msg }
            let depth = history.count - 1 - idx
            let placement = msg.role == .user ? 1 : 2
            let replaced = codec.applyRegexRules(
                text: msg.plainText,
                rules: rules,
                placement: placement,
                stage: .prompt,
                depth: depth,
                charName: assistant.effectiveChatName,
                userName: persona.name
            )
            var copy = msg
            var nonText = msg.parts.filter { if case .text = $0 { return false }; return true }
            if !replaced.isEmpty {
                let textId = msg.parts.first(where: { if case .text = $0 { return true }; return false })?.id ?? UUID()
                nonText.insert(.text(id: textId, text: replaced), at: 0)
            }
            copy.parts = nonText
            return copy
        }

        // Prepend compactedSummary & topOfChat lore as context messages
        if let summary = activeConversation.compactedSummary?.trimmingCharacters(in: .whitespacesAndNewlines), !summary.isEmpty {
            promptHistory.insert(ChatMessage(role: .system, parts: [.text(id: UUID(), text: "[Earlier conversation summary]\n\(summary)")]), at: 0)
        }
        if !loreTopOfChat.isEmpty {
            promptHistory.insert(ChatMessage(role: .system, parts: [.text(id: UUID(), text: loreTopOfChat)]), at: 0)
        }

        let macroCtx = RoleplayPromptAssembler.MacroContext(
            charName: assistant.effectiveChatName,
            userName: persona.name,
            modelName: model.displayName,
            lastMessage: history.last?.plainText ?? "",
            lastUserMessage: history.last(where: { $0.role == .user })?.plainText ?? "",
            lastCharMessage: history.last(where: { $0.role == .assistant })?.plainText ?? "",
            userPronouns: persona.pronouns,
            personaDescription: persona.description,
            charDescription: assistant.systemPrompt,
            charPersonality: assistant.personality ?? "",
            scenario: assistant.scenario ?? ""
        )

        var combinedInjections = settingsStore.globalPromptInjections + assistant.promptInjections
        let note = activeConversation.authorNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty {
            combinedInjections.append(PromptInjection(
                id: "author_note",
                name: "Author's Note",
                content: note,
                role: .system,
                depth: max(0, activeConversation.authorNoteDepth),
                enabled: true
            ))
        }
        for entry in loreBeforeLatestEntries {
            combinedInjections.append(PromptInjection(
                id: "wi_latest_\(entry.id.uuidString)",
                name: entry.name,
                content: entry.prompt,
                role: entry.role,
                depth: 1,
                enabled: true
            ))
        }
        for entry in loreAtDepthEntries {
            combinedInjections.append(PromptInjection(
                id: "wi_depth_\(entry.id.uuidString)",
                name: entry.name,
                content: entry.prompt,
                role: entry.role,
                depth: max(0, entry.depth),
                enabled: true
            ))
        }

        let personaBlock = [
            persona.description,
            persona.pronouns.isEmpty ? "" : "Pronouns: \(persona.pronouns)",
        ].filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.joined(separator: "\n")

        let rpPrefill = settingsStore.displaySetting.rpPrefillEnabled ? settingsStore.displaySetting.rpPrefillText : ""

        if let preset = resolveActivePreset(for: activeConversation) {
            let compiled = RoleplayPromptAssembler.compilePresetMessages(
                input: .init(
                    preset: preset,
                    worldInfoBefore: loreBefore,
                    worldInfoAfter: loreAfter,
                    personaBlock: personaBlock,
                    charDescriptionBlock: assistant.systemPrompt,
                    charPersonalityBlock: assistant.personality ?? "",
                    scenarioBlock: assistant.scenario ?? "",
                    exampleDialogueBlock: assistant.exampleDialogue ?? "",
                    extraSystemPreamble: memoryPrompt,
                    extraSystemPostamble: "",
                    promptInjections: combinedInjections,
                    historyMessages: promptHistory,
                    rpPrefill: rpPrefill
                ),
                ctx: macroCtx
            )
            return (compiled.systemPrompt, compiled.messages, lorebookNames, retrievedMemories.count)
        }

        // Default non-preset path includes persona, exampleDialogue, authorNote, summary, lorebooks & injections
        var sysBlocks: [String] = []
        if !loreBefore.isEmpty { sysBlocks.append(loreBefore) }
        if !personaBlock.isEmpty { sysBlocks.append("[User Persona: \(persona.name)]\n\(personaBlock)") }
        if !assistant.systemPrompt.isEmpty { sysBlocks.append(assistant.systemPrompt) }
        if let p = assistant.personality, !p.isEmpty { sysBlocks.append(p) }
        if let s = assistant.scenario, !s.isEmpty { sysBlocks.append("<Scenario>\n\(s)\n</Scenario>") }
        if let ex = assistant.exampleDialogue, !ex.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sysBlocks.append("<ExampleDialogue>\n\(ex)\n</ExampleDialogue>")
        }
        if !loreAfter.isEmpty { sysBlocks.append(loreAfter) }
        if !memoryPrompt.isEmpty { sysBlocks.append(memoryPrompt) }

        let evaluatedSys = RoleplayPromptAssembler.evaluatePresetMacros(sysBlocks.joined(separator: "\n\n"), ctx: macroCtx)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var msgs = promptHistory
        if !combinedInjections.isEmpty {
            let injBlocks = combinedInjections.enumerated().compactMap { idx, inj -> PresetPromptBlock? in
                guard inj.enabled else { return nil }
                return PresetPromptBlock(
                    identifier: inj.id,
                    name: inj.name,
                    role: inj.role,
                    content: inj.content,
                    enabled: true,
                    injectionPosition: .depth,
                    injectionDepth: inj.depth,
                    injectionOrder: idx
                )
            }
            msgs = RoleplayPromptAssembler.injectDepthBlocks(history: msgs, depthBlocks: injBlocks, ctx: macroCtx)
        }
        if !rpPrefill.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let evaluatedPrefill = RoleplayPromptAssembler.evaluatePresetMacros(rpPrefill, ctx: macroCtx)
            msgs.append(ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: evaluatedPrefill)]))
        }
        return (evaluatedSys.isEmpty ? nil : evaluatedSys, msgs, lorebookNames, retrievedMemories.count)
    }

    public func regenerateTitle(for id: UUID) async {
        guard let targetConv = (activeConversation.id == id ? activeConversation : (try? database.fetchConversation(id: id))) else { return }
        let snippet = targetConv.currentMessages.prefix(4)
            .map { "\($0.role.rawValue): \($0.plainText.prefix(240))" }
            .joined(separator: "\n")
        guard !snippet.isEmpty else { return }

        let targetId = settingsStore.titleModelId
        let chosen: (AIProviderConfig, AIModel)? = targetId.flatMap { tid in
            for p in settingsStore.providers where p.enabled {
                if let m = p.models.first(where: { $0.id == tid }) { return (p, m) }
            }
            return nil
        } ?? settingsStore.activeModel()
        guard let chosen else { return }

        let titleTemplate = settingsStore.titlePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let instruction = titleTemplate.isEmpty
            ? "Summarize this conversation into a concise 3 to 5 word title without quotes:\n\n\(snippet)"
            : "\(titleTemplate)\n\n\(snippet)"
        let keys = resolveApiKeys(for: chosen.0)
        for key in (keys.isEmpty ? [""] : keys) {
            var generated = ""
            do {
                let stream = aiClient.streamCompletion(
                    provider: chosen.0,
                    model: chosen.1,
                    apiKey: key,
                    messages: [ChatMessage(role: .user, parts: [.text(id: UUID(), text: instruction)])],
                    systemPrompt: "Respond with only a short title.",
                    temperature: 0.3,
                    topP: nil,
                    maxTokens: 24,
                    samplers: nil
                )
                for try await delta in stream {
                    if case .text(let chunk) = delta { generated.append(chunk) }
                }
                let clean = generated.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
                guard !clean.isEmpty else { continue }
                await renameConversation(id: id, title: String(clean.prefix(60)))
                return
            } catch {
                continue
            }
        }
    }

    private func autoGenerateTitleIfNeeded(conversationId: UUID, provider: AIProviderConfig, fallbackModel: AIModel, apiKey: String) async {
        // Never overwrite a user-renamed title
        guard activeConversation.id == conversationId else { return }
        let expectedInitial = initialPrefixTitleByConv[conversationId] ?? ""
        guard activeConversation.title.isEmpty || activeConversation.title == expectedInitial else { return }

        let messages = activeConversation.currentMessages.prefix(4)
        let convoSnippet = messages.map { "\($0.role.rawValue): \($0.plainText.prefix(240))" }.joined(separator: "\n")
        guard !convoSnippet.isEmpty else { return }

        let targetId = settingsStore.titleModelId
        let chosen: (AIProviderConfig, AIModel) = targetId.flatMap { tid in
            for p in settingsStore.providers where p.enabled {
                if let m = p.models.first(where: { $0.id == tid }) { return (p, m) }
            }
            return nil
        } ?? (provider, fallbackModel)

        let titleTemplate = settingsStore.titlePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleInstruction = titleTemplate.isEmpty
            ? "Summarize this conversation into a concise 3 to 5 word title without quotes:\n\n\(convoSnippet)"
            : "\(titleTemplate)\n\n\(convoSnippet)"

        let titleKeys = resolveApiKeys(for: chosen.0)
        let candidates = titleKeys.isEmpty ? [apiKey] : titleKeys
        for candidateKey in candidates {
            var generated = ""
            do {
                let stream = aiClient.streamCompletion(
                    provider: chosen.0,
                    model: chosen.1,
                    apiKey: candidateKey,
                    messages: [ChatMessage(role: .user, parts: [.text(id: UUID(), text: titleInstruction)])],
                    systemPrompt: "Respond with only a short title.",
                    temperature: 0.3,
                    topP: nil,
                    maxTokens: 24,
                    samplers: nil
                )
                for try await delta in stream {
                    if case .text(let chunk) = delta { generated.append(chunk) }
                }
                let cleanTitle = generated.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
                guard !cleanTitle.isEmpty, activeConversation.id == conversationId else { return }
                activeConversation.title = String(cleanTitle.prefix(60))
                autoTitledConversationIds.insert(conversationId)
                persistActiveConversation()
                return
            } catch {
                continue
            }
        }
    }

    private static func rulesDigest(_ rules: [PresetRegexRule]) -> Int {
        var hasher = Hasher()
        for r in rules {
            hasher.combine(r.id)
            hasher.combine(r.enabled)
            hasher.combine(r.findRegex)
            hasher.combine(r.replaceString)
            hasher.combine(r.trimStrings)
            hasher.combine(r.placement)
            hasher.combine(r.markdownOnly)
            hasher.combine(r.promptOnly)
            hasher.combine(r.runOnEdit)
            hasher.combine(r.substituteRegex)
            hasher.combine(r.minDepth)
            hasher.combine(r.maxDepth)
        }
        return hasher.finalize()
    }

    private func resolveActivePreset(for conv: Conversation) -> ChatPreset? {
        let presetId = conv.activeChatPresetId ?? settingsStore.displaySetting.activeChatPresetId
        return presetId.flatMap { id in settingsStore.chatPresets.first(where: { $0.id == id }) }
    }

    private func resolveApiKeys(for provider: AIProviderConfig) -> [String] {
        var keys: [String] = []
        let primaryKeyId = "provider.\(provider.id.uuidString)"
        if !provider.disabledKeyIds.contains(primaryKeyId),
           let primary = keychain.loadSecret(forKey: primaryKeyId)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !primary.isEmpty {
            keys.append(primary)
        }
        for keyId in provider.keyPool where !provider.disabledKeyIds.contains(keyId) {
            if let secret = keychain.loadSecret(forKey: keyId)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !secret.isEmpty,
               !keys.contains(secret) {
                keys.append(secret)
            }
        }
        guard keys.count > 1 else { return keys }
        switch provider.keyRotationStrategy {
        case .sticky, .priority:
            return keys
        case .roundRobin:
            let start = (roundRobinKeyCursor[provider.id] ?? 0) % keys.count
            roundRobinKeyCursor[provider.id] = (start + 1) % keys.count
            return Array(keys[start...]) + Array(keys[..<start])
        }
    }

    private func activePersona() -> UserPersona {
        let activeId = settingsStore.displaySetting.activePersonaId
        return settingsStore.personas.first(where: { $0.id == activeId })
            ?? settingsStore.personas.first
            ?? UserPersona()
    }

    private func expandSimpleMacros(_ text: String, assistant: AssistantProfile) -> String {
        let ctx = RoleplayPromptAssembler.MacroContext(
            charName: assistant.effectiveChatName,
            userName: activePersona().name,
            userPronouns: activePersona().pronouns,
            personaDescription: activePersona().description,
            charDescription: assistant.systemPrompt,
            charPersonality: assistant.personality ?? "",
            scenario: assistant.scenario ?? ""
        )
        return RoleplayPromptAssembler.evaluatePresetMacros(text, ctx: ctx)
    }

    private func activeRegexRules(for conv: Conversation) -> [PresetRegexRule] {
        let presetRules = resolveActivePreset(for: conv)?.regexes ?? []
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
