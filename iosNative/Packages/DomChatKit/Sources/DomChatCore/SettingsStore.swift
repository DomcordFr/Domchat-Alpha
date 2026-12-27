import Foundation
import CoreText
import Observation
import DomChatContracts

private struct PersistedSettingsPayload: Codable {
    var displaySetting: DisplaySetting = DisplaySetting()
    var providers: [AIProviderConfig] = []
    var selectedChatModelId: UUID? = nil
    var titleModelId: UUID? = nil
    var summarizerModelId: UUID? = nil
    var subagentModelId: UUID? = nil
    var suggestionModelId: UUID? = nil
    var ocrModelId: UUID? = nil
    var embeddingModelId: UUID? = nil
    var imageGenerationModelId: UUID? = nil
    var titlePrompt: String = "Generate a concise 3-6 word title for this conversation."
    var suggestionPrompt: String = "Suggest 3 short natural user replies in character."
    var ocrPrompt: String = "Transcribe all visible text in the image accurately."
    var ttsTextFilters: [TtsFilterRule] = []
    var assistants: [AssistantProfile] = []
    var selectedAssistantId: UUID = DomChatDefaults.defaultAssistantID
    var personas: [UserPersona] = []
    var chatPresets: [ChatPreset] = []
    var globalRegexes: [PresetRegexRule] = []
    var globalPromptInjections: [PromptInjection] = []
    var lorebooks: [Lorebook] = []
    var ttsProviders: [TTSProviderConfig] = []
    var activeTTSProviderId: UUID? = nil
    var generatedImages: [GeneratedImageItem] = []
    var createNewConversationOnStart: Bool = true
    var hasCompletedOnboarding: Bool = false

    init() {}

