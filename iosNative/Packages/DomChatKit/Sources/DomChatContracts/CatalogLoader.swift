import Foundation

// MARK: - Bundled Android Catalog (`catalog/domchat_catalog.json` + Pinned Presets)

public struct CatalogBalanceOption: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var apiPath: String
    public var resultPath: String

    enum CodingKeys: String, CodingKey {
        case enabled
        case apiPath
        case resultPath
    }

    public init(enabled: Bool = false, apiPath: String = "/credits", resultPath: String = "data.total_credits - data.total_usage") {
        self.enabled = enabled
        self.apiPath = apiPath
        self.resultPath = resultPath
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        apiPath = try c.decodeIfPresent(String.self, forKey: .apiPath) ?? "/credits"
        resultPath = try c.decodeIfPresent(String.self, forKey: .resultPath) ?? "data.total_credits - data.total_usage"
    }
}

public struct CatalogProviderPreset: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let description: String
    public let type: String
    public let baseURL: String
    public let chatCompletionsPath: String
    public let useResponseApi: Bool
    public let balanceOption: CatalogBalanceOption?
    public let icon: String?
    public let preset: Bool
    public let signupURL: String?
    public let apiKeyURL: String?
    public let setupRecommended: Bool
    public let setupOrder: Int?
    public let setupDescription: String?
    public let setupModels: [String]
    public let isPinnedNanoGPT: Bool
    public let isComfyUI: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, description, type, icon, preset
        case baseURL = "base_url"
        case chatCompletionsPath = "chat_completions_path"
        case useResponseApi = "use_response_api"
        case balanceOption = "balance_option"
        case signupURL = "signup_url"
        case apiKeyURL = "api_key_url"
        case setupRecommended = "setup_recommended"
        case setupOrder = "setup_order"
        case setupDescription = "setup_description"
        case setupModels = "setup_models"
    }

    public init(
        id: String,
        name: String,
        description: String,
        type: String,
        baseURL: String,
        chatCompletionsPath: String = "/chat/completions",
        useResponseApi: Bool = false,
        balanceOption: CatalogBalanceOption? = nil,
        icon: String? = nil,
        preset: Bool = true,
        signupURL: String? = nil,
        apiKeyURL: String? = nil,
        setupRecommended: Bool = false,
        setupOrder: Int? = nil,
        setupDescription: String? = nil,
        setupModels: [String] = [],
        isPinnedNanoGPT: Bool = false,
        isComfyUI: Bool = false
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.type = type
        self.baseURL = baseURL
        self.chatCompletionsPath = chatCompletionsPath
        self.useResponseApi = useResponseApi
        self.balanceOption = balanceOption
        self.icon = icon
        self.preset = preset
        self.signupURL = signupURL
        self.apiKeyURL = apiKeyURL
        self.setupRecommended = setupRecommended
        self.setupOrder = setupOrder
        self.setupDescription = setupDescription
        self.setupModels = setupModels
        self.isPinnedNanoGPT = isPinnedNanoGPT
        self.isComfyUI = isComfyUI
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        type = try c.decodeIfPresent(String.self, forKey: .type) ?? "openai"
        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL) ?? ""
        chatCompletionsPath = try c.decodeIfPresent(String.self, forKey: .chatCompletionsPath) ?? "/chat/completions"
        useResponseApi = try c.decodeIfPresent(Bool.self, forKey: .useResponseApi) ?? false
        balanceOption = try c.decodeIfPresent(CatalogBalanceOption.self, forKey: .balanceOption)
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
        preset = try c.decodeIfPresent(Bool.self, forKey: .preset) ?? true
        signupURL = try c.decodeIfPresent(String.self, forKey: .signupURL)
        apiKeyURL = try c.decodeIfPresent(String.self, forKey: .apiKeyURL)
        setupRecommended = try c.decodeIfPresent(Bool.self, forKey: .setupRecommended) ?? false
        setupOrder = try c.decodeIfPresent(Int.self, forKey: .setupOrder)
        setupDescription = try c.decodeIfPresent(String.self, forKey: .setupDescription)
        setupModels = try c.decodeIfPresent([String].self, forKey: .setupModels) ?? []
        isPinnedNanoGPT = id == "nanogpt"
        isComfyUI = id == "comfyui"
    }

    public var providerKind: ProviderKind {
        switch type.lowercased() {
        case "claude", "anthropic": return .claude
        case "google", "gemini": return .google
        default: return .openai
        }
    }

    public var iconSlug: String? {
        guard let icon else { return nil }
        return URL(fileURLWithPath: icon).deletingPathExtension().lastPathComponent
    }

    public func toProviderConfig(existingIds: Set<UUID> = []) -> AIProviderConfig {
        var resolvedUUID = UUID(uuidString: id) ?? UUID()
        if existingIds.contains(resolvedUUID) {
            resolvedUUID = UUID()
        }
        let starterModels = setupModels.map { mid in
            DomChatCatalog.shared.resolveModelMetadata(modelId: mid)
        }
        return AIProviderConfig(
            id: resolvedUUID,
            kind: providerKind,
            name: name,
            enabled: true,
            baseURL: baseURL,
            chatPath: chatCompletionsPath.isEmpty ? "/chat/completions" : chatCompletionsPath,
            useResponseApi: useResponseApi,
            models: starterModels,
            selectedModelId: starterModels.first?.id,
            keyPool: [],
            customHeaders: [:],
            iconSlug: isPinnedNanoGPT ? "nanogpt" : iconSlug,
            balanceEnabled: balanceOption?.enabled ?? false,
            balanceApiPath: balanceOption?.apiPath ?? "/credits",
            balanceResultPath: balanceOption?.resultPath ?? "data.total_credits - data.total_usage"
        )
    }
}

