import Foundation

// MARK: - Appearance & Display Modes

public enum SurfaceTier: String, Codable, Sendable, CaseIterable, Identifiable {
    case liquidGlass = "liquid_glass"
    case fullWaterLens = "full_water_lens"
    case frosted = "frosted"
    case oled = "oled"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .liquidGlass: "Balanced Glass"
        case .fullWaterLens: "Full Water Lens"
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

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if raw == "nightsky_blue" {
            self = .seafoamMint
        } else {
            self = ThemePaletteID(rawValue: raw) ?? .oledLiquidGlass
        }
    }

    public var displayName: String {
        switch self {
        case .oledLiquidGlass: "OLED Liquid Glass"
        case .oledBlackWhite: "OLED Black + White"
        case .seafoamMint: "Seafoam Mint"
        case .ocean: "Ocean"
        case .sakura: "Sakura"
        case .spring: "Spring"
        case .autumn: "Autumn"
        case .black: "Neutral Black"
        }
    }
}

public enum ChatMessageStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case bubbles = "BUBBLES"
    case messenger = "MESSENGER"
    case transparentBottomBlur = "TRANSPARENT_BOTTOM_BLUR"

    public static var immersive: ChatMessageStyle { .messenger }
    public static var compact: ChatMessageStyle { .transparentBottomBlur }

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bubbles: "Chat Bubbles"
        case .messenger: "Messenger"
        case .transparentBottomBlur: "Transparent / Bottom Blur"
        }
    }

    public init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? "BUBBLES"
        switch raw {
        case "MESSENGER", "IMMERSIVE": self = .messenger
        case "TRANSPARENT_BOTTOM_BLUR", "COMPACT": self = .transparentBottomBlur
        default: self = .bubbles
        }
    }
}

public enum ColorSchemePreference: String, Codable, Sendable, CaseIterable {
    case system
    case dark
    case light
}

public enum BlurStylePreference: String, Codable, Sendable, CaseIterable, Identifiable {
    case full = "FULL"
    case bottomFade = "BOTTOM_FADE"
    public var id: String { rawValue }
    public var displayName: String { self == .full ? "Full Image" : "Bottom Fade" }
}

public enum NewChatHeaderStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case bigIcon = "BIG_ICON"
    case greeting = "GREETING"
    case none = "NONE"
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .bigIcon: "Assistant"
        case .greeting: "Greeting"
        case .none: "None"
        }
    }
}

