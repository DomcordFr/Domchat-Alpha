import Foundation
import Observation

@MainActor
public final class NoopHaptics: HapticPerforming {
    public init() {}
    public func perform(_ pattern: HapticPattern, enabled: Bool) {}
}

public final class InMemoryKeychainStore: KeychainStoring, @unchecked Sendable {
    private var storage: [String: String] = [:]
    private let lock = NSLock()

    public init() {}

    public func saveSecret(_ value: String, forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[key] = value
    }

    public func loadSecret(forKey key: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key]
    }

    public func deleteSecret(forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: key)
    }
}

@MainActor
@Observable
public final class MockSettingsStore: SettingsStoring {
    public var displaySetting = DisplaySetting()
    public var providers: [AIProviderConfig]
    public var selectedChatModelId: UUID?
    public var titleModelId: UUID?
    public var summarizerModelId: UUID?
    public var subagentModelId: UUID?
    public var suggestionModelId: UUID?
    public var ocrModelId: UUID?
    public var embeddingModelId: UUID?
    public var imageGenerationModelId: UUID?
    public var titlePrompt: String = "Generate a concise 3-6 word title for this conversation."
    public var suggestionPrompt: String = "Suggest 3 short natural user replies in character."
    public var ocrPrompt: String = "Transcribe all visible text in the image accurately."
    public var ttsTextFilters: [TtsFilterRule] = []
    public var assistants: [AssistantProfile]
    public var selectedAssistantId: UUID = DomChatDefaults.defaultAssistantID
    public var personas: [UserPersona] = [UserPersona(name: "Alex", pronouns: "they/them", isDefault: true)]
    public var chatPresets: [ChatPreset] = []
    public var globalRegexes: [PresetRegexRule] = []
    public var globalPromptInjections: [PromptInjection] = []
    public var lorebooks: [Lorebook] = []
    public var ttsProviders: [TTSProviderConfig] = [
        TTSProviderConfig(kind: .system, name: "Apple System Voice", voiceId: "com.apple.voice.compact.en-US.Samantha")
    ]
    public var activeTTSProviderId: UUID? = nil
    public var generatedImages: [GeneratedImageItem] = []
    public var createNewConversationOnStart: Bool = true
    public var hasCompletedOnboarding: Bool = true

    public init() {
        let model = AIModel(
            modelId: "gpt-4o-mini",
            displayName: "GPT-4o Mini",
            contextWindowTokens: 128_000,
            supportsVision: true,
            supportsTools: true,
            supportsReasoning: false
        )
        let provider = AIProviderConfig(
            kind: .openai,
            name: "OpenAI",
            baseURL: "https://api.openai.com/v1",
            models: [model]
        )
        self.providers = [provider]
        self.selectedChatModelId = model.id
        self.assistants = [DomChatDefaults.makeGenericalAssistant()]
    }

    public func activeAssistant(for conversation: Conversation?) -> AssistantProfile {
        let id = conversation?.assistantId ?? selectedAssistantId
        return assistants.first(where: { $0.id == id }) ?? assistants.first ?? DomChatDefaults.makeGenericalAssistant()
    }

    public func activeModel() -> (provider: AIProviderConfig, model: AIModel)? {
        if let targetId = selectedChatModelId {
            for p in providers where p.enabled {
                if let m = p.models.first(where: { $0.id == targetId }) {
                    return (p, m)
                }
            }
        }
        for p in providers where p.enabled {
            if let m = p.models.first {
                return (p, m)
            }
        }
        return nil
    }

    public func activeTTSProvider() -> TTSProviderConfig? {
        if let activeTTSProviderId, let match = ttsProviders.first(where: { $0.id == activeTTSProviderId }) {
            return match
        }
        return ttsProviders.first
    }

    public func primeColdStartDefaultAssistant() {
        selectedAssistantId = DomChatDefaults.defaultAssistantID
    }

    public func updateDisplaySetting(_ transform: (inout DisplaySetting) -> Void) {
        transform(&displaySetting)
    }

    public func save() {}
    public func saveLocalAssetImage(data: Data, folder: String, fileExtension: String) -> String? { nil }
}

@MainActor
@Observable
public final class MockChatService: ChatServiceProtocol {
    public var conversations: [ConversationSummary] = []
    public var activeConversation = Conversation(assistantId: DomChatDefaults.defaultAssistantID)
    public var isGenerating: Bool = false
    public var lastError: String? = nil
    public var deletedHistory: [Conversation] = []
    public var currentContextBreakdown = ContextUsageBreakdown(totalCapacityTokens: 128_000)

    public init() {}

    public func loadInitialConversation(createNewOnStart: Bool) async {
        activeConversation = Conversation(assistantId: DomChatDefaults.defaultAssistantID)
    }

    public func createNewConversation(assistantId: UUID) async -> Conversation {
        let conv = Conversation(assistantId: assistantId)
        activeConversation = conv
        return conv
    }

    public func selectConversation(id: UUID) async {}
    public func togglePin(id: UUID) async {}
    public func renameConversation(id: UUID, title: String) async {}
    public func deleteConversation(id: UUID) async {}
    public func restoreDeletedConversation(id: UUID) async {}

    public func forkConversation(upToMessageId: UUID) async -> Conversation {
        activeConversation
    }

    public func sendUserMessage(_ text: String, attachments: [ChatMessagePart], persist: Bool) async {
        let userMsg = ChatMessage(role: .user, parts: [.text(id: UUID(), text: text)] + attachments)
        let replyMsg = ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: "Mock reply to: \(text)")])
        activeConversation.messageNodes.append(MessageNode(messages: [userMsg]))
        activeConversation.messageNodes.append(MessageNode(messages: [replyMsg]))
    }

    public func updateActiveConversation(_ transform: (inout Conversation) -> Void) {
        transform(&activeConversation)
    }

    public func continueLastMessage() async {}
    public func impersonateUserDraft() async -> String? { nil }
    public func stopGeneration() {
        isGenerating = false
    }

    public func regenerateLastResponse() async {}
    public func switchVersion(nodeId: UUID, delta: Int) async {}
    public func deleteMessage(nodeId: UUID) async {}
    public func deleteMessageVersion(nodeId: UUID) async {}
    public func editMessage(nodeId: UUID, newText: String) async {}
    public func displayText(for message: ChatMessage, messageIndexFromEnd: Int) -> String { message.plainText }
    public func exportConversation(_ conversation: Conversation, format: ChatExportFormat) -> String { "" }
    public func checkSpontaneousMessages() async {}
}