public struct CatalogModelVersion: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let aliases: [String]
    public let matchPatterns: [String]
    public let type: String?
    public let inputModalities: [String]?
    public let outputModalities: [String]?
    public let abilities: [String]?
    public let contextWindow: Int?

    enum CodingKeys: String, CodingKey {
        case id, aliases, type, abilities
        case matchPatterns = "match_patterns"
        case inputModalities = "input_modalities"
        case outputModalities = "output_modalities"
        case contextWindow = "context_window"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        aliases = try c.decodeIfPresent([String].self, forKey: .aliases) ?? []
        matchPatterns = try c.decodeIfPresent([String].self, forKey: .matchPatterns) ?? []
        type = try c.decodeIfPresent(String.self, forKey: .type)
        inputModalities = try c.decodeIfPresent([String].self, forKey: .inputModalities)
        outputModalities = try c.decodeIfPresent([String].self, forKey: .outputModalities)
        abilities = try c.decodeIfPresent([String].self, forKey: .abilities)
        contextWindow = try c.decodeIfPresent(Int.self, forKey: .contextWindow)
    }
}

public struct CatalogModelFamily: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let aliases: [String]
    public let matchPatterns: [String]
    public let icon: String?
    public let type: String
    public let inputModalities: [String]
    public let outputModalities: [String]
    public let abilities: [String]
    public let providerSlug: String?
    public let contextWindow: Int?
    public let versions: [CatalogModelVersion]

    enum CodingKeys: String, CodingKey {
        case id, aliases, icon, type, abilities, versions
        case matchPatterns = "match_patterns"
        case inputModalities = "input_modalities"
        case outputModalities = "output_modalities"
        case providerSlug = "provider_slug"
        case contextWindow = "context_window"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        aliases = try c.decodeIfPresent([String].self, forKey: .aliases) ?? []
        matchPatterns = try c.decodeIfPresent([String].self, forKey: .matchPatterns) ?? []
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
        type = try c.decodeIfPresent(String.self, forKey: .type) ?? "CHAT"
        inputModalities = try c.decodeIfPresent([String].self, forKey: .inputModalities) ?? ["TEXT"]
        outputModalities = try c.decodeIfPresent([String].self, forKey: .outputModalities) ?? ["TEXT"]
        abilities = try c.decodeIfPresent([String].self, forKey: .abilities) ?? []
        providerSlug = try c.decodeIfPresent(String.self, forKey: .providerSlug)
        contextWindow = try c.decodeIfPresent(Int.self, forKey: .contextWindow)
        versions = try c.decodeIfPresent([CatalogModelVersion].self, forKey: .versions) ?? []
    }
}

