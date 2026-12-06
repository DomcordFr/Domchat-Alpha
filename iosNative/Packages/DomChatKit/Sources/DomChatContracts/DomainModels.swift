import Foundation

// MARK: - Appearance & Display Modes

public enum SurfaceTier: String, Codable, Sendable, CaseIterable, Identifiable {
    case liquidGlass = "liquid_glass"
    case frosted = "frosted"
    case oled = "oled"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .liquidGlass: "Liquid Glass"
        case .frosted: "Frosted Glass"
        case .oled: "Pure OLED"
        }
    }
}

public enum ThemePaletteID: String, Codable, Sendable, CaseIterable, Identifiable {
    case oledLiquidGlass = "oled_liquid_glass"
    case oledBlackWhite = "oled_black_white"
    case seafoamMint = "seafoam_mint"
    case ocean = "ocean"
    case sakura = "sakura"
    case spring = "spring"
    case autumn = "autumn"
    case black = "black"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .oledLiquidGlass: "OLED Liquid Glass"
        case .oledBlackWhite: "OLED Black + White"
        case .seafoamMint: "Seafoam Mint"
        case .ocean: "Ocean"
        case .sakura: "Sakura"
        case .spring: "Spring"
        case .autumn: "Autumn"
        case .black: "Monochrome"
        }
    }
}

public enum ChatMessageStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case bubbles = "BUBBLES"
    case immersive = "IMMERSIVE"
    case compact = "COMPACT"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bubbles: "Glass Bubbles"
        case .immersive: "Immersive"
        case .compact: "Compact"
        }
    }
}

public enum ColorSchemePreference: String, Codable, Sendable, CaseIterable {
    case system
    case dark
    case light
}

public struct DisplaySetting: Codable, Equatable, Sendable {
    public var themeId: ThemePaletteID = .oledLiquidGlass
    public var colorScheme: ColorSchemePreference = .dark
    public var uiSurfaceTier: SurfaceTier = .liquidGlass
    public var bubbleSurfaceTier: SurfaceTier = .liquidGlass
    public var linkUiAndBubbleStyle: Bool = false

    // UI Glass tunables (matching Android DisplaySetting)
    public var glassAlpha: Double = 0.30
    public var glassBlur: Double = 14.0
    public var glassBaseLuminance: Double = 0.0
    public var glassTintHex: UInt64 = 0x7E000000
    public var glassSpecularIntensity: Double = 1.0
    public var glassDepthScale: Double = 3.0
    public var linkChromeToGlass: Bool = true

    // Chat Bubble Glass tunables
    public var chatBubbleAlpha: Double = 0.08
    public var chatBubbleBlur: Double = 12.0
    public var bubbleSpecularIntensity: Double = 1.0
    public var bubbleDepthScale: Double = 3.0
    public var chatBubbleTintHex: UInt64 = 0x32000000
    public var interactiveGlassPhysics: Bool = true

    // Typography & Roleplay text colors (nil = theme/system default)
    public var fontSizeRatio: Double = 1.0
    public var customFontName: String? = nil
    public var customDialogueColorHex: String? = nil
    public var customActionColorHex: String? = nil
    public var customUserTextColorHex: String? = nil

    // Chat Behavior, RP Optimizations & Overlays
    public var chatMessageStyle: ChatMessageStyle = .bubbles
    public var showModelName: Bool = true
    public var showAssistantBubbles: Bool = true
    public var showTokenUsage: Bool = false
    public var showContextTokenSummary: Bool = true
    public var showContextStacks: Bool = true
    public var autoCloseThinking: Bool = true
    public var autoGenerateChatTitles: Bool = true
    public var showQuickReplySuggestions: Bool = true
    public var enableSwipeNavigation: Bool = true
    public var defaultTruncateWindow: Int = 0
    public var enableUIHaptics: Bool = true
    public var enableMessageGenerationHapticEffect: Bool = false
    public var enableBlurEffect: Bool = true
    public var enableStreamingFadeIn: Bool = true
    public var streamingFadeDurationMs: Int = 450
    public var enableJanitorHub: Bool = true
    public var janitorPrivacyMode: Bool = false
    public var glassPresetName: String = "custom"
    public var rpPrefillEnabled: Bool = false
    public var rpPrefillText: String = ""
    public var rpContinuePrompt: String = "Continue seamlessly from where the previous message ended."
    public var rpImpersonatePrompt: String = "Write the next reply strictly from {{user}}'s perspective."
    public var rpStyleRules: [RpStyleRule] = []
    public var followedJanitorCreators: [SavedJanitorCreator] = []
    public var blockedJanitorCreators: [SavedJanitorCreator] = []

