import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import UserNotifications
import DomChatContracts
import DomChatDesignSystem

public enum AppScreenRoute: Hashable, Sendable {
    case settings
    case displaySettings
    case fontsSettings
    case chatsSettings
    case allChats
    case contextBudget
    case rpOptimizations
    case promptInjections
    case providersSettings
    case defaultModels
    case presetsSettings
    case lorebooks
    case lorebookDetail(UUID)
    case personas
    case assistantsAndPersonas
    case localCharacterHub
    case characterHub
    case assistantDetail(UUID)
    case assistantMemory(UUID)
    case ttsSettings
    case stats
    case imagine
    case backup
    case storageCache
    case about
}

public struct DomChatRootView: View {
    private let container: any AppContainerProtocol
    private let initialRoute: AppScreenRoute?
    private let initialDrawerOpen: Bool

    @State private var navPath: [AppScreenRoute] = []
    @State private var isDrawerOpen: Bool = false
    @State private var drawerDragOffset: CGFloat = 0
    @State private var drawerGestureActive: Bool = false
    @State private var showAssistantPicker: Bool = false
    @State private var showOnboarding: Bool = false
    private let drawerWidth: CGFloat = 320

    public init(
        container: any AppContainerProtocol,
        initialRoute: AppScreenRoute? = nil,
        initialDrawerOpen: Bool = false
    ) {
        self.container = container
        self.initialRoute = initialRoute
        self.initialDrawerOpen = initialDrawerOpen
        self._showOnboarding = State(initialValue: !container.settingsStore.hasCompletedOnboarding)
        self._isDrawerOpen = State(initialValue: initialDrawerOpen)
        self._navPath = State(initialValue: initialRoute.map { [$0] } ?? [])
    }

    @Environment(\.colorScheme) private var systemColorScheme
    private var display: DisplaySetting { container.settingsStore.displaySetting }
    private var isDarkEffective: Bool {
        switch display.colorScheme {
        case .light: return false
        case .dark: return true
        case .system: return systemColorScheme == .dark
        }
    }
    private var palette: DomChatThemePalette {
        DomChatThemePalette.resolve(
            id: display.themeId,
            dark: isDarkEffective,
            isOled: display.uiSurfaceTier == .oled
        )
    }

    public var body: some View {
        let drawerOpenOffset: CGFloat = isDrawerOpen ? 0 : -drawerWidth
        let effectiveDrawerX = min(0, max(-drawerWidth, drawerOpenOffset + drawerDragOffset))
        let drawerProgress = max(0, min(1, 1.0 + (effectiveDrawerX / drawerWidth)))
        let drawerVisible = isDrawerOpen || drawerGestureActive || drawerProgress > 0.005

        ZStack {
            NavigationStack(path: $navPath) {
                ZStack(alignment: .leading) {
                    ChatScreen(
                        settingsStore: container.settingsStore,
                        chatService: container.chatService,
                        speechSynthesizer: container.speechSynthesizer,
                        keychain: container.keychain,
                        haptics: container.haptics,
                        palette: palette,
                        onOpenDrawer: {
                            DomChatKeyboard.dismiss()
                            container.haptics.perform(.pop, enabled: display.enableUIHaptics)
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                                isDrawerOpen = true
                                drawerDragOffset = 0
                            }
                        },
                        onOpenPresets: {
                            DomChatKeyboard.dismiss()
                            navPath.append(.presetsSettings)
                        },
                        onOpenAssistantPicker: {
                            DomChatKeyboard.dismiss()
                            showAssistantPicker = true
                        },
                        onOpenPersonas: { navPath.append(.personas) },
                        onOpenLorebook: { id in navPath.append(.lorebookDetail(id)) },
                        onOpenMemory: { aid in navPath.append(.assistantMemory(aid)) },
                        onEditAssistant: { aid in navPath.append(.assistantDetail(aid)) },
                        onOpenContextBudget: { navPath.append(.contextBudget) }
                    )
                    .offset(x: drawerProgress * 20)

                    // Full-height left-edge scrub zone for smooth interactive drawer opening
                    if !isDrawerOpen {
                        Color.clear
                            .frame(width: 24)
                            .frame(maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 8, coordinateSpace: .global)
                                    .onChanged { value in
                                        guard value.translation.width > 0 else { return }
                                        if !drawerGestureActive {
                                            DomChatKeyboard.dismiss()
                                            drawerGestureActive = true
                                            container.haptics.perform(.dragStart, enabled: display.enableUIHaptics)
                                        }
                                        drawerDragOffset = min(drawerWidth, max(0, value.translation.width))
                                    }
                                    .onEnded { value in
                                        let shouldOpen = value.translation.width > 72 || value.predictedEndTranslation.width > drawerWidth * 0.55
                                        drawerGestureActive = false
                                        container.haptics.perform(shouldOpen ? .pop : .dragEnd, enabled: display.enableUIHaptics)
                                        withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                                            isDrawerOpen = shouldOpen
                                            drawerDragOffset = 0
                                        }
                                    }
                            )
                    }

                    if drawerVisible {
                        Color.black.opacity(0.55 * drawerProgress)
                            .ignoresSafeArea()
                            .onTapGesture {
                                DomChatKeyboard.dismiss()
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                    isDrawerOpen = false
                                    drawerDragOffset = 0
                                }
                            }

                        SideDrawerView(
                            settingsStore: container.settingsStore,
                            chatService: container.chatService,
                            haptics: container.haptics,
                            palette: palette,
                            onNavigate: { dest in
                                DomChatKeyboard.dismiss()
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                    isDrawerOpen = false
                                    drawerDragOffset = 0
                                }
                                switch dest {
                                case .home:
                                    Task {
                                        _ = await container.chatService.createNewConversation(
                                            assistantId: DomChatDefaults.defaultAssistantID
                                        )
                                    }
                                case .imagine:
                                    navPath.append(.imagine)
                                case .stats:
                                    navPath.append(.stats)
                                case .janitorHub:
                                    navPath.append(.characterHub)
                                case .characterHub:
                                    navPath.append(.localCharacterHub)
                                case .characters:
                                    navPath.append(.localCharacterHub)
                                case .settings:
                                    navPath.append(.settings)
                                }
                            },
                            onOpenAssistantPicker: {
                                DomChatKeyboard.dismiss()
                                showAssistantPicker = true
                            },
                            onClose: {
                                DomChatKeyboard.dismiss()
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                    isDrawerOpen = false
                                    drawerDragOffset = 0
                                }
                            }
                        )
                        .frame(width: drawerWidth)
                        .offset(x: effectiveDrawerX)
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 12, coordinateSpace: .global)
                                .onChanged { value in
                                    guard abs(value.translation.width) > abs(value.translation.height) * 1.15 else { return }
                                    if value.translation.width < 0 {
                                        drawerGestureActive = true
                                        drawerDragOffset = max(-drawerWidth, value.translation.width)
                                    }
                                }
                                .onEnded { value in
                                    guard drawerGestureActive else { return }
                                    let shouldClose = value.translation.width < -64 || value.predictedEndTranslation.width < -drawerWidth * 0.45
                                    drawerGestureActive = false
                                    container.haptics.perform(shouldClose ? .dragEnd : .pop, enabled: display.enableUIHaptics)
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                        isDrawerOpen = !shouldClose
                                        drawerDragOffset = 0
                                    }
                                }
                        )
                    }
                }
                .navigationDestination(for: AppScreenRoute.self) { route in
                    switch route {
                    case .settings:
                        SettingsHubView(
                            settingsStore: container.settingsStore,
                            keychain: container.keychain,
                            haptics: container.haptics,
                            onSelectRoute: { navPath.append($0) }
                        )
                    case .displaySettings:
                        DisplaySettingsView(settingsStore: container.settingsStore, haptics: container.haptics)
                    case .fontsSettings:
                        FontsAndTypographyView(settingsStore: container.settingsStore, haptics: container.haptics)
                    case .chatsSettings:
                        ChatsSettingsView(settingsStore: container.settingsStore, haptics: container.haptics)
                    case .allChats:
                        AllChatsHistoryView(
                            settingsStore: container.settingsStore,
                            chatService: container.chatService,
                            haptics: container.haptics,
                            onOpenChat: { navPath.removeAll() }
                        )
                    case .contextBudget:
                        ContextBudgetSettingsView(settingsStore: container.settingsStore)
                    case .rpOptimizations:
                        RpOptimizationsSettingsView(settingsStore: container.settingsStore)
                    case .promptInjections:
                        PromptInjectionsSettingsView(settingsStore: container.settingsStore)
                    case .presetsSettings:
                        PresetsSettingsView(
                            settingsStore: container.settingsStore,
                            presetCodec: container.presetCodec,
                            regexCodec: container.regexCodec,
                            haptics: container.haptics
                        )
                    case .providersSettings:
                        ProvidersSettingsView(
                            settingsStore: container.settingsStore,
                            aiClient: container.aiClient,
                            keychain: container.keychain,
                            speechSynthesizer: container.speechSynthesizer,
                            haptics: container.haptics
                        )
                    case .defaultModels:
                        DefaultModelsSettingsView(settingsStore: container.settingsStore, haptics: container.haptics)
                    case .lorebooks:
                        LorebooksView(
                            settingsStore: container.settingsStore,
                            lorebookCodec: container.lorebookCodec,
                            haptics: container.haptics
                        )
                    case .lorebookDetail(let id):
                        LorebooksView(
                            settingsStore: container.settingsStore,
                            lorebookCodec: container.lorebookCodec,
                            haptics: container.haptics,
                            initialLorebookId: id
                        )
                    case .personas:
                        PersonasSettingsView(settingsStore: container.settingsStore, haptics: container.haptics)
                    case .assistantsAndPersonas, .localCharacterHub:
                        LocalCharacterHubView(
                            settingsStore: container.settingsStore,
                            chatService: container.chatService,
                            cardCodec: container.characterCardCodec,
                            haptics: container.haptics,
                            onSelectAssistantEdit: { aid in navPath.append(.assistantDetail(aid)) },
                            onStartChat: { navPath.removeAll() }
                        )
                    case .characterHub:
                        CharacterHubView(
                            hubClient: container.characterHub,
                            settingsStore: container.settingsStore,
                            chatService: container.chatService,
                            haptics: container.haptics,
                            onImportedAndStartChat: { navPath.removeAll() }
                        )
                    case .assistantDetail(let aid):
                        if let assistant = container.settingsStore.assistants.first(where: { $0.id == aid }) {
                            CharacterDetailEditorView(
                                assistant: Binding(
                                    get: { container.settingsStore.assistants.first(where: { $0.id == aid }) ?? assistant },
                                    set: { updated in
                                        if let i = container.settingsStore.assistants.firstIndex(where: { $0.id == aid }) {
                                            container.settingsStore.assistants[i] = updated
                                        }
                                    }
                                ),
                                settingsStore: container.settingsStore,
                                cardCodec: container.characterCardCodec,
                                memoryManager: container.memoryManager,
                                onStartChat: {
                                    Task {
                                        _ = await container.chatService.createNewConversation(assistantId: aid)
                                        navPath.removeAll()
                                    }
                                }
                            )
                        }
                    case .assistantMemory(let aid):
                        if let assistant = container.settingsStore.assistants.first(where: { $0.id == aid }) {
                            MemorySettingsView(
                                assistant: assistant,
                                memoryManager: container.memoryManager,
                                settingsStore: container.settingsStore,
                                onToggleMemory: { val in
                                    if let i = container.settingsStore.assistants.firstIndex(where: { $0.id == aid }) {
                                        container.settingsStore.assistants[i].enableMemory = val
                                    }
                                },
                                onSelectMemoryMode: { mode in
                                    if let i = container.settingsStore.assistants.firstIndex(where: { $0.id == aid }) {
                                        container.settingsStore.assistants[i].memoryMode = mode
                                    }
                                }
                            )
                        }
                    case .ttsSettings:
                        TTSSettingsView(
                            settingsStore: container.settingsStore,
                            keychain: container.keychain,
                            speechSynthesizer: container.speechSynthesizer
                        )
                    case .stats:
                        StatsDashboardView(statsProvider: container.statsProvider, display: display)
                    case .imagine:
                        ImagineGalleryView(
                            settingsStore: container.settingsStore,
                            keychain: container.keychain,
                            imageGenerator: container.imageGenerator,
                            haptics: container.haptics
                        )
                    case .backup:
                        BackupImportView(
                            backupImporter: container.backupImporter,
                            settingsStore: container.settingsStore,
                            haptics: container.haptics,
                            hapticsEnabled: display.enableUIHaptics
                        )
                    case .storageCache:
                        StorageCacheView(
                            backupImporter: container.backupImporter,
                            settingsStore: container.settingsStore,
                            haptics: container.haptics,
                            hapticsEnabled: display.enableUIHaptics
                        )
                    case .about:
                        AboutSettingsView(
                            settingsStore: container.settingsStore,
                            onReplayOnboarding: { showOnboarding = true }
                        )
                    }
                }
            }

            DomChatToastOverlay()

            if !ProcessInfo.processInfo.arguments.contains("--seed-demo") {
                SplashRevealOverlay()
            }
        }
        .sheet(isPresented: $showAssistantPicker) {
            AssistantPickerSheet(
                settingsStore: container.settingsStore,
                chatService: container.chatService,
                haptics: container.haptics,
                onEditAssistant: { aid in
                    showAssistantPicker = false
                    navPath.append(.assistantDetail(aid))
                },
                onDismiss: { showAssistantPicker = false }
            )
            .presentationDetents([.fraction(0.58), .large])
            .presentationDragIndicator(.hidden)
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView(
                settingsStore: container.settingsStore,
                keychain: container.keychain,
                haptics: container.haptics,
                onComplete: { showOnboarding = false }
            )
        }
        .task {
            await container.chatService.loadInitialConversation(
                createNewOnStart: container.settingsStore.createNewConversationOnStart
            )
            await container.chatService.checkSpontaneousMessages()
        }
        .environment(\.domChatPalette, palette)
        .environment(\.domChatAnimationSpeed, display.animationSpeedMultiplier)
        .environment(\.domChatHapticsEnabled, display.enableUIHaptics)
        .preferredColorScheme(
            display.colorScheme == .light ? .light : (display.colorScheme == .dark ? .dark : nil)
        )
    }
}