public struct TTSProviderPreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let kind: TTSProviderKind
    public let name: String
    public let description: String
    public let baseURL: String
    public let defaultModel: String
    public let defaultVoice: String
    public let isBuiltInSystem: Bool

    public init(
        id: String,
        kind: TTSProviderKind,
        name: String,
        description: String,
        baseURL: String,
        defaultModel: String,
        defaultVoice: String,
        isBuiltInSystem: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.description = description
        self.baseURL = baseURL
        self.defaultModel = defaultModel
        self.defaultVoice = defaultVoice
        self.isBuiltInSystem = isBuiltInSystem
    }

    public func toConfig() -> TTSProviderConfig {
        TTSProviderConfig(
            kind: kind,
            name: name,
            baseURL: baseURL,
            modelId: defaultModel,
            voiceId: defaultVoice,
            enabled: true
        )
    }
}

private struct RawCatalogRoot: Codable {
    let providers: [CatalogProviderPreset]?
    let modelFamilies: [CatalogModelFamily]?

    enum CodingKeys: String, CodingKey {
        case providers
        case modelFamilies = "model_families"
    }
}

public final class DomChatCatalog: Sendable {
    public static let shared = DomChatCatalog()

    public let catalogProviders: [CatalogProviderPreset]
    public let modelFamilies: [CatalogModelFamily]
    public let availableIconSlugs: [String]

    public static let nanoGPTPreset = CatalogProviderPreset(
        id: "nanogpt",
        name: "NanoGPT",
        description: "Pay-per-prompt & subscription gateway for flagship RP, uncensored & open weights models.",
        type: "openai",
        baseURL: "https://nano-gpt.com/api/v1",
        chatCompletionsPath: "/chat/completions",
        balanceOption: CatalogBalanceOption(enabled: true, apiPath: "/check-balance", resultPath: "usd_balance"),
        icon: "icons/nanogpt.svg",
        preset: true,
        signupURL: "https://nano-gpt.com/invite",
        apiKeyURL: "https://nano-gpt.com/api",
        setupRecommended: true,
        setupOrder: 1,
        setupDescription: "Pay-per-prompt access to top RP & frontier models",
        setupModels: ["deepseek/deepseek-v3.2", "chatgpt-4o-latest", "claude-sonnet-4-5"],
        isPinnedNanoGPT: true
    )

    public static let comfyUIPreset = CatalogProviderPreset(
        id: "comfyui",
        name: "ComfyUI",
        description: "Local or LAN ComfyUI image generation workflow server.",
        type: "openai",
        baseURL: "http://127.0.0.1:8188",
        chatCompletionsPath: "/prompt",
        icon: "icons/comfyui.svg",
        preset: true,
        setupRecommended: false,
        isComfyUI: true
    )

