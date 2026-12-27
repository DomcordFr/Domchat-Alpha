import Foundation

// MARK: - Lorebooks (SillyTavern World Info & Tavern CharacterBook compatible)

public enum LorebookActivationType: String, Codable, Sendable, CaseIterable, Identifiable {
    case always
    case keywords
    case rag

    public var id: String { rawValue }
}

public enum LorebookSelectiveLogic: String, Codable, Sendable, CaseIterable {
    case andAny = "and_any"
    case notAll = "not_all"
    case notAny = "not_any"
    case andAll = "and_all"

    public var displayName: String {
        switch self {
        case .andAny: "AND ANY"
        case .notAll: "NOT ALL"
        case .notAny: "NOT ANY"
        case .andAll: "AND ALL"
        }
    }
}

public enum LorebookInjectionPosition: String, Codable, Sendable, CaseIterable {
    case beforeSystem
    case afterSystem
    case topOfChat
    case beforeLatest
    case atDepth

    public var displayName: String {
        switch self {
        case .beforeSystem: "Before System"
        case .afterSystem: "After System"
        case .topOfChat: "Top of Chat"
        case .beforeLatest: "Before Latest"
        case .atDepth: "At Depth"
        }
    }
}

public struct LorebookEntry: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var prompt: String
    public var enabled: Bool
    public var activationType: LorebookActivationType
    public var keywords: [String]
    public var secondaryKeywords: [String]
    public var selectiveLogic: LorebookSelectiveLogic
    public var caseSensitive: Bool
    public var matchWholeWords: Bool
    public var useRegex: Bool
    public var scanDepth: Int
    public var insertionOrder: Int
    public var injectionPosition: LorebookInjectionPosition
    public var role: PresetBlockRole
    public var depth: Int
    public var tokenBudget: Int
    public var unlimitedBudget: Bool
    public var probability: Int
    public var sticky: Int
    public var cooldown: Int
    public var delay: Int
    public var excludeRecursion: Bool
    public var preventRecursion: Bool
    public var delayUntilRecursion: Bool

    public init(
        id: UUID = UUID(),
        name: String = "",
        prompt: String = "",
        enabled: Bool = true,
        activationType: LorebookActivationType = .keywords,
        keywords: [String] = [],
        secondaryKeywords: [String] = [],
        selectiveLogic: LorebookSelectiveLogic = .andAny,
        caseSensitive: Bool = false,
        matchWholeWords: Bool = false,
        useRegex: Bool = false,
        scanDepth: Int = 10,
        insertionOrder: Int = 100,
        injectionPosition: LorebookInjectionPosition = .afterSystem,
        role: PresetBlockRole = .system,
        depth: Int = 4,
        tokenBudget: Int = 1000,
        unlimitedBudget: Bool = false,
        probability: Int = 100,
        sticky: Int = 0,
        cooldown: Int = 0,
        delay: Int = 0,
        excludeRecursion: Bool = false,
        preventRecursion: Bool = false,
        delayUntilRecursion: Bool = false
    ) {
        self.id = id
        self.name = name
        self.prompt = prompt
        self.enabled = enabled
        self.activationType = activationType
        self.keywords = keywords
        self.secondaryKeywords = secondaryKeywords
        self.selectiveLogic = selectiveLogic
        self.caseSensitive = caseSensitive
        self.matchWholeWords = matchWholeWords
        self.useRegex = useRegex
        self.scanDepth = scanDepth
        self.insertionOrder = insertionOrder
        self.injectionPosition = injectionPosition
        self.role = role
        self.depth = depth
        self.tokenBudget = tokenBudget
        self.unlimitedBudget = unlimitedBudget
        self.probability = probability
        self.sticky = sticky
        self.cooldown = cooldown
        self.delay = delay
        self.excludeRecursion = excludeRecursion
        self.preventRecursion = preventRecursion
        self.delayUntilRecursion = delayUntilRecursion
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        prompt = try c.decodeIfPresent(String.self, forKey: .prompt) ?? ""
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        activationType = try c.decodeIfPresent(LorebookActivationType.self, forKey: .activationType) ?? .keywords
        keywords = try c.decodeIfPresent([String].self, forKey: .keywords) ?? []
        secondaryKeywords = try c.decodeIfPresent([String].self, forKey: .secondaryKeywords) ?? []
        selectiveLogic = try c.decodeIfPresent(LorebookSelectiveLogic.self, forKey: .selectiveLogic) ?? .andAny
        caseSensitive = try c.decodeIfPresent(Bool.self, forKey: .caseSensitive) ?? false
        matchWholeWords = try c.decodeIfPresent(Bool.self, forKey: .matchWholeWords) ?? false
        useRegex = try c.decodeIfPresent(Bool.self, forKey: .useRegex) ?? false
        scanDepth = try c.decodeIfPresent(Int.self, forKey: .scanDepth) ?? 10
        insertionOrder = try c.decodeIfPresent(Int.self, forKey: .insertionOrder) ?? 100
        injectionPosition = try c.decodeIfPresent(LorebookInjectionPosition.self, forKey: .injectionPosition) ?? .afterSystem
        role = try c.decodeIfPresent(PresetBlockRole.self, forKey: .role) ?? .system
        depth = try c.decodeIfPresent(Int.self, forKey: .depth) ?? 4
        tokenBudget = try c.decodeIfPresent(Int.self, forKey: .tokenBudget) ?? 1000
        unlimitedBudget = try c.decodeIfPresent(Bool.self, forKey: .unlimitedBudget) ?? (tokenBudget == 0)
        probability = try c.decodeIfPresent(Int.self, forKey: .probability) ?? 100
        sticky = try c.decodeIfPresent(Int.self, forKey: .sticky) ?? 0
        cooldown = try c.decodeIfPresent(Int.self, forKey: .cooldown) ?? 0
        delay = try c.decodeIfPresent(Int.self, forKey: .delay) ?? 0
        excludeRecursion = try c.decodeIfPresent(Bool.self, forKey: .excludeRecursion) ?? false
        preventRecursion = try c.decodeIfPresent(Bool.self, forKey: .preventRecursion) ?? false
        delayUntilRecursion = try c.decodeIfPresent(Bool.self, forKey: .delayUntilRecursion) ?? false
    }
}