// MARK: - Searchable OLED Settings Hub (`SettingPage.kt`, Exact 5 Categories, Spec §8.1)

public struct SettingsHubView: View {
    private let settingsStore: any SettingsStoring
    private let keychain: (any KeychainStoring)?
    private let haptics: any HapticPerforming
    private let onSelectRoute: (AppScreenRoute) -> Void

    @Environment(\.domChatPalette) private var palette
    @State private var searchQuery = ""

    public init(
        settingsStore: any SettingsStoring,
        keychain: (any KeychainStoring)? = nil,
        haptics: any HapticPerforming,
        onSelectRoute: @escaping (AppScreenRoute) -> Void
    ) {
        self.settingsStore = settingsStore
        self.keychain = keychain
        self.haptics = haptics
        self.onSelectRoute = onSelectRoute
    }

    private var display: DisplaySetting { settingsStore.displaySetting }

    // Android parity: warn only when no enabled provider has models configured (don't false-positive keyless local servers)
    private var needsProviderWarning: Bool {
        settingsStore.providers.filter { $0.enabled && !$0.models.isEmpty }.isEmpty
    }

    private func plural(_ n: Int, _ singular: String, _ pluralForm: String? = nil) -> String {
        n == 1 ? "1 \(singular)" : "\(n) \(pluralForm ?? "\(singular)s")"
    }

    private struct HubRowSpec: Identifiable {
        let id: String
        let icon: String
        let svgSlug: String?
        let title: String
        let subtitle: String
        let keywords: String
        let route: AppScreenRoute

        init(id: String, icon: String, svgSlug: String? = nil, title: String, subtitle: String, keywords: String, route: AppScreenRoute) {
            self.id = id
            self.icon = icon
            self.svgSlug = svgSlug
            self.title = title
            self.subtitle = subtitle
            self.keywords = keywords
            self.route = route
        }
    }

