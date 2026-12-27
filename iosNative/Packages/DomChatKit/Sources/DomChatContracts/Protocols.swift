import Foundation

// MARK: - Haptics

public enum HapticPattern: Sendable {
    case tick
    case pop
    case thud
    case buildup
    case dragStart
    case dragEnd
    case send
    case scrollEdge
    case selection
    case cancel
    case success
    case error
}

@MainActor
public protocol HapticPerforming: AnyObject {
    func perform(_ pattern: HapticPattern, enabled: Bool)
}

// MARK: - Keychain

public protocol KeychainStoring: Sendable {
    func saveSecret(_ value: String, forKey key: String) throws
    func loadSecret(forKey key: String) -> String?
    func deleteSecret(forKey key: String) throws
}

// MARK: - Streaming AI Events

public enum StreamDelta: Sendable {
    case text(String)
    case reasoning(String)
    case usage(TokenUsage)
    case finished
}

public protocol AIStreamingClientProtocol: Sendable {
    func streamCompletion(
        provider: AIProviderConfig,
        model: AIModel,
        apiKey: String,
        messages: [ChatMessage],
        systemPrompt: String?,
        temperature: Double?,
        topP: Double?,
        maxTokens: Int?,
        samplers: PresetSamplers?
    ) -> AsyncThrowingStream<StreamDelta, Error>

    func fetchModels(provider: AIProviderConfig, apiKey: String) async throws -> [AIModel]
    func generateEmbedding(text: String, provider: AIProviderConfig, model: AIModel, apiKey: String) async throws -> [Double]
}

public extension AIStreamingClientProtocol {
    func streamCompletion(
        provider: AIProviderConfig,
        model: AIModel,
        apiKey: String,
        messages: [ChatMessage],
        systemPrompt: String?,
        temperature: Double?,
        topP: Double?,
        maxTokens: Int?
    ) -> AsyncThrowingStream<StreamDelta, Error> {
        streamCompletion(
            provider: provider,
            model: model,
            apiKey: apiKey,
            messages: messages,
            systemPrompt: systemPrompt,
            temperature: temperature,
            topP: topP,
            maxTokens: maxTokens,
            samplers: nil
        )
    }

    func fetchModels(provider: AIProviderConfig, apiKey: String) async throws -> [AIModel] { [] }
    func generateEmbedding(text: String, provider: AIProviderConfig, model: AIModel, apiKey: String) async throws -> [Double] { [] }
}

// MARK: - Stores & Services

@MainActor
public protocol SettingsStoring: AnyObject {
    var displaySetting: DisplaySetting { get set }
    var providers: [AIProviderConfig] { get set }
    var selectedChatModelId: UUID? { get set }
    var titleModelId: UUID? { get set }
    var summarizerModelId: UUID? { get set }
    var subagentModelId: UUID? { get set }
    var suggestionModelId: UUID? { get set }
    var ocrModelId: UUID? { get set }
    var embeddingModelId: UUID? { get set }
    var imageGenerationModelId: UUID? { get set }
    var titlePrompt: String { get set }
    var suggestionPrompt: String { get set }
    var ocrPrompt: String { get set }
    var ttsTextFilters: [TtsFilterRule] { get set }
    var assistants: [AssistantProfile] { get set }
    var selectedAssistantId: UUID { get set }
    var personas: [UserPersona] { get set }
    var chatPresets: [ChatPreset] { get set }
    var globalRegexes: [PresetRegexRule] { get set }
    var globalPromptInjections: [PromptInjection] { get set }
    var lorebooks: [Lorebook] { get set }
    var ttsProviders: [TTSProviderConfig] { get set }
    var activeTTSProviderId: UUID? { get set }
    var generatedImages: [GeneratedImageItem] { get set }
    var createNewConversationOnStart: Bool { get set }
    var hasCompletedOnboarding: Bool { get set }

    func activeAssistant(for conversation: Conversation?) -> AssistantProfile
    func activeModel() -> (provider: AIProviderConfig, model: AIModel)?
    func activeTTSProvider() -> TTSProviderConfig?
    func primeColdStartDefaultAssistant()
    func updateDisplaySetting(_ transform: (inout DisplaySetting) -> Void)
    func save()
    func saveLocalAssetImage(data: Data, folder: String, fileExtension: String) -> String?
}