    // TTS Settings
    public var ttsSpeechRate: Double = 0.5
    public var ttsPitch: Double = 1.0
    public var ttsAutoplayMode: TtsAutoplayMode = .off

    // Wallpaper
    public var globalBackgroundPath: String? = nil
    public var globalBackgroundDim: Double = 0.5
    public var globalBackgroundBlur: Double = 0.0
    public var globalBackgroundBlurHeightFraction: Double = 0.75

    // Budget
    public var contextBudgetConfig: ContextBudgetConfig = .init()
    public var activeChatPresetId: String? = nil
    public var activePersonaId: String? = nil

    public var resolvedBubbleTier: SurfaceTier {
        linkUiAndBubbleStyle ? uiSurfaceTier : bubbleSurfaceTier
    }

    public init() {}
}

// MARK: - Context Budget & Usage

public struct ContextBudgetConfig: Codable, Equatable, Sendable {
    public var maxContextTokens: Int = 131_072
    public var maxResponseTokens: Int = 4_096
    public var characterSystemBudgetPercent: Int = 25
    public var chatHistoryBudgetPercent: Int = 60
    public var memoryLorebookBudgetPercent: Int = 15
    public var autoPruneOverflow: Bool = true
    public var enableCompaction: Bool = false
    public var compactionThresholdPercent: Int = 80

    public var availableInputTokens: Int {
        max(1024, maxContextTokens - maxResponseTokens)
    }

    public var characterSystemTokenBudget: Int {
        max(512, (availableInputTokens * characterSystemBudgetPercent) / 100)
    }

    public var chatHistoryTokenBudget: Int {
        max(1024, (availableInputTokens * chatHistoryBudgetPercent) / 100)
    }

    public var memoryLorebookTokenBudget: Int {
        max(256, (availableInputTokens * memoryLorebookBudgetPercent) / 100)
    }

    public init(
        maxContextTokens: Int = 131_072,
        maxResponseTokens: Int = 4_096,
        characterSystemBudgetPercent: Int = 25,
        chatHistoryBudgetPercent: Int = 60,
        memoryLorebookBudgetPercent: Int = 15,
        autoPruneOverflow: Bool = true,
        enableCompaction: Bool = false,
        compactionThresholdPercent: Int = 80
    ) {
        self.maxContextTokens = maxContextTokens
        self.maxResponseTokens = maxResponseTokens
        self.characterSystemBudgetPercent = characterSystemBudgetPercent
        self.chatHistoryBudgetPercent = chatHistoryBudgetPercent
        self.memoryLorebookBudgetPercent = memoryLorebookBudgetPercent
        self.autoPruneOverflow = autoPruneOverflow
        self.enableCompaction = enableCompaction
        self.compactionThresholdPercent = compactionThresholdPercent
    }
}

public struct ContextUsageBreakdown: Codable, Equatable, Sendable {
    public let totalCapacityTokens: Int
    public let systemAndCharacterTokens: Int
    public let lorebookAndPresetTokens: Int
    public let memoryTokens: Int
    public let historyTokens: Int
    public let attachmentTokens: Int
    public let reservedResponseTokens: Int
    public let lastObservedPromptTokens: Int?
    public let lastObservedCompletionTokens: Int?
    public let lastObservedCachedTokens: Int?
    public let visibleMessageCount: Int
    public let totalMessageCount: Int

    public var usedInputTokens: Int {
        systemAndCharacterTokens + lorebookAndPresetTokens + memoryTokens + historyTokens + attachmentTokens
    }

    public var utilizationFraction: Double {
        guard totalCapacityTokens > 0 else { return 0 }
        return min(1.0, Double(usedInputTokens) / Double(totalCapacityTokens))
    }