    private var categories: [(title: String, rows: [HubRowSpec])] {
        let ver = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.1.1"
        let build = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "48"
        let charCount = settingsStore.assistants.filter { !$0.isDeleted }.count
        let activeProvCount = settingsStore.providers.filter(\.enabled).count
        let windowK = max(1, display.contextBudgetConfig.maxContextTokens / 1024)

        var rpRows: [HubRowSpec] = [
            HubRowSpec(id: "personas", icon: "person.crop.circle", title: "Personas", subtitle: plural(settingsStore.personas.count, "persona"), keywords: "player identity", route: .personas)
        ]
        if display.enableJanitorHub {
            rpRows.append(HubRowSpec(id: "janitor", icon: "globe", svgSlug: "janitorai", title: "JanitorAI Hub", subtitle: "Browse community bots & creators", keywords: "browse creators bots janitor", route: .characterHub))
        }
        rpRows.append(contentsOf: [
            HubRowSpec(id: "chars", icon: "person.2", title: "Character Hub", subtitle: plural(charCount, "character"), keywords: "local library cards", route: .localCharacterHub),
            HubRowSpec(id: "lore", icon: "book.closed", title: "Lorebooks & World Info", subtitle: plural(settingsStore.lorebooks.count, "lorebook"), keywords: "entries world info", route: .lorebooks),
            HubRowSpec(id: "rp", icon: "paintbrush.pointed", title: "Text Styling & Dialogue Rules", subtitle: "\(plural(display.rpStyleRules.count, "rule")) · Prefill & Prompts", keywords: "highlight rp colors", route: .rpOptimizations),
            HubRowSpec(id: "presets", icon: "slider.horizontal.3", title: "Prompt Injections & Presets", subtitle: "\(plural(settingsStore.chatPresets.count, "preset")) · \(settingsStore.globalRegexes.count) global regex", keywords: "sillytavern regex prompts", route: .presetsSettings),
        ])

        return [
            ("Roleplay & Characters", rpRows),
            ("Visuals & Atmosphere", [
                HubRowSpec(id: "display", icon: "sparkles.rectangle.stack", title: "Display, Themes & Glass", subtitle: "\(display.uiSurfaceTier.displayName) · Optics & Wallpaper", keywords: "oled liquid glass wallpaper theme", route: .displaySettings),
                HubRowSpec(id: "fonts", icon: "textformat.size", title: "Fonts & Typography", subtitle: display.useSystemFont ? "System Font" : (display.customFontName ?? "Custom Font"), keywords: "ttf size spacing font", route: .fontsSettings),
                HubRowSpec(id: "chats", icon: "bubble.left.and.bubble.right", title: "Chat Layout & Motion", subtitle: "\(display.chatMessageStyle.displayName) · Jumper & Streaming", keywords: "interface streaming jumper", route: .chatsSettings),
            ]),
            ("AI Models & Endpoints", [
                HubRowSpec(id: "providers", icon: "cpu", title: "Model Providers & API Keys", subtitle: "\(activeProvCount) active · NanoGPT & 62 presets · TTS", keywords: "nanogpt openrouter tts key provider", route: .providersSettings),
                HubRowSpec(id: "defaults", icon: "dial.high", title: "Default Models & Catalog", subtitle: settingsStore.activeModel()?.model.displayName ?? "Assign role models", keywords: "title summarizer ocr voice embedding", route: .defaultModels),
                HubRowSpec(id: "budget", icon: "gauge.with.needle", title: "Context & Token Budget", subtitle: "\(windowK)k window · Compaction", keywords: "window compaction tokens", route: .contextBudget),
            ]),
            ("Data & Storage", [
                HubRowSpec(id: "allchats", icon: "tray.full", title: "All Chats & History", subtitle: "Browse, search, pin & export conversations", keywords: "search import batch history", route: .allChats),
                HubRowSpec(id: "backup", icon: "archivebox", title: "Backup and Restore", subtitle: "Export and restore chats, characters, and settings", keywords: "backup sync restore export import zip", route: .backup),
                HubRowSpec(id: "storage", icon: "internaldrive", title: "Storage & Cache", subtitle: "Manage local database, image cache, and files", keywords: "storage cache clear images database disk", route: .storageCache),
            ]),
            ("System & About", [
                HubRowSpec(id: "about", icon: "info.circle", title: "About Domchat", subtitle: "Version \(ver) (\(build))", keywords: "version update onboarding github", route: .about),
            ]),
        ]
    }

    private func rowMatches(_ row: HubRowSpec, categoryTitle: String, query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        return row.title.lowercased().contains(q)
            || row.subtitle.lowercased().contains(q)
            || row.keywords.lowercased().contains(q)
            || categoryTitle.lowercased().contains(q)
    }

    public var body: some View {
        let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let isSearching = !trimmedQuery.isEmpty
        let flatMatches = categories.flatMap { cat in
            cat.rows.filter { rowMatches($0, categoryTitle: cat.title, query: trimmedQuery) }
        }

        DomChatOneUIScaffold(title: "Settings", bottomChinHeight: 72) {
            VStack(spacing: 16) {
                DomChatSearchBar(text: $searchQuery, placeholder: "Search settings, models, personas...")
                    .padding(.horizontal, 16)

                if needsProviderWarning {
                    Button {
                        DomChatKeyboard.dismiss()
                        onSelectRoute(.providersSettings)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.title3)
                                .foregroundStyle(Color(rgbHex: 0xFF453A))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Please configure API")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(palette.onSurface)
                                Text("Add a provider and model (NanoGPT, OpenRouter, Ollama, etc.).")
                                    .font(.caption)
                                    .foregroundStyle(palette.onSurfaceVariant)
                            }
                            Spacer()
                        }
                        .padding(14)
                        .background(Color(rgbHex: 0xFF453A).opacity(0.14), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(rgbHex: 0xFF453A).opacity(0.40), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                }

                if isSearching {
                    if flatMatches.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.title2)
                                .foregroundStyle(palette.onSurfaceVariant.opacity(0.6))
                            Text("No Matching Settings")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.onSurface)
                            Text("Try searching for \"glass\", \"lorebook\", or \"API\".")
                                .font(.caption)
                                .foregroundStyle(palette.onSurfaceVariant)
                        }
                        .padding(28)
                    } else {
                        DomChatSettingsGroup(title: "Search Results (\(flatMatches.count))", cornerRadius: 16) {
                            ForEach(Array(flatMatches.enumerated()), id: \.element.id) { idx, row in
                                navRow(icon: row.icon, svgSlug: row.svgSlug, title: row.title, subtitle: row.subtitle, route: row.route)
                                    .domChatEntrance(index: idx, key: "settings-search-\(row.id)")
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                } else {
                    ForEach(Array(categories.enumerated()), id: \.element.title) { catIdx, cat in
                        DomChatSettingsGroup(title: cat.title, cornerRadius: 16) {
                            ForEach(Array(cat.rows.enumerated()), id: \.element.id) { rowIdx, row in
                                navRow(icon: row.icon, svgSlug: row.svgSlug, title: row.title, subtitle: row.subtitle, route: row.route)
                                    .domChatEntrance(index: catIdx * 3 + rowIdx, key: "settings-\(row.id)")
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
        }
    }

    private func navRow(icon: String, svgSlug: String? = nil, title: String, subtitle: String, route: AppScreenRoute) -> some View {
        DomChatSettingItem(
            icon: svgSlug == nil ? icon : nil,
            svgSlug: svgSlug,
            iconColor: .white,
            title: title,
            subtitle: subtitle,
            showDivider: false,
            action: {
                haptics.perform(.pop, enabled: display.enableUIHaptics)
                onSelectRoute(route)
            }
        ) {
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.42))
        }
    }
}

// MARK: - Assistant Picker Sheet (`55%` Height, Spec §4.8.B)

private struct AssistantPickerSheet: View {
    let settingsStore: any SettingsStoring
    let chatService: any ChatServiceProtocol
    let haptics: any HapticPerforming
    var onEditAssistant: ((UUID) -> Void)? = nil
    let onDismiss: () -> Void

    @State private var searchQuery = ""
    @State private var selectedTag: String? = nil
    @State private var switchingId: UUID? = nil

    private var distinctTags: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for a in settingsStore.assistants where !a.isDeleted {
            for t in a.tags where !t.isEmpty && seen.insert(t).inserted {
                out.append(t)
            }
        }
        return out.sorted()
    }

    private var assistants: [AssistantProfile] {
        let q = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
        let base = settingsStore.assistants.filter { !$0.isDeleted }
        let byTag = selectedTag == nil ? base : base.filter { $0.tags.contains(selectedTag!) }
        guard !q.isEmpty else { return byTag }
        return byTag.filter { $0.effectiveDisplayName.lowercased().contains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(
                title: "Choose Character",
                subtitle: assistants.count == 1 ? "1 character" : "\(assistants.count) characters",
                onClose: onDismiss
            )
            DomChatSearchBar(text: $searchQuery, placeholder: "Search characters...")
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 8)
            if !distinctTags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(distinctTags, id: \.self) { tag in
                            let sel = selectedTag == tag
                            Button {
                                selectedTag = sel ? nil : tag
                            } label: {
                                Text(tag.replacingOccurrences(of: "_", with: " "))
                                    .font(.caption2.weight(sel ? .bold : .medium))
                                    .foregroundStyle(.white.opacity(sel ? 1.0 : 0.72))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 5)
                                    .background(Color.black, in: Capsule())
                                    .overlay(
                                        Capsule().strokeBorder(
                                            sel ? AnyShapeStyle(Color.white.opacity(0.28)) : AnyShapeStyle(DomChatTokens.specularBorderSubtle),
                                            lineWidth: sel ? 0.65 : 0.5
                                        )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
                .domChatHorizontalFadeEdges(width: 24)
            }
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Array(assistants.enumerated()), id: \.element.id) { idx, assistant in
                        let isSelected = chatService.activeConversation.assistantId == assistant.id
                        let isSwitching = switchingId == assistant.id
                        let topR: CGFloat = isSelected ? 28 : (idx == 0 ? 24 : 10)
                        let botR: CGFloat = isSelected ? 28 : (idx == assistants.count - 1 ? 24 : 10)
                        let rowShape = UnevenRoundedRectangle(
                            topLeadingRadius: topR,
                            bottomLeadingRadius: botR,
                            bottomTrailingRadius: botR,
                            topTrailingRadius: topR,
                            style: .continuous
                        )
                        Button {
                            guard switchingId == nil else { return }
                            DomChatKeyboard.dismiss()
                            haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                            switchingId = assistant.id
                            Task {
                                _ = await chatService.createNewConversation(assistantId: assistant.id)
                                switchingId = nil
                                onDismiss()
                            }
                        } label: {
                            HStack(spacing: 12) {
                                DomChatAvatarView(source: assistant.avatar, fallbackName: assistant.effectiveDisplayName, size: 40)
                                    .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(assistant.effectiveDisplayName)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(assistant.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "No system prompt" : assistant.systemPrompt)
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.60))
                                        .lineLimit(1)
                                }
                                Spacer()
                                if let onEditAssistant {
                                    Button {
                                        DomChatKeyboard.dismiss()
                                        onEditAssistant(assistant.id)
                                    } label: {
                                        Image(systemName: "pencil")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(.white.opacity(0.68))
                                            .frame(width: 30, height: 30)
                                            .background(Color.black, in: Circle())
                                            .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                    }
                                    .buttonStyle(.plain)
                                }
                                if isSwitching {
                                    ProgressView().controlSize(.small).tint(.white)
                                } else if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 18))
                                        .foregroundStyle(.white)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(Color.black, in: rowShape)
                            .overlay(
                                rowShape.strokeBorder(
                                    isSelected ? AnyShapeStyle(Color.white.opacity(0.32)) : AnyShapeStyle(DomChatTokens.specularBorderSubtle),
                                    lineWidth: isSelected ? 0.7 : 0.5
                                )
                            )
                        }
                        .buttonStyle(.plain)
                        .animation(.spring(response: 0.34, dampingFraction: 0.8), value: isSelected)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .domChatFadeEdges(topHeight: 16, bottomHeight: 72)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