    init(
        displaySetting: DisplaySetting,
        providers: [AIProviderConfig],
        selectedChatModelId: UUID?,
        titleModelId: UUID?,
        summarizerModelId: UUID?,
        subagentModelId: UUID?,
        suggestionModelId: UUID?,
        ocrModelId: UUID?,
        embeddingModelId: UUID?,
        imageGenerationModelId: UUID?,
        titlePrompt: String,
        suggestionPrompt: String,
        ocrPrompt: String,
        ttsTextFilters: [TtsFilterRule],
        assistants: [AssistantProfile],
        selectedAssistantId: UUID,
        personas: [UserPersona],
        chatPresets: [ChatPreset],
        globalRegexes: [PresetRegexRule],
        globalPromptInjections: [PromptInjection],
        lorebooks: [Lorebook],
        ttsProviders: [TTSProviderConfig],
        activeTTSProviderId: UUID?,
        generatedImages: [GeneratedImageItem],
        createNewConversationOnStart: Bool,
        hasCompletedOnboarding: Bool
    ) {
        self.displaySetting = displaySetting
        self.providers = providers
        self.selectedChatModelId = selectedChatModelId
        self.titleModelId = titleModelId
        self.summarizerModelId = summarizerModelId
        self.subagentModelId = subagentModelId
        self.suggestionModelId = suggestionModelId
        self.ocrModelId = ocrModelId
        self.embeddingModelId = embeddingModelId
        self.imageGenerationModelId = imageGenerationModelId
        self.titlePrompt = titlePrompt
        self.suggestionPrompt = suggestionPrompt
        self.ocrPrompt = ocrPrompt
        self.ttsTextFilters = ttsTextFilters
        self.assistants = assistants
        self.selectedAssistantId = selectedAssistantId
        self.personas = personas
        self.chatPresets = chatPresets
        self.globalRegexes = globalRegexes
        self.globalPromptInjections = globalPromptInjections
        self.lorebooks = lorebooks
        self.ttsProviders = ttsProviders
        self.activeTTSProviderId = activeTTSProviderId
        self.generatedImages = generatedImages
        self.createNewConversationOnStart = createNewConversationOnStart
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        displaySetting = try c.decodeIfPresent(DisplaySetting.self, forKey: .displaySetting) ?? DisplaySetting()
        providers = try c.decodeIfPresent([AIProviderConfig].self, forKey: .providers) ?? []
        selectedChatModelId = try c.decodeIfPresent(UUID.self, forKey: .selectedChatModelId)
        titleModelId = try c.decodeIfPresent(UUID.self, forKey: .titleModelId)
        summarizerModelId = try c.decodeIfPresent(UUID.self, forKey: .summarizerModelId)
        subagentModelId = try c.decodeIfPresent(UUID.self, forKey: .subagentModelId)
        suggestionModelId = try c.decodeIfPresent(UUID.self, forKey: .suggestionModelId)
        ocrModelId = try c.decodeIfPresent(UUID.self, forKey: .ocrModelId)
        embeddingModelId = try c.decodeIfPresent(UUID.self, forKey: .embeddingModelId)
        imageGenerationModelId = try c.decodeIfPresent(UUID.self, forKey: .imageGenerationModelId)
        titlePrompt = try c.decodeIfPresent(String.self, forKey: .titlePrompt) ?? "Generate a concise 3-6 word title for this conversation."
        suggestionPrompt = try c.decodeIfPresent(String.self, forKey: .suggestionPrompt) ?? "Suggest 3 short natural user replies in character."
        ocrPrompt = try c.decodeIfPresent(String.self, forKey: .ocrPrompt) ?? "Transcribe all visible text in the image accurately."
        ttsTextFilters = try c.decodeIfPresent([TtsFilterRule].self, forKey: .ttsTextFilters) ?? []
        assistants = try c.decodeIfPresent([AssistantProfile].self, forKey: .assistants) ?? []
        selectedAssistantId = try c.decodeIfPresent(UUID.self, forKey: .selectedAssistantId) ?? DomChatDefaults.defaultAssistantID
        personas = try c.decodeIfPresent([UserPersona].self, forKey: .personas) ?? []
        chatPresets = try c.decodeIfPresent([ChatPreset].self, forKey: .chatPresets) ?? []
        globalRegexes = try c.decodeIfPresent([PresetRegexRule].self, forKey: .globalRegexes) ?? []
        globalPromptInjections = try c.decodeIfPresent([PromptInjection].self, forKey: .globalPromptInjections) ?? []
        lorebooks = try c.decodeIfPresent([Lorebook].self, forKey: .lorebooks) ?? []
        ttsProviders = try c.decodeIfPresent([TTSProviderConfig].self, forKey: .ttsProviders) ?? []
        activeTTSProviderId = try c.decodeIfPresent(UUID.self, forKey: .activeTTSProviderId)
        generatedImages = try c.decodeIfPresent([GeneratedImageItem].self, forKey: .generatedImages) ?? []
        createNewConversationOnStart = try c.decodeIfPresent(Bool.self, forKey: .createNewConversationOnStart) ?? true
        hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? true
    }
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
    public var titleModelId: UUID? {
        didSet { scheduleSave() }
    }
    public var summarizerModelId: UUID? {
        didSet { scheduleSave() }
    }
    public var subagentModelId: UUID? {
        didSet { scheduleSave() }
    }
    public var suggestionModelId: UUID? {
        didSet { scheduleSave() }
    }
    public var ocrModelId: UUID? {
        didSet { scheduleSave() }
    }
    public var embeddingModelId: UUID? {
        didSet { scheduleSave() }
    }
    public var imageGenerationModelId: UUID? {
        didSet { scheduleSave() }
    }
    public var titlePrompt: String {
        didSet { scheduleSave() }
    }
    public var suggestionPrompt: String {
        didSet { scheduleSave() }
    }
    public var ocrPrompt: String {
        didSet { scheduleSave() }
    }
    public var ttsTextFilters: [TtsFilterRule] {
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
    public var globalPromptInjections: [PromptInjection] {
        didSet { scheduleSave() }
    }
    public var lorebooks: [Lorebook] {
        didSet { scheduleSave() }
    }
    public var ttsProviders: [TTSProviderConfig] {
        didSet { scheduleSave() }
    }
    public var activeTTSProviderId: UUID? {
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
    public var hasCompletedOnboarding: Bool {
        didSet { scheduleSave() }
    }

    private static let quickDisplayKey = "domchat.quick.display.v1"
    private static let quickAssistantKey = "domchat.quick.assistant_id.v1"
    private static let createNewOnStartKey = "create_new_conversation_on_start"

    private let settingsURL: URL?
    private let defaults: UserDefaults
    private var isBootstrapping = true
    private var pendingSaveTask: Task<Void, Never>?
    private var corruptBackupQuarantined = false
    public var lastPersistenceError: String? = nil

    public init(settingsURL: URL? = nil, defaults: UserDefaults = .standard) {
        self.settingsURL = settingsURL ?? Self.defaultSettingsURL()
        self.defaults = defaults

        var loaded = PersistedSettingsPayload()
        if let url = self.settingsURL, FileManager.default.fileExists(atPath: url.path) {
            do {
                let data = try Data(contentsOf: url)
                loaded = try JSONDecoder().decode(PersistedSettingsPayload.self, from: data)
            } catch {
                // Attempt recovery from .bak snapshot before quarantining the corrupt file
                let bakURL = url.deletingPathExtension().appendingPathExtension("bak.json")
                if let bakData = try? Data(contentsOf: bakURL),
                   let bakDecoded = try? JSONDecoder().decode(PersistedSettingsPayload.self, from: bakData) {
                    loaded = bakDecoded
                    self.lastPersistenceError = "Recovered settings from backup after read error."
                } else {
                    let ts = Int(Date().timeIntervalSince1970)
                    let quarantine = url.deletingPathExtension().appendingPathExtension("corrupt.\(ts).json")
                    try? FileManager.default.copyItem(at: url, to: quarantine)
                    self.corruptBackupQuarantined = true
                    self.lastPersistenceError = "Settings file could not be decoded and was quarantined to \(quarantine.lastPathComponent)."
                    if let quickData = defaults.data(forKey: Self.quickDisplayKey),
                       let quickDisplay = try? JSONDecoder().decode(DisplaySetting.self, from: quickData) {
                        loaded.displaySetting = quickDisplay
                    }
                }
            }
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
        if loaded.ttsProviders.isEmpty {
            loaded.ttsProviders = Self.defaultTTSProviders()
            loaded.activeTTSProviderId = loaded.ttsProviders.first?.id
        }

        self.displaySetting = loaded.displaySetting
        self.providers = loaded.providers
        self.selectedChatModelId = loaded.selectedChatModelId
        self.titleModelId = loaded.titleModelId
        self.summarizerModelId = loaded.summarizerModelId
        self.subagentModelId = loaded.subagentModelId
        self.suggestionModelId = loaded.suggestionModelId
        self.ocrModelId = loaded.ocrModelId
        self.embeddingModelId = loaded.embeddingModelId
        self.imageGenerationModelId = loaded.imageGenerationModelId
        self.titlePrompt = loaded.titlePrompt
        self.suggestionPrompt = loaded.suggestionPrompt
        self.ocrPrompt = loaded.ocrPrompt
        self.ttsTextFilters = loaded.ttsTextFilters
        self.assistants = loaded.assistants
        self.selectedAssistantId = loaded.selectedAssistantId
        self.personas = loaded.personas
        self.chatPresets = loaded.chatPresets
        self.globalRegexes = loaded.globalRegexes
        self.globalPromptInjections = loaded.globalPromptInjections
        self.lorebooks = loaded.lorebooks
        self.ttsProviders = loaded.ttsProviders
        self.activeTTSProviderId = loaded.activeTTSProviderId
        self.generatedImages = loaded.generatedImages
        self.createNewConversationOnStart = loaded.createNewConversationOnStart
        self.hasCompletedOnboarding = loaded.hasCompletedOnboarding
        self.isBootstrapping = false
        Self.registerCustomFonts(near: self.settingsURL)
    }

    public static func registerCustomFonts(near settingsURL: URL?) {
        let baseDir = settingsURL?.deletingLastPathComponent()
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("DomChat", isDirectory: true)
        let fontsDir = baseDir.appendingPathComponent("custom_fonts", isDirectory: true)
        guard let urls = try? FileManager.default.contentsOfDirectory(at: fontsDir, includingPropertiesForKeys: nil) else {
            return
        }
        for url in urls {
            let ext = url.pathExtension.lowercased()
            if ext == "ttf" || ext == "otf" || ext == "ttc" {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }

    public nonisolated static func defaultSettingsURL() -> URL {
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

    public func activeTTSProvider() -> TTSProviderConfig? {
        if let activeTTSProviderId, let match = ttsProviders.first(where: { $0.id == activeTTSProviderId && $0.enabled }) {
            return match
        }
        return ttsProviders.first(where: \.enabled) ?? ttsProviders.first
    }

    public func saveLocalAssetImage(data: Data, folder: String, fileExtension: String = "png") -> String? {
        let baseDir = settingsURL?.deletingLastPathComponent()
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("DomChat", isDirectory: true)
        let safeFolder = folder.replacingOccurrences(of: "..", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let targetDir = baseDir.appendingPathComponent(safeFolder, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)
            let cleanedExt = fileExtension
                .trimmingCharacters(in: CharacterSet(charactersIn: "."))
                .filter { $0.isLetter || $0.isNumber }
                .lowercased()
            let ext = cleanedExt.isEmpty ? "png" : cleanedExt
            let filename = "\(UUID().uuidString).\(ext)"
            let outURL = targetDir.appendingPathComponent(filename)
            try data.write(to: outURL, options: .atomic)
            // Return relative path so iOS container UUID changes on update/restore never break assets
            return "\(safeFolder)/\(filename)"
        } catch {
            lastPersistenceError = "Failed to save asset: \(error.localizedDescription)"
            return nil
        }
    }

    /// Resolves either a stored relative asset path (`avatars/<id>.png`) or legacy absolute path.
    public nonisolated static func resolveAssetURL(_ storedPath: String, baseDirectory: URL? = nil) -> URL {
        let trimmed = storedPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("/") {
            if FileManager.default.fileExists(atPath: trimmed) {
                return URL(fileURLWithPath: trimmed)
            }
            // Repair legacy container UUID path by checking trailing `<folder>/<file>`
            let parts = trimmed.split(separator: "/")
            if parts.count >= 2 {
                let rel = "\(parts[parts.count - 2])/\(parts[parts.count - 1])"
                let base = baseDirectory ?? defaultSettingsURL().deletingLastPathComponent()
                return base.appendingPathComponent(rel)
            }
            return URL(fileURLWithPath: trimmed)
        }
        let base = baseDirectory ?? defaultSettingsURL().deletingLastPathComponent()
        return base.appendingPathComponent(trimmed)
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

    public func flushPendingSave() {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        save(sync: true)
    }

    public func save() {
        save(sync: true)
    }

    private func save(sync: Bool) {
        guard let url = settingsURL else { return }
        if corruptBackupQuarantined {
            corruptBackupQuarantined = false
        }
        let payload = PersistedSettingsPayload(
            displaySetting: displaySetting,
            providers: providers,
            selectedChatModelId: selectedChatModelId,
            titleModelId: titleModelId,
            summarizerModelId: summarizerModelId,
            subagentModelId: subagentModelId,
            suggestionModelId: suggestionModelId,
            ocrModelId: ocrModelId,
            embeddingModelId: embeddingModelId,
            imageGenerationModelId: imageGenerationModelId,
            titlePrompt: titlePrompt,
            suggestionPrompt: suggestionPrompt,
            ocrPrompt: ocrPrompt,
            ttsTextFilters: ttsTextFilters,
            assistants: assistants,
            selectedAssistantId: selectedAssistantId,
            personas: personas,
            chatPresets: chatPresets,
            globalRegexes: globalRegexes,
            globalPromptInjections: globalPromptInjections,
            lorebooks: lorebooks,
            ttsProviders: ttsProviders,
            activeTTSProviderId: activeTTSProviderId,
            generatedImages: generatedImages,
            createNewConversationOnStart: createNewConversationOnStart,
            hasCompletedOnboarding: hasCompletedOnboarding
        )

        let writeWork: @Sendable () -> String? = {
            do {
                let fm = FileManager.default
                try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                let data = try encoder.encode(payload)
                let bakURL = url.deletingPathExtension().appendingPathExtension("bak.json")
                if fm.fileExists(atPath: url.path) {
                    try? fm.removeItem(at: bakURL)
                    try? fm.copyItem(at: url, to: bakURL)
                }
                try data.write(to: url, options: .atomic)
                return nil
            } catch {
                return "Failed to save settings: \(error.localizedDescription)"
            }
        }

        if sync {
            lastPersistenceError = writeWork()
        } else {
            Task.detached(priority: .utility) { [weak self] in
                let err = writeWork()
                if let err {
                    await MainActor.run { self?.lastPersistenceError = err }
                }
            }
        }
    }

    private func scheduleSave() {
        guard !isBootstrapping else { return }
        pendingSaveTask?.cancel()
        pendingSaveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            self?.save(sync: false)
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

    private static func defaultTTSProviders() -> [TTSProviderConfig] {
        [
            TTSProviderConfig(
                id: UUID(uuidString: "44444444-4444-4444-4444-444444444401")!,
                kind: .system,
                name: "Apple System Voice",
                baseURL: "",
                modelId: "system",
                voiceId: "com.apple.voice.compact.en-US.Samantha",
                enabled: true
            ),
            TTSProviderConfig(
                id: UUID(uuidString: "44444444-4444-4444-4444-444444444402")!,
                kind: .openai,
                name: "OpenAI Audio TTS",
                baseURL: "https://api.openai.com/v1",
                modelId: "gpt-4o-mini-tts",
                voiceId: "alloy",
                enabled: true
            ),
            TTSProviderConfig(
                id: UUID(uuidString: "44444444-4444-4444-4444-444444444403")!,
                kind: .gemini,
                name: "Google Gemini TTS",
                baseURL: "https://generativelanguage.googleapis.com/v1beta",
                modelId: "gemini-2.5-flash-preview-tts",
                voiceId: "Kore",
                enabled: true
            ),
            TTSProviderConfig(
                id: UUID(uuidString: "44444444-4444-4444-4444-444444444404")!,
                kind: .elevenlabs,
                name: "ElevenLabs",
                baseURL: "https://api.elevenlabs.io/v1",
                modelId: "eleven_multilingual_v2",
                voiceId: "21m00Tcm4TlvDq8ikWAM",
                enabled: true
            ),
        ]
    }
}