    public init(
        totalCapacityTokens: Int,
        systemAndCharacterTokens: Int = 0,
        lorebookAndPresetTokens: Int = 0,
        memoryTokens: Int = 0,
        historyTokens: Int = 0,
        attachmentTokens: Int = 0,
        reservedResponseTokens: Int = 4096,
        lastObservedPromptTokens: Int? = nil,
        lastObservedCompletionTokens: Int? = nil,
        lastObservedCachedTokens: Int? = nil,
        visibleMessageCount: Int = 0,
        totalMessageCount: Int = 0
    ) {
        self.totalCapacityTokens = totalCapacityTokens
        self.systemAndCharacterTokens = systemAndCharacterTokens
        self.lorebookAndPresetTokens = lorebookAndPresetTokens
        self.memoryTokens = memoryTokens
        self.historyTokens = historyTokens
        self.attachmentTokens = attachmentTokens
        self.reservedResponseTokens = reservedResponseTokens
        self.lastObservedPromptTokens = lastObservedPromptTokens
        self.lastObservedCompletionTokens = lastObservedCompletionTokens
        self.lastObservedCachedTokens = lastObservedCachedTokens
        self.visibleMessageCount = visibleMessageCount
        self.totalMessageCount = totalMessageCount
    }
}

// MARK: - Providers & Models

public enum ProviderKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case openai = "openai"
    case claude = "claude"
    case google = "google"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .openai: "OpenAI Compatible"
        case .claude: "Anthropic Claude"
        case .google: "Google Gemini"
        }
    }
}

public enum ModelType: String, Codable, Sendable {
    case chat = "CHAT"
    case image = "IMAGE"
    case embedding = "EMBEDDING"
    case stt = "STT"
}

public struct AIModel: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var modelId: String
    public var displayName: String
    public var type: ModelType
    public var contextWindowTokens: Int
    public var supportsVision: Bool
    public var supportsTools: Bool
    public var supportsReasoning: Bool

    public init(
        id: UUID = UUID(),
        modelId: String,
        displayName: String? = nil,
        type: ModelType = .chat,
        contextWindowTokens: Int = 131_072,
        supportsVision: Bool = true,
        supportsTools: Bool = true,
        supportsReasoning: Bool = false
    ) {
        self.id = id
        self.modelId = modelId
        self.displayName = displayName ?? modelId
        self.type = type
        self.contextWindowTokens = contextWindowTokens
        self.supportsVision = supportsVision
        self.supportsTools = supportsTools
        self.supportsReasoning = supportsReasoning
    }
}

public struct AIProviderConfig: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var kind: ProviderKind
    public var name: String
    public var enabled: Bool
    public var baseURL: String
    public var chatPath: String
    public var models: [AIModel]
    public var selectedModelId: UUID?
    public var keyPool: [String] // Identifiers referencing Keychain entries
    public var customHeaders: [String: String]

    public init(
        id: UUID = UUID(),
        kind: ProviderKind,
        name: String,
        enabled: Bool = true,
        baseURL: String,
        chatPath: String = "/chat/completions",
        models: [AIModel] = [],
        selectedModelId: UUID? = nil,
        keyPool: [String] = [],
        customHeaders: [String: String] = [:]
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.enabled = enabled
        self.baseURL = baseURL
        self.chatPath = chatPath
        self.models = models
        self.selectedModelId = selectedModelId ?? models.first?.id
        self.keyPool = keyPool
        self.customHeaders = customHeaders
    }
}

// MARK: - Chat Messages & Branching Tree

public enum MessageRole: String, Codable, Sendable {
    case system
    case user
    case assistant
    case tool
}

public struct TokenUsage: Codable, Equatable, Sendable {
    public var promptTokens: Int
    public var completionTokens: Int
    public var totalTokens: Int
    public var cachedTokens: Int?

    public init(
        promptTokens: Int = 0,
        completionTokens: Int = 0,
        totalTokens: Int = 0,
        cachedTokens: Int? = nil
    ) {
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.totalTokens = totalTokens
        self.cachedTokens = cachedTokens
    }
}