public struct Lorebook: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var description: String
    public var entries: [LorebookEntry]
    public var enabled: Bool
    public var tokenBudget: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        description: String = "",
        entries: [LorebookEntry] = [],
        enabled: Bool = true,
        tokenBudget: Int = 2048,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.entries = entries
        self.enabled = enabled
        self.tokenBudget = tokenBudget
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

// MARK: - Memory & RAG

public enum MemoryMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case off
    case basic
    case searchable
    case adaptive

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: "Off"
        case .basic: "Basic"
        case .searchable: "Searchable"
        case .adaptive: "Adaptive"
        }
    }
}

public enum MemoryKind: Int, Codable, Sendable {
    case core = 0
    case episodic = 1
}

public struct AssistantMemory: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var assistantId: UUID
    public var content: String
    public var kind: MemoryKind
    public var embedding: [Double]?
    public var createdAt: Date
    public var lastAccessedAt: Date

    public init(
        id: UUID = UUID(),
        assistantId: UUID,
        content: String,
        kind: MemoryKind = .core,
        embedding: [Double]? = nil,
        createdAt: Date = Date(),
        lastAccessedAt: Date = Date()
    ) {
        self.id = id
        self.assistantId = assistantId
        self.content = content
        self.kind = kind
        self.embedding = embedding
        self.createdAt = createdAt
        self.lastAccessedAt = lastAccessedAt
    }
}

// MARK: - Character Card Parse Result & Character Hub

public struct ParsedCharacterCard: Sendable {
    public let assistant: AssistantProfile
    public let embeddedLorebook: Lorebook?
    public let embeddedRegexes: [PresetRegexRule]
    public let avatarImageData: Data?