public enum NewChatContentStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case actions = "ACTIONS"
    case templates = "TEMPLATES"
    case none = "NONE"
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .actions: "Actions"
        case .templates: "Templates"
        case .none: "None"
        }
    }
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
    public var glassDepthScale: Double = 1.5
    public var linkChromeToGlass: Bool = true
    public var barGradientDensity: Double = 0.85
    public var barGradientBlur: Double = 14.0
    public var glassChromaticDispersion: Bool = false

    // Chat Bubble Glass tunables
    public var chatBubbleAlpha: Double = 0.08
    public var chatBubbleBlur: Double = 12.0
    public var bubbleSpecularIntensity: Double = 1.0
    public var bubbleDepthScale: Double = 1.5
    public var chatBubbleTintHex: UInt64 = 0x32000000
    public var interactiveGlassPhysics: Bool = true

    // Typography & Roleplay text colors (nil = theme/system default)
    public var fontSizeRatio: Double = 1.0
    public var customFontName: String? = nil
    public var codeFontName: String? = nil
    public var useSystemFont: Bool = true
    public var typographyLineSpacing: Double = 1.0
    public var typographyLetterSpacing: Double = 0.0
    public var customDialogueColorHex: String? = nil
    public var customActionColorHex: String? = nil
    public var customUserTextColorHex: String? = nil

    // Chat Behavior, RP Optimizations & Overlays
    public var chatMessageStyle: ChatMessageStyle = .bubbles
    public var chatToolbarAtBottom: Bool = false
    public var showModelName: Bool = true
    public var showUserAvatarInHeader: Bool = true
    public var showAssistantBubbles: Bool = true
    public var showTokenUsage: Bool = false
    public var showContextTokenSummary: Bool = true
    public var showContextStacks: Bool = true
    public var autoCloseThinking: Bool = true
    public var reasoningPreviewEnabled: Bool = true
    public var autoGenerateChatTitles: Bool = true
    public var showQuickReplySuggestions: Bool = true
    public var enableSwipeNavigation: Bool = true
    public var defaultTruncateWindow: Int = 0
    public var enableHapticFeedback: Bool = true
    public var enableUIHaptics: Bool = true
    public var enableMessageGenerationHapticEffect: Bool = false
    public var enableBlurEffect: Bool = true
    public var enableStreamingFadeIn: Bool = true
    public var streamingContinuousFluid: Bool = true
    public var streamingFadeDurationMs: Int = 450
    public var streamingFadeOpacity: Double = 0.20
    public var showMessageJumper: Bool = true
    public var messageJumperOnLeft: Bool = false
    public var codeBlockWordWrap: Bool = true
    public var codeBlockAutoCollapse: Bool = false
    public var newChatHeaderStyle: NewChatHeaderStyle = .bigIcon
    public var newChatContentStyle: NewChatContentStyle = .actions
    public var showNewChatAvatar: Bool = true
    public var enableNotificationOnCompletion: Bool = false
    public var animationSpeedMultiplier: Double = 1.0
    public var enableChatSwitchingAnimation: Bool = true
    public var enableJanitorHub: Bool = true
    public var autoCheckUpdates: Bool = true
    public var janitorPrivacyMode: Bool = false
    public var glassPresetName: String = "custom"
    public var rpPrefillEnabled: Bool = false
    public var rpPrefillText: String = ""
    public var rpContinuePrompt: String = "Continue seamlessly from where the previous message ended."
    public var rpImpersonatePrompt: String = "Write the next reply strictly from {{user}}'s perspective."
    public var rpCustomSymbols: String = ""
    public var rpStyleRules: [RpStyleRule] = []
    public var followedJanitorCreators: [SavedJanitorCreator] = []
    public var blockedJanitorCreators: [SavedJanitorCreator] = []
    public var favoriteModelIds: [UUID] = []
    public var recentModelIds: [UUID] = []

    // TTS Settings
    public var ttsSpeechRate: Double = 0.5
    public var ttsPitch: Double = 1.0
    public var ttsAutoplayMode: TtsAutoplayMode = .off

    // Wallpaper
    public var globalBackgroundPath: String? = nil
    public var globalBackgroundDim: Double = 0.5
    public var globalBackgroundBlur: Double = 0.0
    public var globalBackgroundBlurStyle: BlurStylePreference = .full
    public var globalBackgroundBlurHeightFraction: Double = 0.75

    // Budget
    public var contextBudgetConfig: ContextBudgetConfig = .init()
    public var activeChatPresetId: String? = nil
    public var activePersonaId: String? = nil

    // Storage maintenance preferences
    public var uploadMaxResolution: Int? = nil
    public var autoDeleteChatDays: Int? = nil

    // Memory RAG retrieval defaults
    public var memorySimilarityThreshold: Double = 0.35
    public var memoryRagLimit: Int = 15

    public var resolvedBubbleTier: SurfaceTier {
        linkUiAndBubbleStyle ? uiSurfaceTier : bubbleSurfaceTier
    }

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        themeId = try c.decodeIfPresent(ThemePaletteID.self, forKey: .themeId) ?? .oledLiquidGlass
        colorScheme = try c.decodeIfPresent(ColorSchemePreference.self, forKey: .colorScheme) ?? .dark
        uiSurfaceTier = try c.decodeIfPresent(SurfaceTier.self, forKey: .uiSurfaceTier) ?? .liquidGlass
        bubbleSurfaceTier = try c.decodeIfPresent(SurfaceTier.self, forKey: .bubbleSurfaceTier) ?? .liquidGlass
        linkUiAndBubbleStyle = try c.decodeIfPresent(Bool.self, forKey: .linkUiAndBubbleStyle) ?? false
        glassAlpha = try c.decodeIfPresent(Double.self, forKey: .glassAlpha) ?? 0.30
        glassBlur = try c.decodeIfPresent(Double.self, forKey: .glassBlur) ?? 14.0
        glassBaseLuminance = try c.decodeIfPresent(Double.self, forKey: .glassBaseLuminance) ?? 0.0
        glassTintHex = try c.decodeIfPresent(UInt64.self, forKey: .glassTintHex) ?? 0x7E000000
        glassSpecularIntensity = try c.decodeIfPresent(Double.self, forKey: .glassSpecularIntensity) ?? 1.0
        glassDepthScale = try c.decodeIfPresent(Double.self, forKey: .glassDepthScale) ?? 1.5
        linkChromeToGlass = try c.decodeIfPresent(Bool.self, forKey: .linkChromeToGlass) ?? true
        barGradientDensity = try c.decodeIfPresent(Double.self, forKey: .barGradientDensity) ?? 0.85
        barGradientBlur = try c.decodeIfPresent(Double.self, forKey: .barGradientBlur) ?? 14.0
        glassChromaticDispersion = try c.decodeIfPresent(Bool.self, forKey: .glassChromaticDispersion) ?? false
        chatBubbleAlpha = try c.decodeIfPresent(Double.self, forKey: .chatBubbleAlpha) ?? 0.08
        chatBubbleBlur = try c.decodeIfPresent(Double.self, forKey: .chatBubbleBlur) ?? 12.0
        bubbleSpecularIntensity = try c.decodeIfPresent(Double.self, forKey: .bubbleSpecularIntensity) ?? 1.0
        bubbleDepthScale = try c.decodeIfPresent(Double.self, forKey: .bubbleDepthScale) ?? 1.5
        chatBubbleTintHex = try c.decodeIfPresent(UInt64.self, forKey: .chatBubbleTintHex) ?? 0x32000000
        interactiveGlassPhysics = try c.decodeIfPresent(Bool.self, forKey: .interactiveGlassPhysics) ?? true
        fontSizeRatio = try c.decodeIfPresent(Double.self, forKey: .fontSizeRatio) ?? 1.0
        customFontName = try c.decodeIfPresent(String.self, forKey: .customFontName)
        codeFontName = try c.decodeIfPresent(String.self, forKey: .codeFontName)
        useSystemFont = try c.decodeIfPresent(Bool.self, forKey: .useSystemFont) ?? true
        typographyLineSpacing = try c.decodeIfPresent(Double.self, forKey: .typographyLineSpacing) ?? 1.0
        typographyLetterSpacing = try c.decodeIfPresent(Double.self, forKey: .typographyLetterSpacing) ?? 0.0
        customDialogueColorHex = try c.decodeIfPresent(String.self, forKey: .customDialogueColorHex)
        customActionColorHex = try c.decodeIfPresent(String.self, forKey: .customActionColorHex)
        customUserTextColorHex = try c.decodeIfPresent(String.self, forKey: .customUserTextColorHex)
        chatMessageStyle = try c.decodeIfPresent(ChatMessageStyle.self, forKey: .chatMessageStyle) ?? .bubbles
        chatToolbarAtBottom = try c.decodeIfPresent(Bool.self, forKey: .chatToolbarAtBottom) ?? false
        showModelName = try c.decodeIfPresent(Bool.self, forKey: .showModelName) ?? true
        showUserAvatarInHeader = try c.decodeIfPresent(Bool.self, forKey: .showUserAvatarInHeader) ?? true
        showAssistantBubbles = try c.decodeIfPresent(Bool.self, forKey: .showAssistantBubbles) ?? true
        showTokenUsage = try c.decodeIfPresent(Bool.self, forKey: .showTokenUsage) ?? false
        showContextTokenSummary = try c.decodeIfPresent(Bool.self, forKey: .showContextTokenSummary) ?? true
        showContextStacks = try c.decodeIfPresent(Bool.self, forKey: .showContextStacks) ?? true
        autoCloseThinking = try c.decodeIfPresent(Bool.self, forKey: .autoCloseThinking) ?? true
        reasoningPreviewEnabled = try c.decodeIfPresent(Bool.self, forKey: .reasoningPreviewEnabled) ?? true
        autoGenerateChatTitles = try c.decodeIfPresent(Bool.self, forKey: .autoGenerateChatTitles) ?? true
        showQuickReplySuggestions = try c.decodeIfPresent(Bool.self, forKey: .showQuickReplySuggestions) ?? true
        enableSwipeNavigation = try c.decodeIfPresent(Bool.self, forKey: .enableSwipeNavigation) ?? true
        defaultTruncateWindow = try c.decodeIfPresent(Int.self, forKey: .defaultTruncateWindow) ?? 0
        enableHapticFeedback = try c.decodeIfPresent(Bool.self, forKey: .enableHapticFeedback) ?? true
        enableUIHaptics = try c.decodeIfPresent(Bool.self, forKey: .enableUIHaptics) ?? true
        enableMessageGenerationHapticEffect = try c.decodeIfPresent(Bool.self, forKey: .enableMessageGenerationHapticEffect) ?? false
        enableBlurEffect = try c.decodeIfPresent(Bool.self, forKey: .enableBlurEffect) ?? true
        enableStreamingFadeIn = try c.decodeIfPresent(Bool.self, forKey: .enableStreamingFadeIn) ?? true
        streamingContinuousFluid = try c.decodeIfPresent(Bool.self, forKey: .streamingContinuousFluid) ?? true
        streamingFadeDurationMs = try c.decodeIfPresent(Int.self, forKey: .streamingFadeDurationMs) ?? 450
        streamingFadeOpacity = try c.decodeIfPresent(Double.self, forKey: .streamingFadeOpacity) ?? 0.20
        showMessageJumper = try c.decodeIfPresent(Bool.self, forKey: .showMessageJumper) ?? true
        messageJumperOnLeft = try c.decodeIfPresent(Bool.self, forKey: .messageJumperOnLeft) ?? false
        codeBlockWordWrap = try c.decodeIfPresent(Bool.self, forKey: .codeBlockWordWrap) ?? true
        codeBlockAutoCollapse = try c.decodeIfPresent(Bool.self, forKey: .codeBlockAutoCollapse) ?? false
        newChatHeaderStyle = try c.decodeIfPresent(NewChatHeaderStyle.self, forKey: .newChatHeaderStyle) ?? .bigIcon
        newChatContentStyle = try c.decodeIfPresent(NewChatContentStyle.self, forKey: .newChatContentStyle) ?? .actions
        showNewChatAvatar = try c.decodeIfPresent(Bool.self, forKey: .showNewChatAvatar) ?? true
        enableNotificationOnCompletion = try c.decodeIfPresent(Bool.self, forKey: .enableNotificationOnCompletion) ?? false
        animationSpeedMultiplier = try c.decodeIfPresent(Double.self, forKey: .animationSpeedMultiplier) ?? 1.0
        enableChatSwitchingAnimation = try c.decodeIfPresent(Bool.self, forKey: .enableChatSwitchingAnimation) ?? true
        enableJanitorHub = try c.decodeIfPresent(Bool.self, forKey: .enableJanitorHub) ?? true
        autoCheckUpdates = try c.decodeIfPresent(Bool.self, forKey: .autoCheckUpdates) ?? true
        janitorPrivacyMode = try c.decodeIfPresent(Bool.self, forKey: .janitorPrivacyMode) ?? false
        glassPresetName = try c.decodeIfPresent(String.self, forKey: .glassPresetName) ?? "custom"
        rpPrefillEnabled = try c.decodeIfPresent(Bool.self, forKey: .rpPrefillEnabled) ?? false
        rpPrefillText = try c.decodeIfPresent(String.self, forKey: .rpPrefillText) ?? ""
        rpContinuePrompt = try c.decodeIfPresent(String.self, forKey: .rpContinuePrompt) ?? "Continue seamlessly from where the previous message ended."
        rpImpersonatePrompt = try c.decodeIfPresent(String.self, forKey: .rpImpersonatePrompt) ?? "Write the next reply strictly from {{user}}'s perspective."
        rpCustomSymbols = try c.decodeIfPresent(String.self, forKey: .rpCustomSymbols) ?? ""
        rpStyleRules = try c.decodeIfPresent([RpStyleRule].self, forKey: .rpStyleRules) ?? []
        followedJanitorCreators = try c.decodeIfPresent([SavedJanitorCreator].self, forKey: .followedJanitorCreators) ?? []
        blockedJanitorCreators = try c.decodeIfPresent([SavedJanitorCreator].self, forKey: .blockedJanitorCreators) ?? []
        favoriteModelIds = try c.decodeIfPresent([UUID].self, forKey: .favoriteModelIds) ?? []
        recentModelIds = try c.decodeIfPresent([UUID].self, forKey: .recentModelIds) ?? []
        ttsSpeechRate = try c.decodeIfPresent(Double.self, forKey: .ttsSpeechRate) ?? 0.5
        ttsPitch = try c.decodeIfPresent(Double.self, forKey: .ttsPitch) ?? 1.0
        ttsAutoplayMode = try c.decodeIfPresent(TtsAutoplayMode.self, forKey: .ttsAutoplayMode) ?? .off
        globalBackgroundPath = try c.decodeIfPresent(String.self, forKey: .globalBackgroundPath)
        globalBackgroundDim = try c.decodeIfPresent(Double.self, forKey: .globalBackgroundDim) ?? 0.5
        globalBackgroundBlur = try c.decodeIfPresent(Double.self, forKey: .globalBackgroundBlur) ?? 0.0
        globalBackgroundBlurStyle = try c.decodeIfPresent(BlurStylePreference.self, forKey: .globalBackgroundBlurStyle) ?? .full
        globalBackgroundBlurHeightFraction = try c.decodeIfPresent(Double.self, forKey: .globalBackgroundBlurHeightFraction) ?? 0.75
        contextBudgetConfig = try c.decodeIfPresent(ContextBudgetConfig.self, forKey: .contextBudgetConfig) ?? .init()
        activeChatPresetId = try c.decodeIfPresent(String.self, forKey: .activeChatPresetId)
        activePersonaId = try c.decodeIfPresent(String.self, forKey: .activePersonaId)
        uploadMaxResolution = try c.decodeIfPresent(Int.self, forKey: .uploadMaxResolution)
        autoDeleteChatDays = try c.decodeIfPresent(Int.self, forKey: .autoDeleteChatDays)
        memorySimilarityThreshold = try c.decodeIfPresent(Double.self, forKey: .memorySimilarityThreshold) ?? 0.35
        memoryRagLimit = try c.decodeIfPresent(Int.self, forKey: .memoryRagLimit) ?? 15
    }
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