    public static let fallbackTTSPresets: [TTSProviderPreset] = [
        TTSProviderPreset(id: "system", kind: .system, name: "System TTS", description: "Native iOS AVSpeechSynthesizer offline engine.", baseURL: "", defaultModel: "system", defaultVoice: "com.apple.voice.compact.en-US.Samantha", isBuiltInSystem: true),
        TTSProviderPreset(id: "openai", kind: .openai, name: "OpenAI", description: "OpenAI gpt-4o-mini-tts / tts-1.", baseURL: "https://api.openai.com/v1", defaultModel: "gpt-4o-mini-tts", defaultVoice: "alloy"),
        TTSProviderPreset(id: "gemini", kind: .gemini, name: "Gemini", description: "Google Gemini 2.5 native audio TTS.", baseURL: "https://generativelanguage.googleapis.com/v1beta", defaultModel: "gemini-2.5-flash-preview-tts", defaultVoice: "Kore"),
        TTSProviderPreset(id: "elevenlabs", kind: .elevenlabs, name: "ElevenLabs", description: "Ultra-expressive ElevenLabs character voices.", baseURL: "https://api.elevenlabs.io/v1", defaultModel: "eleven_multilingual_v2", defaultVoice: "21m00Tcm4TlvDq8ikWAM"),
        TTSProviderPreset(id: "minimax", kind: .minimax, name: "MiniMax", description: "MiniMax speech-02 with emotion control.", baseURL: "https://api.minimaxi.chat", defaultModel: "speech-02-hd", defaultVoice: "male-qn-qingse"),
        TTSProviderPreset(id: "qwen", kind: .qwen, name: "Qwen", description: "Alibaba DashScope Qwen TTS with language control.", baseURL: "https://dashscope.aliyuncs.com/api/v1", defaultModel: "qwen-tts", defaultVoice: "Cherry"),
        TTSProviderPreset(id: "fish_audio", kind: .fishAudio, name: "Fish Audio", description: "Fish Audio neural voice cloning & TTS.", baseURL: "https://api.fish.audio", defaultModel: "s1", defaultVoice: ""),
        TTSProviderPreset(id: "cartesia", kind: .cartesia, name: "Cartesia", description: "Low-latency Cartesia Sonic 2 streaming voices.", baseURL: "https://api.cartesia.ai", defaultModel: "sonic-2", defaultVoice: ""),
        TTSProviderPreset(id: "playht", kind: .playht, name: "PlayHT", description: "PlayHT v2 / PlayDialog natural voices.", baseURL: "https://api.play.ht/api/v2", defaultModel: "PlayDialog", defaultVoice: ""),
        TTSProviderPreset(id: "groq", kind: .groq, name: "Groq", description: "Fast PlayAI / Orpheus TTS via Groq.", baseURL: "https://api.groq.com/openai/v1", defaultModel: "playai-tts", defaultVoice: "Arista-PlayAI"),
        TTSProviderPreset(id: "openrouter", kind: .openrouter, name: "OpenRouter", description: "Audio-capable endpoints routed through OpenRouter.", baseURL: "https://openrouter.ai/api/v1", defaultModel: "openai/gpt-4o-audio-preview", defaultVoice: "alloy"),
    ]

    private init() {
        var loadedProviders: [CatalogProviderPreset] = []
        var loadedFamilies: [CatalogModelFamily] = []
        if let url = Bundle.module.url(forResource: "domchat_catalog", withExtension: "json", subdirectory: "Resources")
            ?? Bundle.module.url(forResource: "domchat_catalog", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let root = try? JSONDecoder().decode(RawCatalogRoot.self, from: data) {
            loadedProviders = (root.providers ?? []).filter(\.preset)
            loadedFamilies = root.modelFamilies ?? []
        }
        self.catalogProviders = loadedProviders
        self.modelFamilies = loadedFamilies

        var slugs: [String] = []
        if let resURL = Bundle.module.resourceURL?.appendingPathComponent("Resources/icons", isDirectory: true),
           let files = try? FileManager.default.contentsOfDirectory(at: resURL, includingPropertiesForKeys: nil) {
            slugs = files
                .filter { $0.pathExtension.lowercased() == "svg" }
                .map { $0.deletingPathExtension().lastPathComponent }
                .sorted()
        }
        self.availableIconSlugs = slugs
    }

    /// All Android provider presets in ChooseProviderSheet order: Pinned NanoGPT + 62 catalog presets + ComfyUI.
    public var allSelectableProviderPresets: [CatalogProviderPreset] {
        var out: [CatalogProviderPreset] = [Self.nanoGPTPreset]
        let existingIds = Set(catalogProviders.map { $0.id.lowercased() })
        out.append(contentsOf: catalogProviders)
        if !existingIds.contains("comfyui") {
            out.append(Self.comfyUIPreset)
        }
        return out
    }

    public func loadIconSVG(slug: String) -> String? {
        let cleanSlug = slug
            .replacingOccurrences(of: "icons/", with: "")
            .replacingOccurrences(of: ".svg", with: "")
        guard !cleanSlug.isEmpty else { return nil }
        if let url = Bundle.module.url(forResource: cleanSlug, withExtension: "svg", subdirectory: "Resources/icons")
            ?? Bundle.module.url(forResource: cleanSlug, withExtension: "svg", subdirectory: "icons") {
            return try? String(contentsOf: url, encoding: .utf8)
        }
        return nil
    }

    public func resolveModelMetadata(modelId: String, displayName: String? = nil) -> AIModel {
        let lower = modelId.lowercased()
        let fullRange = NSRange(location: 0, length: (modelId as NSString).length)
        func matches(_ patterns: [String]) -> Bool {
            for pat in patterns {
                if let regex = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]),
                   regex.firstMatch(in: modelId, range: fullRange) != nil {
                    return true
                }
            }
            return false
        }

