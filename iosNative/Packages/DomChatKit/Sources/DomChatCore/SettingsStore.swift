import Foundation
import Observation
import DomChatContracts

private struct PersistedSettingsPayload: Codable {
    var displaySetting: DisplaySetting = DisplaySetting()
    var providers: [AIProviderConfig] = []
    var selectedChatModelId: UUID? = nil
    var assistants: [AssistantProfile] = []
    var selectedAssistantId: UUID = DomChatDefaults.defaultAssistantID
    var personas: [UserPersona] = []
    var chatPresets: [ChatPreset] = []
    var globalRegexes: [PresetRegexRule] = []
    var lorebooks: [Lorebook] = []
    var generatedImages: [GeneratedImageItem] = []
    var createNewConversationOnStart: Bool = true
}

/// Persistent settings store backed by `settings.json` plus a lightweight UserDefaults cold-start cache.
/// Note: Heavy `chatPresets` and `globalRegexes` stay out of UserDefaults to avoid synchronous startup bloat.
@MainActor
@Observable
public final class SettingsStore: SettingsStoring {
    public var displaySetting: DisplaySetting {
        didSet { persistQuickDisplayCache(); scheduleSave() }
    }
    public var providers: [AIProviderConfig] {
        didSet { scheduleSave() }
    }
    public var selectedChatModelId: UUID? {
        didSet { scheduleSave() }
    }
    public var assistants: [AssistantProfile] {
        didSet { scheduleSave() }
    }
    public var selectedAssistantId: UUID {
        didSet {
            defaults.set(selectedAssistantId.uuidString, forKey: Self.quickAssistantKey)
            scheduleSave()
        }
    }
    public var personas: [UserPersona] {
        didSet { scheduleSave() }
    }
    public var chatPresets: [ChatPreset] {
        didSet { scheduleSave() }
    }
    public var globalRegexes: [PresetRegexRule] {
        didSet { scheduleSave() }
    }
    public var lorebooks: [Lorebook] {
        didSet { scheduleSave() }
    }
    public var generatedImages: [GeneratedImageItem] {
        didSet { scheduleSave() }
    }
    public var createNewConversationOnStart: Bool {
        didSet {
            defaults.set(createNewConversationOnStart, forKey: Self.createNewOnStartKey)
            scheduleSave()
        }
    }

    private static let quickDisplayKey = "domchat.quick.display.v1"
    private static let quickAssistantKey = "domchat.quick.assistant_id.v1"
    private static let createNewOnStartKey = "create_new_conversation_on_start"

    private let settingsURL: URL?
    private let defaults: UserDefaults
    private var isBootstrapping = true
    private var pendingSaveTask: Task<Void, Never>?

    public init(settingsURL: URL? = nil, defaults: UserDefaults = .standard) {
        self.settingsURL = settingsURL ?? Self.defaultSettingsURL()
        self.defaults = defaults

        var loaded = PersistedSettingsPayload()
        if let url = self.settingsURL,
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(PersistedSettingsPayload.self, from: data) {
            loaded = decoded
        } else if let quickData = defaults.data(forKey: Self.quickDisplayKey),
                  let quickDisplay = try? JSONDecoder().decode(DisplaySetting.self, from: quickData) {
            loaded.displaySetting = quickDisplay
        }

        if loaded.providers.isEmpty {
            loaded.providers = Self.defaultProviders()
            loaded.selectedChatModelId = loaded.providers.first?.models.first?.id
        }
        if !loaded.assistants.contains(where: { $0.id == DomChatDefaults.defaultAssistantID }) {
            loaded.assistants.insert(DomChatDefaults.makeGenericalAssistant(), at: 0)
        }
        if loaded.personas.isEmpty {
            loaded.personas = [UserPersona(name: "User", pronouns: "", isDefault: true)]
        }

        self.displaySetting = loaded.displaySetting
        self.providers = loaded.providers
        self.selectedChatModelId = loaded.selectedChatModelId
        self.assistants = loaded.assistants
        self.selectedAssistantId = loaded.selectedAssistantId
        self.personas = loaded.personas
        self.chatPresets = loaded.chatPresets
        self.globalRegexes = loaded.globalRegexes
        self.lorebooks = loaded.lorebooks
        self.generatedImages = loaded.generatedImages
        self.createNewConversationOnStart = loaded.createNewConversationOnStart
        self.isBootstrapping = false
    }

    public static func defaultSettingsURL() -> URL {
        let support = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent("DomChat/settings.json")
    }