    public init(
        assistant: AssistantProfile,
        embeddedLorebook: Lorebook? = nil,
        embeddedRegexes: [PresetRegexRule] = [],
        avatarImageData: Data? = nil
    ) {
        self.assistant = assistant
        self.embeddedLorebook = embeddedLorebook
        self.embeddedRegexes = embeddedRegexes
        self.avatarImageData = avatarImageData
    }
}

public enum HubBrowseTab: String, CaseIterable, Identifiable, Sendable {
    case trending
    case popular
    case latest

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .trending: "Trending"
        case .popular: "Popular"
        case .latest: "Latest"
        }
    }
}

public struct HubCharacter: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let creator: String
    public let creatorId: String
    public let bio: String
    public let description: String
    public let scenario: String?
    public let exampleDialogue: String?
    public let systemPrompt: String
    public let firstMessage: String
    public let alternateGreetings: [String]
    public let tags: [String]
    public let avatarURL: String?
    public let chatCount: Int
    public let messageCount: Int
    public let totalTokens: Int
    public let isNsfw: Bool
    public let creatorVerified: Bool

    public init(
        id: String,
        name: String,
        creator: String = "",
        creatorId: String = "",
        bio: String = "",
        description: String = "",
        scenario: String? = nil,
        exampleDialogue: String? = nil,
        systemPrompt: String = "",
        firstMessage: String = "",
        alternateGreetings: [String] = [],
        tags: [String] = [],
        avatarURL: String? = nil,
        chatCount: Int = 0,
        messageCount: Int = 0,
        totalTokens: Int = 0,
        isNsfw: Bool = true,
        creatorVerified: Bool = false
    ) {
        self.id = id
        self.name = name
        self.creator = creator
        self.creatorId = creatorId
        self.bio = bio
        self.description = description
        self.scenario = scenario
        self.exampleDialogue = exampleDialogue
        self.systemPrompt = systemPrompt
        self.firstMessage = firstMessage
        self.alternateGreetings = alternateGreetings
        self.tags = tags
        self.avatarURL = avatarURL
        self.chatCount = chatCount
        self.messageCount = messageCount
        self.totalTokens = totalTokens
        self.isNsfw = isNsfw
        self.creatorVerified = creatorVerified
    }

    public func toAssistantProfile(
        options: HubImportOptions = .init(),
        localAvatarPath: String? = nil
    ) -> AssistantProfile {
        let resolvedSystem = !systemPrompt.isEmpty ? systemPrompt : description
        let resolvedAvatar: AvatarSource = if !options.importAvatar {
            .dummy
        } else if let localAvatarPath, !localAvatarPath.isEmpty {
            .file(path: localAvatarPath)
        } else if let avatarURL, !avatarURL.isEmpty {
            .file(path: avatarURL)
        } else {
            .dummy
        }
        return AssistantProfile(
            id: UUID(),
            name: name,
            displayName: name,
            chatName: name,
            avatar: resolvedAvatar,
            systemPrompt: resolvedSystem,
            firstMessage: options.importGreetings ? firstMessage : "",
            alternateGreetings: options.importAlternateGreetings ? alternateGreetings : [],
            scenario: options.importScenario ? scenario : nil,
            exampleDialogue: options.importExampleDialogue ? exampleDialogue : nil,
            creatorNotes: bio.isEmpty ? description : bio,
            creator: creator.isEmpty ? nil : creator
        )
    }
}

// MARK: - Stats, Imagine, TTS & Backup

public struct StatsDailyActivity: Equatable, Sendable, Identifiable {
    public let date: Date
    public let count: Int
    public var id: Date { date }

    public init(date: Date, count: Int) {
        self.date = date
        self.count = count
    }
}