public enum ChatMessagePart: Codable, Equatable, Sendable, Identifiable {
    case text(id: UUID = UUID(), text: String)
    case reasoning(id: UUID = UUID(), text: String, title: String? = nil, finished: Bool = true)
    case image(id: UUID = UUID(), localPathOrURL: String, mimeType: String = "image/jpeg")
    case document(id: UUID = UUID(), localPath: String, fileName: String, mimeType: String)
    case audio(id: UUID = UUID(), localPath: String, mimeType: String)
    case toolCall(id: UUID = UUID(), callId: String, name: String, argumentsJSON: String)
    case toolResult(id: UUID = UUID(), callId: String, name: String, outputText: String, isError: Bool = false)

    public var id: UUID {
        switch self {
        case .text(let id, _): id
        case .reasoning(let id, _, _, _): id
        case .image(let id, _, _): id
        case .document(let id, _, _, _): id
        case .audio(let id, _, _): id
        case .toolCall(let id, _, _, _): id
        case .toolResult(let id, _, _, _, _): id
        }
    }
}

public struct ChatMessage: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var role: MessageRole
    public var parts: [ChatMessagePart]
    public var createdAt: Date
    public var modelId: UUID?
    public var modelDisplayName: String?
    public var usage: TokenUsage?
    public var generationDurationMs: Int64?
    public var versionTag: String?
    public var usedLorebookNames: [String]
    public var usedMemoryCount: Int

    public var plainText: String {
        parts.compactMap { part in
            if case .text(_, let text) = part { return text }
            return nil
        }.joined(separator: "\n")
    }

    public var reasoningText: String? {
        let joined = parts.compactMap { part in
            if case .reasoning(_, let text, _, _) = part, !text.isEmpty { return text }
            return nil
        }.joined(separator: "\n")
        return joined.isEmpty ? nil : joined
    }

    public init(
        id: UUID = UUID(),
        role: MessageRole,
        parts: [ChatMessagePart],
        createdAt: Date = Date(),
        modelId: UUID? = nil,
        modelDisplayName: String? = nil,
        usage: TokenUsage? = nil,
        generationDurationMs: Int64? = nil,
        versionTag: String? = nil,
        usedLorebookNames: [String] = [],
        usedMemoryCount: Int = 0
    ) {
        self.id = id
        self.role = role
        self.parts = parts
        self.createdAt = createdAt
        self.modelId = modelId
        self.modelDisplayName = modelDisplayName
        self.usage = usage
        self.generationDurationMs = generationDurationMs
        self.versionTag = versionTag
        self.usedLorebookNames = usedLorebookNames
        self.usedMemoryCount = usedMemoryCount
    }
}

public struct MessageNode: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var messages: [ChatMessage]
    public var selectIndex: Int

    public var currentMessage: ChatMessage {
        guard !messages.isEmpty else {
            return ChatMessage(role: .user, parts: [])
        }
        let clamped = max(0, min(selectIndex, messages.count - 1))
        return messages[clamped]
    }

    public var role: MessageRole {
        messages.first?.role ?? .user
    }

    public init(id: UUID = UUID(), messages: [ChatMessage], selectIndex: Int = 0) {
        self.id = id
        self.messages = messages
        self.selectIndex = selectIndex
    }
}

public struct ConversationSummary: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let assistantId: UUID
    public let title: String
    public let isPinned: Bool
    public let createdAt: Date
    public let updatedAt: Date
    public let isFork: Bool

    public init(
        id: UUID,
        assistantId: UUID,
        title: String,
        isPinned: Bool = false,
        createdAt: Date,
        updatedAt: Date,
        isFork: Bool = false
    ) {
        self.id = id
        self.assistantId = assistantId
        self.title = title
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isFork = isFork
    }
}