        // First check specific family versions across all families, then fall back to broad family match
        for family in modelFamilies {
            for version in family.versions where matches(version.matchPatterns) {
                let effectiveType = (version.type ?? family.type).uppercased()
                let effectiveInput = version.inputModalities ?? family.inputModalities
                let effectiveOutput = version.outputModalities ?? family.outputModalities
                let effectiveAbilities = version.abilities ?? family.abilities
                let effectiveCtx = version.contextWindow ?? family.contextWindow ?? 131_072
                let mType: ModelType = ModelType(rawValue: effectiveType) ?? .chat
                let iconSlug = family.icon.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent } ?? family.providerSlug
                return AIModel(
                    modelId: modelId,
                    displayName: displayName ?? modelId,
                    type: mType,
                    contextWindowTokens: effectiveCtx,
                    supportsVision: effectiveInput.contains("IMAGE"),
                    supportsTools: effectiveAbilities.contains("TOOL"),
                    supportsReasoning: effectiveAbilities.contains("REASONING"),
                    inputModalities: effectiveInput,
                    outputModalities: effectiveOutput,
                    customIconSlug: iconSlug
                )
            }
        }

        for family in modelFamilies where matches(family.matchPatterns) {
            let mType: ModelType = ModelType(rawValue: family.type.uppercased()) ?? .chat
            let iconSlug = family.icon.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent } ?? family.providerSlug
            return AIModel(
                modelId: modelId,
                displayName: displayName ?? modelId,
                type: mType,
                contextWindowTokens: family.contextWindow ?? 131_072,
                supportsVision: family.inputModalities.contains("IMAGE"),
                supportsTools: family.abilities.contains("TOOL"),
                supportsReasoning: family.abilities.contains("REASONING"),
                inputModalities: family.inputModalities,
                outputModalities: family.outputModalities,
                customIconSlug: iconSlug
            )
        }
        let isEmbedding = lower.contains("embed") || lower.contains("bge-") || lower.contains("e5-")
        let isImage = lower.contains("dall-e") || lower.contains("imagen") || lower.contains("flux") || lower.contains("stable-diffusion")
        let isReasoning = lower.contains("reasoner") || lower.contains("-r1") || lower.hasPrefix("o1") || lower.hasPrefix("o3") || lower.hasPrefix("o4") || lower.contains("thinking")
        return AIModel(
            modelId: modelId,
            displayName: displayName ?? modelId,
            type: isEmbedding ? .embedding : (isImage ? .image : .chat),
            contextWindowTokens: lower.contains("gemini") ? 1_048_576 : (lower.contains("claude") ? 200_000 : 131_072),
            supportsVision: !isEmbedding && !lower.contains("o3-mini"),
            supportsTools: !isEmbedding && !isImage,
            supportsReasoning: isReasoning
        )
    }
}