    public func activeAssistant(for conversation: Conversation?) -> AssistantProfile {
        let targetId = conversation?.assistantId ?? selectedAssistantId
        return assistants.first(where: { $0.id == targetId && !$0.isDeleted })
            ?? assistants.first(where: { $0.id == DomChatDefaults.defaultAssistantID })
            ?? DomChatDefaults.makeGenericalAssistant()
    }

    public func activeModel() -> (provider: AIProviderConfig, model: AIModel)? {
        if let targetId = selectedChatModelId {
            for provider in providers where provider.enabled {
                if let model = provider.models.first(where: { $0.id == targetId }) {
                    return (provider, model)
                }
            }
        }
        for provider in providers where provider.enabled {
            if let model = provider.models.first {
                return (provider, model)
            }
        }
        return nil
    }

    public func primeColdStartDefaultAssistant() {
        selectedAssistantId = DomChatDefaults.defaultAssistantID
        defaults.set(DomChatDefaults.defaultAssistantID.uuidString, forKey: Self.quickAssistantKey)
    }

    public func updateDisplaySetting(_ transform: (inout DisplaySetting) -> Void) {
        var copy = displaySetting
        transform(&copy)
        if copy != displaySetting {
            displaySetting = copy
        }
    }

    public func save() {
        guard let url = settingsURL else { return }
        let payload = PersistedSettingsPayload(
            displaySetting: displaySetting,
            providers: providers,
            selectedChatModelId: selectedChatModelId,
            assistants: assistants,
            selectedAssistantId: selectedAssistantId,
            personas: personas,
            chatPresets: chatPresets,
            globalRegexes: globalRegexes,
            lorebooks: lorebooks,
            generatedImages: generatedImages,
            createNewConversationOnStart: createNewConversationOnStart
        )
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(payload)
            try data.write(to: url, options: .atomic)
        } catch {
            // Persisting errors shouldn't crash active UI state
        }
    }

    private func scheduleSave() {
        guard !isBootstrapping else { return }
        pendingSaveTask?.cancel()
        pendingSaveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    private func persistQuickDisplayCache() {
        guard !isBootstrapping else { return }
        // Only small display appearance values go into UserDefaults; never heavy preset/regex blobs
        if let data = try? JSONEncoder().encode(displaySetting) {
            defaults.set(data, forKey: Self.quickDisplayKey)
        }
    }

    private static func defaultProviders() -> [AIProviderConfig] {
        let openaiModels = [
            AIModel(modelId: "gpt-4o", displayName: "GPT-4o", contextWindowTokens: 128_000, supportsVision: true, supportsTools: true, supportsReasoning: false),
            AIModel(modelId: "gpt-4o-mini", displayName: "GPT-4o Mini", contextWindowTokens: 128_000, supportsVision: true, supportsTools: true, supportsReasoning: false),
            AIModel(modelId: "o3-mini", displayName: "o3-mini", contextWindowTokens: 200_000, supportsVision: false, supportsTools: true, supportsReasoning: true),
        ]
        let claudeModels = [
            AIModel(modelId: "claude-sonnet-4-5-20250929", displayName: "Claude Sonnet 4.5", contextWindowTokens: 200_000, supportsVision: true, supportsTools: true, supportsReasoning: true),
            AIModel(modelId: "claude-3-7-sonnet-20250219", displayName: "Claude 3.7 Sonnet", contextWindowTokens: 200_000, supportsVision: true, supportsTools: true, supportsReasoning: true),
        ]
        let geminiModels = [
            AIModel(modelId: "gemini-2.5-flash", displayName: "Gemini 2.5 Flash", contextWindowTokens: 1_048_576, supportsVision: true, supportsTools: true, supportsReasoning: true),
            AIModel(modelId: "gemini-2.5-pro", displayName: "Gemini 2.5 Pro", contextWindowTokens: 1_048_576, supportsVision: true, supportsTools: true, supportsReasoning: true),
        ]
        return [
            AIProviderConfig(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
                kind: .openai,
                name: "OpenAI",
                enabled: true,
                baseURL: "https://api.openai.com/v1",
                chatPath: "/chat/completions",
                models: openaiModels,
                selectedModelId: openaiModels.first?.id
            ),
            AIProviderConfig(
                id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
                kind: .claude,
                name: "Anthropic Claude",
                enabled: true,
                baseURL: "https://api.anthropic.com/v1",
                chatPath: "/messages",
                models: claudeModels,
                selectedModelId: claudeModels.first?.id
            ),
            AIProviderConfig(
                id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
                kind: .google,
                name: "Google Gemini",
                enabled: true,
                baseURL: "https://generativelanguage.googleapis.com/v1beta",
                chatPath: "/models",
                models: geminiModels,
                selectedModelId: geminiModels.first?.id
            ),
        ]
    }
}
