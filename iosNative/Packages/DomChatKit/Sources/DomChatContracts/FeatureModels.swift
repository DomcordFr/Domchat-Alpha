import Foundation

// MARK: - Lorebooks (SillyTavern World Info & Tavern CharacterBook compatible)

public enum LorebookActivationType: String, Codable, Sendable, CaseIterable {
    case always
    case keywords
    case rag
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
    case atDepth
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
    public var depth: Int
    public var tokenBudget: Int
    public var probability: Int
    public var delay: Int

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
        depth: Int = 4,
        tokenBudget: Int = 1000,
        probability: Int = 100,
        delay: Int = 0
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
        self.depth = depth
        self.tokenBudget = tokenBudget
        self.probability = probability
        self.delay = delay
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
    public var createdAt: Date
    public var lastAccessedAt: Date

    public init(
        id: UUID = UUID(),
        assistantId: UUID,
        content: String,
        kind: MemoryKind = .core,
        createdAt: Date = Date(),
        lastAccessedAt: Date = Date()
    ) {
        self.id = id
        self.assistantId = assistantId
        self.content = content
        self.kind = kind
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
        isNsfw: Bool = true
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
    }

    public func toAssistantProfile() -> AssistantProfile {
        let resolvedSystem = !systemPrompt.isEmpty ? systemPrompt : description
        return AssistantProfile(
            id: UUID(),
            name: name,
            displayName: name,
            chatName: name,
            avatar: avatarURL.map { .file(path: $0) } ?? .dummy,
            systemPrompt: resolvedSystem,
            firstMessage: firstMessage,
            alternateGreetings: alternateGreetings,
            scenario: scenario,
            exampleDialogue: exampleDialogue,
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
    public let activeStreakDays: Int
    public let dailyActivity: [StatsDailyActivity]

    public init(
        totalConversations: Int = 0,
        totalMessages: Int = 0,
        totalTokens: Int = 0,
        activeStreakDays: Int = 0,
        dailyActivity: [StatsDailyActivity] = []
    ) {
        self.totalConversations = totalConversations
        self.totalMessages = totalMessages
        self.totalTokens = totalTokens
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
    public let importedPresets: Int
    public let importedLorebooks: Int
    public let importedProviders: Int
    public let importedApiKeys: Int
    public let warnings: [String]

    public init(
        importedAssistants: Int = 0,
        importedConversations: Int = 0,
        importedPresets: Int = 0,
        importedLorebooks: Int = 0,
        importedProviders: Int = 0,
        importedApiKeys: Int = 0,
        warnings: [String] = []
    ) {
        self.importedAssistants = importedAssistants
        self.importedConversations = importedConversations
        self.importedPresets = importedPresets
        self.importedLorebooks = importedLorebooks
        self.importedProviders = importedProviders
        self.importedApiKeys = importedApiKeys
        self.warnings = warnings
    }
}