public struct StatsSummary: Equatable, Sendable {
    public let totalConversations: Int
    public let totalMessages: Int
    public let totalTokens: Int
    public let inputTokens: Int
    public let outputTokens: Int
    public let cachedTokens: Int
    public let activeStreakDays: Int
    public let dailyActivity: [StatsDailyActivity]

    public init(
        totalConversations: Int = 0,
        totalMessages: Int = 0,
        totalTokens: Int = 0,
        inputTokens: Int = 0,
        outputTokens: Int = 0,
        cachedTokens: Int = 0,
        activeStreakDays: Int = 0,
        dailyActivity: [StatsDailyActivity] = []
    ) {
        self.totalConversations = totalConversations
        self.totalMessages = totalMessages
        self.totalTokens = totalTokens
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cachedTokens = cachedTokens
        self.activeStreakDays = activeStreakDays
        self.dailyActivity = dailyActivity
    }
}

public struct GeneratedImageItem: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let prompt: String
    public let filePath: String
    public let createdAt: Date

    public init(id: UUID = UUID(), prompt: String, filePath: String, createdAt: Date = Date()) {
        self.id = id
        self.prompt = prompt
        self.filePath = filePath
        self.createdAt = createdAt
    }
}

public struct BackupImportReport: Equatable, Sendable {
    public let importedAssistants: Int
    public let importedConversations: Int
    public let importedMessages: Int
    public let importedPresets: Int
    public let importedLorebooks: Int
    public let importedProviders: Int
    public let importedApiKeys: Int
    public let importedPersonas: Int
    public let importedMemories: Int
    public let warnings: [String]

    public init(
        importedAssistants: Int = 0,
        importedConversations: Int = 0,
        importedMessages: Int = 0,
        importedPresets: Int = 0,
        importedLorebooks: Int = 0,
        importedProviders: Int = 0,
        importedApiKeys: Int = 0,
        importedPersonas: Int = 0,
        importedMemories: Int = 0,
        warnings: [String] = []
    ) {
        self.importedAssistants = importedAssistants
        self.importedConversations = importedConversations
        self.importedMessages = importedMessages
        self.importedPresets = importedPresets
        self.importedLorebooks = importedLorebooks
        self.importedProviders = importedProviders
        self.importedApiKeys = importedApiKeys
        self.importedPersonas = importedPersonas
        self.importedMemories = importedMemories
        self.warnings = warnings
    }
}

// MARK: - RP Settings, Hub Extensions, TTS & Export Models

public struct RpStyleRule: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var pattern: String
    public var colorHex: String
    public var enabled: Bool

    public init(
        id: String = UUID().uuidString,
        pattern: String = "*",
        colorHex: String = "#90EE90",
        enabled: Bool = true
    ) {
        self.id = id
        self.pattern = pattern
        self.colorHex = colorHex
        self.enabled = enabled
    }
}

public struct PromptInjection: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var content: String
    public var role: PresetBlockRole
    public var depth: Int
    public var enabled: Bool

    public init(
        id: String = UUID().uuidString,
        name: String = "Injection",
        content: String = "",
        role: PresetBlockRole = .system,
        depth: Int = 0,
        enabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.content = content
        self.role = role
        self.depth = depth
        self.enabled = enabled
    }
}

public enum TtsAutoplayMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case off = "OFF"
    case afterGeneration = "AFTER_GENERATION"
    case whileGenerating = "WHILE_GENERATING"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .off: "Off"
        case .afterGeneration: "After Generation"
        case .whileGenerating: "Streaming Sentences"
        }
    }
}

public enum TTSProviderKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case system = "system"
    case openai = "openai"
    case gemini = "gemini"
    case elevenlabs = "elevenlabs"
    case fishAudio = "fish_audio"
    case cartesia = "cartesia"
    case minimax = "minimax"
    case qwen = "qwen"
    case playht = "playht"
    case groq = "groq"
    case openrouter = "openrouter"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .system: "System TTS"
        case .openai: "OpenAI"
        case .gemini: "Gemini"
        case .elevenlabs: "ElevenLabs"
        case .fishAudio: "Fish Audio"
        case .cartesia: "Cartesia"
        case .minimax: "MiniMax"
        case .qwen: "Qwen"
        case .playht: "PlayHT"
        case .groq: "Groq"
        case .openrouter: "OpenRouter"
        }
    }
}