@MainActor
public protocol ChatServiceProtocol: AnyObject {
    var conversations: [ConversationSummary] { get }
    var activeConversation: Conversation { get }
    var isGenerating: Bool { get }
    var lastError: String? { get }
    var deletedHistory: [Conversation] { get }
    var currentContextBreakdown: ContextUsageBreakdown { get }

    func loadInitialConversation(createNewOnStart: Bool) async
    func createNewConversation(assistantId: UUID) async -> Conversation
    func selectConversation(id: UUID) async
    func togglePin(id: UUID) async
    func renameConversation(id: UUID, title: String) async
    func regenerateTitle(for id: UUID) async
    func deleteConversation(id: UUID) async
    func restoreDeletedConversation(id: UUID) async
    func forkConversation(upToMessageId: UUID) async -> Conversation

    func sendUserMessage(_ text: String, attachments: [ChatMessagePart], persist: Bool) async
    func updateActiveConversation(_ transform: (inout Conversation) -> Void)
    func continueLastMessage() async
    func impersonateUserDraft() async -> String?
    func stopGeneration()
    func regenerateLastResponse() async
    func switchVersion(nodeId: UUID, delta: Int) async
    func deleteMessage(nodeId: UUID) async
    func deleteMessageVersion(nodeId: UUID) async
    func editMessage(nodeId: UUID, newText: String) async
    func displayText(for message: ChatMessage, messageIndexFromEnd: Int) -> String
    func exportConversation(_ conversation: Conversation, format: ChatExportFormat) -> String
    func checkSpontaneousMessages() async
}

public extension ChatServiceProtocol {
    func sendUserMessage(_ text: String, attachments: [ChatMessagePart]) async {
        await sendUserMessage(text, attachments: attachments, persist: true)
    }

    func updateActiveConversation(_ transform: (inout Conversation) -> Void) {}

    func deleteMessageVersion(nodeId: UUID) async {
        await deleteMessage(nodeId: nodeId)
    }

    func regenerateTitle(for id: UUID) async {}
}

// MARK: - Codecs

public protocol PresetCodecProtocol: Sendable {
    func parseSillyTavernPreset(rawJSON: String, fileName: String?) throws -> ChatPreset
    func exportToSillyTavernJSON(preset: ChatPreset) throws -> String
}

public protocol RegexCodecProtocol: Sendable {
    func isZipPayload(_ data: Data, fileName: String?) -> Bool
    func parseRegexes(from files: [(name: String?, data: Data)]) throws -> [PresetRegexRule]
    func mergeRegexRules(existing: [PresetRegexRule], incoming: [PresetRegexRule]) -> RegexMergeResult
    func applyRegexRules(
        text: String,
        rules: [PresetRegexRule],
        placement: Int,
        stage: RegexApplyStage,
        depth: Int?,
        charName: String,
        userName: String
    ) -> String
}

public protocol CharacterCardCodecProtocol: Sendable {
    func parseCharacterCard(data: Data, fileName: String?) throws -> ParsedCharacterCard
    func exportCharacterCardV2JSON(_ assistant: AssistantProfile) throws -> String
    func exportCharacterCardPNG(_ assistant: AssistantProfile, basePNGData: Data) throws -> Data
}

public protocol LorebookCodecProtocol: Sendable {
    func parseLorebook(data: Data, fileName: String?) throws -> Lorebook
    func exportLorebookJSON(_ lorebook: Lorebook) throws -> String
}

public protocol MemoryManaging: Sendable {
    func fetchMemories(assistantId: UUID) throws -> [AssistantMemory]
    func addMemory(assistantId: UUID, content: String, kind: MemoryKind, embedding: [Double]?) throws -> AssistantMemory
    func deleteMemory(id: UUID) throws
    func searchRelevantMemories(assistantId: UUID, query: String, queryEmbedding: [Double]?, limit: Int, minScore: Double) throws -> [AssistantMemory]
    func extractAdaptiveClaims(assistantId: UUID, userText: String, assistantText: String) throws -> [AssistantMemory]
}

public extension MemoryManaging {
    @discardableResult
    func addMemory(assistantId: UUID, content: String, kind: MemoryKind) throws -> AssistantMemory {
        try addMemory(assistantId: assistantId, content: content, kind: kind, embedding: nil)
    }

    func searchRelevantMemories(assistantId: UUID, query: String, queryEmbedding: [Double]?, limit: Int) throws -> [AssistantMemory] {
        try searchRelevantMemories(assistantId: assistantId, query: query, queryEmbedding: queryEmbedding, limit: limit, minScore: 0.0)
    }

