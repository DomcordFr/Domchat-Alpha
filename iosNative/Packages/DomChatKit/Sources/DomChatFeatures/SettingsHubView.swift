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
    case chatsSettings
    case contextBudget
    case rpOptimizations
    case promptInjections
    case providersSettings
    case presetsSettings
    case lorebooks
    case assistantsAndPersonas
    case characterHub
    case ttsSettings
    case stats
    case imagine
    case backup
    case about
}

public struct DomChatRootView: View {
    private let container: any AppContainerProtocol

    @State private var navPath: [AppScreenRoute] = []
    @State private var isDrawerOpen: Bool = false
    @State private var showAssistantPicker: Bool = false
    @State private var showOnboarding: Bool = false

    public init(container: any AppContainerProtocol) {
        self.container = container
        self._showOnboarding = State(initialValue: !container.settingsStore.hasCompletedOnboarding)
    }

    private var display: DisplaySetting { container.settingsStore.displaySetting }
    private var palette: DomChatThemePalette {
        DomChatThemePalette.resolve(
            id: display.themeId,
            dark: display.colorScheme != .light,
            isOled: display.uiSurfaceTier == .oled
        )
    }

    public var body: some View {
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
                        withAnimation(.spring(duration: 0.34, bounce: 0.14)) {
                            isDrawerOpen = true
                        }
                    },
                    onOpenPresets: {
                        navPath.append(.presetsSettings)
                    },
                    onOpenAssistantPicker: {
                        showAssistantPicker = true
                    }
                )

                if !isDrawerOpen {
                    Color.clear
                        .frame(width: 24)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 16, coordinateSpace: .local)
                                .onEnded { value in
                                    if value.translation.width > 50 {
                                        withAnimation(.spring(duration: 0.32, bounce: 0.14)) {
                                            isDrawerOpen = true
                                        }
                                    }
                                }
                        )
                }

                if isDrawerOpen {
                    Color.black.opacity(0.45)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.spring(duration: 0.28, bounce: 0)) {
                                isDrawerOpen = false
                            }
                        }

                    SideDrawerView(
                        settingsStore: container.settingsStore,
                        chatService: container.chatService,
                        haptics: container.haptics,
                        palette: palette,
                        onNavigate: { dest in
                            withAnimation(.spring(duration: 0.28, bounce: 0)) {
                                isDrawerOpen = false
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
                            case .characters:
                                navPath.append(.assistantsAndPersonas)
                            case .settings:
                                navPath.append(.settings)
                            }
                        },
                        onOpenAssistantPicker: {
                            showAssistantPicker = true
                        },
                        onClose: {
                            withAnimation(.spring(duration: 0.28, bounce: 0)) {
                                isDrawerOpen = false
                            }
                        }
                    )
                    .frame(width: 310)
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 24, coordinateSpace: .local)
                            .onEnded { value in
                                if value.translation.width < -55 {
                                    withAnimation(.spring(duration: 0.28, bounce: 0)) {
                                        isDrawerOpen = false
                                    }
                                }
                            }
                    )
                    .transition(.move(edge: .leading))
                }
            }
            .navigationDestination(for: AppScreenRoute.self) { route in
                switch route {
                case .settings:
                    SettingsHubView(
                        settingsStore: container.settingsStore,
                        haptics: container.haptics,
                        onSelectRoute: { navPath.append($0) }
                    )
                case .displaySettings:
                    DisplaySettingsView(settingsStore: container.settingsStore, haptics: container.haptics)
                case .chatsSettings:
                    ChatsSettingsView(settingsStore: container.settingsStore, haptics: container.haptics)
                case .contextBudget:
                    ContextBudgetSettingsView(settingsStore: container.settingsStore)
                case .rpOptimizations:
                    RpOptimizationsSettingsView(settingsStore: container.settingsStore)
                case .promptInjections:
                    PromptInjectionsSettingsView(settingsStore: container.settingsStore)
                case .providersSettings:
                    ProvidersSettingsView(
                        settingsStore: container.settingsStore,
                        aiClient: container.aiClient,
                        keychain: container.keychain,
                        haptics: container.haptics
                    )
                case .presetsSettings:
                    PresetsSettingsView(
                        settingsStore: container.settingsStore,
                        presetCodec: container.presetCodec,
                        regexCodec: container.regexCodec,
                        haptics: container.haptics
                    )
                case .lorebooks:
                    LorebooksView(
                        settingsStore: container.settingsStore,
                        lorebookCodec: container.lorebookCodec,
                        haptics: container.haptics
                    )
                case .assistantsAndPersonas:
                    AssistantsAndPersonasView(
                        settingsStore: container.settingsStore,
                        chatService: container.chatService,
                        cardCodec: container.characterCardCodec,
                        memoryManager: container.memoryManager,
                        haptics: container.haptics,
                        onOpenHub: { navPath.append(.characterHub) }
                    )
                case .characterHub:
                    CharacterHubView(
                        hubClient: container.characterHub,
                        settingsStore: container.settingsStore,
                        chatService: container.chatService,
                        haptics: container.haptics,
                        onImportedAndStartChat: { navPath.removeAll() }
                    )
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
        .sheet(isPresented: $showAssistantPicker) {
            AssistantPickerSheet(
                settingsStore: container.settingsStore,
                chatService: container.chatService,
                haptics: container.haptics,
                onDismiss: { showAssistantPicker = false }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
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
        .preferredColorScheme(
            display.colorScheme == .light ? .light : (display.colorScheme == .dark ? .dark : nil)
        )
    }
}

// MARK: - Styled Liquid Glass / Frosted / OLED Settings Hub

public struct SettingsHubView: View {
    private let settingsStore: any SettingsStoring
    private let haptics: any HapticPerforming
    private let onSelectRoute: (AppScreenRoute) -> Void

    public init(
        settingsStore: any SettingsStoring,
        haptics: any HapticPerforming,
        onSelectRoute: @escaping (AppScreenRoute) -> Void
    ) {
        self.settingsStore = settingsStore
        self.haptics = haptics
        self.onSelectRoute = onSelectRoute
    }

    private var display: DisplaySetting { settingsStore.displaySetting }
    private var palette: DomChatThemePalette {
        DomChatThemePalette.resolve(id: display.themeId, dark: display.colorScheme != .light, isOled: display.uiSurfaceTier == .oled)
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                groupCard(title: "Appearance & Chat") {
                    settingsRow(icon: "sparkles.rectangle.stack", tint: .cyan, title: "Display, Liquid Glass & Themes", subtitle: "\(display.uiSurfaceTier.displayName) · \(display.themeId.displayName)", route: .displaySettings)
                    Divider().opacity(0.14)
                    settingsRow(icon: "bubble.left.and.bubble.right.fill", tint: .blue, title: "Chat Layout & Behavior", subtitle: "\(display.chatMessageStyle.displayName) · Auto-Title", route: .chatsSettings)
                    Divider().opacity(0.14)
                    settingsRow(icon: "gauge.with.needle.fill", tint: .orange, title: "Context Budget & Pruning", subtitle: "\(display.contextBudgetConfig.maxContextTokens / 1000)k window", route: .contextBudget)
                }

                groupCard(title: "Roleplay Engine") {
                    settingsRow(icon: "slider.horizontal.3", tint: .purple, title: "Prompt Presets & Regex Scripts", subtitle: "\(settingsStore.chatPresets.count) presets · \(settingsStore.globalRegexes.count) global regex", route: .presetsSettings)
                    Divider().opacity(0.14)
                    settingsRow(icon: "text.insert", tint: .indigo, title: "Global Prompt Injections", subtitle: "\(settingsStore.globalPromptInjections.count) depth injections", route: .promptInjections)
                    Divider().opacity(0.14)
                    settingsRow(icon: "book.closed.fill", tint: .mint, title: "Lorebooks & World Info", subtitle: "\(settingsStore.lorebooks.count) lorebooks", route: .lorebooks)
                    Divider().opacity(0.14)
                    settingsRow(icon: "theatermasks.fill", tint: .pink, title: "RP Optimizations & Styling", subtitle: "Prefill, Continue, Impersonate & highlight rules", route: .rpOptimizations)
                }

                groupCard(title: "Characters, Models & Voice") {
                    settingsRow(icon: "cpu", tint: .green, title: "AI Providers & Models", subtitle: "\(settingsStore.providers.filter(\.enabled).count) active providers", route: .providersSettings)
                    Divider().opacity(0.14)
                    settingsRow(icon: "person.2.fill", tint: .teal, title: "Characters, Cards & Personas", subtitle: "\(settingsStore.assistants.filter { !$0.isDeleted }.count) characters · \(settingsStore.personas.count) personas", route: .assistantsAndPersonas)
                    Divider().opacity(0.14)
                    settingsRow(icon: "globe", tint: .indigo, title: "Character Hub (JAI / DataCat)", subtitle: display.enableJanitorHub ? "Enabled" : "Hidden", route: .characterHub)
                    Divider().opacity(0.14)
                    settingsRow(icon: "speaker.wave.3.fill", tint: .yellow, title: "Voice & TTS", subtitle: settingsStore.activeTTSProvider()?.name ?? "Apple System Voice", route: .ttsSettings)
                }

                groupCard(title: "Data & Info") {
                    settingsRow(icon: "archivebox.fill", tint: .brown, title: "Backup Import, Export & Storage", subtitle: "Android .zip & iOS portable backup", route: .backup)
                    Divider().opacity(0.14)
                    settingsRow(icon: "info.circle.fill", tint: .gray, title: "About DomChat", subtitle: "Version 1.1.0", route: .about)
                }
            }
            .padding(16)
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
    }

    private func groupCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.onSurfaceVariant)
                .padding(.horizontal, 6)

            VStack(spacing: 2) {
                content()
            }
            .padding(12)
            .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: DomChatTokens.cardRadius), display: display)
        }
    }

    private func settingsRow(icon: String, tint: Color, title: String, subtitle: String, route: AppScreenRoute) -> some View {
        Button {
            haptics.perform(.pop, enabled: display.enableUIHaptics)
            onSelectRoute(route)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(tint.gradient, in: RoundedRectangle(cornerRadius: 9))

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.onSurface)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(palette.onSurfaceVariant)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.onSurfaceVariant)
            }
            .padding(.vertical, 6)
        }
    }
}

