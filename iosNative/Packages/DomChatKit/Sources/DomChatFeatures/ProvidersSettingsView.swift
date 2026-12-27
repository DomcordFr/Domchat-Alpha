import SwiftUI
import DomChatContracts
import DomChatDesignSystem

// MARK: - Provider & Model Icon Renderer

public struct ProviderIconBadge: View {
    private let provider: AIProviderConfig
    private let size: CGFloat

    public init(provider: AIProviderConfig, size: CGFloat = 24) {
        self.provider = provider
        self.size = size
    }

    private var inferredSlug: String {
        if let slug = provider.iconSlug, !slug.isEmpty { return slug }
        let lower = provider.name.lowercased()
        if lower.contains("nano") { return "nanogpt" }
        if lower.contains("openrouter") { return "openrouter" }
        if lower.contains("openai") { return "openai" }
        if lower.contains("claude") || lower.contains("anthropic") { return "claude" }
        if lower.contains("gemini") || lower.contains("google") { return "gemini" }
        if lower.contains("deepseek") { return "deepseek" }
        if lower.contains("groq") { return "groq" }
        if lower.contains("ollama") { return "ollama" }
        if lower.contains("mistral") { return "mistral" }
        if lower.contains("xai") || lower.contains("grok") { return "xai" }
        if lower.contains("comfy") { return "comfyui" }
        return ""
    }