    func searchRelevantMemories(assistantId: UUID, query: String, limit: Int) throws -> [AssistantMemory] {
        try searchRelevantMemories(assistantId: assistantId, query: query, queryEmbedding: nil, limit: limit, minScore: 0.0)
    }

    func searchRelevantMemories(assistantId: UUID, query: String, limit: Int, minScore: Double) throws -> [AssistantMemory] {
        try searchRelevantMemories(assistantId: assistantId, query: query, queryEmbedding: nil, limit: limit, minScore: minScore)
    }
}

public protocol CharacterHubFetching: Sendable {
    func browse(tab: HubBrowseTab, tag: String?, sort: HubSortOption, includeNsfw: Bool, page: Int) async throws -> HubBrowseResult
    func search(query: String, sort: HubSortOption, includeNsfw: Bool, page: Int) async throws -> HubBrowseResult
    func searchCreators(query: String, page: Int) async throws -> [SavedJanitorCreator]
    func fetchFollowingFeed(creatorIds: [String], page: Int) async throws -> HubBrowseResult
    func extractCharacter(idOrUrl: String) async throws -> HubCharacter
    func fetchCreatorProfile(creatorId: String, sort: HubSortOption, page: Int) async throws -> JanitorCreatorProfile
    func resolveCreator(rawCreator: String) async -> CreatorBackendResolution
}

public extension CharacterHubFetching {
    func searchCreators(query: String, page: Int = 1) async throws -> [SavedJanitorCreator] { [] }
    func fetchFollowingFeed(creatorIds: [String], page: Int = 1) async throws -> HubBrowseResult {
        HubBrowseResult(items: [], hasMore: false, nextPage: 1)
    }
    func browse(tab: HubBrowseTab, page: Int) async throws -> [HubCharacter] {
        try await browse(tab: tab, tag: nil, sort: .popular, includeNsfw: true, page: page).items
    }

    func search(query: String) async throws -> [HubCharacter] {
        try await search(query: query, sort: .popular, includeNsfw: true, page: 1).items
    }

    func extractCharacter(id: String) async throws -> HubCharacter {
        try await extractCharacter(idOrUrl: id)
    }
}

public protocol StatsProviding: Sendable {
    func computeStats() throws -> StatsSummary
}

public protocol ImageGenerating: Sendable {
    func generateImage(prompt: String, size: String, provider: AIProviderConfig, model: AIModel, apiKey: String) async throws -> GeneratedImageItem
}

@MainActor
public protocol SpeechSynthesizing: AnyObject {
    var isSpeaking: Bool { get }
    var lastTTSError: String? { get }
    func speak(_ text: String, provider: TTSProviderConfig?, apiKey: String?, rate: Double, pitch: Double)
    func stop()
}

public extension SpeechSynthesizing {
    var lastTTSError: String? { nil }
    func speak(_ text: String) {
        speak(text, provider: nil, apiKey: nil, rate: 0.5, pitch: 1.0)
    }
}

public protocol BackupImporting: Sendable {
    @MainActor
    func importAndroidBackupZip(data: Data) async throws -> BackupImportReport
    @MainActor
    func exportBackupZip(options: BackupExportOptions) async throws -> Data
    @MainActor
    func computeStorageBreakdown() -> StorageUsageBreakdown
    @MainActor
    func clearCachedMedia()
}

// MARK: - Container

@MainActor
public protocol AppContainerProtocol: AnyObject {
    var settingsStore: any SettingsStoring { get }
    var chatService: any ChatServiceProtocol { get }
    var aiClient: any AIStreamingClientProtocol { get }
    var keychain: any KeychainStoring { get }
    var haptics: any HapticPerforming { get }
    var presetCodec: any PresetCodecProtocol { get }
    var regexCodec: any RegexCodecProtocol { get }
    var characterCardCodec: any CharacterCardCodecProtocol { get }
    var lorebookCodec: any LorebookCodecProtocol { get }
    var memoryManager: any MemoryManaging { get }
    var characterHub: any CharacterHubFetching { get }
    var statsProvider: any StatsProviding { get }
    var imageGenerator: any ImageGenerating { get }
    var speechSynthesizer: any SpeechSynthesizing { get }
    var backupImporter: any BackupImporting { get }
}