public enum ModelType: String, Codable, Sendable, CaseIterable, Identifiable {
    case chat = "CHAT"
    case image = "IMAGE"
    case embedding = "EMBEDDING"
    case stt = "STT"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .chat: "Chat"
        case .image: "Image"
        case .embedding: "Embedding"
        case .stt: "STT"
        }
    }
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
    public var inputModalities: [String]
    public var outputModalities: [String]
    public var customHeaders: [String: String]
    public var customBodies: String
    public var reasoningEffort: String?
    public var customIconSlug: String?
    public var isBackendModel: Bool

    public init(
        id: UUID = UUID(),
        modelId: String,
        displayName: String? = nil,
        type: ModelType = .chat,
        contextWindowTokens: Int = 131_072,
        supportsVision: Bool = true,
        supportsTools: Bool = true,
        supportsReasoning: Bool = false,
        inputModalities: [String] = ["TEXT"],
        outputModalities: [String] = ["TEXT"],
        customHeaders: [String: String] = [:],
        customBodies: String = "",
        reasoningEffort: String? = nil,
        customIconSlug: String? = nil,
        isBackendModel: Bool = false
    ) {
        self.id = id
        self.modelId = modelId
        self.displayName = displayName ?? modelId
        self.type = type
        self.contextWindowTokens = contextWindowTokens
        self.supportsVision = supportsVision
        self.supportsTools = supportsTools
        self.supportsReasoning = supportsReasoning
        self.inputModalities = inputModalities
        self.outputModalities = outputModalities
        self.customHeaders = customHeaders
        self.customBodies = customBodies
        self.reasoningEffort = reasoningEffort
        self.customIconSlug = customIconSlug
        self.isBackendModel = isBackendModel
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        modelId = try c.decode(String.self, forKey: .modelId)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? modelId
        type = try c.decodeIfPresent(ModelType.self, forKey: .type) ?? .chat
        contextWindowTokens = try c.decodeIfPresent(Int.self, forKey: .contextWindowTokens) ?? 131_072
        supportsVision = try c.decodeIfPresent(Bool.self, forKey: .supportsVision) ?? true
        supportsTools = try c.decodeIfPresent(Bool.self, forKey: .supportsTools) ?? true
        supportsReasoning = try c.decodeIfPresent(Bool.self, forKey: .supportsReasoning) ?? false
        inputModalities = try c.decodeIfPresent([String].self, forKey: .inputModalities) ?? (supportsVision ? ["TEXT", "IMAGE"] : ["TEXT"])
        outputModalities = try c.decodeIfPresent([String].self, forKey: .outputModalities) ?? ["TEXT"]
        customHeaders = try c.decodeIfPresent([String: String].self, forKey: .customHeaders) ?? [:]
        customBodies = try c.decodeIfPresent(String.self, forKey: .customBodies) ?? ""
        reasoningEffort = try c.decodeIfPresent(String.self, forKey: .reasoningEffort)
        customIconSlug = try c.decodeIfPresent(String.self, forKey: .customIconSlug)
        isBackendModel = try c.decodeIfPresent(Bool.self, forKey: .isBackendModel) ?? false
    }
}