// MARK: - Personas Page & 2-Step Dialog (`SettingPersonaPage`, Spec §8.5)

public struct PersonasSettingsView: View {
    private let settingsStore: any SettingsStoring
    private let haptics: any HapticPerforming

    @State private var searchQuery = ""
    @State private var editingPersona: UserPersona? = nil
    @State private var personaPendingDelete: UserPersona? = nil
    @State private var showDeletePersonaConfirm = false

    public init(settingsStore: any SettingsStoring, haptics: any HapticPerforming) {
        self.settingsStore = settingsStore
        self.haptics = haptics
    }

    private var filtered: [UserPersona] {
        let q = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return settingsStore.personas }
        return settingsStore.personas.filter {
            $0.name.lowercased().contains(q)
                || $0.pronouns.lowercased().contains(q)
                || $0.description.lowercased().contains(q)
        }
    }

    public var body: some View {
        DomChatOneUIScaffold(
            title: "Personas",
            trailing: {
                Button {
                    editingPersona = UserPersona(name: "", pronouns: "", description: "")
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Color.black, in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
            }
        ) {
            VStack(spacing: 12) {
                DomChatSearchBar(text: $searchQuery, placeholder: "Search personas...")
                    .padding(.horizontal, 16)

                ForEach(filtered) { p in
                    let active = (settingsStore.displaySetting.activePersonaId ?? settingsStore.personas.first?.id) == p.id
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            DomChatAvatarView(source: p.avatar, fallbackName: p.name, size: 46)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(p.name).font(.headline).foregroundStyle(.white)
                                    if !p.pronouns.isEmpty {
                                        Text(p.pronouns).font(.caption).foregroundStyle(.white.opacity(0.55))
                                    }
                                    if active {
                                        Text("ACTIVE")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color(rgbHex: 0x34D399).opacity(0.20), in: RoundedRectangle(cornerRadius: 8))
                                    }
                                }
                                if !p.description.isEmpty {
                                    Text(p.description).font(.caption).foregroundStyle(.white.opacity(0.68)).lineLimit(2)
                                }
                            }
                            Spacer()
                        }

                        HStack(spacing: 8) {
                            Button {
                                settingsStore.updateDisplaySetting { $0.activePersonaId = p.id }
                                haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                            } label: {
                                Label(active ? "Active" : "Use in Chat", systemImage: "checkmark")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(active ? .black : .white)
                                    .padding(.horizontal, 12)
                                    .frame(height: 36)
                                    .background(active ? Color.white : Color.white.opacity(0.10), in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button("Edit") {
                                editingPersona = p
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                            .background(Color.white.opacity(0.10), in: Capsule())
                            .buttonStyle(.plain)

                            Spacer()

                            if settingsStore.personas.count > 1 {
                                Button(role: .destructive) {
                                    personaPendingDelete = p
                                    showDeletePersonaConfirm = true
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                        .foregroundStyle(.red)
                                        .frame(width: 36, height: 36)
                                        .background(Color.red.opacity(0.14), in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(14)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(active ? DomChatTokens.specularBorderGradient : DomChatTokens.specularBorderSubtle, lineWidth: active ? 1.0 : 0.5))
                    .padding(.horizontal, 16)
                }
            }
        }
        .sheet(item: $editingPersona) { persona in
            PersonaTwoStepDialogSheet(
                initialPersona: persona,
                settingsStore: settingsStore,
                onSave: { updated in
                    if let idx = settingsStore.personas.firstIndex(where: { $0.id == updated.id }) {
                        settingsStore.personas[idx] = updated
                    } else {
                        settingsStore.personas.append(updated)
                        settingsStore.updateDisplaySetting { $0.activePersonaId = updated.id }
                    }
                    editingPersona = nil
                },
                onCancel: { editingPersona = nil }
            )
            .presentationDetents([.fraction(0.80), .large])
            .presentationDragIndicator(.hidden)
        }
        .domChatDestructiveConfirm(
            isPresented: $showDeletePersonaConfirm,
            title: "Delete Persona?",
            message: personaPendingDelete.map { "Delete \"\($0.name)\"? If it is active, another persona will be selected automatically." } ?? "",
            confirmLabel: "Delete"
        ) {
            guard let target = personaPendingDelete else { return }
            settingsStore.personas.removeAll { $0.id == target.id }
            if settingsStore.displaySetting.activePersonaId == target.id {
                let fallback = settingsStore.personas.first?.id
                settingsStore.updateDisplaySetting { $0.activePersonaId = fallback }
            }
            haptics.perform(.thud, enabled: settingsStore.displaySetting.enableUIHaptics)
            personaPendingDelete = nil
        }
    }
}

private struct PersonaTwoStepDialogSheet: View {
    let initialPersona: UserPersona
    let settingsStore: any SettingsStoring
    let onSave: (UserPersona) -> Void
    let onCancel: () -> Void

    @State private var draft: UserPersona
    @State private var step: Int = 1 // 1=Details, 2=Lorebooks
    @State private var lorebookSearch = ""
    @State private var pickedAvatar: PhotosPickerItem? = nil
    @State private var imageToCrop: UIImage? = nil

    init(initialPersona: UserPersona, settingsStore: any SettingsStoring, onSave: @escaping (UserPersona) -> Void, onCancel: @escaping () -> Void) {
        self.initialPersona = initialPersona
        self.settingsStore = settingsStore
        self.onSave = onSave
        self.onCancel = onCancel
        self._draft = State(initialValue: initialPersona)
    }

    var body: some View {
        VStack(spacing: 0) {
            DomChatSheetHeader(
                title: step == 1 ? (draft.name.isEmpty ? "New Persona" : draft.name) : "Attach Lorebooks",
                subtitle: step == 1 ? "Injected as {{user}}" : "Step 2 of 2",
                onClose: onCancel
            )

            ScrollView {
                VStack(spacing: 14) {
                    if step == 1 {
                        HStack(spacing: 14) {
                            DomChatAvatarView(source: draft.avatar, fallbackName: draft.name.isEmpty ? "U" : draft.name, size: 56)
                            PhotosPicker(selection: $pickedAvatar, matching: .images) {
                                Text("Pick & Crop Avatar")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Color.black, in: Capsule())
                                    .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                            }
                            Spacer()
                        }

                        DomChatSettingsGroup {
                            VStack(spacing: 10) {
                                field("Name", text: $draft.name)
                                field("Pronouns (e.g. they/them)", text: $draft.pronouns)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Lore / Background (Injected for {{user}})")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.white.opacity(0.65))
                                    TextField("Persona background...", text: $draft.description, axis: .vertical)
                                        .lineLimit(4...8)
                                        .padding(10)
                                        .foregroundStyle(.white)
                                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                                }
                            }
                            .padding(14)

                            DomChatSettingItem(
                                icon: "book.closed.fill",
                                iconColor: .white,
                                title: "Attach Lorebooks",
                                subtitle: "\(draft.enabledLorebookIds.count) attached",
                                showDivider: false,
                                action: { withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) { step = 2 } }
                            ) {
                                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.white.opacity(0.45))
                            }
                        }
                    } else {
                        Button("< Back to Details") {
                            withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) { step = 1 }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)

                        DomChatSearchBar(text: $lorebookSearch, placeholder: "Search lorebooks...")

                        DomChatSettingsGroup {
                            let q = lorebookSearch.trimmingCharacters(in: .whitespaces).lowercased()
                            let list = settingsStore.lorebooks.filter { q.isEmpty || $0.name.lowercased().contains(q) }
                            ForEach(Array(list.enumerated()), id: \.element.id) { idx, lb in
                                DomChatSettingItem(title: lb.name, subtitle: "\(lb.entries.count) entries", showDivider: idx < list.count - 1) {
                                    DomChatGlassSwitch(
                                        isOn: Binding(
                                            get: { draft.enabledLorebookIds.contains(lb.id.uuidString) },
                                            set: { on in
                                                if on { draft.enabledLorebookIds.insert(lb.id.uuidString) }
                                                else { draft.enabledLorebookIds.remove(lb.id.uuidString) }
                                            }
                                        )
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .domChatFadeEdges(topHeight: 16, bottomHeight: 72)

            HStack(spacing: 12) {
                Button("Cancel", action: onCancel)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .foregroundStyle(.white)
                    .buttonStyle(.plain)
                Button("Save") {
                    DomChatKeyboard.dismiss()
                    if draft.name.trimmingCharacters(in: .whitespaces).isEmpty { draft.name = "User" }
                    onSave(draft)
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 46)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.7))
                .foregroundStyle(.black)
                .fontWeight(.bold)
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .background(Color.black.ignoresSafeArea())
        .domChatKeyboardDoneToolbar()
        .onChange(of: pickedAvatar) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    imageToCrop = img
                }
                pickedAvatar = nil
            }
        }
        .fullScreenCover(isPresented: Binding(get: { imageToCrop != nil }, set: { if !$0 { imageToCrop = nil } })) {
            if let img = imageToCrop {
                DomChatImageCropperView(
                    image: img,
                    aspect: .square,
                    title: "Crop Avatar",
                    onCancel: { imageToCrop = nil },
                    onCrop: { cropped in
                        if let data = cropped.pngData(),
                           let path = settingsStore.saveLocalAssetImage(data: data, folder: "avatars", fileExtension: "png") {
                            draft.avatar = .file(path: path)
                        }
                        imageToCrop = nil
                    }
                )
            }
        }
    }

    private func field(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.65))
            TextField(label, text: text)
                .padding(10)
                .foregroundStyle(.white)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

// MARK: - All Chats & History Page (`SettingChatsPage`, Spec §8.10)

public struct AllChatsHistoryView: View {
    private let settingsStore: any SettingsStoring
    private let chatService: any ChatServiceProtocol
    private let haptics: any HapticPerforming
    private let onOpenChat: () -> Void

    @State private var searchQuery = ""
    @State private var selectedAssistantFilter: UUID? = nil
    @State private var sortMode: ChatSortMode = .newest
    @State private var pendingDeleteChat: ConversationSummary? = nil
    @State private var showDeleteChatConfirm = false
    @State private var renamingChat: ConversationSummary? = nil
    @State private var renameDraft = ""
    @State private var showRenameAlert = false

    private enum ChatSortMode: String, CaseIterable, Identifiable {
        case newest = "Newest"
        case oldest = "Oldest"
        case titleAZ = "Title A–Z"
        case pinnedFirst = "Pinned First"
        var id: String { rawValue }
    }

    public init(settingsStore: any SettingsStoring, chatService: any ChatServiceProtocol, haptics: any HapticPerforming, onOpenChat: @escaping () -> Void) {
        self.settingsStore = settingsStore
        self.chatService = chatService
        self.haptics = haptics
        self.onOpenChat = onOpenChat
    }

    private var filtered: [ConversationSummary] {
        let base = chatService.conversations.filter { c in
            let matchChar = selectedAssistantFilter == nil || c.assistantId == selectedAssistantFilter
            let q = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
            let matchQuery = q.isEmpty || c.title.lowercased().contains(q)
            return matchChar && matchQuery
        }
        switch sortMode {
        case .newest: return base.sorted { $0.updatedAt > $1.updatedAt }
        case .oldest: return base.sorted { $0.updatedAt < $1.updatedAt }
        case .titleAZ: return base.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .pinnedFirst:
            return base.sorted {
                if $0.isPinned != $1.isPinned { return $0.isPinned }
                return $0.updatedAt > $1.updatedAt
            }
        }
    }

    private func assistant(for id: UUID) -> AssistantProfile? {
        settingsStore.assistants.first(where: { $0.id == id })
    }

    public var body: some View {
        DomChatOneUIScaffold(
            title: "All Chats",
            trailing: {
                Menu {
                    ForEach(ChatSortMode.allCases) { mode in
                        Button {
                            sortMode = mode
                        } label: {
                            HStack {
                                Text(mode.rawValue)
                                if sortMode == mode { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Color.black.opacity(0.75), in: Circle())
                        .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                }
            }
        ) {
            VStack(spacing: 12) {
                DomChatSearchBar(text: $searchQuery, placeholder: "Search all chats...")
                    .padding(.horizontal, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button("All Characters (\(chatService.conversations.count))") { selectedAssistantFilter = nil }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(selectedAssistantFilter == nil ? 1.0 : 0.72))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Color.black, in: Capsule())
                            .overlay(
                                Capsule().strokeBorder(
                                    selectedAssistantFilter == nil ? AnyShapeStyle(Color.white.opacity(0.28)) : AnyShapeStyle(DomChatTokens.specularBorderSubtle),
                                    lineWidth: selectedAssistantFilter == nil ? 0.65 : 0.5
                                )
                            )
                            .buttonStyle(.plain)

                        ForEach(settingsStore.assistants.filter { !$0.isDeleted }) { a in
                            let sel = selectedAssistantFilter == a.id
                            Button(a.effectiveDisplayName) { selectedAssistantFilter = sel ? nil : a.id }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(sel ? 1.0 : 0.72))
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(Color.black, in: Capsule())
                                .overlay(
                                    Capsule().strokeBorder(
                                        sel ? AnyShapeStyle(Color.white.opacity(0.28)) : AnyShapeStyle(DomChatTokens.specularBorderSubtle),
                                        lineWidth: sel ? 0.65 : 0.5
                                    )
                                )
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if filtered.isEmpty {
                    DomChatEmptyStateCard(
                        icon: "bubble.left.and.bubble.right",
                        title: "No Conversations Found",
                        message: searchQuery.isEmpty ? "Start a new chat from the drawer or Character Hub." : "Try a different search or clear the character filter."
                    )
                    .padding(.horizontal, 16)
                } else {
                    DomChatSettingsGroup(title: "Conversations (\(filtered.count))") {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, conv in
                            let char = assistant(for: conv.assistantId)
                            DomChatPhysicsSwipeToDelete(
                                baseCornerRadius: 12,
                                onDelete: {
                                    Task { await chatService.deleteConversation(id: conv.id) }
                                    haptics.perform(.thud, enabled: settingsStore.displaySetting.enableUIHaptics)
                                }
                            ) {
                            HStack(spacing: 12) {
                                DomChatAvatarView(
                                    source: char?.avatar ?? .dummy,
                                    fallbackName: char?.effectiveDisplayName ?? "C",
                                    size: 40
                                )
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        if conv.isPinned {
                                            Image(systemName: "pin.fill")
                                                .font(.system(size: 10))
                                                .foregroundStyle(Color(rgbHex: 0xFFD60A))
                                        }
                                        Text(conv.title.isEmpty ? "Untitled Chat" : conv.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                    }
                                    HStack(spacing: 6) {
                                        if let char {
                                            Text(char.effectiveDisplayName)
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(.white.opacity(0.78))
                                                .padding(.horizontal, 7).padding(.vertical, 2)
                                                .background(Color.black, in: Capsule())
                                                .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
                                        }
                                        Text(conv.updatedAt.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption2)
                                            .foregroundStyle(.white.opacity(0.50))
                                    }
                                }
                                Spacer()
                                if conv.isFork {
                                    Text("Branch")
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.black, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5)
                                        )
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .background(Color.black)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                Task {
                                    await chatService.selectConversation(id: conv.id)
                                    onOpenChat()
                                }
                            }
                            }
                            .contextMenu {
                                Button(conv.isPinned ? "Unpin" : "Pin") {
                                    Task { await chatService.togglePin(id: conv.id) }
                                }
                                Button("Edit Title") {
                                    renamingChat = conv
                                    renameDraft = conv.title
                                    showRenameAlert = true
                                }
                                Button("Regenerate Title") {
                                    Task { await chatService.regenerateTitle(for: conv.id) }
                                }
                                Button("Delete Chat", role: .destructive) {
                                    pendingDeleteChat = conv
                                    showDeleteChatConfirm = true
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
        .alert("Rename Conversation", isPresented: $showRenameAlert) {
            TextField("Chat title", text: $renameDraft)
            Button("Cancel", role: .cancel) { renamingChat = nil }
            Button("Save") {
                if let target = renamingChat {
                    let clean = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    Task { await chatService.renameConversation(id: target.id, title: clean) }
                }
                renamingChat = nil
            }
        }
        .domChatDestructiveConfirm(
            isPresented: $showDeleteChatConfirm,
            title: "Delete Conversation?",
            message: pendingDeleteChat.map { "Permanently delete \"\($0.title.isEmpty ? "Untitled Chat" : $0.title)\"?" } ?? "",
            confirmLabel: "Delete"
        ) {
            guard let target = pendingDeleteChat else { return }
            Task { await chatService.deleteConversation(id: target.id) }
            haptics.perform(.thud, enabled: settingsStore.displaySetting.enableUIHaptics)
            pendingDeleteChat = nil
        }
    }
}

// MARK: - Complete Assistant / Character Detail (`AssistantDetailPage` 7 Roleplay + 4 Advanced, `DomChatMarkdownEditor`, Spec §7)

private enum AssistantSubPage: Hashable, Identifiable {
    case profile
    case creatorNotes
    case personality
    case scenario
    case greetings
    case lorebooks
    case exampleDialogues
    case models
    case contextBudget
    case uiCustomization
    case advanced
    var id: Self { self }
}

private struct CharacterDetailEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var assistant: AssistantProfile
    let settingsStore: any SettingsStoring
    let cardCodec: any CharacterCardCodecProtocol
    let memoryManager: any MemoryManaging
    let onStartChat: () -> Void

    @State private var openSubPage: AssistantSubPage? = nil
    @State private var selectedAvatarPhoto: PhotosPickerItem? = nil
    @State private var avatarToCrop: UIImage? = nil
    @State private var confirmDeleteAssistant = false

    var body: some View {
        DomChatOneUIScaffold(
            title: assistant.effectiveDisplayName,
            trailing: {
                if let json = try? cardCodec.exportCharacterCardV2JSON(assistant) {
                    ShareLink(item: json, preview: SharePreview("\(assistant.name)_card_v2.json")) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(Color.black.opacity(0.75), in: Circle())
                            .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                    }
                }
            }
        ) {
            VStack(spacing: 16) {
                VStack(spacing: 10) {
                    PhotosPicker(selection: $selectedAvatarPhoto, matching: .images) {
                        DomChatAvatarView(source: assistant.avatar, fallbackName: assistant.effectiveDisplayName, size: 96)
                    }
                    Text("Tap to change avatar").font(.caption2).foregroundStyle(.white.opacity(0.50))
                    Text(assistant.effectiveDisplayName).font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
                    if !assistant.systemPrompt.isEmpty {
                        Text(assistant.systemPrompt).font(.caption).foregroundStyle(.white.opacity(0.60)).lineLimit(2).multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)

                // 7 Roleplay Cards (Exact Android Spec §7 — monochrome white icons, zero inner dividers)
                DomChatSettingsGroup(title: "Roleplay", cornerRadius: 16) {
                    detailNavRow("Character Profile", subtitle: "Name, tags, avatar & spontaneous schedule", icon: "person.text.rectangle") { openSubPage = .profile }
                    detailNavRow("Creator Notes", subtitle: "Author comments & character bio", icon: "doc.plaintext") { openSubPage = .creatorNotes }
                    detailNavRow("Personality & System Prompt", subtitle: "Core definition & instructions", icon: "brain.head.profile") { openSubPage = .personality }
                    detailNavRow("Scenario & World Context", subtitle: "Setting & situational framing", icon: "map") { openSubPage = .scenario }
                    detailNavRow("Initial Messages", subtitle: "\(1 + assistant.alternateGreetings.count) greeting(s)", icon: "text.bubble") { openSubPage = .greetings }
                    detailNavRow("Lorebooks & World Info", subtitle: "\(assistant.enabledLorebookIds.count) attached", icon: "book.closed") { openSubPage = .lorebooks }
                    detailNavRow("Example Dialogues", subtitle: "<START> sample exchanges", icon: "quote.bubble") { openSubPage = .exampleDialogues }
                }
                .padding(.horizontal, 16)

                // 4 Advanced Cards (No Tools/Workspaces on iOS)
                DomChatSettingsGroup(title: "Advanced", cornerRadius: 16) {
                    detailNavRow("Models & Samplers", subtitle: "Chat/background model, 7 samplers & reasoning", icon: "cpu") { openSubPage = .models }
                    detailNavRow("Context & Budget", subtitle: "Smart management, summarize & image limits", icon: "gauge.with.needle") { openSubPage = .contextBudget }
                    detailNavRow("UI Customization", subtitle: "New chat header, bubbles, jumper & scale", icon: "sparkles.rectangle.stack") { openSubPage = .uiCustomization }
                    detailNavRow("Advanced", subtitle: "Message template, regex scripts & headers", icon: "slider.horizontal.3") { openSubPage = .advanced }
                }
                .padding(.horizontal, 16)

                if !assistant.isDefault {
                    Button("Delete Character", role: .destructive) {
                        confirmDeleteAssistant = true
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Color(rgbHex: 0xE53935), in: Capsule())
                    .padding(.horizontal, 16)
                }
            }
        }
        .domChatDestructiveConfirm(
            isPresented: $confirmDeleteAssistant,
            title: "Delete Character?",
            message: "Remove \(assistant.effectiveDisplayName) from your Character Hub? Existing chats stay searchable in History.",
            confirmLabel: "Delete"
        ) {
            assistant.isDeleted = true
            dismiss()
        }
        .onChange(of: selectedAvatarPhoto) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    avatarToCrop = img
                }
                selectedAvatarPhoto = nil
            }
        }
        .fullScreenCover(isPresented: Binding(get: { avatarToCrop != nil }, set: { if !$0 { avatarToCrop = nil } })) {
            if let img = avatarToCrop {
                DomChatImageCropperView(
                    image: img,
                    aspect: .square,
                    title: "Crop Avatar",
                    onCancel: { avatarToCrop = nil },
                    onCrop: { cropped in
                        if let data = cropped.pngData(),
                           let path = settingsStore.saveLocalAssetImage(data: data, folder: "avatars", fileExtension: "png") {
                            assistant.avatar = .file(path: path)
                        }
                        avatarToCrop = nil
                    }
                )
            }
        }
        .navigationDestination(item: $openSubPage) { page in
            subPageDestination(page)
        }
    }

    @ViewBuilder
    private func subPageDestination(_ page: AssistantSubPage) -> some View {
        switch page {
        case .profile:
            AssistantProfileSubPage(assistant: $assistant)
        case .creatorNotes:
            DomChatMarkdownEditorSubPage(
                title: "Creator Notes",
                text: Binding(get: { assistant.creatorNotes ?? "" }, set: { assistant.creatorNotes = $0.isEmpty ? nil : $0 })
            )
        case .personality:
            DomChatMarkdownEditorSubPage(title: "Personality & System Prompt", text: $assistant.systemPrompt)
        case .scenario:
            DomChatMarkdownEditorSubPage(
                title: "Scenario & World Context",
                text: Binding(get: { assistant.scenario ?? "" }, set: { assistant.scenario = $0.isEmpty ? nil : $0 })
            )
        case .greetings:
            AssistantGreetingsSubPage(assistant: $assistant)
        case .lorebooks:
            AssistantLorebooksSubPage(assistant: $assistant, settingsStore: settingsStore)
        case .exampleDialogues:
            DomChatMarkdownEditorSubPage(
                title: "Example Dialogues",
                text: Binding(get: { assistant.exampleDialogue ?? "" }, set: { assistant.exampleDialogue = $0.isEmpty ? nil : $0 })
            )
        case .models:
            AssistantModelsSubPage(assistant: $assistant, display: settingsStore.displaySetting)
        case .contextBudget:
            AssistantContextSubPage(assistant: $assistant, display: settingsStore.displaySetting)
        case .uiCustomization:
            AssistantUISubPage(assistant: $assistant, display: settingsStore.displaySetting)
        case .advanced:
            AssistantAdvancedSubPage(assistant: $assistant)
        }
    }

    private func detailNavRow(_ title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        DomChatSettingItem(icon: icon, iconColor: .white, title: title, subtitle: subtitle, showDivider: false, action: action) {
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.white.opacity(0.42))
        }
    }

    private func cropSquarePNGData(_ image: UIImage) -> Data? {
        let side = min(image.size.width, image.size.height)
        guard side > 0 else { return image.pngData() }
        let targetSide = min(side, 512)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: targetSide, height: targetSide))
        let square = renderer.image { _ in
            let scale = targetSide / side
            let drawW = image.size.width * scale
            let drawH = image.size.height * scale
            image.draw(in: CGRect(x: (targetSide - drawW) / 2.0, y: (targetSide - drawH) / 2.0, width: drawW, height: drawH))
        }
        return square.pngData()
    }
}