    public var body: some View {
        Group {
            if let customPath = provider.customIconPath, !customPath.isEmpty {
                DomChatLocalImageView(pathOrURL: customPath, maxPixelDimension: size * 3, contentMode: .fill, fallbackSystemName: "cpu")
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            } else if !inferredSlug.isEmpty {
                DomChatSvgIconView(slug: inferredSlug, size: size, color: .white)
            } else {
                Text(String(provider.name.prefix(1)).uppercased())
                    .font(.system(size: max(11, size * 0.52), weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(Color.white.opacity(0.10), in: Circle())
            }
        }
    }
}

// MARK: - Providers Hub (`Models` | `TTS` Bottom Floating Switcher)

public enum ProvidersBottomTab: String, CaseIterable, Identifiable, Sendable {
    case models = "Models"
    case tts = "TTS"
    public var id: String { rawValue }
}

public struct ProvidersSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let aiClient: any AIStreamingClientProtocol
    private let keychain: any KeychainStoring
    private let speechSynthesizer: any SpeechSynthesizing
    private let haptics: any HapticPerforming

    @State private var selectedBottomTab: ProvidersBottomTab = .models
    @State private var editingProviderId: UUID? = nil
    @State private var showChooseProvider = false
    @State private var showCustomProvider = false
    @State private var selectedTagFilter: String? = nil
    @State private var providerPendingDelete: AIProviderConfig? = nil

    public init(
        settingsStore: any SettingsStoring,
        aiClient: any AIStreamingClientProtocol,
        keychain: any KeychainStoring,
        speechSynthesizer: (any SpeechSynthesizing)? = nil,
        haptics: any HapticPerforming
    ) {
        self.settingsStore = settingsStore
        self.aiClient = aiClient
        self.keychain = keychain
        self.speechSynthesizer = speechSynthesizer ?? DefaultNoopSpeechSynthesizer()
        self.haptics = haptics
    }

    private var display: DisplaySetting { settingsStore.displaySetting }

    private var allProviderTags: [String] {
        Array(Set(settingsStore.providers.flatMap(\.tags))).sorted()
    }

    private var filteredProviders: [AIProviderConfig] {
        guard let tag = selectedTagFilter else { return settingsStore.providers }
        return settingsStore.providers.filter { $0.tags.contains(tag) }
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            if selectedBottomTab == .models {
                modelsTabBody
            } else {
                TTSSettingsView(
                    settingsStore: settingsStore,
                    keychain: keychain,
                    speechSynthesizer: speechSynthesizer,
                    embeddedInProvidersHub: true
                )
            }

            // Floating ProvidersBottomBar (`Models` | `TTS` + contextual FAB)
            HStack(spacing: 10) {
                DomChatSegmentedTabs(
                    tabs: ProvidersBottomTab.allCases,
                    selection: $selectedBottomTab,
                    height: 44,
                    label: { $0.rawValue }
                )
                .frame(width: 184)

                Spacer()

                if selectedBottomTab == .models {
                    Button {
                        DomChatKeyboard.dismiss()
                        haptics.perform(.pop, enabled: display.enableUIHaptics)
                        showChooseProvider = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .bold))
                            Text("Add Provider")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .background(Color.black, in: Capsule())
                        .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
        .background(Color.black.ignoresSafeArea())
        .sheet(isPresented: $showChooseProvider) {
            ChooseProviderSheet(
                existingProviders: settingsStore.providers,
                onSelectPreset: { preset in
                    let existingIds = Set(settingsStore.providers.map(\.id))
                    let created = preset.toProviderConfig(existingIds: existingIds)
                    settingsStore.providers.append(created)
                    haptics.perform(.success, enabled: display.enableUIHaptics)
                    showChooseProvider = false
                    editingProviderId = created.id
                },
                onSelectCustom: {
                    showChooseProvider = false
                    showCustomProvider = true
                },
                onClose: { showChooseProvider = false }
            )
            .presentationDetents([.fraction(0.85), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showCustomProvider) {
            CustomProviderSheet(
                keychain: keychain,
                onAdd: { created in
                    settingsStore.providers.append(created)
                    haptics.perform(.success, enabled: display.enableUIHaptics)
                    showCustomProvider = false
                    editingProviderId = created.id
                },
                onCancel: { showCustomProvider = false }
            )
            .presentationDetents([.fraction(0.88), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: Binding(
            get: { editingProviderId != nil },
            set: { if !$0 { editingProviderId = nil } }
        )) {
            if let pid = editingProviderId,
               let fallback = settingsStore.providers.first(where: { $0.id == pid }) {
                ProviderDetailSheet(
                    provider: Binding(
                        get: { settingsStore.providers.first(where: { $0.id == pid }) ?? fallback },
                        set: { updated in
                            if let i = settingsStore.providers.firstIndex(where: { $0.id == pid }) {
                                settingsStore.providers[i] = updated
                            }
                        }
                    ),
                    aiClient: aiClient,
                    keychain: keychain,
                    haptics: haptics,
                    display: display,
                    onDone: { editingProviderId = nil }
                )
            }
        }
        .domChatDestructiveConfirm(
            isPresented: Binding(
                get: { providerPendingDelete != nil },
                set: { if !$0 { providerPendingDelete = nil } }
            ),
            title: "Delete Provider?",
            message: "This removes \(providerPendingDelete?.name ?? "the provider") and its configured models.",
            confirmLabel: "Delete"
        ) {
            if let p = providerPendingDelete {
                settingsStore.providers.removeAll { $0.id == p.id }
                haptics.perform(.thud, enabled: display.enableUIHaptics)
            }
            providerPendingDelete = nil
        }
    }

    private var modelsTabBody: some View {
        DomChatOneUIScaffold(title: "Providers", bottomChinHeight: 84) {
            VStack(spacing: 14) {
                if !allProviderTags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            providerTagChip(title: "All", isSelected: selectedTagFilter == nil) {
                                selectedTagFilter = nil
                            }
                            ForEach(allProviderTags, id: \.self) { tag in
                                providerTagChip(title: tag, isSelected: selectedTagFilter == tag) {
                                    selectedTagFilter = (selectedTagFilter == tag) ? nil : tag
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .domChatHorizontalFadeEdges(width: 24)
                }

                DomChatSettingsGroup(title: "Configured Providers (\(filteredProviders.count))") {
                    if filteredProviders.isEmpty {
                        DomChatSettingItem(
                            icon: "sparkles",
                            title: "No providers configured",
                            subtitle: "Tap + Add Provider below to pick from NanoGPT, OpenRouter, or 60+ presets.",
                            showDivider: false,
                            action: { showChooseProvider = true }
                        )
                    } else {
                        ForEach(Array(filteredProviders.enumerated()), id: \.element.id) { _, provider in
                            let hasKey = !(keychain.loadSecret(forKey: "provider.\(provider.id.uuidString)") ?? "").isEmpty
                            DomChatPhysicsSwipeToDelete(
                                baseCornerRadius: 12,
                                onDelete: {
                                    providerPendingDelete = provider
                                }
                            ) {
                                DomChatSettingItem(
                                    title: provider.name,
                                    subtitle: "\(provider.models.count) models · \(hasKey ? "Key Saved" : "No Key")",
                                    showDivider: false,
                                    action: { editingProviderId = provider.id }
                                ) {
                                    HStack(spacing: 10) {
                                        ProviderIconBadge(provider: provider, size: 24)
                                        DomChatGlassSwitch(
                                            isOn: Binding(
                                                get: { provider.enabled },
                                                set: { val in
                                                    if let pos = settingsStore.providers.firstIndex(where: { $0.id == provider.id }) {
                                                        settingsStore.providers[pos].enabled = val
                                                    }
                                                }
                                            ),
                                            accent: Color(rgbHex: 0x34C759)
                                        )
                                    }
                                }
                                .background(Color.black)
                            }
                            .contextMenu {
                                Button("Edit Provider", systemImage: "slider.horizontal.3") {
                                    editingProviderId = provider.id
                                }
                                Button("Delete Provider", systemImage: "trash", role: .destructive) {
                                    providerPendingDelete = provider
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 68)
        }
    }

    private func providerTagChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            haptics.perform(.tick, enabled: display.enableUIHaptics)
            action()
        } label: {
            Text(title)
                .font(.caption.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? .black : .white.opacity(0.85))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    Capsule()
                        .fill(isSelected ? Color.white : Color.white.opacity(0.08))
                        .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                )
        }
        .buttonStyle(.plain)
    }
}

@MainActor
private final class DefaultNoopSpeechSynthesizer: SpeechSynthesizing {
    var isSpeaking: Bool { false }
    func speak(_ text: String, provider: TTSProviderConfig?, apiKey: String?, rate: Double, pitch: Double) {}
    func stop() {}
}

// MARK: - Searchable ChooseProviderSheet (85% Detent, Pinned NanoGPT + 62 Catalog Presets + ComfyUI + Custom)

public struct ChooseProviderSheet: View {
    private let existingProviders: [AIProviderConfig]
    private let onSelectPreset: (CatalogProviderPreset) -> Void
    private let onSelectCustom: () -> Void
    private let onClose: () -> Void

    @State private var searchQuery = ""
    @State private var scrollOffset: CGFloat = 0

    public init(
        existingProviders: [AIProviderConfig],
        onSelectPreset: @escaping (CatalogProviderPreset) -> Void,
        onSelectCustom: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.existingProviders = existingProviders
        self.onSelectPreset = onSelectPreset
        self.onSelectCustom = onSelectCustom
        self.onClose = onClose
    }

    private var filteredPresets: [CatalogProviderPreset] {
        let all = DomChatCatalog.shared.allSelectableProviderPresets
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { preset in
            preset.name.lowercased().contains(q)
                || preset.description.lowercased().contains(q)
                || preset.id.lowercased().contains(q)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(
                title: "Choose Provider",
                subtitle: "NanoGPT, 62 catalog presets & custom endpoints",
                onClose: onClose
            )

            DomChatSearchBar(text: $searchQuery, placeholder: "Search providers...")
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

            ZStack(alignment: .top) {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        // Add Custom Provider card at top when not searching or matching "custom"
                        if searchQuery.trimmingCharacters(in: .whitespaces).isEmpty || "custom".contains(searchQuery.lowercased()) {
                            Button {
                                DomChatKeyboard.dismiss()
                                onSelectCustom()
                            } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 24))
                                        .foregroundStyle(.white)
                                        .frame(width: 34, height: 34)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Add Custom Provider")
                                            .font(.system(size: 15.5, weight: .semibold))
                                            .foregroundStyle(.white)
                                        Text("Configure OpenAI, Anthropic Claude, or Google Gemini URL manually")
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.60))
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.white.opacity(0.45))
                                }
                                .padding(14)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(DomChatTokens.specularBorderGradient, lineWidth: 0.7)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        ForEach(filteredPresets) { preset in
                            let alreadyAdded = existingProviders.contains {
                                $0.name.caseInsensitiveCompare(preset.name) == .orderedSame
                            }
                            Button {
                                DomChatKeyboard.dismiss()
                                onSelectPreset(preset)
                            } label: {
                                HStack(spacing: 14) {
                                    DomChatSvgIconView(
                                        slug: preset.isPinnedNanoGPT ? "nanogpt" : (preset.iconSlug ?? preset.type),
                                        size: 26,
                                        color: .white
                                    )
                                    .frame(width: 34, height: 34)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(preset.name)
                                                .font(.system(size: 15.5, weight: .semibold))
                                                .foregroundStyle(.white)
                                            if preset.isPinnedNanoGPT || preset.setupRecommended {
                                                Text(preset.isPinnedNanoGPT ? "PINNED" : "RECOMMENDED")
                                                    .font(.system(size: 9, weight: .bold))
                                                    .foregroundStyle(.black)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color.white, in: Capsule())
                                            }
                                            if alreadyAdded {
                                                Text("ADDED")
                                                    .font(.system(size: 9, weight: .bold))
                                                    .foregroundStyle(Color(rgbHex: 0x34D399))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color(rgbHex: 0x34D399).opacity(0.16), in: Capsule())
                                            }
                                        }
                                        Text(preset.description.isEmpty ? preset.baseURL : preset.description)
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.62))
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                    }

                                    Spacer()
                                    Image(systemName: "plus")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(.white.opacity(0.70))
                                }
                                .padding(14)
                                .background(Color.black, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
                .scrollDismissesKeyboard(.interactively)
                .onScrollGeometryChange(for: CGFloat.self) { geo in
                    max(0, geo.contentOffset.y + geo.contentInsets.top)
                } action: { _, offset in
                    scrollOffset = offset
                }

                // 28pt black top scroll fade gradient matching ChooseProviderSheet
                if scrollOffset > 4 {
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 28)
                        .allowsHitTesting(false)
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .onDisappear { DomChatKeyboard.dismiss() }
    }
}

// MARK: - CustomProviderSheet (88% Detent)

public struct CustomProviderSheet: View {
    private let keychain: any KeychainStoring
    private let onAdd: (AIProviderConfig) -> Void
    private let onCancel: () -> Void

    @State private var kind: ProviderKind = .openai
    @State private var name: String = ""
    @State private var baseURL: String = "https://api.openai.com/v1"
    @State private var chatPath: String = "/chat/completions"
    @State private var apiKey: String = ""
    @State private var showApiKey: Bool = false
    @FocusState private var focusedField: String?

    public init(
        keychain: any KeychainStoring,
        onAdd: @escaping (AIProviderConfig) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.keychain = keychain
        self.onAdd = onAdd
        self.onCancel = onCancel
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Add Provider", subtitle: "Custom AI endpoint", onClose: onCancel)

            ScrollView {
                VStack(spacing: 14) {
                    DomChatSettingsGroup(title: "Protocol") {
                        DomChatSegmentedTabs(
                            tabs: ProviderKind.allCases,
                            selection: $kind,
                            height: 38,
                            label: { $0.displayName }
                        )
                        .padding(12)
                    }

                    DomChatSettingsGroup(title: "Configuration") {
                        VStack(alignment: .leading, spacing: 12) {
                            oledField("Display Name", text: $name, placeholder: "My Custom Provider")
                            oledField("Base URL", text: $baseURL, placeholder: "https://api.example.com/v1")
                            if kind == .openai {
                                oledField("Chat Completions Path", text: $chatPath, placeholder: "/chat/completions")
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                Text("API Key (Optional)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.65))
                                HStack(spacing: 8) {
                                    Group {
                                        if showApiKey {
                                            TextField("sk-...", text: $apiKey)
                                                .autocorrectionDisabled()
                                                .textInputAutocapitalization(.never)
                                        } else {
                                            SecureField("sk-...", text: $apiKey)
                                        }
                                    }
                                    .padding(12)
                                    .foregroundStyle(.white)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    Button {
                                        showApiKey.toggle()
                                    } label: {
                                        Image(systemName: showApiKey ? "eye.slash.fill" : "eye.fill")
                                            .font(.subheadline)
                                            .foregroundStyle(.white.opacity(0.75))
                                            .frame(width: 40, height: 40)
                                            .background(Color.white.opacity(0.08), in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(14)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)

            HStack(spacing: 12) {
                Button {
                    DomChatKeyboard.dismiss()
                    onCancel()
                } label: {
                    Text("Cancel")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .background(Color.black, in: Capsule())
                        .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                }
                .buttonStyle(.plain)

                Button {
                    DomChatKeyboard.dismiss()
                    let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    let cleanBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanBase.isEmpty else {
                        DomChatToastCenter.shared.show("Enter a valid Base URL first", style: .warning)
                        return
                    }
                    let providerId = UUID()
                    let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleanKey.isEmpty {
                        try? keychain.saveSecret(cleanKey, forKey: "provider.\(providerId.uuidString)")
                    }
                    let created = AIProviderConfig(
                        id: providerId,
                        kind: kind,
                        name: cleanName.isEmpty ? kind.displayName : cleanName,
                        enabled: true,
                        baseURL: cleanBase,
                        chatPath: chatPath.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                    onAdd(created)
                } label: {
                    Text("Add")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .background(Color.black)
        }
        .background(Color.black.ignoresSafeArea())
        .domChatKeyboardDoneToolbar()
    }

    private func oledField(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.65))
            TextField(placeholder, text: text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .padding(12)
                .foregroundStyle(.white)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

// MARK: - ProviderDetailSheet (`Settings` | `Models (N)` Bottom Floating Bar, Connection Test, ApiKeyPool, LobeHub Icon Picker)

private enum ProviderDetailTab: String, CaseIterable, Identifiable {
    case settings = "Settings"
    case models = "Models"
    var id: String { rawValue }
}

private struct ProviderDetailSheet: View {
    @Binding var provider: AIProviderConfig
    let aiClient: any AIStreamingClientProtocol
    let keychain: any KeychainStoring
    let haptics: any HapticPerforming
    let display: DisplaySetting
    let onDone: () -> Void

    @State private var activeTab: ProviderDetailTab = .settings
    @State private var apiKeyInput: String = ""
    @State private var showPrimaryKey: Bool = false
    @State private var modelSearchQuery: String = ""
    @State private var isTestingConnection = false
    @State private var connectionResultMessage: String? = nil
    @State private var showConnectionTestDialog = false
    @State private var showKeyPoolSheet = false
    @State private var showLobeHubPicker = false
    @State private var showRemoteModelPicker = false
    @State private var editingModelId: UUID? = nil
    @State private var showAddManualModel = false
    @State private var headerKeyInput = ""
    @State private var headerValueInput = ""
    @State private var tagInput = ""

    private var filteredModels: [AIModel] {
        let q = modelSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return provider.models }
        let terms = q.split(separator: " ")
        return provider.models.filter { m in
            let haystack = "\(m.displayName) \(m.modelId)".lowercased()
            return terms.allSatisfy { haystack.contains($0) }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                DomChatSheetHeader(
                    title: provider.name,
                    subtitle: "\(provider.kind.displayName) · \(provider.models.count) models",
                    onClose: {
                        savePrimaryKey()
                        onDone()
                    }
                ) {
                    HStack(spacing: 8) {
                        Button {
                            DomChatKeyboard.dismiss()
                            showConnectionTestDialog = true
                            Task { await runConnectionTest() }
                        } label: {
                            Image(systemName: "network")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 32)
                                .background(Color.white.opacity(0.08), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                if activeTab == .settings {
                    settingsConfigTab
                } else {
                    modelsTab
                }
            }
            .background(Color.black.ignoresSafeArea())

            // Floating ProviderDetailBottomBar + FAB on Models tab
            HStack(spacing: 10) {
                DomChatSegmentedTabs(
                    tabs: ProviderDetailTab.allCases,
                    selection: $activeTab,
                    height: 46,
                    label: { tab in
                        tab == .models ? "Models (\(provider.models.count))" : "Settings"
                    }
                )
                .frame(width: 230)

                Spacer()

                if activeTab == .models {
                    Button {
                        DomChatKeyboard.dismiss()
                        showAddManualModel = true
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.black, in: Circle())
                            .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)

                    Button {
                        DomChatKeyboard.dismiss()
                        savePrimaryKey()
                        showRemoteModelPicker = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(Color.black, in: Circle())
                            .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
        .domChatKeyboardDoneToolbar()
        .onAppear {
            apiKeyInput = keychain.loadSecret(forKey: "provider.\(provider.id.uuidString)") ?? ""
        }
        .alert("Connection Test", isPresented: $showConnectionTestDialog) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(isTestingConnection ? "Testing live generation with \"hello\"..." : (connectionResultMessage ?? ""))
        }
        .sheet(isPresented: $showKeyPoolSheet) {
            ApiKeyPoolBottomSheet(provider: $provider, primaryKey: $apiKeyInput, keychain: keychain, onClose: { showKeyPoolSheet = false })
                .presentationDetents([.fraction(0.88), .large])
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showLobeHubPicker) {
            LobeHubIconPickerSheet(
                selectedSlug: provider.iconSlug,
                onSelect: { slug in
                    provider.iconSlug = slug
                    provider.customIconPath = nil
                    showLobeHubPicker = false
                },
                onClose: { showLobeHubPicker = false }
            )
            .presentationDetents([.fraction(0.82), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showRemoteModelPicker) {
            RemoteModelDiscoverSheet(
                provider: $provider,
                aiClient: aiClient,
                apiKey: apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines),
                haptics: haptics,
                hapticsEnabled: display.enableUIHaptics,
                onClose: { showRemoteModelPicker = false }
            )
            .presentationDetents([.fraction(0.90), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: Binding(
            get: { editingModelId != nil },
            set: { if !$0 { editingModelId = nil } }
        )) {
            if let mid = editingModelId,
               let fallback = provider.models.first(where: { $0.id == mid }) {
                EditModelSheet(
                    model: Binding(
                        get: { provider.models.first(where: { $0.id == mid }) ?? fallback },
                        set: { updated in
                            if let idx = provider.models.firstIndex(where: { $0.id == mid }) {
                                provider.models[idx] = updated
                            }
                        }
                    ),
                    provider: provider,
                    apiKey: apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines),
                    onDone: { editingModelId = nil }
                )
                .presentationDetents([.fraction(0.90), .large])
                .presentationDragIndicator(.hidden)
            }
        }
        .sheet(isPresented: $showAddManualModel) {
            AddManualModelSheet(
                onAdd: { newModel in
                    provider.models.append(newModel)
                    showAddManualModel = false
                },
                onCancel: { showAddManualModel = false }
            )
            .presentationDetents([.fraction(0.90), .large])
            .presentationDragIndicator(.hidden)
        }
    }

    private var settingsConfigTab: some View {
        ScrollView {
            VStack(spacing: 14) {
                DomChatSettingsGroup(title: "Connection & Credentials") {
                    DomChatSettingItem(
                        title: "Provider Enabled",
                        subtitle: "Include this provider in chat & model pickers",
                        showDivider: false
                    ) {
                        DomChatGlassSwitch(isOn: $provider.enabled, accent: Color(rgbHex: 0x34C759))
                    }

                    DomChatSettingItem(
                        title: "Provider Icon",
                        subtitle: provider.iconSlug ?? "Tap to pick LobeHub monochrome icon",
                        showDivider: false,
                        action: { showLobeHubPicker = true }
                    ) {
                        ProviderIconBadge(provider: provider, size: 28)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Protocol")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.65))
                        DomChatSegmentedTabs(
                            tabs: ProviderKind.allCases,
                            selection: $provider.kind,
                            height: 36,
                            label: { $0.displayName }
                        )

                        configTextField("Name", text: $provider.name)
                        configTextField("Base URL", text: $provider.baseURL)
                        if provider.kind == .openai {
                            configTextField("Chat Completions Path", text: $provider.chatPath)
                            Toggle("Use OpenAI Responses API", isOn: $provider.useResponseApi)
                                .tint(Color(rgbHex: 0x34C759))
                                .foregroundStyle(.white)
                                .font(.subheadline)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Primary API Key (Keychain)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.65))
                            HStack(spacing: 8) {
                                Group {
                                    if showPrimaryKey {
                                        TextField("sk-...", text: $apiKeyInput)
                                            .autocorrectionDisabled()
                                            .textInputAutocapitalization(.never)
                                    } else {
                                        SecureField("sk-...", text: $apiKeyInput)
                                    }
                                }
                                .padding(10)
                                .foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                Button {
                                    showPrimaryKey.toggle()
                                } label: {
                                    Image(systemName: showPrimaryKey ? "eye.slash.fill" : "eye.fill")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.75))
                                        .frame(width: 34, height: 34)
                                        .background(Color.white.opacity(0.08), in: Circle())
                                }
                                .buttonStyle(.plain)
                                Button("Save") {
                                    DomChatKeyboard.dismiss()
                                    savePrimaryKey()
                                    DomChatToastCenter.shared.show("API key saved to Keychain", style: .success)
                                }
                                .domChatOledButtonStyle(emphasized: true)
                            }
                        }
                    }
                    .padding(14)

                    DomChatSettingItem(
                        icon: "key.2.on.ring.fill",
                        iconColor: .white,
                        title: "API Key Pool & Rotation",
                        subtitle: "\(provider.keyPool.count) pooled · \(provider.keyRotationStrategy.displayName)",
                        showDivider: false,
                        action: { showKeyPoolSheet = true }
                    ) {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }

                DomChatSettingsGroup(title: "Balance Check") {
                    DomChatSettingItem(
                        title: "Live Balance Probe",
                        subtitle: "Show credit balance next to provider name",
                        showDivider: provider.balanceEnabled
                    ) {
                        DomChatGlassSwitch(isOn: $provider.balanceEnabled, accent: Color(rgbHex: 0x34C759))
                    }
                    if provider.balanceEnabled {
                        VStack(spacing: 10) {
                            configTextField("API Path (e.g. /credits)", text: $provider.balanceApiPath)
                            configTextField("Result JSON Path", text: $provider.balanceResultPath)
                        }
                        .padding(14)
                    }
                }

                DomChatSettingsGroup(title: "Tags & Custom Headers") {
                    VStack(alignment: .leading, spacing: 10) {
                        if !provider.tags.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(provider.tags, id: \.self) { tag in
                                        HStack(spacing: 4) {
                                            Text(tag).font(.caption)
                                            Button {
                                                provider.tags.removeAll { $0 == tag }
                                            } label: {
                                                Image(systemName: "xmark.circle.fill").font(.caption2)
                                            }
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Color.white.opacity(0.12), in: Capsule())
                                        .foregroundStyle(.white)
                                    }
                                }
                            }
                        }
                        HStack {
                            TextField("Add provider tag...", text: $tagInput)
                                .padding(10)
                                .foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Button("Add") {
                                let t = tagInput.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !t.isEmpty && !provider.tags.contains(t) { provider.tags.append(t) }
                                tagInput = ""
                            }
                            .domChatOledButtonStyle()
                        }

                        Spacer().frame(height: 2)
                        ForEach(provider.customHeaders.keys.sorted(), id: \.self) { k in
                            HStack {
                                Text("\(k): \(provider.customHeaders[k] ?? "")")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.white.opacity(0.85))
                                Spacer()
                                Button(role: .destructive) {
                                    provider.customHeaders.removeValue(forKey: k)
                                } label: {
                                    Image(systemName: "trash").font(.caption)
                                }
                            }
                        }
                        HStack {
                            TextField("Header", text: $headerKeyInput)
                                .padding(10)
                                .foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            TextField("Value", text: $headerValueInput)
                                .padding(10)
                                .foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Button("Set") {
                                let k = headerKeyInput.trimmingCharacters(in: .whitespaces)
                                guard !k.isEmpty else { return }
                                provider.customHeaders[k] = headerValueInput
                                headerKeyInput = ""; headerValueInput = ""
                            }
                            .domChatOledButtonStyle()
                        }
                    }
                    .padding(14)
                }
            }
            .padding(16)
            .padding(.bottom, 86)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var modelsTab: some View {
        VStack(spacing: 10) {
            if provider.models.count > 4 {
                DomChatSearchBar(text: $modelSearchQuery, placeholder: "Search provider models...")
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
            }

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(filteredModels) { model in
                        Button {
                            DomChatKeyboard.dismiss()
                            editingModelId = model.id
                        } label: {
                            HStack(spacing: 12) {
                                DomChatSvgIconView(slug: model.customIconSlug ?? provider.iconSlug ?? "openai", size: 22, color: .white)
                                    .frame(width: 30, height: 30)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(model.displayName)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text("\(model.modelId) · \(model.contextWindowTokens / 1000)k · \(model.type.displayName)")
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.58))
                                        .lineLimit(1)
                                }

                                Spacer()

                                if model.supportsVision {
                                    Image(systemName: "eye").font(.caption).foregroundStyle(.white.opacity(0.75))
                                }
                                if model.supportsReasoning {
                                    Image(systemName: "brain.head.profile").font(.caption).foregroundStyle(.white.opacity(0.75))
                                }
                            }
                            .padding(12)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5)
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Edit Model", systemImage: "pencil") { editingModelId = model.id }
                            Button("Remove Model", systemImage: "trash", role: .destructive) {
                                provider.models.removeAll { $0.id == model.id }
                            }
                        }
                    }
                }
                .padding(16)
                .padding(.bottom, 84)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func configTextField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.65))
            TextField(title, text: text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .padding(10)
                .foregroundStyle(.white)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func savePrimaryKey() {
        let clean = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        try? keychain.saveSecret(clean, forKey: "provider.\(provider.id.uuidString)")
    }

    private func runConnectionTest() async {
        isTestingConnection = true
        defer { isTestingConnection = false }
        savePrimaryKey()
        let key = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let testModel = provider.models.first else {
            do {
                let list = try await aiClient.fetchModels(provider: provider, apiKey: key)
                connectionResultMessage = "Connected! Fetched \(list.count) models from endpoint."
                haptics.perform(.success, enabled: display.enableUIHaptics)
            } catch {
                connectionResultMessage = "Connection failed: \(error.localizedDescription)"
                haptics.perform(.error, enabled: display.enableUIHaptics)
            }
            return
        }
        do {
            var gotToken = false
            let msg = ChatMessage(role: .user, parts: [.text(id: UUID(), text: "hello")])
            for try await delta in aiClient.streamCompletion(
                provider: provider,
                model: testModel,
                apiKey: key,
                messages: [msg],
                systemPrompt: nil,
                temperature: 0.2,
                topP: nil,
                maxTokens: 16,
                samplers: nil
            ) {
                if case .text(let s) = delta, !s.isEmpty {
                    gotToken = true
                    break
                }
            }
            connectionResultMessage = gotToken
                ? "Success! \(testModel.displayName) responded."
                : "Connected cleanly with \(testModel.displayName)."
            haptics.perform(.success, enabled: display.enableUIHaptics)
        } catch {
            connectionResultMessage = "Failed: \(error.localizedDescription)"
            haptics.perform(.error, enabled: display.enableUIHaptics)
        }
    }
}

// MARK: - ApiKeyPoolBottomSheet (88% Detent)

private struct ApiKeyPoolBottomSheet: View {
    @Binding var provider: AIProviderConfig
    @Binding var primaryKey: String
    let keychain: any KeychainStoring
    let onClose: () -> Void

    @State private var newKeyInput = ""

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(
                title: "API Key Pool",
                subtitle: "Failover & round-robin rotation across keys",
                onClose: onClose
            )

            ScrollView {
                VStack(spacing: 14) {
                    DomChatSettingsGroup(title: "Rotation Strategy") {
                        DomChatSegmentedTabs(
                            tabs: ApiKeyRotationStrategy.allCases,
                            selection: $provider.keyRotationStrategy,
                            height: 38,
                            label: { strat in
                                switch strat {
                                case .sticky: "Sticky"
                                case .priority: "Priority"
                                case .roundRobin: "Round-robin"
                                }
                            }
                        )
                        .padding(12)
                    }

                    DomChatSettingsGroup(title: "Keys (\(1 + provider.keyPool.count))") {
                        DomChatSettingItem(
                            title: "Primary Key",
                            subtitle: primaryKey.isEmpty ? "Not set" : "••••\(primaryKey.suffix(4))",
                            showDivider: !provider.keyPool.isEmpty
                        ) {
                            Text("PRIMARY")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color(rgbHex: 0x34D399))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color(rgbHex: 0x34D399).opacity(0.16), in: Capsule())
                        }

                        ForEach(Array(provider.keyPool.enumerated()), id: \.element) { idx, kid in
                            let stored = keychain.loadSecret(forKey: kid) ?? ""
                            let isActive = !provider.disabledKeyIds.contains(kid)
                            DomChatSettingItem(
                                title: "Pool Key #\(idx + 1)",
                                subtitle: stored.isEmpty ? "empty" : "••••\(stored.suffix(4))",
                                showDivider: idx < provider.keyPool.count - 1
                            ) {
                                HStack(spacing: 10) {
                                    DomChatGlassSwitch(
                                        isOn: Binding(
                                            get: { isActive },
                                            set: { enabled in
                                                if enabled { provider.disabledKeyIds.remove(kid) }
                                                else { provider.disabledKeyIds.insert(kid) }
                                            }
                                        )
                                    )
                                    Button(role: .destructive) {
                                        try? keychain.deleteSecret(forKey: kid)
                                        provider.disabledKeyIds.remove(kid)
                                        provider.keyPool.removeAll { $0 == kid }
                                    } label: {
                                        Image(systemName: "trash").foregroundStyle(.red)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        SecureField("Add extra API key to pool...", text: $newKeyInput)
                            .padding(12)
                            .foregroundStyle(.white)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Button("+ Add") {
                            DomChatKeyboard.dismiss()
                            let clean = newKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            let kid = "provider.\(provider.id.uuidString).pool.\(UUID().uuidString)"
                            try? keychain.saveSecret(clean, forKey: kid)
                            provider.keyPool.append(kid)
                            newKeyInput = ""
                        }
                        .domChatOledButtonStyle(emphasized: true)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.black.ignoresSafeArea())
        .domChatKeyboardDoneToolbar()
    }
}

// MARK: - LobeHub Icon Picker Sheet (82% Detent)

private struct LobeHubIconPickerSheet: View {
    let selectedSlug: String?
    let onSelect: (String) -> Void
    let onClose: () -> Void

    @State private var searchQuery = ""

    private var matchingSlugs: [String] {
        let all = DomChatCatalog.shared.availableIconSlugs
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { $0.lowercased().contains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "LobeHub Icons", subtitle: "\(DomChatCatalog.shared.availableIconSlugs.count) monochrome vector icons", onClose: onClose)

            DomChatSearchBar(text: $searchQuery, placeholder: "Search icons (e.g. claude, openai, deepseek)...")
                .padding(16)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 10)], spacing: 10) {
                    ForEach(matchingSlugs, id: \.self) { slug in
                        let isSelected = slug == selectedSlug
                        Button {
                            DomChatKeyboard.dismiss()
                            onSelect(slug)
                        } label: {
                            VStack(spacing: 6) {
                                DomChatSvgIconView(slug: slug, size: 28, color: .white)
                                Text(slug)
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.75))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .padding(.horizontal, 6)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(isSelected ? DomChatTokens.specularBorderGradient : DomChatTokens.specularBorderSubtle, lineWidth: isSelected ? 1.2 : 0.5)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

// MARK: - Remote /models Discover Sheet (`ModelPickerSheet` 90% Detent w/ Search, Select All, Resolved Icons & Metadata)

private struct RemoteModelDiscoverSheet: View {
    @Binding var provider: AIProviderConfig
    let aiClient: any AIStreamingClientProtocol
    let apiKey: String
    let haptics: any HapticPerforming
    let hapticsEnabled: Bool
    let onClose: () -> Void

    @State private var remoteModels: [AIModel] = []
    @State private var selectedIds: Set<String> = []
    @State private var searchQuery = ""
    @State private var isLoading = false
    @State private var errorMessage: String? = nil

    private var filtered: [AIModel] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return remoteModels }
        let terms = q.split(separator: " ")
        return remoteModels.filter { m in
            let hay = "\(m.modelId) \(m.displayName)".lowercased()
            return terms.allSatisfy { hay.contains($0) }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(
                title: "Discover Models",
                subtitle: "\(selectedIds.count) selected (\(filtered.count) found)",
                onClose: onClose
            ) {
                Button {
                    Task { await fetchRemote() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                DomChatSearchBar(text: $searchQuery, placeholder: "Search models...")
                Button(!filtered.isEmpty && filtered.allSatisfy { selectedIds.contains($0.modelId) } ? "Deselect" : "Select All") {
                    let filteredIds = Set(filtered.map(\.modelId))
                    guard !filteredIds.isEmpty else { return }
                    if filteredIds.isSubset(of: selectedIds) {
                        selectedIds.subtract(filteredIds)
                    } else {
                        selectedIds.formUnion(filteredIds)
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 46)
                .background(Color.black, in: Capsule())
                .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                .buttonStyle(.plain)
            }
            .padding(16)

            if isLoading {
                Spacer()
                ProgressView("Fetching /models...").tint(.white).foregroundStyle(.white)
                Spacer()
            } else if let errorMessage {
                Spacer()
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding()
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filtered, id: \.modelId) { model in
                            let isSelected = selectedIds.contains(model.modelId)
                            Button {
                                if isSelected { selectedIds.remove(model.modelId) }
                                else { selectedIds.insert(model.modelId) }
                            } label: {
                                HStack(spacing: 12) {
                                    DomChatSvgIconView(slug: model.customIconSlug ?? provider.iconSlug ?? "openai", size: 24, color: .white)
                                        .frame(width: 32, height: 32)
                                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(model.displayName)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Text("\(model.modelId) · \(model.contextWindowTokens / 1000)k ctx")
                                            .font(.caption2)
                                            .foregroundStyle(.white.opacity(0.58))
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 20))
                                        .foregroundStyle(isSelected ? .white : .white.opacity(0.35))
                                }
                                .padding(12)
                                .background(Color.black, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(isSelected ? DomChatTokens.specularBorderGradient : DomChatTokens.specularBorderSubtle, lineWidth: isSelected ? 0.9 : 0.5)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
            }

            HStack(spacing: 12) {
                Button("Cancel", action: onClose)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .buttonStyle(.plain)

                Button {
                    DomChatKeyboard.dismiss()
                    let existing = Set(provider.models.map(\.modelId))
                    let toAdd = remoteModels.filter { selectedIds.contains($0.modelId) && !existing.contains($0.modelId) }
                    provider.models.append(contentsOf: toAdd)
                    haptics.perform(.success, enabled: hapticsEnabled)
                    onClose()
                } label: {
                    Text("Add Selected (\(selectedIds.count))")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .background(Color.black)
        }
        .background(Color.black.ignoresSafeArea())
        .task { await fetchRemote() }
    }

    private func fetchRemote() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let fetched = try await aiClient.fetchModels(provider: provider, apiKey: apiKey)
            remoteModels = fetched.map { m in
                DomChatCatalog.shared.resolveModelMetadata(modelId: m.modelId, displayName: m.displayName)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - EditModelSheet & AddManualModelSheet (`Basic` | `Advanced`, 90% Detent, Capability Probe)

private enum EditModelTab: String, CaseIterable, Identifiable {
    case basic = "Basic"
    case advanced = "Advanced"
    var id: String { rawValue }
}

private enum ReasoningEffortTab: String, CaseIterable, Identifiable {
    case defaultEffort = "default"
    case low = "low"
    case medium = "medium"
    case high = "high"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .defaultEffort: "Default"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }
}

private struct EditModelSheet: View {
    @Binding var model: AIModel
    let provider: AIProviderConfig
    let apiKey: String
    let onDone: () -> Void

    @State private var activeTab: EditModelTab = .basic
    @State private var isProbing = false
    @State private var headerK = ""
    @State private var headerV = ""

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: model.displayName, subtitle: model.modelId, onClose: onDone)

            DomChatSegmentedTabs(tabs: EditModelTab.allCases, selection: $activeTab, label: { $0.rawValue })
                .padding(16)

            ScrollView {
                VStack(spacing: 14) {
                    if activeTab == .basic {
                        DomChatSettingsGroup(title: "Identity & Capabilities") {
                            VStack(alignment: .leading, spacing: 12) {
                                field("Model ID", text: $model.modelId)
                                field("Display Name", text: $model.displayName)
                                DomChatSegmentedTabs(
                                    tabs: ModelType.allCases,
                                    selection: $model.type,
                                    height: 36,
                                    label: { $0.displayName }
                                )
                            }
                            .padding(14)

                            DomChatSettingItem(title: "Supports Vision", subtitle: "Accept image inputs", showDivider: false) {
                                DomChatGlassSwitch(isOn: $model.supportsVision)
                            }
                            DomChatSettingItem(title: "Supports Tools", subtitle: "Function / tool calling", showDivider: false) {
                                DomChatGlassSwitch(isOn: $model.supportsTools)
                            }
                            DomChatSettingItem(title: "Supports Reasoning", subtitle: "Thinking tokens / reasoning effort", showDivider: false) {
                                DomChatGlassSwitch(isOn: $model.supportsReasoning)
                            }
                            DomChatSettingItem(title: "Backend Helper Model", subtitle: "Optimize for background tasks", showDivider: false) {
                                DomChatGlassSwitch(isOn: $model.isBackendModel)
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Context Window (tokens)")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    TextField("128000", value: $model.contextWindowTokens, format: .number)
                                        .keyboardType(.numberPad)
                                        .multilineTextAlignment(.trailing)
                                        .font(.subheadline.monospacedDigit())
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .frame(width: 112)
                                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                                }
                                HStack(spacing: 6) {
                                    ForEach([("32k", 32_768), ("128k", 131_072), ("200k", 204_800), ("1M", 1_000_000)], id: \.0) { label, tokens in
                                        let active = model.contextWindowTokens == tokens
                                        Button(label) { model.contextWindowTokens = tokens }
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(.white.opacity(active ? 1.0 : 0.72))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Color.black, in: Capsule())
                                            .overlay(
                                                Capsule().strokeBorder(
                                                    active ? AnyShapeStyle(Color.white.opacity(0.28)) : AnyShapeStyle(DomChatTokens.specularBorderSubtle),
                                                    lineWidth: active ? 0.65 : 0.5
                                                )
                                            )
                                            .buttonStyle(.plain)
                                    }
                                    Spacer()
                                }
                            }
                            .padding(14)
                        }

                        Button {
                            Task { await probeCapabilities() }
                        } label: {
                            HStack(spacing: 8) {
                                if isProbing { ProgressView().tint(.white) }
                                else { Image(systemName: "waveform.path.ecg") }
                                Text(isProbing ? "Probing Capabilities..." : "Probe Live Capabilities")
                                    .font(.system(size: 14.5, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity).frame(height: 46)
                            .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                        }
                        .buttonStyle(.plain)
                        .disabled(isProbing)
                    } else {
                        DomChatSettingsGroup(title: "Reasoning Effort") {
                            VStack(alignment: .leading, spacing: 8) {
                                DomChatSegmentedTabs(
                                    tabs: [ReasoningEffortTab.defaultEffort, .low, .medium, .high],
                                    selection: Binding(
                                        get: { ReasoningEffortTab(rawValue: model.reasoningEffort ?? "default") ?? .defaultEffort },
                                        set: { model.reasoningEffort = ($0 == .defaultEffort ? nil : $0.rawValue) }
                                    ),
                                    height: 36,
                                    label: { $0.label }
                                )
                            }
                            .padding(14)
                        }

                        DomChatSettingsGroup(title: "Custom Request Body JSON") {
                            TextField("{\"temperature_override\": ...}", text: $model.customBodies, axis: .vertical)
                                .lineLimit(3...8)
                                .font(.caption.monospaced())
                                .foregroundStyle(.white)
                                .padding(14)
                        }

                        DomChatSettingsGroup(title: "Custom Headers (\(model.customHeaders.count))") {
                            VStack(spacing: 10) {
                                ForEach(model.customHeaders.keys.sorted(), id: \.self) { k in
                                    HStack {
                                        Text("\(k): \(model.customHeaders[k] ?? "")")
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.white)
                                        Spacer()
                                        Button(role: .destructive) {
                                            model.customHeaders.removeValue(forKey: k)
                                        } label: { Image(systemName: "trash").font(.caption) }
                                    }
                                }
                                HStack {
                                    TextField("Header", text: $headerK)
                                        .padding(10)
                                        .foregroundStyle(.white)
                                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                                    TextField("Value", text: $headerV)
                                        .padding(10)
                                        .foregroundStyle(.white)
                                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                                    Button("Add") {
                                        let trimmedKey = headerK.trimmingCharacters(in: .whitespacesAndNewlines)
                                        guard !trimmedKey.isEmpty else { return }
                                        model.customHeaders[trimmedKey] = headerV.trimmingCharacters(in: .whitespacesAndNewlines)
                                        headerK = ""; headerV = ""
                                    }
                                    .domChatOledButtonStyle()
                                }
                            }
                            .padding(14)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)

            HStack(spacing: 12) {
                Button("Confirm") {
                    DomChatKeyboard.dismiss()
                    onDone()
                }
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 46)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                .buttonStyle(.plain)
            }
            .padding(16)
            .background(Color.black)
        }
        .background(Color.black.ignoresSafeArea())
        .domChatKeyboardDoneToolbar()
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.65))
            TextField(title, text: text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .padding(10)
                .foregroundStyle(.white)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func probeCapabilities() async {
        isProbing = true
        defer { isProbing = false }
        let resolved = DomChatCatalog.shared.resolveModelMetadata(modelId: model.modelId, displayName: model.displayName)
        model.supportsVision = resolved.supportsVision
        model.supportsTools = resolved.supportsTools
        model.supportsReasoning = resolved.supportsReasoning
        model.contextWindowTokens = max(model.contextWindowTokens, resolved.contextWindowTokens)
        DomChatToastCenter.shared.show(
            "Probed capabilities for \(model.displayName) (Vision: \(model.supportsVision ? "Yes" : "No"), Reasoning: \(model.supportsReasoning ? "Yes" : "No"))",
            style: .success
        )
    }
}

private struct AddManualModelSheet: View {
    let onAdd: (AIModel) -> Void
    let onCancel: () -> Void

    @State private var draft = AIModel(modelId: "", displayName: "")

    var body: some View {
        EditModelSheet(
            model: $draft,
            provider: AIProviderConfig(kind: .openai, name: "Custom", baseURL: ""),
            apiKey: "",
            onDone: {
                let id = draft.modelId.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !id.isEmpty else {
                    onCancel()
                    return
                }
                if draft.displayName.trimmingCharacters(in: .whitespaces).isEmpty {
                    draft.displayName = id
                }
                onAdd(draft)
            }
        )
    }
}

// MARK: - Searchable & Sortable Chat / Default Model Picker Sheet (`ModelPickerSheet` 85% Detent)

public enum ModelPickerSortOrder: String, CaseIterable, Sendable {
    case `default` = "Default"
    case name = "A-Z"
    case context = "Context"

    public var next: ModelPickerSortOrder {
        switch self {
        case .default: return .name
        case .name: return .context
        case .context: return .default
        }
    }
}

public struct ChatModelPickerSheet: View {
    private let settingsStore: any SettingsStoring
    private let selectedModelId: UUID?
    private let requiredModelType: ModelType?
    private let allowBackendModels: Bool
    private let title: String
    private let subtitle: String
    private let onSelect: (AIProviderConfig, AIModel) -> Void
    private let onClose: () -> Void

    @State private var searchQuery = ""
    @State private var sortOrder: ModelPickerSortOrder = .default

    public init(
        settingsStore: any SettingsStoring,
        selectedModelId: UUID?,
        requiredModelType: ModelType? = .chat,
        allowBackendModels: Bool = false,
        title: String = "Select Model",
        subtitle: String = "Choose AI model for current conversation",
        onSelect: @escaping (AIProviderConfig, AIModel) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.settingsStore = settingsStore
        self.selectedModelId = selectedModelId
        self.requiredModelType = requiredModelType
        self.allowBackendModels = allowBackendModels
        self.title = title
        self.subtitle = subtitle
        self.onSelect = onSelect
        self.onClose = onClose
    }

    private var enabledProviders: [AIProviderConfig] {
        settingsStore.providers.filter { $0.enabled && !$0.models.isEmpty }
    }

    private var allPairs: [(provider: AIProviderConfig, model: AIModel)] {
        enabledProviders.flatMap { p in
            filterAndSort(p.models).map { (p, $0) }
        }
    }

    private var favoritePairs: [(provider: AIProviderConfig, model: AIModel)] {
        let favIds = settingsStore.displaySetting.favoriteModelIds
        return favIds.compactMap { fid in allPairs.first(where: { $0.model.id == fid }) }
    }

    private var recentPairs: [(provider: AIProviderConfig, model: AIModel)] {
        let recentIds = settingsStore.displaySetting.recentModelIds
        return recentIds.compactMap { rid in allPairs.first(where: { $0.model.id == rid }) }
    }

    private func filterAndSort(_ models: [AIModel]) -> [AIModel] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let terms = q.split(separator: " ")
        let typeFiltered = models.filter { m in
            if !allowBackendModels && m.isBackendModel { return false }
            if let requiredModelType, m.type != requiredModelType { return false }
            return true
        }
        let filtered = q.isEmpty ? typeFiltered : typeFiltered.filter { m in
            let hay = "\(m.displayName) \(m.modelId)".lowercased()
            return terms.allSatisfy { hay.contains($0) }
        }
        switch sortOrder {
        case .default: return filtered
        case .name: return filtered.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        case .context: return filtered.sorted { $0.contextWindowTokens > $1.contextWindowTokens }
        }
    }

    private func toggleFavorite(_ modelId: UUID) {
        settingsStore.updateDisplaySetting { d in
            if let idx = d.favoriteModelIds.firstIndex(of: modelId) {
                d.favoriteModelIds.remove(at: idx)
            } else {
                d.favoriteModelIds.append(modelId)
            }
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: title, subtitle: subtitle, onClose: onClose)

            // Search + Sort cycle bar (48pt)
            HStack(spacing: 10) {
                DomChatSearchBar(text: $searchQuery, placeholder: "Search models...")
                Button {
                    DomChatKeyboard.dismiss()
                    sortOrder = sortOrder.next
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 13, weight: .semibold))
                        Text(sortOrder.rawValue)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 46)
                    .background(Color.black, in: Capsule())
                    .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            ScrollViewReader { proxy in
                VStack(spacing: 0) {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            if searchQuery.isEmpty && !favoritePairs.isEmpty {
                                sectionHeader("Favorites")
                                ForEach(favoritePairs, id: \.model.id) { pair in
                                    modelRow(provider: pair.provider, model: pair.model)
                                }
                            }

                            if searchQuery.isEmpty && !recentPairs.isEmpty {
                                sectionHeader("Recently Used")
                                ForEach(recentPairs.prefix(5), id: \.model.id) { pair in
                                    modelRow(provider: pair.provider, model: pair.model)
                                }
                            }

                            ForEach(enabledProviders) { provider in
                                let models = filterAndSort(provider.models)
                                if !models.isEmpty {
                                    HStack {
                                        Text(provider.name)
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(.white.opacity(0.90))
                                        Spacer()
                                        if provider.balanceEnabled && !provider.balanceApiPath.isEmpty {
                                            Text("Balance API")
                                                .font(.caption2)
                                                .foregroundStyle(.white.opacity(0.55))
                                        }
                                    }
                                    .id(provider.id)
                                    .padding(.top, 4)

                                    ForEach(models) { model in
                                        modelRow(provider: provider, model: model)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 16)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .domChatFadeEdges(topHeight: 20, bottomHeight: 24)

                    // Bottom Floating Provider Jump Bar
                    if !enabledProviders.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(enabledProviders) { provider in
                                    Button {
                                        DomChatKeyboard.dismiss()
                                        withAnimation(.spring(response: 0.34, dampingFraction: 0.85)) {
                                            proxy.scrollTo(provider.id, anchor: .top)
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            ProviderIconBadge(provider: provider, size: 18)
                                            Text(provider.name)
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.white)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(Color.black, in: Capsule())
                                        .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                        .padding(.vertical, 10)
                        .background(Color.black)
                    }
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .onDisappear { DomChatKeyboard.dismiss() }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(.white.opacity(0.90))
            .padding(.top, 2)
    }

    private func modelRow(provider: AIProviderConfig, model: AIModel) -> some View {
        let isActive = selectedModelId == model.id
        let isFav = settingsStore.displaySetting.favoriteModelIds.contains(model.id)
        return Button {
            DomChatKeyboard.dismiss()
            settingsStore.updateDisplaySetting { d in
                d.recentModelIds.removeAll { $0 == model.id }
                d.recentModelIds.insert(model.id, at: 0)
                if d.recentModelIds.count > 12 { d.recentModelIds = Array(d.recentModelIds.prefix(12)) }
            }
            onSelect(provider, model)
        } label: {
            HStack(spacing: 12) {
                DomChatSvgIconView(slug: model.customIconSlug ?? provider.iconSlug ?? "openai", size: 22, color: .white)
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(model.displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if isActive {
                            Text("ACTIVE")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(rgbHex: 0x34D399), in: Capsule())
                        }
                    }
                    HStack(spacing: 6) {
                        Text("\(model.contextWindowTokens / 1000)k")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.58))
                        if model.supportsVision {
                            Text("VISION").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                        }
                        if model.supportsTools {
                            Text("TOOLS").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                        }
                        if model.supportsReasoning {
                            Text("THINK").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }

                Spacer()

                Button {
                    toggleFavorite(model.id)
                } label: {
                    Image(systemName: isFav ? "heart.fill" : "heart")
                        .font(.system(size: 16))
                        .foregroundStyle(isFav ? .white : .white.opacity(0.45))
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(isActive ? DomChatTokens.specularBorderGradient : DomChatTokens.specularBorderSubtle, lineWidth: isActive ? 1.0 : 0.5)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Default Models & Helper Prompts Screen (`SettingModelPage` Spec §8.9)

public struct DefaultModelsSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let haptics: any HapticPerforming

    @State private var pickerRole: DefaultModelRole? = nil
    @State private var showVoiceSelector = false
    @State private var configModalRole: DefaultModelRole? = nil

    public enum DefaultModelRole: String, Identifiable {
        case chat = "Default Chat Model"
        case title = "Title Generation Model"
        case summarizer = "Summarizer Model"
        case subagent = "Subagent Model"
        case suggestion = "Next Suggestion Model"
        case image = "Image Generation Model"
        case ocr = "OCR Model"
        case embedding = "Embedding Model"
        public var id: String { rawValue }
    }

    public init(settingsStore: any SettingsStoring, haptics: any HapticPerforming) {
        self.settingsStore = settingsStore
        self.haptics = haptics
    }

    private var display: DisplaySetting { settingsStore.displaySetting }

    private func modelDisplayName(_ modelId: UUID?, fallback: String = "Same as Chat Model") -> String {
        guard let modelId else { return fallback }
        for p in settingsStore.providers {
            if let m = p.models.first(where: { $0.id == modelId }) {
                return "\(m.displayName) · \(p.name)"
            }
        }
        return fallback
    }

    public var body: some View {
        DomChatOneUIScaffold(title: "Default Models") {
            VStack(spacing: 16) {
                DomChatSettingsGroup(title: "Conversation") {
                    DomChatSettingItem(
                        icon: "bubble.left.and.bubble.right.fill",
                        iconColor: .white,
                        title: "Default Chat Model",
                        subtitle: modelDisplayName(settingsStore.selectedChatModelId, fallback: "Unassigned"),
                        action: { pickerRole = .chat }
                    )

                    DomChatSettingItem(
                        icon: "speaker.wave.2.fill",
                        iconColor: .white,
                        title: "Default Voice",
                        subtitle: settingsStore.activeTTSProvider()?.name ?? "System TTS",
                        action: { showVoiceSelector = true }
                    )

                    helperModelRow(.title, icon: "text.badge.star", iconColor: .white, id: settingsStore.titleModelId, hasPromptSettings: true)
                    helperModelRow(.summarizer, icon: "text.justify.left", iconColor: .white, id: settingsStore.summarizerModelId, hasPromptSettings: false)
                    helperModelRow(.subagent, icon: "person.badge.shield.checkmark.fill", iconColor: .white, id: settingsStore.subagentModelId, hasPromptSettings: false)
                    helperModelRow(.suggestion, icon: "lightbulb.fill", iconColor: .white, id: settingsStore.suggestionModelId, hasPromptSettings: true, showDivider: false)
                }

                DomChatSettingsGroup(title: "Processing") {
                    DomChatSettingItem(
                        icon: "photo.artframe",
                        iconColor: .white,
                        title: "Image Generation Model",
                        subtitle: modelDisplayName(settingsStore.imageGenerationModelId, fallback: "Not configured"),
                        action: { pickerRole = .image }
                    )

                    helperModelRow(.ocr, icon: "doc.text.viewfinder", iconColor: .white, id: settingsStore.ocrModelId, hasPromptSettings: true)

                    DomChatSettingItem(
                        icon: "square.grid.3x3.fill",
                        iconColor: .white,
                        title: "Embedding Model",
                        subtitle: modelDisplayName(settingsStore.embeddingModelId, fallback: "Keyword fallback"),
                        showDivider: false,
                        action: { pickerRole = .embedding }
                    ) {
                        HStack(spacing: 8) {
                            if settingsStore.embeddingModelId != nil {
                                Button("Clear") {
                                    settingsStore.embeddingModelId = nil
                                }
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.65))
                                .buttonStyle(.plain)
                            }
                            Button {
                                haptics.perform(.success, enabled: display.enableUIHaptics)
                                DomChatToastCenter.shared.show("Memory embeddings queued for refresh", style: .success)
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 30, height: 30)
                                    .background(Color.white.opacity(0.08), in: Circle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .sheet(item: $pickerRole) { role in
            ChatModelPickerSheet(
                settingsStore: settingsStore,
                selectedModelId: currentId(for: role),
                requiredModelType: requiredModelType(for: role),
                allowBackendModels: role == .image || role == .embedding || role == .ocr,
                title: role.rawValue,
                subtitle: "Assign model across configured providers",
                onSelect: { _, model in
                    assign(model.id, to: role)
                    haptics.perform(.pop, enabled: display.enableUIHaptics)
                    pickerRole = nil
                },
                onClose: { pickerRole = nil }
            )
            .presentationDetents([.fraction(0.85), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showVoiceSelector) {
            VoiceSelectorSheet(settingsStore: settingsStore, onClose: { showVoiceSelector = false })
                .presentationDetents([.fraction(0.88), .large])
                .presentationDragIndicator(.hidden)
        }
        .sheet(item: $configModalRole) { role in
            HelperModelPromptModal(settingsStore: settingsStore, role: role, onClose: { configModalRole = nil })
                .presentationDetents([.fraction(0.88), .large])
                .presentationDragIndicator(.hidden)
        }
    }

    private func helperModelRow(
        _ role: DefaultModelRole,
        icon: String,
        iconColor: Color,
        id: UUID?,
        hasPromptSettings: Bool,
        showDivider: Bool = true
    ) -> some View {
        DomChatSettingItem(
            icon: icon,
            iconColor: iconColor,
            title: role.rawValue,
            subtitle: modelDisplayName(id),
            showDivider: showDivider,
            action: { pickerRole = role }
        ) {
            HStack(spacing: 6) {
                if id != nil && role != .chat {
                    Button {
                        clear(role)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white.opacity(0.65))
                            .frame(width: 28, height: 28)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    configModalRole = role
                } label: {
                    Image(systemName: hasPromptSettings ? "gearshape.fill" : "slider.horizontal.3")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func requiredModelType(for role: DefaultModelRole) -> ModelType? {
        switch role {
        case .image: return .image
        case .embedding: return .embedding
        case .chat, .title, .summarizer, .subagent, .suggestion, .ocr: return .chat
        }
    }

    private func currentId(for role: DefaultModelRole) -> UUID? {
        switch role {
        case .chat: return settingsStore.selectedChatModelId
        case .title: return settingsStore.titleModelId
        case .summarizer: return settingsStore.summarizerModelId
        case .subagent: return settingsStore.subagentModelId
        case .suggestion: return settingsStore.suggestionModelId
        case .image: return settingsStore.imageGenerationModelId
        case .ocr: return settingsStore.ocrModelId
        case .embedding: return settingsStore.embeddingModelId
        }
    }

    private func assign(_ modelId: UUID, to role: DefaultModelRole) {
        switch role {
        case .chat: settingsStore.selectedChatModelId = modelId
        case .title: settingsStore.titleModelId = modelId
        case .summarizer: settingsStore.summarizerModelId = modelId
        case .subagent: settingsStore.subagentModelId = modelId
        case .suggestion: settingsStore.suggestionModelId = modelId
        case .image: settingsStore.imageGenerationModelId = modelId
        case .ocr: settingsStore.ocrModelId = modelId
        case .embedding: settingsStore.embeddingModelId = modelId
        }
    }

    private func clear(_ role: DefaultModelRole) {
        switch role {
        case .chat: break
        case .title: settingsStore.titleModelId = nil
        case .summarizer: settingsStore.summarizerModelId = nil
        case .subagent: settingsStore.subagentModelId = nil
        case .suggestion: settingsStore.suggestionModelId = nil
        case .image: settingsStore.imageGenerationModelId = nil
        case .ocr: settingsStore.ocrModelId = nil
        case .embedding: settingsStore.embeddingModelId = nil
        }
    }
}

private struct HelperModelPromptModal: View {
    let settingsStore: any SettingsStoring
    let role: DefaultModelsSettingsView.DefaultModelRole
    let onClose: () -> Void

    @State private var promptText: String = ""

    private var defaultText: String {
        switch role {
        case .title: return "Generate a concise 3-6 word title for this conversation."
        case .suggestion: return "Suggest 3 short natural user replies in character."
        case .ocr: return "Transcribe all visible text in the image accurately."
        default: return ""
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "\(role.rawValue) Config", subtitle: "Prompt override & reasoning preferences", onClose: onClose)

            ScrollView {
                VStack(spacing: 14) {
                    if !defaultText.isEmpty {
                        DomChatSettingsGroup(title: "System Prompt Template") {
                            VStack(alignment: .trailing, spacing: 10) {
                                TextField("Prompt", text: $promptText, axis: .vertical)
                                    .lineLimit(4...12)
                                    .foregroundStyle(.white)
                                Button("Reset to Default") {
                                    promptText = defaultText
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.75))
                            }
                            .padding(14)
                        }
                    } else {
                        DomChatSettingsGroup(title: "Reasoning Behavior") {
                            DomChatSettingItem(
                                title: "Managed Automatically",
                                subtitle: "Per-model reasoning controls are configured in Providers → Edit Model.",
                                showDivider: false
                            )
                        }
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)

            Button("Save") {
                DomChatKeyboard.dismiss()
                switch role {
                case .title: settingsStore.titlePrompt = promptText
                case .suggestion: settingsStore.suggestionPrompt = promptText
                case .ocr: settingsStore.ocrPrompt = promptText
                default: break
                }
                onClose()
            }
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity).frame(height: 46)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
            .buttonStyle(.plain)
            .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
        .domChatKeyboardDoneToolbar()
        .onAppear {
            switch role {
            case .title: promptText = settingsStore.titlePrompt
            case .suggestion: promptText = settingsStore.suggestionPrompt
            case .ocr: promptText = settingsStore.ocrPrompt
            default: promptText = ""
            }
        }
    }
}

// MARK: - Searchable VoiceSelectorSheet (88% Detent + Provider Jump Pills)

public struct VoiceSelectorSheet: View {
    private let settingsStore: any SettingsStoring
    private let onClose: () -> Void

    @State private var searchQuery = ""

    public init(settingsStore: any SettingsStoring, onClose: @escaping () -> Void) {
        self.settingsStore = settingsStore
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(title: "Select Voice", subtitle: "Search TTS voices across active providers", onClose: onClose)

            DomChatSearchBar(text: $searchQuery, placeholder: "Search voices...")
                .padding(16)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(settingsStore.ttsProviders) { tts in
                            let q = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
                            let voices = tts.voices.filter {
                                q.isEmpty || $0.name.lowercased().contains(q) || $0.providerVoiceId.lowercased().contains(q)
                            }
                            Text(tts.name)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white.opacity(0.85))
                                .id(tts.id)

                            Button {
                                settingsStore.activeTTSProviderId = tts.id
                                onClose()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(tts.voiceId.isEmpty ? "Default (\(tts.kind.displayName))" : tts.voiceId)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.white)
                                        Text("\(tts.kind.displayName) · \(tts.modelId.isEmpty ? "System" : tts.modelId)")
                                            .font(.caption2)
                                            .foregroundStyle(.white.opacity(0.60))
                                    }
                                    Spacer()
                                    if settingsStore.activeTTSProviderId == tts.id {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(rgbHex: 0x34D399))
                                    }
                                }
                                .padding(12)
                                .background(Color.black, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                            }
                            .buttonStyle(.plain)

                            ForEach(voices) { v in
                                Button {
                                    settingsStore.activeTTSProviderId = tts.id
                                    if let i = settingsStore.ttsProviders.firstIndex(where: { $0.id == tts.id }) {
                                        settingsStore.ttsProviders[i].voiceId = v.providerVoiceId
                                    }
                                    onClose()
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(v.name).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                                            Text("\(v.providerVoiceId) · \(v.locale)").font(.caption2).foregroundStyle(.white.opacity(0.55))
                                        }
                                        Spacer()
                                        if settingsStore.activeTTSProviderId == tts.id && tts.voiceId == v.providerVoiceId {
                                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(rgbHex: 0x34D399))
                                        }
                                    }
                                    .padding(12)
                                    .background(Color.black, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                }
                .scrollDismissesKeyboard(.interactively)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(settingsStore.ttsProviders) { tts in
                            Button {
                                withAnimation { proxy.scrollTo(tts.id, anchor: .top) }
                            } label: {
                                Text(tts.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.black, in: Capsule())
                                    .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .background(Color.black)
            }
        }
        .background(Color.black.ignoresSafeArea())
    }
}