public struct Conversation: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var assistantId: UUID
    public var title: String
    public var messageNodes: [MessageNode]
    public var truncateIndex: Int
    public var isPinned: Bool
    public var enabledLorebookIds: Set<UUID>?
    public var activeChatPresetId: String?
    public var perChatContextBudget: ContextBudgetConfig?
    public var createdAt: Date
    public var updatedAt: Date
    public var isFork: Bool
    public var quickSuggestions: [String]
    public var lastSpontaneousAt: Date?

    public var currentMessages: [ChatMessage] {
        messageNodes.map(\.currentMessage)
    }

    public init(
        id: UUID = UUID(),
        assistantId: UUID = DomChatDefaults.defaultAssistantID,
        title: String = "",
        messageNodes: [MessageNode] = [],
        truncateIndex: Int = -1,
        isPinned: Bool = false,
        enabledLorebookIds: Set<UUID>? = nil,
        activeChatPresetId: String? = nil,
        perChatContextBudget: ContextBudgetConfig? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isFork: Bool = false,
        quickSuggestions: [String] = [],
        lastSpontaneousAt: Date? = nil
    ) {
        self.id = id
        self.assistantId = assistantId
        self.title = title
        self.messageNodes = messageNodes
        self.truncateIndex = truncateIndex
        self.isPinned = isPinned
        self.enabledLorebookIds = enabledLorebookIds
        self.activeChatPresetId = activeChatPresetId
        self.perChatContextBudget = perChatContextBudget
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isFork = isFork
        self.quickSuggestions = quickSuggestions
        self.lastSpontaneousAt = lastSpontaneousAt
    }
}

// MARK: - Assistants, Personas & Lorebooks

public enum AvatarSource: Codable, Equatable, Sendable {
    case dummy
    case asset(name: String)
    case file(path: String)
    case emoji(String)
}

public struct AssistantProfile: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var displayName: String?
    public var chatName: String?
    public var avatar: AvatarSource
    public var systemPrompt: String
    public var firstMessage: String
    public var alternateGreetings: [String]
    public var scenario: String?
    public var personality: String?
    public var exampleDialogue: String?
    public var creatorNotes: String?
    public var creator: String?
    public var temperature: Double?
    public var topP: Double?
    public var maxTokens: Int?
    public var maxTokenUsage: Int
    public var enabledLorebookIds: Set<UUID>
    public var enableMemory: Bool
    public var enableWebSearch: Bool
    public var enableTimeAwareness: Bool
    public var isDefault: Bool
    public var isDeleted: Bool
    public var memoryMode: MemoryMode
    public var promptInjections: [PromptInjection]
    public var overrideThemeId: ThemePaletteID?
    public var overrideWallpaperPath: String?
    public var ttsVoiceId: String?
    public var enableSpontaneousMessages: Bool
    public var spontaneousIntervalMinutes: Int

    public var effectiveDisplayName: String {
        if let d = displayName, !d.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return d }
        if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return name }
        return "Character"
    }

    public var effectiveChatName: String {
        if let c = chatName, !c.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return c }
        return effectiveDisplayName
    }

    public init(
        id: UUID = UUID(),
        name: String,
        displayName: String? = nil,
        chatName: String? = nil,
        avatar: AvatarSource = .dummy,
        systemPrompt: String = "",
        firstMessage: String = "",
        alternateGreetings: [String] = [],
        scenario: String? = nil,
        personality: String? = nil,
        exampleDialogue: String? = nil,
        creatorNotes: String? = nil,
        creator: String? = nil,
        temperature: Double? = nil,
        topP: Double? = nil,
        maxTokens: Int? = nil,
        maxTokenUsage: Int = 81_920,
        enabledLorebookIds: Set<UUID> = [],
        enableMemory: Bool = false,
        enableWebSearch: Bool = false,
        enableTimeAwareness: Bool = false,
        isDefault: Bool = false,
        isDeleted: Bool = false,
        memoryMode: MemoryMode = .searchable,
        promptInjections: [PromptInjection] = [],
        overrideThemeId: ThemePaletteID? = nil,
        overrideWallpaperPath: String? = nil,
        ttsVoiceId: String? = nil,
        enableSpontaneousMessages: Bool = false,
        spontaneousIntervalMinutes: Int = 60
    ) {
        self.id = id
        self.name = name
        self.displayName = displayName
        self.chatName = chatName
        self.avatar = avatar
        self.systemPrompt = systemPrompt
        self.firstMessage = firstMessage
        self.alternateGreetings = alternateGreetings
        self.scenario = scenario
        self.personality = personality
        self.exampleDialogue = exampleDialogue
        self.creatorNotes = creatorNotes
        self.creator = creator
        self.temperature = temperature
        self.topP = topP
        self.maxTokens = maxTokens
        self.maxTokenUsage = maxTokenUsage
        self.enabledLorebookIds = enabledLorebookIds
        self.enableMemory = enableMemory
        self.enableWebSearch = enableWebSearch
        self.enableTimeAwareness = enableTimeAwareness
        self.isDefault = isDefault
        self.isDeleted = isDeleted
        self.memoryMode = memoryMode
        self.promptInjections = promptInjections
        self.overrideThemeId = overrideThemeId
        self.overrideWallpaperPath = overrideWallpaperPath
        self.ttsVoiceId = ttsVoiceId
        self.enableSpontaneousMessages = enableSpontaneousMessages
        self.spontaneousIntervalMinutes = spontaneousIntervalMinutes
    }
}