// MARK: - Assistant Picker Sheet

private struct AssistantPickerSheet: View {
    let settingsStore: any SettingsStoring
    let chatService: any ChatServiceProtocol
    let haptics: any HapticPerforming
    let onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(settingsStore.assistants.filter { !$0.isDeleted }) { assistant in
                    let isSelected = chatService.activeConversation.assistantId == assistant.id
                    Button {
                        haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                        Task {
                            _ = await chatService.createNewConversation(assistantId: assistant.id)
                            onDismiss()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            DomChatAvatarView(
                                source: assistant.avatar,
                                fallbackName: assistant.effectiveDisplayName,
                                size: 40
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(assistant.effectiveDisplayName)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(assistant.isDefault ? "Default Generic Assistant" : (assistant.creator ?? "Custom Character"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.tint)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Choose Character")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Characters & Multi-Persona Manager

public struct AssistantsAndPersonasView: View {
    private let settingsStore: any SettingsStoring
    private let chatService: any ChatServiceProtocol
    private let cardCodec: any CharacterCardCodecProtocol
    private let memoryManager: any MemoryManaging
    private let haptics: any HapticPerforming
    private let onOpenHub: () -> Void

    @State private var showNewCharacterSheet = false
    @State private var showNewPersonaSheet = false
    @State private var showCardImporter = false
    @State private var importError: String? = nil
    @State private var newName = ""
    @State private var newSystemPrompt = ""
    @State private var newPersonaName = ""
    @State private var newPersonaPronouns = ""
    @State private var newPersonaBio = ""

    public init(
        settingsStore: any SettingsStoring,
        chatService: any ChatServiceProtocol,
        cardCodec: any CharacterCardCodecProtocol,
        memoryManager: any MemoryManaging,
        haptics: any HapticPerforming,
        onOpenHub: @escaping () -> Void
    ) {
        self.settingsStore = settingsStore
        self.chatService = chatService
        self.cardCodec = cardCodec
        self.memoryManager = memoryManager
        self.haptics = haptics
        self.onOpenHub = onOpenHub
    }

    public var body: some View {
        List {
            if let importError {
                Section {
                    Label(importError, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            Section("User Personas (\(settingsStore.personas.count))") {
                ForEach(settingsStore.personas) { persona in
                    let active = (settingsStore.displaySetting.activePersonaId ?? settingsStore.personas.first?.id) == persona.id
                    NavigationLink {
                        Form {
                            Section("Persona Details") {
                                TextField("Name", text: personaFieldBinding(id: persona.id, fallback: persona, keyPath: \.name))
                                TextField("Pronouns (e.g. they/them)", text: personaFieldBinding(id: persona.id, fallback: persona, keyPath: \.pronouns))
                                TextField("Bio / Description", text: personaFieldBinding(id: persona.id, fallback: persona, keyPath: \.description), axis: .vertical)
                                    .lineLimit(3...8)
                            }
                            if !settingsStore.lorebooks.isEmpty {
                                Section("Persona Lorebooks") {
                                    ForEach(settingsStore.lorebooks) { lb in
                                        Toggle(lb.name, isOn: Binding(
                                            get: { settingsStore.personas.first(where: { $0.id == persona.id })?.enabledLorebookIds.contains(lb.id.uuidString) ?? false },
                                            set: { on in
                                                if let pi = settingsStore.personas.firstIndex(where: { $0.id == persona.id }) {
                                                    if on { settingsStore.personas[pi].enabledLorebookIds.insert(lb.id.uuidString) }
                                                    else { settingsStore.personas[pi].enabledLorebookIds.remove(lb.id.uuidString) }
                                                }
                                            }
                                        ))
                                    }
                                }
                            }
                            Section {
                                Button("Set as Active Persona") {
                                    settingsStore.updateDisplaySetting { $0.activePersonaId = persona.id }
                                }
                            }
                        }
                        .navigationTitle(persona.name)
                    } label: {
                        HStack(spacing: 10) {
                            DomChatAvatarView(source: persona.avatar, fallbackName: persona.name, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(persona.name).font(.subheadline.weight(.semibold))
                                Text(persona.pronouns.isEmpty ? "Tap to edit" : persona.pronouns)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if active {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    guard settingsStore.personas.count > 1 else { return }
                    settingsStore.personas.remove(atOffsets: offsets)
                }

                Button { showNewPersonaSheet = true } label: {
                    Label("Add User Persona", systemImage: "person.badge.plus")
                }
            }

            Section("Character Actions") {
                Button { showCardImporter = true } label: {
                    Label("Import Character Card (.png / .json)", systemImage: "square.and.arrow.down")
                }
                Button { onOpenHub() } label: {
                    Label("Browse Character Hub", systemImage: "globe")
                }
                Button { showNewCharacterSheet = true } label: {
                    Label("Create New Character", systemImage: "plus")
                }
            }

            Section("Characters (\(settingsStore.assistants.filter { !$0.isDeleted }.count))") {
                ForEach(settingsStore.assistants.filter { !$0.isDeleted }) { assistant in
                    NavigationLink {
                        CharacterDetailEditorView(
                            assistant: Binding(
                                get: { settingsStore.assistants.first(where: { $0.id == assistant.id }) ?? assistant },
                                set: { updated in
                                    if let i = settingsStore.assistants.firstIndex(where: { $0.id == assistant.id }) {
                                        settingsStore.assistants[i] = updated
                                    }
                                }
                            ),
                            settingsStore: settingsStore,
                            cardCodec: cardCodec,
                            memoryManager: memoryManager,
                            onStartChat: {
                                Task { _ = await chatService.createNewConversation(assistantId: assistant.id) }
                            }
                        )
                    } label: {
                        HStack(spacing: 12) {
                            DomChatAvatarView(source: assistant.avatar, fallbackName: assistant.effectiveDisplayName, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(assistant.effectiveDisplayName).font(.headline)
                                Text(assistant.isDefault ? "Default Generic Assistant" : (assistant.creator ?? "Character"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Characters & Personas")
        .fileImporter(
            isPresented: $showCardImporter,
            allowedContentTypes: [.png, .json, .data],
            allowsMultipleSelection: true
        ) { result in
            importError = nil
            do {
                let urls = try result.get()
                for url in urls {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    let parsed = try cardCodec.parseCharacterCard(data: data, fileName: url.lastPathComponent)
                    if let lb = parsed.embeddedLorebook {
                        settingsStore.lorebooks.append(lb)
                    }
                    for rule in parsed.embeddedRegexes where !settingsStore.globalRegexes.contains(where: { $0.id == rule.id }) {
                        settingsStore.globalRegexes.append(rule)
                    }
                    var profile = parsed.assistant
                    if let imgData = parsed.avatarImageData,
                       let savedPath = settingsStore.saveLocalAssetImage(data: imgData, folder: "avatars", fileExtension: "png") {
                        profile.avatar = .file(path: savedPath)
                    }
                    settingsStore.assistants.append(profile)
                }
                haptics.perform(.success, enabled: settingsStore.displaySetting.enableUIHaptics)
            } catch {
                importError = error.localizedDescription
                haptics.perform(.error, enabled: settingsStore.displaySetting.enableUIHaptics)
            }
        }
        .sheet(isPresented: $showNewPersonaSheet) {
            NavigationStack {
                Form {
                    TextField("Persona Name", text: $newPersonaName)
                    TextField("Pronouns", text: $newPersonaPronouns)
                    TextField("Persona Bio", text: $newPersonaBio, axis: .vertical).lineLimit(3...6)
                }
                .navigationTitle("New Persona")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showNewPersonaSheet = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") {
                            let clean = newPersonaName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            let p = UserPersona(name: clean, pronouns: newPersonaPronouns, description: newPersonaBio)
                            settingsStore.personas.append(p)
                            settingsStore.updateDisplaySetting { $0.activePersonaId = p.id }
                            newPersonaName = ""; newPersonaPronouns = ""; newPersonaBio = ""
                            showNewPersonaSheet = false
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showNewCharacterSheet) {
            NavigationStack {
                Form {
                    TextField("Character Name", text: $newName)
                    TextField("System Prompt / Card", text: $newSystemPrompt, axis: .vertical).lineLimit(4...10)
                }
                .navigationTitle("New Character")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showNewCharacterSheet = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") {
                            let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            settingsStore.assistants.append(AssistantProfile(name: trimmed, systemPrompt: newSystemPrompt))
                            newName = ""; newSystemPrompt = ""
                            showNewCharacterSheet = false
                        }
                    }
                }
            }
        }
    }

    private func personaFieldBinding(id: String, fallback: UserPersona, keyPath: WritableKeyPath<UserPersona, String>) -> Binding<String> {
        Binding(
            get: { (settingsStore.personas.first(where: { $0.id == id }) ?? fallback)[keyPath: keyPath] },
            set: { val in
                if let i = settingsStore.personas.firstIndex(where: { $0.id == id }) {
                    settingsStore.personas[i][keyPath: keyPath] = val
                }
            }
        )
    }
}

// MARK: - Full Character Detail Editor Sub-Pages

private struct CharacterDetailEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var assistant: AssistantProfile
    let settingsStore: any SettingsStoring
    let cardCodec: any CharacterCardCodecProtocol
    let memoryManager: any MemoryManaging
    let onStartChat: () -> Void

    @State private var selectedAvatarPhoto: PhotosPickerItem? = nil
    @State private var selectedWallpaperPhoto: PhotosPickerItem? = nil
    @State private var newAltGreeting = ""
    @State private var pngExportURL: URL? = nil

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    DomChatAvatarView(source: assistant.avatar, fallbackName: assistant.effectiveDisplayName, size: 58)
                    VStack(alignment: .leading, spacing: 6) {
                        PhotosPicker(selection: $selectedAvatarPhoto, matching: .images) {
                            Label("Change Avatar (auto-square crop)", systemImage: "photo.crop")
                                .font(.subheadline)
                        }
                        Button("Start New Chat with \(assistant.effectiveDisplayName)", action: onStartChat)
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }

            Section("Roleplay Sub-Pages") {
                NavigationLink("Core Roleplay Card & Notes") {
                    Form {
                        TextField("Internal Name", text: $assistant.name)
                        TextField("Display Name", text: Binding(get: { assistant.displayName ?? "" }, set: { assistant.displayName = $0.isEmpty ? nil : $0 }))
                        TextField("In-Chat Name ({{char}})", text: Binding(get: { assistant.chatName ?? "" }, set: { assistant.chatName = $0.isEmpty ? nil : $0 }))
                        TextField("System Prompt / Description", text: $assistant.systemPrompt, axis: .vertical).lineLimit(5...15)
                        TextField("Personality", text: Binding(get: { assistant.personality ?? "" }, set: { assistant.personality = $0.isEmpty ? nil : $0 }), axis: .vertical).lineLimit(3...8)
                        TextField("Scenario", text: Binding(get: { assistant.scenario ?? "" }, set: { assistant.scenario = $0.isEmpty ? nil : $0 }), axis: .vertical).lineLimit(3...8)
                        TextField("Example Dialogue", text: Binding(get: { assistant.exampleDialogue ?? "" }, set: { assistant.exampleDialogue = $0.isEmpty ? nil : $0 }), axis: .vertical).lineLimit(3...10)
                        TextField("Creator Notes", text: Binding(get: { assistant.creatorNotes ?? "" }, set: { assistant.creatorNotes = $0.isEmpty ? nil : $0 }), axis: .vertical).lineLimit(2...6)
                    }
                    .navigationTitle("Core Roleplay")
                }

                NavigationLink("Greetings & Alternate Openings (\(1 + assistant.alternateGreetings.count))") {
                    List {
                        Section("First Greeting") {
                            TextField("First Greeting", text: $assistant.firstMessage, axis: .vertical).lineLimit(4...12)
                        }
                        Section("Alternate Greetings") {
                            ForEach(Array(assistant.alternateGreetings.enumerated()), id: \.offset) { idx, _ in
                                HStack {
                                    TextField(
                                        "Alt #\(idx + 1)",
                                        text: Binding(
                                            get: { idx < assistant.alternateGreetings.count ? assistant.alternateGreetings[idx] : "" },
                                            set: { val in
                                                if idx < assistant.alternateGreetings.count {
                                                    assistant.alternateGreetings[idx] = val
                                                }
                                            }
                                        ),
                                        axis: .vertical
                                    )
                                    .lineLimit(2...8)
                                    Button(role: .destructive) {
                                        if idx < assistant.alternateGreetings.count {
                                            assistant.alternateGreetings.remove(at: idx)
                                        }
                                    } label: {
                                        Image(systemName: "trash").font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                            HStack {
                                TextField("New alternate greeting...", text: $newAltGreeting)
                                Button("Add") {
                                    let t = newAltGreeting.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !t.isEmpty else { return }
                                    assistant.alternateGreetings.append(t)
                                    newAltGreeting = ""
                                }
                            }
                        }
                    }
                    .navigationTitle("Greetings")
                }

                NavigationLink("Memories & Recall") {
                    MemorySettingsView(
                        assistant: assistant,
                        memoryManager: memoryManager,
                        onToggleMemory: { assistant.enableMemory = $0 },
                        onSelectMemoryMode: { assistant.memoryMode = $0 }
                    )
                }

                NavigationLink("Per-Character Theme & Wallpaper") {
                    Form {
                        Picker("Theme Override", selection: $assistant.overrideThemeId) {
                            Text("Inherit Global Theme").tag(ThemePaletteID?.none)
                            ForEach(ThemePaletteID.allCases) { t in
                                Text(t.displayName).tag(ThemePaletteID?.some(t))
                            }
                        }
                        PhotosPicker(selection: $selectedWallpaperPhoto, matching: .images) {
                            Label("Choose Character Wallpaper", systemImage: "photo")
                        }
                        if assistant.overrideWallpaperPath != nil {
                            Button("Clear Character Wallpaper", role: .destructive) {
                                assistant.overrideWallpaperPath = nil
                            }
                        }
                    }
                    .navigationTitle("Character Appearance")
                }

                NavigationLink("Spontaneous Messages & Samplers") {
                    Form {
                        Section("Spontaneous Check-Ins") {
                            Toggle("Enable Spontaneous Check-Ins", isOn: $assistant.enableSpontaneousMessages)
                                .onChange(of: assistant.enableSpontaneousMessages) { _, on in
                                    if on {
                                        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
                                    }
                                }
                            Stepper("Interval: \(assistant.spontaneousIntervalMinutes) min", value: $assistant.spontaneousIntervalMinutes, in: 5...1440, step: 15)
                        }
                        Section("Sampler Overrides") {
                            Stepper("Max Tokens: \(assistant.maxTokens ?? 0)", value: Binding(get: { assistant.maxTokens ?? 0 }, set: { assistant.maxTokens = $0 == 0 ? nil : $0 }), in: 0...16384, step: 256)
                        }
                    }
                    .navigationTitle("Behavior & Samplers")
                }
            }

            if !assistant.isDefault {
                Section {
                    Button("Delete Character", role: .destructive) {
                        assistant.isDeleted = true
                        dismiss()
                    }
                }
            }

            if !settingsStore.lorebooks.isEmpty {
                Section("Attached Lorebooks") {
                    ForEach(settingsStore.lorebooks) { lb in
                        Toggle(lb.name, isOn: Binding(
                            get: { assistant.enabledLorebookIds.contains(lb.id) },
                            set: { on in
                                if on { assistant.enabledLorebookIds.insert(lb.id) }
                                else { assistant.enabledLorebookIds.remove(lb.id) }
                            }
                        ))
                    }
                }
            }

            Section("Export V2 Character Card") {
                if let exported = try? cardCodec.exportCharacterCardV2JSON(assistant) {
                    ShareLink(item: exported, preview: SharePreview("\(assistant.name)_card_v2.json")) {
                        Label("Export V2 Card JSON", systemImage: "doc.text")
                    }
                }
                Button {
                    preparePNGExport()
                } label: {
                    Label("Build V2 Character Card (.png)", systemImage: "photo.badge.arrow.down")
                }
                if let pngExportURL {
                    ShareLink(item: pngExportURL) {
                        Label("Share \(assistant.name).png Card", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .navigationTitle(assistant.effectiveDisplayName)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: selectedAvatarPhoto) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data),
                   let cropped = cropSquarePNGData(img),
                   let path = settingsStore.saveLocalAssetImage(data: cropped, folder: "avatars", fileExtension: "png") {
                    assistant.avatar = .file(path: path)
                }
                selectedAvatarPhoto = nil
            }
        }
        .onChange(of: selectedWallpaperPhoto) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let path = settingsStore.saveLocalAssetImage(data: data, folder: "wallpapers", fileExtension: "jpg") {
                    assistant.overrideWallpaperPath = path
                }
                selectedWallpaperPhoto = nil
            }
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
            let x = (targetSide - drawW) / 2.0
            let y = (targetSide - drawH) / 2.0
            image.draw(in: CGRect(x: x, y: y, width: drawW, height: drawH))
        }
        return square.pngData()
    }

    private func preparePNGExport() {
        let basePNG: Data
        if case .file(let path) = assistant.avatar, let img = UIImage(contentsOfFile: path), let png = img.pngData() {
            basePNG = png
        } else {
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256))
            let img = renderer.image { ctx in
                UIColor.black.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
            }
            basePNG = img.pngData() ?? Data()
        }
        if let cardData = try? cardCodec.exportCharacterCardPNG(assistant, basePNGData: basePNG) {
            let outURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(assistant.name)_card.png")
            try? cardData.write(to: outURL, options: .atomic)
            pngExportURL = outURL
        }
    }
}