// MARK: - Assistant Detail Sub-Pages (Spec §7)

private struct AssistantProfileSubPage: View {
    @Binding var assistant: AssistantProfile
    @State private var tagInput = ""

    var body: some View {
        DomChatOneUIScaffold(title: "Character Profile") {
            VStack(spacing: 14) {
                DomChatSettingsGroup(title: "Identity") {
                    VStack(spacing: 10) {
                        pField("Character Name", text: $assistant.name)
                        pField("Display Name", text: Binding(get: { assistant.displayName ?? "" }, set: { assistant.displayName = $0.isEmpty ? nil : $0 }))
                        pField("Chat Name ({{char}})", text: Binding(get: { assistant.chatName ?? "" }, set: { assistant.chatName = $0.isEmpty ? nil : $0 }))
                        pField("Creator", text: Binding(get: { assistant.creator ?? "" }, set: { assistant.creator = $0.isEmpty ? nil : $0 }))
                        pField("Version", text: Binding(get: { assistant.characterVersion ?? "" }, set: { assistant.characterVersion = $0.isEmpty ? nil : $0 }))
                        if !assistant.tags.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(assistant.tags, id: \.self) { tag in
                                        HStack(spacing: 4) {
                                            Text(tag).font(.caption2.weight(.semibold)).foregroundStyle(.white)
                                            Button {
                                                assistant.tags.removeAll { $0 == tag }
                                            } label: {
                                                Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(.white.opacity(0.75))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        .padding(.horizontal, 9).padding(.vertical, 5)
                                        .background(Color.white.opacity(0.12), in: Capsule())
                                    }
                                }
                            }
                        }
                        HStack {
                            TextField("Add tag...", text: $tagInput)
                                .padding(10).foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            Button("Add") {
                                let t = tagInput.trimmingCharacters(in: .whitespaces)
                                if !t.isEmpty && !assistant.tags.contains(t) { assistant.tags.append(t) }
                                tagInput = ""
                            }
                            .domChatOledButtonStyle()
                        }
                    }
                    .padding(14)
                }

                DomChatSettingsGroup(title: "Spontaneous Messaging") {
                    DomChatSettingItem(title: "Enable Spontaneous Check-Ins", showDivider: assistant.enableSpontaneousMessages) {
                        DomChatGlassSwitch(isOn: $assistant.enableSpontaneousMessages)
                    }
                    if assistant.enableSpontaneousMessages {
                        VStack(spacing: 10) {
                            DomChatSlider(
                                value: Binding(get: { Double(assistant.spontaneousIntervalMinutes) }, set: { assistant.spontaneousIntervalMinutes = Int($0.rounded()) }),
                                in: 15...1440,
                                step: 15,
                                label: "Minimum Gap",
                                valueFormatter: { "\(Int($0)) min" }
                            )
                            Button("Send Test Notification") {
                                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
                                DomChatToastCenter.shared.show("Scheduled check-in test queued", style: .info)
                            }
                            .domChatOledButtonStyle(emphasized: true, compact: false)
                        }
                        .padding(14)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .domChatKeyboardDoneToolbar()
    }

    private func pField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.65))
            TextField(label, text: text)
                .padding(10).foregroundStyle(.white)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

private struct DomChatMarkdownEditorSubPage: View {
    let title: String
    @Binding var text: String
    @State private var isPreview = false

    private var wordCount: Int { text.split { $0.isWhitespace || $0.isNewline }.count }
    private var tokenCount: Int { max(0, text.count / 4) }

    var body: some View {
        DomChatOneUIScaffold(title: title) {
            VStack(spacing: 12) {
                HStack {
                    DomChatSegmentedTabs(
                        tabs: [PreviewTab.write, PreviewTab.preview],
                        selection: Binding(get: { isPreview ? .preview : .write }, set: { isPreview = ($0 == .preview) }),
                        height: 36,
                        label: { $0.rawValue }
                    )
                    .frame(width: 170)

                    Spacer()
                    Text("\(wordCount) words · \(tokenCount) tokens")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.60))
                }
                .padding(.horizontal, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        macroChip("{{char}}")
                        macroChip("{{user}}")
                        macroChip("{{time}}")
                        macroChip("{{date}}")
                    }
                    .padding(.horizontal, 16)
                }

                DomChatSettingsGroup {
                    if isPreview {
                        Text(text.isEmpty ? "Nothing written yet." : text)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.9))
                            .frame(maxWidth: .infinity, minHeight: 260, alignment: .topLeading)
                            .padding(14)
                    } else {
                        TextField("Write markdown content...", text: $text, axis: .vertical)
                            .lineLimit(14...28)
                            .foregroundStyle(.white)
                            .padding(14)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .domChatKeyboardDoneToolbar()
    }

    private enum PreviewTab: String, Identifiable { case write = "Write", preview = "Preview"; var id: String { rawValue } }

    private func macroChip(_ token: String) -> some View {
        Button(token) { text.append(token) }
            .font(.caption.monospaced().weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color.black, in: Capsule())
            .overlay(Capsule().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5))
            .buttonStyle(.plain)
    }
}

