import Foundation

// MARK: - Haptics

public enum HapticPattern: Sendable {
    case tick
    case pop
    case thud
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
        maxTokens: Int?
    ) -> AsyncThrowingStream<StreamDelta, Error>
}

// MARK: - Stores & Services

@MainActor
public protocol SettingsStoring: AnyObject {
    var displaySetting: DisplaySetting { get set }
    var providers: [AIProviderConfig] { get set }
    var selectedChatModelId: UUID? { get set }
    var assistants: [AssistantProfile] { get set }
    var selectedAssistantId: UUID { get set }
    var personas: [UserPersona] { get set }
    var chatPresets: [ChatPreset] { get set }
    var globalRegexes: [PresetRegexRule] { get set }
    var createNewConversationOnStart: Bool { get set }

    func activeAssistant(for conversation: Conversation?) -> AssistantProfile
    func activeModel() -> (provider: AIProviderConfig, model: AIModel)?
    func primeColdStartDefaultAssistant()
    func updateDisplaySetting(_ transform: (inout DisplaySetting) -> Void)
    func save()
}

@MainActor
public protocol ChatServiceProtocol: AnyObject {
    var conversations: [ConversationSummary] { get }
    var activeConversation: Conversation { get }
    var isGenerating: Bool { get }
    var currentContextBreakdown: ContextUsageBreakdown { get }

    func loadInitialConversation(createNewOnStart: Bool) async
    func createNewConversation(assistantId: UUID) async -> Conversation
    func selectConversation(id: UUID) async
    func togglePin(id: UUID) async
    func renameConversation(id: UUID, title: String) async
    func deleteConversation(id: UUID) async
    func forkConversation(upToMessageId: UUID) async -> Conversation

    func sendUserMessage(_ text: String, attachments: [ChatMessagePart]) async
    func stopGeneration()
    func regenerateLastResponse() async
    func switchVersion(nodeId: UUID, delta: Int) async
    func deleteMessage(nodeId: UUID) async
    func editMessage(nodeId: UUID, newText: String) async
}

// MARK: - Codecs

public protocol PresetCodecProtocol: Sendable {
    func parseSillyTavernPreset(rawJSON: String, fileName: String?) throws -> ChatPreset
    func exportToSillyTavernJSON(preset: ChatPreset) throws -> String
}

public protocol RegexCodecProtocol: Sendable {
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

// MARK: - Container

@MainActor
public protocol AppContainerProtocol: AnyObject {
    var settingsStore: any SettingsStoring { get }
    var chatService: any ChatServiceProtocol { get }
    var keychain: any KeychainStoring { get }
    var haptics: any HapticPerforming { get }
    var presetCodec: any PresetCodecProtocol { get }
    var regexCodec: any RegexCodecProtocol { get }
}