public struct TTSVoiceItem: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var providerVoiceId: String
    public var locale: String
    public var speed: Double
    public var pitch: Double
    public var modelOverride: String
    public var emotion: String
    public var languageType: String

    public init(
        id: UUID = UUID(),
        name: String,
        providerVoiceId: String,
        locale: String = "en-US",
        speed: Double = 1.0,
        pitch: Double = 1.0,
        modelOverride: String = "",
        emotion: String = "",
        languageType: String = ""
    ) {
        self.id = id
        self.name = name
        self.providerVoiceId = providerVoiceId
        self.locale = locale
        self.speed = speed
        self.pitch = pitch
        self.modelOverride = modelOverride
        self.emotion = emotion
        self.languageType = languageType
    }
}

public struct TtsFilterRule: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var pattern: String
    public var replacement: String
    public var isReadOnlyScope: Bool
    public var enabled: Bool

    public init(
        id: UUID = UUID(),
        pattern: String,
        replacement: String = "",
        isReadOnlyScope: Bool = false,
        enabled: Bool = true
    ) {
        self.id = id
        self.pattern = pattern
        self.replacement = replacement
        self.isReadOnlyScope = isReadOnlyScope
        self.enabled = enabled
    }

    public static func apply(to text: String, rules: [TtsFilterRule]) -> String {
        var result = text
        for rule in rules where rule.enabled && !rule.pattern.isEmpty {
            if let regex = try? NSRegularExpression(pattern: rule.pattern, options: [.dotMatchesLineSeparators]) {
                let range = NSRange(result.startIndex..., in: result)
                result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: rule.replacement)
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public struct TTSProviderConfig: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var kind: TTSProviderKind
    public var name: String
    public var baseURL: String
    public var modelId: String
    public var voiceId: String
    public var userId: String
    public var voices: [TTSVoiceItem]
    public var enabled: Bool

    public init(
        id: UUID = UUID(),
        kind: TTSProviderKind,
        name: String,
        baseURL: String = "",
        modelId: String = "",
        voiceId: String = "",
        userId: String = "",
        voices: [TTSVoiceItem] = [],
        enabled: Bool = true
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.baseURL = baseURL
        self.modelId = modelId
        self.voiceId = voiceId
        self.userId = userId
        self.voices = voices
        self.enabled = enabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        kind = try c.decodeIfPresent(TTSProviderKind.self, forKey: .kind) ?? .system
        name = try c.decode(String.self, forKey: .name)
        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL) ?? ""
        modelId = try c.decodeIfPresent(String.self, forKey: .modelId) ?? ""
        voiceId = try c.decodeIfPresent(String.self, forKey: .voiceId) ?? ""
        userId = try c.decodeIfPresent(String.self, forKey: .userId) ?? ""
        voices = try c.decodeIfPresent([TTSVoiceItem].self, forKey: .voices) ?? []
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }
}

public struct SavedJanitorCreator: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var avatarURL: String
    public var isVerified: Bool

    public init(id: String, name: String, avatarURL: String = "", isVerified: Bool = false) {
        self.id = id
        self.name = name
        self.avatarURL = avatarURL
        self.isVerified = isVerified
    }
}

public struct JanitorCreatorProfile: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let avatarURL: String
    public let aboutMe: String
    public let followersCount: Int
    public let isVerified: Bool
    public let botCount: Int
    public let totalChats: Int
    public let totalMessages: Int
    public let bots: [HubCharacter]

    public init(
        id: String,
        name: String,
        avatarURL: String = "",
        aboutMe: String = "",
        followersCount: Int = 0,
        isVerified: Bool = false,
        botCount: Int = 0,
        totalChats: Int = 0,
        totalMessages: Int = 0,
        bots: [HubCharacter] = []
    ) {
        self.id = id
        self.name = name
        self.avatarURL = avatarURL
        self.aboutMe = aboutMe
        self.followersCount = followersCount
        self.isVerified = isVerified
        self.botCount = botCount
        self.totalChats = totalChats
        self.totalMessages = totalMessages
        self.bots = bots
    }
}