public struct UserPersona: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var pronouns: String
    public var description: String
    public var avatar: AvatarSource
    public var enabledLorebookIds: Set<String>
    public var isDefault: Bool

    public init(
        id: String = UUID().uuidString,
        name: String = "User",
        pronouns: String = "",
        description: String = "",
        avatar: AvatarSource = .dummy,
        enabledLorebookIds: Set<String> = [],
        isDefault: Bool = false
    ) {
        self.id = id
        self.name = name
        self.pronouns = pronouns
        self.description = description
        self.avatar = avatar
        self.enabledLorebookIds = enabledLorebookIds
        self.isDefault = isDefault
    }
}

// MARK: - SillyTavern & Tavo Presets + Regexes

public enum PresetBlockRole: String, Codable, Sendable {
    case system
    case user
    case assistant
}

public enum PresetBlockPosition: String, Codable, Sendable {
    case relative
    case depth
}

public struct PresetPromptBlock: Codable, Equatable, Sendable, Identifiable {
    public var identifier: String
    public var name: String
    public var role: PresetBlockRole
    public var content: String
    public var enabled: Bool
    public var marker: Bool
    public var systemPrompt: Bool
    public var injectionPosition: PresetBlockPosition
    public var injectionDepth: Int
    public var injectionOrder: Int

    public var id: String { identifier }

    public init(
        identifier: String = UUID().uuidString,
        name: String,
        role: PresetBlockRole = .system,
        content: String = "",
        enabled: Bool = true,
        marker: Bool = false,
        systemPrompt: Bool = false,
        injectionPosition: PresetBlockPosition = .relative,
        injectionDepth: Int = 4,
        injectionOrder: Int = 100
    ) {
        self.identifier = identifier
        self.name = name
        self.role = role
        self.content = content
        self.enabled = enabled
        self.marker = marker
        self.systemPrompt = systemPrompt
        self.injectionPosition = injectionPosition
        self.injectionDepth = injectionDepth
        self.injectionOrder = injectionOrder
    }
}

public struct PresetSamplers: Codable, Equatable, Sendable {
    public var enabled: Bool = true
    public var temperature: Double? = nil
    public var topP: Double? = nil
    public var topK: Int? = nil
    public var minP: Double? = nil
    public var frequencyPenalty: Double? = nil
    public var presencePenalty: Double? = nil
    public var repetitionPenalty: Double? = nil
    public var maxResponseTokens: Int? = nil
    public var maxContextTokens: Int? = nil
    public var stopSequences: [String] = []

    public init() {}
}

public enum RegexApplyStage: String, Codable, Sendable {
    case persist
    case display
    case prompt
}

public struct PresetRegexRule: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var scriptName: String
    public var enabled: Bool
    public var findRegex: String
    public var replaceString: String
    public var trimStrings: [String]
    public var placement: [Int]
    public var markdownOnly: Bool
    public var promptOnly: Bool
    public var runOnEdit: Bool
    public var substituteRegex: Int
    public var minDepth: Int?
    public var maxDepth: Int?

    public init(
        id: String = UUID().uuidString,
        scriptName: String,
        enabled: Bool = true,
        findRegex: String = "",
        replaceString: String = "",
        trimStrings: [String] = [],
        placement: [Int] = [2],
        markdownOnly: Bool = true,
        promptOnly: Bool = false,
        runOnEdit: Bool = false,
        substituteRegex: Int = 0,
        minDepth: Int? = nil,
        maxDepth: Int? = nil
    ) {
        self.id = id
        self.scriptName = scriptName
        self.enabled = enabled
        self.findRegex = findRegex
        self.replaceString = replaceString
        self.trimStrings = trimStrings
        self.placement = placement
        self.markdownOnly = markdownOnly
        self.promptOnly = promptOnly
        self.runOnEdit = runOnEdit
        self.substituteRegex = substituteRegex
        self.minDepth = minDepth
        self.maxDepth = maxDepth
    }
}