public enum ApiKeyRotationStrategy: String, Codable, Sendable, CaseIterable, Identifiable {
    case sticky = "sticky"
    case priority = "priority"
    case roundRobin = "round_robin"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .sticky: "Sticky until failure"
        case .priority: "Priority failover"
        case .roundRobin: "Round-robin"
        }
    }
}

public struct AIProviderConfig: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var kind: ProviderKind
    public var name: String
    public var enabled: Bool
    public var baseURL: String
    public var chatPath: String
    public var useResponseApi: Bool
    public var models: [AIModel]
    public var selectedModelId: UUID?
    public var keyPool: [String] // Identifiers referencing Keychain entries
    public var disabledKeyIds: Set<String>
    public var keyRotationStrategy: ApiKeyRotationStrategy
    public var customHeaders: [String: String]
    public var iconSlug: String?
    public var customIconPath: String?
    public var tags: [String]
    public var balanceEnabled: Bool
    public var balanceApiPath: String
    public var balanceResultPath: String

    public init(
        id: UUID = UUID(),
        kind: ProviderKind,
        name: String,
        enabled: Bool = true,
        baseURL: String,
        chatPath: String = "/chat/completions",
        useResponseApi: Bool = false,
        models: [AIModel] = [],
        selectedModelId: UUID? = nil,
        keyPool: [String] = [],
        disabledKeyIds: Set<String> = [],
        keyRotationStrategy: ApiKeyRotationStrategy = .sticky,
        customHeaders: [String: String] = [:],
        iconSlug: String? = nil,
        customIconPath: String? = nil,
        tags: [String] = [],
        balanceEnabled: Bool = false,
        balanceApiPath: String = "/credits",
        balanceResultPath: String = "data.total_credits - data.total_usage"
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.enabled = enabled
        self.baseURL = baseURL
        self.chatPath = chatPath
        self.useResponseApi = useResponseApi
        self.models = models
        self.selectedModelId = selectedModelId ?? models.first?.id
        self.keyPool = keyPool
        self.disabledKeyIds = disabledKeyIds
        self.keyRotationStrategy = keyRotationStrategy
        self.customHeaders = customHeaders
        self.iconSlug = iconSlug
        self.customIconPath = customIconPath
        self.tags = tags
        self.balanceEnabled = balanceEnabled
        self.balanceApiPath = balanceApiPath
        self.balanceResultPath = balanceResultPath
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        kind = try c.decodeIfPresent(ProviderKind.self, forKey: .kind) ?? .openai
        name = try c.decode(String.self, forKey: .name)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL) ?? ""
        chatPath = try c.decodeIfPresent(String.self, forKey: .chatPath) ?? "/chat/completions"
        useResponseApi = try c.decodeIfPresent(Bool.self, forKey: .useResponseApi) ?? false
        models = try c.decodeIfPresent([AIModel].self, forKey: .models) ?? []
        selectedModelId = try c.decodeIfPresent(UUID.self, forKey: .selectedModelId) ?? models.first?.id
        keyPool = try c.decodeIfPresent([String].self, forKey: .keyPool) ?? []
        disabledKeyIds = try c.decodeIfPresent(Set<String>.self, forKey: .disabledKeyIds) ?? []
        keyRotationStrategy = try c.decodeIfPresent(ApiKeyRotationStrategy.self, forKey: .keyRotationStrategy) ?? .sticky
        customHeaders = try c.decodeIfPresent([String: String].self, forKey: .customHeaders) ?? [:]
        iconSlug = try c.decodeIfPresent(String.self, forKey: .iconSlug)
        customIconPath = try c.decodeIfPresent(String.self, forKey: .customIconPath)
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        balanceEnabled = try c.decodeIfPresent(Bool.self, forKey: .balanceEnabled) ?? false
        balanceApiPath = try c.decodeIfPresent(String.self, forKey: .balanceApiPath) ?? "/credits"
        balanceResultPath = try c.decodeIfPresent(String.self, forKey: .balanceResultPath) ?? "data.total_credits - data.total_usage"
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
    public var authorNote: String
    public var authorNoteDepth: Int
    public var overrideWallpaperPath: String?
    public var overrideWallpaperDim: Double?
    public var overrideWallpaperBlur: Double?
    public var overrideWallpaperBlurStyle: BlurStylePreference?
    public var overrideWallpaperBlurHeightFraction: Double?
    public var overrideTemperature: Double?
    public var overrideTopP: Double?
    public var overrideTopK: Int?
    public var overrideMinP: Double?
    public var overrideFrequencyPenalty: Double?
    public var overridePresencePenalty: Double?
    public var overrideRepetitionPenalty: Double?
    public var compactedSummary: String?
    public var compactedUpToIndex: Int
    public var isCompacting: Bool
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
        authorNote: String = "",
        authorNoteDepth: Int = 2,
        overrideWallpaperPath: String? = nil,
        overrideWallpaperDim: Double? = nil,
        overrideWallpaperBlur: Double? = nil,
        overrideWallpaperBlurStyle: BlurStylePreference? = nil,
        overrideWallpaperBlurHeightFraction: Double? = nil,
        overrideTemperature: Double? = nil,
        overrideTopP: Double? = nil,
        overrideTopK: Int? = nil,
        overrideMinP: Double? = nil,
        overrideFrequencyPenalty: Double? = nil,
        overridePresencePenalty: Double? = nil,
        overrideRepetitionPenalty: Double? = nil,
        compactedSummary: String? = nil,
        compactedUpToIndex: Int = 0,
        isCompacting: Bool = false,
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
        self.authorNote = authorNote
        self.authorNoteDepth = authorNoteDepth
        self.overrideWallpaperPath = overrideWallpaperPath
        self.overrideWallpaperDim = overrideWallpaperDim
        self.overrideWallpaperBlur = overrideWallpaperBlur
        self.overrideWallpaperBlurStyle = overrideWallpaperBlurStyle
        self.overrideWallpaperBlurHeightFraction = overrideWallpaperBlurHeightFraction
        self.overrideTemperature = overrideTemperature
        self.overrideTopP = overrideTopP
        self.overrideTopK = overrideTopK
        self.overrideMinP = overrideMinP
        self.overrideFrequencyPenalty = overrideFrequencyPenalty
        self.overridePresencePenalty = overridePresencePenalty
        self.overrideRepetitionPenalty = overrideRepetitionPenalty
        self.compactedSummary = compactedSummary
        self.compactedUpToIndex = compactedUpToIndex
        self.isCompacting = isCompacting
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isFork = isFork
        self.quickSuggestions = quickSuggestions
        self.lastSpontaneousAt = lastSpontaneousAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        assistantId = try c.decodeIfPresent(UUID.self, forKey: .assistantId) ?? DomChatDefaults.defaultAssistantID
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        messageNodes = try c.decodeIfPresent([MessageNode].self, forKey: .messageNodes) ?? []
        truncateIndex = try c.decodeIfPresent(Int.self, forKey: .truncateIndex) ?? -1
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        enabledLorebookIds = try c.decodeIfPresent(Set<UUID>.self, forKey: .enabledLorebookIds)
        activeChatPresetId = try c.decodeIfPresent(String.self, forKey: .activeChatPresetId)
        perChatContextBudget = try c.decodeIfPresent(ContextBudgetConfig.self, forKey: .perChatContextBudget)
        authorNote = try c.decodeIfPresent(String.self, forKey: .authorNote) ?? ""
        authorNoteDepth = try c.decodeIfPresent(Int.self, forKey: .authorNoteDepth) ?? 2
        overrideWallpaperPath = try c.decodeIfPresent(String.self, forKey: .overrideWallpaperPath)
        overrideWallpaperDim = try c.decodeIfPresent(Double.self, forKey: .overrideWallpaperDim)
        overrideWallpaperBlur = try c.decodeIfPresent(Double.self, forKey: .overrideWallpaperBlur)
        overrideWallpaperBlurStyle = try c.decodeIfPresent(BlurStylePreference.self, forKey: .overrideWallpaperBlurStyle)
        overrideWallpaperBlurHeightFraction = try c.decodeIfPresent(Double.self, forKey: .overrideWallpaperBlurHeightFraction)
        overrideTemperature = try c.decodeIfPresent(Double.self, forKey: .overrideTemperature)
        overrideTopP = try c.decodeIfPresent(Double.self, forKey: .overrideTopP)
        overrideTopK = try c.decodeIfPresent(Int.self, forKey: .overrideTopK)
        overrideMinP = try c.decodeIfPresent(Double.self, forKey: .overrideMinP)
        overrideFrequencyPenalty = try c.decodeIfPresent(Double.self, forKey: .overrideFrequencyPenalty)
        overridePresencePenalty = try c.decodeIfPresent(Double.self, forKey: .overridePresencePenalty)
        overrideRepetitionPenalty = try c.decodeIfPresent(Double.self, forKey: .overrideRepetitionPenalty)
        compactedSummary = try c.decodeIfPresent(String.self, forKey: .compactedSummary)
        compactedUpToIndex = try c.decodeIfPresent(Int.self, forKey: .compactedUpToIndex) ?? 0
        isCompacting = try c.decodeIfPresent(Bool.self, forKey: .isCompacting) ?? false
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        isFork = try c.decodeIfPresent(Bool.self, forKey: .isFork) ?? false
        quickSuggestions = try c.decodeIfPresent([String].self, forKey: .quickSuggestions) ?? []
        lastSpontaneousAt = try c.decodeIfPresent(Date.self, forKey: .lastSpontaneousAt)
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
    public var cycleGreetingsOnNewChat: Bool
    public var scenario: String?
    public var personality: String?
    public var exampleDialogue: String?
    public var creatorNotes: String?
    public var creator: String?
    public var characterVersion: String?
    public var tags: [String]
    public var groupName: String?
    public var temperature: Double?
    public var topP: Double?
    public var topK: Int?
    public var minP: Double?
    public var repetitionPenalty: Double?
    public var frequencyPenalty: Double?
    public var presencePenalty: Double?
    public var maxTokens: Int?
    public var streamOutput: Bool
    public var thinkingBudgetTokens: Int?
    public var backgroundModelId: UUID?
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
    public var ttsAutoplayMode: TtsAutoplayMode?
    public var enableSpontaneousMessages: Bool
    public var spontaneousIntervalMinutes: Int
    public var spontaneousStartMinute: Int
    public var spontaneousEndMinute: Int
    public var spontaneousMessageType: String
    public var messageTemplate: String
    public var messageRegexes: [PresetRegexRule]
    public var customHeaders: [String: String]
    public var customBodies: String
    public var smartContextManagement: Bool
    public var autoSummarizeHistoryLimit: Int
    public var imageContextLimit: Int
    public var uiNewChatHeader: NewChatHeaderStyle?
    public var uiShowNewChatAvatar: Bool?
    public var uiNewChatContent: NewChatContentStyle?
    public var uiShowAvatar: Bool?
    public var uiShowBubbles: Bool?
    public var uiShowTokenStats: Bool?
    public var uiAutoCollapseThinking: Bool?
    public var uiShowJumper: Bool?
    public var uiJumperLeft: Bool?
    public var uiWordWrap: Bool?
    public var uiAutoCollapseCode: Bool?
    public var uiShowContextStacks: Bool?
    public var uiFontScale: Double?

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
        cycleGreetingsOnNewChat: Bool = false,
        scenario: String? = nil,
        personality: String? = nil,
        exampleDialogue: String? = nil,
        creatorNotes: String? = nil,
        creator: String? = nil,
        characterVersion: String? = nil,
        tags: [String] = [],
        groupName: String? = nil,
        temperature: Double? = nil,
        topP: Double? = nil,
        topK: Int? = nil,
        minP: Double? = nil,
        repetitionPenalty: Double? = nil,
        frequencyPenalty: Double? = nil,
        presencePenalty: Double? = nil,
        maxTokens: Int? = nil,
        streamOutput: Bool = true,
        thinkingBudgetTokens: Int? = nil,
        backgroundModelId: UUID? = nil,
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
        ttsAutoplayMode: TtsAutoplayMode? = nil,
        enableSpontaneousMessages: Bool = false,
        spontaneousIntervalMinutes: Int = 60,
        spontaneousStartMinute: Int = 540,
        spontaneousEndMinute: Int = 1320,
        spontaneousMessageType: String = "both",
        messageTemplate: String = "",
        messageRegexes: [PresetRegexRule] = [],
        customHeaders: [String: String] = [:],
        customBodies: String = "",
        smartContextManagement: Bool = false,
        autoSummarizeHistoryLimit: Int = 20,
        imageContextLimit: Int = 0,
        uiNewChatHeader: NewChatHeaderStyle? = nil,
        uiShowNewChatAvatar: Bool? = nil,
        uiNewChatContent: NewChatContentStyle? = nil,
        uiShowAvatar: Bool? = nil,
        uiShowBubbles: Bool? = nil,
        uiShowTokenStats: Bool? = nil,
        uiAutoCollapseThinking: Bool? = nil,
        uiShowJumper: Bool? = nil,
        uiJumperLeft: Bool? = nil,
        uiWordWrap: Bool? = nil,
        uiAutoCollapseCode: Bool? = nil,
        uiShowContextStacks: Bool? = nil,
        uiFontScale: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.displayName = displayName
        self.chatName = chatName
        self.avatar = avatar
        self.systemPrompt = systemPrompt
        self.firstMessage = firstMessage
        self.alternateGreetings = alternateGreetings
        self.cycleGreetingsOnNewChat = cycleGreetingsOnNewChat
        self.scenario = scenario
        self.personality = personality
        self.exampleDialogue = exampleDialogue
        self.creatorNotes = creatorNotes
        self.creator = creator
        self.characterVersion = characterVersion
        self.tags = tags
        self.groupName = groupName
        self.temperature = temperature
        self.topP = topP
        self.topK = topK
        self.minP = minP
        self.repetitionPenalty = repetitionPenalty
        self.frequencyPenalty = frequencyPenalty
        self.presencePenalty = presencePenalty
        self.maxTokens = maxTokens
        self.streamOutput = streamOutput
        self.thinkingBudgetTokens = thinkingBudgetTokens
        self.backgroundModelId = backgroundModelId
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
        self.ttsAutoplayMode = ttsAutoplayMode
        self.enableSpontaneousMessages = enableSpontaneousMessages
        self.spontaneousIntervalMinutes = spontaneousIntervalMinutes
        self.spontaneousStartMinute = spontaneousStartMinute
        self.spontaneousEndMinute = spontaneousEndMinute
        self.spontaneousMessageType = spontaneousMessageType
        self.messageTemplate = messageTemplate
        self.messageRegexes = messageRegexes
        self.customHeaders = customHeaders
        self.customBodies = customBodies
        self.smartContextManagement = smartContextManagement
        self.autoSummarizeHistoryLimit = autoSummarizeHistoryLimit
        self.imageContextLimit = imageContextLimit
        self.uiNewChatHeader = uiNewChatHeader
        self.uiShowNewChatAvatar = uiShowNewChatAvatar
        self.uiNewChatContent = uiNewChatContent
        self.uiShowAvatar = uiShowAvatar
        self.uiShowBubbles = uiShowBubbles
        self.uiShowTokenStats = uiShowTokenStats
        self.uiAutoCollapseThinking = uiAutoCollapseThinking
        self.uiShowJumper = uiShowJumper
        self.uiJumperLeft = uiJumperLeft
        self.uiWordWrap = uiWordWrap
        self.uiAutoCollapseCode = uiAutoCollapseCode
        self.uiShowContextStacks = uiShowContextStacks
        self.uiFontScale = uiFontScale
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        chatName = try c.decodeIfPresent(String.self, forKey: .chatName)
        avatar = try c.decodeIfPresent(AvatarSource.self, forKey: .avatar) ?? .dummy
        systemPrompt = try c.decodeIfPresent(String.self, forKey: .systemPrompt) ?? ""
        firstMessage = try c.decodeIfPresent(String.self, forKey: .firstMessage) ?? ""
        alternateGreetings = try c.decodeIfPresent([String].self, forKey: .alternateGreetings) ?? []
        cycleGreetingsOnNewChat = try c.decodeIfPresent(Bool.self, forKey: .cycleGreetingsOnNewChat) ?? false
        scenario = try c.decodeIfPresent(String.self, forKey: .scenario)
        personality = try c.decodeIfPresent(String.self, forKey: .personality)
        exampleDialogue = try c.decodeIfPresent(String.self, forKey: .exampleDialogue)
        creatorNotes = try c.decodeIfPresent(String.self, forKey: .creatorNotes)
        creator = try c.decodeIfPresent(String.self, forKey: .creator)
        characterVersion = try c.decodeIfPresent(String.self, forKey: .characterVersion)
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        groupName = try c.decodeIfPresent(String.self, forKey: .groupName)
        temperature = try c.decodeIfPresent(Double.self, forKey: .temperature)
        topP = try c.decodeIfPresent(Double.self, forKey: .topP)
        topK = try c.decodeIfPresent(Int.self, forKey: .topK)
        minP = try c.decodeIfPresent(Double.self, forKey: .minP)
        repetitionPenalty = try c.decodeIfPresent(Double.self, forKey: .repetitionPenalty)
        frequencyPenalty = try c.decodeIfPresent(Double.self, forKey: .frequencyPenalty)
        presencePenalty = try c.decodeIfPresent(Double.self, forKey: .presencePenalty)
        maxTokens = try c.decodeIfPresent(Int.self, forKey: .maxTokens)
        streamOutput = try c.decodeIfPresent(Bool.self, forKey: .streamOutput) ?? true
        thinkingBudgetTokens = try c.decodeIfPresent(Int.self, forKey: .thinkingBudgetTokens)
        backgroundModelId = try c.decodeIfPresent(UUID.self, forKey: .backgroundModelId)
        maxTokenUsage = try c.decodeIfPresent(Int.self, forKey: .maxTokenUsage) ?? 81_920
        enabledLorebookIds = try c.decodeIfPresent(Set<UUID>.self, forKey: .enabledLorebookIds) ?? []
        enableMemory = try c.decodeIfPresent(Bool.self, forKey: .enableMemory) ?? false
        enableWebSearch = try c.decodeIfPresent(Bool.self, forKey: .enableWebSearch) ?? false
        enableTimeAwareness = try c.decodeIfPresent(Bool.self, forKey: .enableTimeAwareness) ?? false
        isDefault = try c.decodeIfPresent(Bool.self, forKey: .isDefault) ?? false
        isDeleted = try c.decodeIfPresent(Bool.self, forKey: .isDeleted) ?? false
        memoryMode = try c.decodeIfPresent(MemoryMode.self, forKey: .memoryMode) ?? .searchable
        promptInjections = try c.decodeIfPresent([PromptInjection].self, forKey: .promptInjections) ?? []
        overrideThemeId = try c.decodeIfPresent(ThemePaletteID.self, forKey: .overrideThemeId)
        overrideWallpaperPath = try c.decodeIfPresent(String.self, forKey: .overrideWallpaperPath)
        ttsVoiceId = try c.decodeIfPresent(String.self, forKey: .ttsVoiceId)
        ttsAutoplayMode = try c.decodeIfPresent(TtsAutoplayMode.self, forKey: .ttsAutoplayMode)
        enableSpontaneousMessages = try c.decodeIfPresent(Bool.self, forKey: .enableSpontaneousMessages) ?? false
        spontaneousIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .spontaneousIntervalMinutes) ?? 60
        spontaneousStartMinute = try c.decodeIfPresent(Int.self, forKey: .spontaneousStartMinute) ?? 540
        spontaneousEndMinute = try c.decodeIfPresent(Int.self, forKey: .spontaneousEndMinute) ?? 1320
        spontaneousMessageType = try c.decodeIfPresent(String.self, forKey: .spontaneousMessageType) ?? "both"
        messageTemplate = try c.decodeIfPresent(String.self, forKey: .messageTemplate) ?? ""
        messageRegexes = try c.decodeIfPresent([PresetRegexRule].self, forKey: .messageRegexes) ?? []
        customHeaders = try c.decodeIfPresent([String: String].self, forKey: .customHeaders) ?? [:]
        customBodies = try c.decodeIfPresent(String.self, forKey: .customBodies) ?? ""
        smartContextManagement = try c.decodeIfPresent(Bool.self, forKey: .smartContextManagement) ?? false
        autoSummarizeHistoryLimit = try c.decodeIfPresent(Int.self, forKey: .autoSummarizeHistoryLimit) ?? 20
        imageContextLimit = try c.decodeIfPresent(Int.self, forKey: .imageContextLimit) ?? 0
        uiNewChatHeader = try c.decodeIfPresent(NewChatHeaderStyle.self, forKey: .uiNewChatHeader)
        uiShowNewChatAvatar = try c.decodeIfPresent(Bool.self, forKey: .uiShowNewChatAvatar)
        uiNewChatContent = try c.decodeIfPresent(NewChatContentStyle.self, forKey: .uiNewChatContent)
        uiShowAvatar = try c.decodeIfPresent(Bool.self, forKey: .uiShowAvatar)
        uiShowBubbles = try c.decodeIfPresent(Bool.self, forKey: .uiShowBubbles)
        uiShowTokenStats = try c.decodeIfPresent(Bool.self, forKey: .uiShowTokenStats)
        uiAutoCollapseThinking = try c.decodeIfPresent(Bool.self, forKey: .uiAutoCollapseThinking)
        uiShowJumper = try c.decodeIfPresent(Bool.self, forKey: .uiShowJumper)
        uiJumperLeft = try c.decodeIfPresent(Bool.self, forKey: .uiJumperLeft)
        uiWordWrap = try c.decodeIfPresent(Bool.self, forKey: .uiWordWrap)
        uiAutoCollapseCode = try c.decodeIfPresent(Bool.self, forKey: .uiAutoCollapseCode)
        uiShowContextStacks = try c.decodeIfPresent(Bool.self, forKey: .uiShowContextStacks)
        uiFontScale = try c.decodeIfPresent(Double.self, forKey: .uiFontScale)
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