public enum CreatorBackendResolution: Equatable, Sendable {
    case resolved(SavedJanitorCreator)
    case deleted
    case unavailable
}

public enum HubSortOption: String, CaseIterable, Identifiable, Sendable {
    case popular
    case trending
    case latest

    public var id: String { rawValue }
    public var displayName: String { rawValue.capitalized }
}

public struct HubImportOptions: Equatable, Sendable {
    public var importGreetings: Bool = true
    public var importAlternateGreetings: Bool = true
    public var importScenario: Bool = true
    public var importExampleDialogue: Bool = true
    public var importAvatar: Bool = true
    public var startChatImmediately: Bool = false

    public init(
        importGreetings: Bool = true,
        importAlternateGreetings: Bool = true,
        importScenario: Bool = true,
        importExampleDialogue: Bool = true,
        importAvatar: Bool = true,
        startChatImmediately: Bool = false
    ) {
        self.importGreetings = importGreetings
        self.importAlternateGreetings = importAlternateGreetings
        self.importScenario = importScenario
        self.importExampleDialogue = importExampleDialogue
        self.importAvatar = importAvatar
        self.startChatImmediately = startChatImmediately
    }
}

public struct HubBrowseResult: Equatable, Sendable {
    public let items: [HubCharacter]
    public let hasMore: Bool
    public let nextPage: Int

    public init(items: [HubCharacter], hasMore: Bool, nextPage: Int) {
        self.items = items
        self.hasMore = hasMore
        self.nextPage = nextPage
    }
}

public enum ChatExportFormat: String, CaseIterable, Identifiable, Sendable {
    case markdown
    case plainText
    case json

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .markdown: "Markdown (.md)"
        case .plainText: "Plain Text (.txt)"
        case .json: "SillyTavern / DomChat (.json)"
        }
    }
}

public struct BackupExportOptions: Equatable, Sendable {
    public var includeAssistants: Bool = true
    public var includeConversations: Bool = true
    public var includePresets: Bool = true
    public var includeLorebooks: Bool = true
    public var includeSettings: Bool = true
    public var includeApiKeys: Bool = false

    public init(
        includeAssistants: Bool = true,
        includeConversations: Bool = true,
        includePresets: Bool = true,
        includeLorebooks: Bool = true,
        includeSettings: Bool = true,
        includeApiKeys: Bool = false
    ) {
        self.includeAssistants = includeAssistants
        self.includeConversations = includeConversations
        self.includePresets = includePresets
        self.includeLorebooks = includeLorebooks
        self.includeSettings = includeSettings
        self.includeApiKeys = includeApiKeys
    }
}

public struct StorageUsageBreakdown: Equatable, Sendable {
    public let databaseBytes: Int64
    public let avatarsBytes: Int64
    public let wallpapersBytes: Int64
    public let galleryBytes: Int64
    public let settingsBytes: Int64

    public var totalBytes: Int64 {
        databaseBytes + avatarsBytes + wallpapersBytes + galleryBytes + settingsBytes
    }

    public init(
        databaseBytes: Int64 = 0,
        avatarsBytes: Int64 = 0,
        wallpapersBytes: Int64 = 0,
        galleryBytes: Int64 = 0,
        settingsBytes: Int64 = 0
    ) {
        self.databaseBytes = databaseBytes
        self.avatarsBytes = avatarsBytes
        self.wallpapersBytes = wallpapersBytes
        self.galleryBytes = galleryBytes
        self.settingsBytes = settingsBytes
    }
}