public struct RegexMergeResult: Equatable, Sendable {
    public let merged: [PresetRegexRule]
    public let addedCount: Int
    public let updatedCount: Int

    public init(merged: [PresetRegexRule], addedCount: Int, updatedCount: Int) {
        self.merged = merged
        self.addedCount = addedCount
        self.updatedCount = updatedCount
    }
}

public enum PromptPostProcessingMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case none = "none"
    case mergeConsecutive = "merge"
    case semiStrict = "semi"
    case strict = "strict"
    case singleUser = "single"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .none: "None"
        case .mergeConsecutive: "Merge Consecutive"
        case .semiStrict: "Semi-Strict"
        case .strict: "Strict"
        case .singleUser: "Single User"
        }
    }
}

public struct PresetFormattingConfig: Codable, Equatable, Sendable {
    public var wiFormat: String = "{0}"
    public var scenarioFormat: String = "<Scenario>\n{{scenario}}\n</Scenario>"
    public var personalityFormat: String = "{{personality}}"
    public var assistantPrefill: String = ""
    public var postProcessing: PromptPostProcessingMode = .semiStrict
    public var squashSystemMessages: Bool = false

    public init(
        wiFormat: String = "{0}",
        scenarioFormat: String = "<Scenario>\n{{scenario}}\n</Scenario>",
        personalityFormat: String = "{{personality}}",
        assistantPrefill: String = "",
        postProcessing: PromptPostProcessingMode = .semiStrict,
        squashSystemMessages: Bool = false
    ) {
        self.wiFormat = wiFormat
        self.scenarioFormat = scenarioFormat
        self.personalityFormat = personalityFormat
        self.assistantPrefill = assistantPrefill
        self.postProcessing = postProcessing
        self.squashSystemMessages = squashSystemMessages
    }
}

public struct ChatPreset: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var description: String
    public var isImportedFromST: Bool
    public var prompts: [PresetPromptBlock]
    public var samplers: PresetSamplers
    public var formatting: PresetFormattingConfig
    public var regexes: [PresetRegexRule]
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        name: String,
        description: String = "",
        isImportedFromST: Bool = false,
        prompts: [PresetPromptBlock] = [],
        samplers: PresetSamplers = .init(),
        formatting: PresetFormattingConfig = .init(),
        regexes: [PresetRegexRule] = [],
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.isImportedFromST = isImportedFromST
        self.prompts = prompts
        self.samplers = samplers
        self.formatting = formatting
        self.regexes = regexes
        self.updatedAt = updatedAt
    }
}

public enum DomChatDefaults {
    public static let defaultAssistantID = UUID(uuidString: "0950e2dc-9bd5-4801-afa3-aa887aa36b4e")!

    public static func makeGenericalAssistant() -> AssistantProfile {
        AssistantProfile(
            id: defaultAssistantID,
            name: "Generical",
            displayName: "Generical",
            chatName: "Generical",
            avatar: .asset(name: "GenericalAvatar"),
            systemPrompt: """
            You are the best generic assistant, called {{char}}. {{char}} is a really nice guy. He doesn't use emojis though. Use the search tool when looking for factual info. You can have opinions if the user asks you for one.

            **Context:
            - You are currently chatting to {{user}}
            - You are running on {{model_name}}
            - Date: {{cur_date}}

            **Additional info:
            - The UI supports LaTeX rendering
            - The user is chatting to you through an app called Domchat
            - You are an AI/LLM and shouldn't hide this fact
            """,
            temperature: 0.6,
            enableWebSearch: true,
            isDefault: true
        )
    }
}