private struct AssistantGreetingsSubPage: View {
    @Binding var assistant: AssistantProfile
    @State private var newGreeting = ""

    var body: some View {
        DomChatOneUIScaffold(title: "Initial Messages") {
            VStack(spacing: 14) {
                DomChatSettingsGroup {
                    DomChatSettingItem(title: "Cycle Intros on New Chat", showDivider: false) {
                        DomChatGlassSwitch(isOn: $assistant.cycleGreetingsOnNewChat)
                    }
                }

                DomChatSettingsGroup(title: "Greeting #1 (Default)") {
                    TextField("First message...", text: $assistant.firstMessage, axis: .vertical)
                        .lineLimit(4...12)
                        .foregroundStyle(.white)
                        .padding(14)
                }

                DomChatSettingsGroup(title: "Alternate Greetings (\(assistant.alternateGreetings.count))") {
                    VStack(spacing: 10) {
                        ForEach(Array(assistant.alternateGreetings.enumerated()), id: \.offset) { idx, _ in
                            HStack(alignment: .top, spacing: 8) {
                                TextField("Alt #\(idx + 1)", text: Binding(
                                    get: { idx < assistant.alternateGreetings.count ? assistant.alternateGreetings[idx] : "" },
                                    set: { if idx < assistant.alternateGreetings.count { assistant.alternateGreetings[idx] = $0 } }
                                ), axis: .vertical)
                                .lineLimit(2...6)
                                .padding(10).foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))

                                Button(role: .destructive) {
                                    if idx < assistant.alternateGreetings.count { assistant.alternateGreetings.remove(at: idx) }
                                } label: { Image(systemName: "trash").foregroundStyle(.red) }
                            }
                        }

                        HStack {
                            TextField("Add alternate greeting...", text: $newGreeting)
                                .padding(10).foregroundStyle(.white)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            Button("+ Add") {
                                let t = newGreeting.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !t.isEmpty else { return }
                                assistant.alternateGreetings.append(t)
                                newGreeting = ""
                            }
                            .domChatOledButtonStyle(emphasized: true)
                        }
                    }
                    .padding(14)
                }
            }
            .padding(.horizontal, 16)
        }
        .domChatKeyboardDoneToolbar()
    }
}