public enum PresetBlockRole: String, Codable, Sendable, Identifiable {
    case system
    case user
    case assistant

    public var id: String { rawValue }
}

public enum PresetBlockPosition: String, Codable, Sendable, Identifiable {
    case relative
    case depth

    public var id: String { rawValue }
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
    public var topA: Double? = nil
    public var frequencyPenalty: Double? = nil
    public var presencePenalty: Double? = nil
    public var repetitionPenalty: Double? = nil
    public var maxResponseTokens: Int? = nil
    public var maxContextTokens: Int? = nil
    public var stopSequences: [String] = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        temperature = try c.decodeIfPresent(Double.self, forKey: .temperature)
        topP = try c.decodeIfPresent(Double.self, forKey: .topP)
        topK = try c.decodeIfPresent(Int.self, forKey: .topK)
        minP = try c.decodeIfPresent(Double.self, forKey: .minP)
        topA = try c.decodeIfPresent(Double.self, forKey: .topA)
        frequencyPenalty = try c.decodeIfPresent(Double.self, forKey: .frequencyPenalty)
        presencePenalty = try c.decodeIfPresent(Double.self, forKey: .presencePenalty)
        repetitionPenalty = try c.decodeIfPresent(Double.self, forKey: .repetitionPenalty)
        maxResponseTokens = try c.decodeIfPresent(Int.self, forKey: .maxResponseTokens)
        maxContextTokens = try c.decodeIfPresent(Int.self, forKey: .maxContextTokens)
        stopSequences = try c.decodeIfPresent([String].self, forKey: .stopSequences) ?? []
    }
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
    public var preservedExtraJson: [String: String]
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
        preservedExtraJson: [String: String] = [:],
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
        self.preservedExtraJson = preservedExtraJson
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decode(String.self, forKey: .name)
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        isImportedFromST = try c.decodeIfPresent(Bool.self, forKey: .isImportedFromST) ?? false
        prompts = try c.decodeIfPresent([PresetPromptBlock].self, forKey: .prompts) ?? []
        samplers = try c.decodeIfPresent(PresetSamplers.self, forKey: .samplers) ?? .init()
        formatting = try c.decodeIfPresent(PresetFormattingConfig.self, forKey: .formatting) ?? .init()
        regexes = try c.decodeIfPresent([PresetRegexRule].self, forKey: .regexes) ?? []
        preservedExtraJson = try c.decodeIfPresent([String: String].self, forKey: .preservedExtraJson) ?? [:]
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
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