private struct AssistantLorebooksSubPage: View {
    @Binding var assistant: AssistantProfile
    let settingsStore: any SettingsStoring
    @State private var searchQuery = ""

    var body: some View {
        DomChatOneUIScaffold(title: "Lorebooks") {
            VStack(spacing: 12) {
                DomChatSearchBar(text: $searchQuery, placeholder: "Search lorebooks...")
                DomChatSettingsGroup(title: "Attached Lorebooks (\(assistant.enabledLorebookIds.count)/\(settingsStore.lorebooks.count))") {
                    let q = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
                    let list = settingsStore.lorebooks.filter { q.isEmpty || $0.name.lowercased().contains(q) }
                    ForEach(Array(list.enumerated()), id: \.element.id) { idx, lb in
                        DomChatSettingItem(title: lb.name, subtitle: "\(lb.entries.count) entries", showDivider: idx < list.count - 1) {
                            DomChatGlassSwitch(
                                isOn: Binding(
                                    get: { assistant.enabledLorebookIds.contains(lb.id) },
                                    set: { on in
                                        if on { assistant.enabledLorebookIds.insert(lb.id) }
                                        else { assistant.enabledLorebookIds.remove(lb.id) }
                                    }
                                )
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

private struct AssistantModelsSubPage: View {
    @Binding var assistant: AssistantProfile
    let display: DisplaySetting

    var body: some View {
        DomChatOneUIScaffold(title: "Character Models") {
            VStack(spacing: 14) {
                DomChatSettingsGroup(title: "Generation Overrides") {
                    DomChatSettingItem(title: "Stream Output") {
                        DomChatGlassSwitch(isOn: $assistant.streamOutput)
                    }
                    VStack(spacing: 10) {
                        DomChatSlider(
                            value: Binding(get: { assistant.temperature ?? 0.8 }, set: { assistant.temperature = $0 }),
                            in: 0...2.0,
                            step: 0.05,
                            label: "Temperature",
                            stickyPoints: [0, 0.7, 1.0, 1.2, 1.5, 2.0],
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                        DomChatSlider(
                            value: Binding(get: { assistant.topP ?? 0.95 }, set: { assistant.topP = $0 }),
                            in: 0...1.0,
                            step: 0.05,
                            label: "Top P",
                            stickyPoints: [0, 0.7, 0.9, 0.95, 1.0],
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                        DomChatSlider(
                            value: Binding(get: { Double(assistant.topK ?? 40) }, set: { assistant.topK = Int($0) }),
                            in: 1...100,
                            step: 1,
                            label: "Top K",
                            stickyPoints: [20, 40, 50, 80, 100],
                            display: display,
                            valueFormatter: { "\(Int($0))" }
                        )
                        DomChatSlider(
                            value: Binding(get: { assistant.minP ?? 0.0 }, set: { assistant.minP = $0 }),
                            in: 0...1.0,
                            step: 0.025,
                            label: "Min P",
                            stickyPoints: [0, 0.05, 0.1, 0.2, 1.0],
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                        DomChatSlider(
                            value: Binding(get: { assistant.repetitionPenalty ?? 1.0 }, set: { assistant.repetitionPenalty = $0 }),
                            in: 1...2.0,
                            step: 0.05,
                            label: "Repetition Penalty",
                            stickyPoints: [1, 1.05, 1.1, 1.15, 1.2, 1.5, 2.0],
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                        DomChatSlider(
                            value: Binding(get: { assistant.frequencyPenalty ?? 0.0 }, set: { assistant.frequencyPenalty = $0 }),
                            in: -2...2.0,
                            step: 0.1,
                            label: "Frequency Penalty",
                            stickyPoints: [-2, -1, 0, 0.5, 1, 2],
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                        DomChatSlider(
                            value: Binding(get: { assistant.presencePenalty ?? 0.0 }, set: { assistant.presencePenalty = $0 }),
                            in: -2...2.0,
                            step: 0.1,
                            label: "Presence Penalty",
                            stickyPoints: [-2, -1, 0, 0.5, 1, 2],
                            display: display,
                            valueFormatter: { String(format: "%.2f", $0) }
                        )
                    }
                    .padding(14)
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

private struct AssistantContextSubPage: View {
    @Binding var assistant: AssistantProfile
    let display: DisplaySetting

    var body: some View {
        DomChatOneUIScaffold(title: "Context & Budget") {
            DomChatSettingsGroup {
                DomChatSettingItem(title: "Smart Context Management") {
                    DomChatGlassSwitch(isOn: $assistant.smartContextManagement)
                }
                VStack(spacing: 12) {
                    DomChatSlider(
                        value: Binding(get: { Double(assistant.autoSummarizeHistoryLimit) }, set: { assistant.autoSummarizeHistoryLimit = Int($0.rounded()) }),
                        in: 5...50,
                        step: 1,
                        label: "Auto Summarize History Limit",
                        display: display,
                        valueFormatter: { "\(Int($0)) msgs" }
                    )
                    DomChatSlider(
                        value: Binding(get: { Double(assistant.imageContextLimit) }, set: { assistant.imageContextLimit = Int($0.rounded()) }),
                        in: 0...60,
                        step: 1,
                        label: "Image Context Limit",
                        display: display,
                        valueFormatter: { $0 == 0 ? "Keep all images" : "\(Int($0)) imgs" }
                    )
                }
                .padding(14)
            }
            .padding(.horizontal, 16)
        }
    }
}

private struct AssistantUISubPage: View {
    @Binding var assistant: AssistantProfile
    let display: DisplaySetting

    private func triStatePicker(_ title: String, value: Binding<Bool?>, showDivider: Bool = false) -> some View {
        DomChatSettingItem(
            title: title,
            subtitle: value.wrappedValue == nil ? "Global Default" : (value.wrappedValue == true ? "On" : "Off"),
            showDivider: showDivider
        ) {
            Picker("", selection: value) {
                Text("Global").tag(Bool?.none)
                Text("On").tag(Bool?.some(true))
                Text("Off").tag(Bool?.some(false))
            }
            .labelsHidden()
            .tint(.white)
        }
    }

    var body: some View {
        let resolvedHeader = assistant.uiNewChatHeader ?? display.newChatHeaderStyle
        DomChatOneUIScaffold(title: "UI Customization") {
            VStack(spacing: 14) {
                DomChatSettingsGroup(title: "New Chat", cornerRadius: 16) {
                    DomChatSettingItem(title: "Header Style", subtitle: assistant.uiNewChatHeader?.displayName ?? "Global Default", showDivider: false) {
                        Picker("", selection: $assistant.uiNewChatHeader) {
                            Text("Global").tag(NewChatHeaderStyle?.none)
                            ForEach(NewChatHeaderStyle.allCases) { s in Text(s.displayName).tag(NewChatHeaderStyle?.some(s)) }
                        }
                        .labelsHidden().tint(.white)
                    }
                    if resolvedHeader != .none {
                        triStatePicker("Show Avatar in Header", value: $assistant.uiShowNewChatAvatar)
                    }
                    DomChatSettingItem(title: "Content Style", subtitle: assistant.uiNewChatContent?.displayName ?? "Global Default", showDivider: false) {
                        Picker("", selection: $assistant.uiNewChatContent) {
                            Text("Global").tag(NewChatContentStyle?.none)
                            ForEach(NewChatContentStyle.allCases) { s in Text(s.displayName).tag(NewChatContentStyle?.some(s)) }
                        }
                        .labelsHidden().tint(.white)
                    }
                }

                DomChatSettingsGroup(title: "Message & Chrome Overrides", cornerRadius: 16) {
                    triStatePicker("Show Character Avatar & Name", value: $assistant.uiShowAvatar)
                    triStatePicker("Message Bubbles", value: $assistant.uiShowBubbles)
                    triStatePicker("Token Statistics", value: $assistant.uiShowTokenStats)
                    triStatePicker("Auto Collapse Thinking", value: $assistant.uiAutoCollapseThinking)
                    triStatePicker("Show Message Jumper", value: $assistant.uiShowJumper)
                    triStatePicker("Jumper on Left Side", value: $assistant.uiJumperLeft)
                    triStatePicker("Code Block Word Wrap", value: $assistant.uiWordWrap)
                    triStatePicker("Auto Collapse Code Blocks", value: $assistant.uiAutoCollapseCode)
                    triStatePicker("Context Stacks", value: $assistant.uiShowContextStacks)
                }

                DomChatSettingsGroup(title: "Chat Text Scale Override", cornerRadius: 16) {
                    VStack(spacing: 10) {
                        DomChatSettingItem(
                            title: "Override Font Scale",
                            subtitle: assistant.uiFontScale == nil ? "Using global scale" : String(format: "%.0f%%", (assistant.uiFontScale ?? display.fontSizeRatio) * 100),
                            showDivider: false
                        ) {
                            DomChatGlassSwitch(isOn: Binding(
                                get: { assistant.uiFontScale != nil },
                                set: { on in assistant.uiFontScale = on ? display.fontSizeRatio : nil }
                            ))
                        }
                        DomChatExpandableContent(visible: assistant.uiFontScale != nil) {
                            DomChatSlider(
                                value: Binding(
                                    get: { assistant.uiFontScale ?? display.fontSizeRatio },
                                    set: { assistant.uiFontScale = $0 }
                                ),
                                in: 0.7...1.8,
                                step: 0.05,
                                label: "Character Font Scale",
                                stickyPoints: [1.0],
                                display: display,
                                valueFormatter: { "\(Int(($0 * 100).rounded()))%" }
                            )
                            .padding(.horizontal, 14)
                            .padding(.bottom, 12)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

private struct AssistantAdvancedSubPage: View {
    @Binding var assistant: AssistantProfile

    var body: some View {
        DomChatOneUIScaffold(title: "Advanced") {
            VStack(spacing: 14) {
                DomChatSettingsGroup(title: "TTS Autoplay Override") {
                    Picker("TTS Autoplay", selection: $assistant.ttsAutoplayMode) {
                        Text("Global").tag(TtsAutoplayMode?.none)
                        ForEach(TtsAutoplayMode.allCases) { m in Text(m.displayName).tag(TtsAutoplayMode?.some(m)) }
                    }
                    .padding(12)
                    .tint(.white)
                }

                DomChatSettingsGroup(title: "Message Template ({{ role }}, {{ message }}, {{ time }}, {{ date }})") {
                    TextField("Optional message wrapper template...", text: $assistant.messageTemplate, axis: .vertical)
                        .lineLimit(5...10)
                        .font(.caption.monospaced())
                        .foregroundStyle(.white)
                        .padding(14)
                }

                DomChatSettingsGroup(title: "Character Regex Scripts (\(assistant.messageRegexes.count))") {
                    ForEach(Array(assistant.messageRegexes.enumerated()), id: \.element.id) { idx, rule in
                        DomChatSettingItem(title: rule.scriptName, subtitle: rule.findRegex, showDivider: idx < assistant.messageRegexes.count - 1) {
                            DomChatGlassSwitch(isOn: $assistant.messageRegexes[idx].enabled)
                        }
                    }
                    Button("+ Add Regex Script") {
                        assistant.messageRegexes.append(PresetRegexRule(scriptName: "Character Script"))
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 42)
                }
            }
            .padding(.horizontal, 16)
        }
        .domChatKeyboardDoneToolbar()
    }
}
