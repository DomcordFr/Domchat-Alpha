import SwiftUI
import UniformTypeIdentifiers
import DomChatContracts
import DomChatDesignSystem

public enum AppScreenRoute: Hashable, Sendable {
    case settings
    case displaySettings
    case providersSettings
    case presetsSettings
    case lorebooks
    case assistantsAndPersonas
    case characterHub
    case stats
    case imagine
    case backup
}

public struct DomChatRootView: View {
    private let container: any AppContainerProtocol

    @State private var navPath: [AppScreenRoute] = []
    @State private var isDrawerOpen: Bool = false
    @State private var showAssistantPicker: Bool = false

    public init(container: any AppContainerProtocol) {
        self.container = container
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
                    DisplaySettingsView(
                        settingsStore: container.settingsStore,
                        haptics: container.haptics
                    )
                case .providersSettings:
                    ProvidersSettingsView(
                        settingsStore: container.settingsStore,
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
                case .stats:
                    StatsDashboardView(
                        statsProvider: container.statsProvider,
                        display: display
                    )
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
        .task {
            await container.chatService.loadInitialConversation(
                createNewOnStart: container.settingsStore.createNewConversationOnStart
            )
        }
        .preferredColorScheme(
            display.colorScheme == .light ? .light : (display.colorScheme == .dark ? .dark : nil)
        )
    }
}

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

    public var body: some View {
        List {
            Section("Interface & Style") {
                Button {
                    haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                    onSelectRoute(.displaySettings)
                } label: {
                    Label("Display, Liquid Glass & Themes", systemImage: "sparkles.rectangle.stack")
                }

                Button {
                    haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                    onSelectRoute(.presetsSettings)
                } label: {
                    Label("Prompt Presets & Regex Scripts", systemImage: "slider.horizontal.3")
                }

                Button {
                    haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                    onSelectRoute(.lorebooks)
                } label: {
                    Label("Lorebooks & World Info", systemImage: "book.closed.fill")
                }
            }

            Section("Models & Characters") {
                Button {
                    haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                    onSelectRoute(.providersSettings)
                } label: {
                    Label("AI Providers & API Keys", systemImage: "cpu")
                }

                Button {
                    haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                    onSelectRoute(.assistantsAndPersonas)
                } label: {
                    Label("Characters, Cards & Personas", systemImage: "person.2")
                }

                Button {
                    haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                    onSelectRoute(.characterHub)
                } label: {
                    Label("Character Hub", systemImage: "globe")
                }
            }

            Section("Data & Behavior") {
                Button {
                    haptics.perform(.pop, enabled: settingsStore.displaySetting.enableUIHaptics)
                    onSelectRoute(.backup)
                } label: {
                    Label("Import Android Backup (.zip)", systemImage: "archivebox.fill")
                }

                Toggle(
                    "New Chat with Generical on Cold Start",
                    isOn: Binding(
                        get: { settingsStore.createNewConversationOnStart },
                        set: { settingsStore.createNewConversationOnStart = $0 }
                    )
                )

                Toggle(
                    "Enable Character Hub",
                    isOn: Binding(
                        get: { settingsStore.displaySetting.enableJanitorHub },
                        set: { enabled in settingsStore.updateDisplaySetting { $0.enableJanitorHub = enabled } }
                    )
                )
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
    }
}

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
                            Circle()
                                .fill(Color.accentColor.opacity(0.22))
                                .frame(width: 38, height: 38)
                                .overlay {
                                    Text(String(assistant.effectiveDisplayName.prefix(1)).uppercased())
                                        .font(.headline)
                                }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(assistant.effectiveDisplayName)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(assistant.isDefault ? "Default Generic Assistant" : "Custom Character")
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

public struct AssistantsAndPersonasView: View {
    private let settingsStore: any SettingsStoring
    private let chatService: any ChatServiceProtocol
    private let cardCodec: any CharacterCardCodecProtocol
    private let memoryManager: any MemoryManaging
    private let haptics: any HapticPerforming
    private let onOpenHub: () -> Void

    @State private var showNewCharacterSheet = false
    @State private var showCardImporter = false
    @State private var editingIndex: Int? = nil
    @State private var importError: String? = nil
    @State private var newName = ""
    @State private var newSystemPrompt = ""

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

            Section("Active Persona") {
                if let idx = settingsStore.personas.indices.first {
                    TextField("Your Name", text: Binding(
                        get: { settingsStore.personas[idx].name },
                        set: { settingsStore.personas[idx].name = $0 }
                    ))
                    TextField("Pronouns", text: Binding(
                        get: { settingsStore.personas[idx].pronouns },
                        set: { settingsStore.personas[idx].pronouns = $0 }
                    ))
                    TextField("Persona Bio / Lore", text: Binding(
                        get: { settingsStore.personas[idx].description },
                        set: { settingsStore.personas[idx].description = $0 }
                    ), axis: .vertical)
                    .lineLimit(2...5)
                }
            }

            Section("Actions") {
                Button {
                    showCardImporter = true
                } label: {
                    Label("Import Character Card (.png / .json)", systemImage: "person.badge.plus")
                }
                Button {
                    onOpenHub()
                } label: {
                    Label("Browse Character Hub", systemImage: "globe")
                }
                Button {
                    showNewCharacterSheet = true
                } label: {
                    Label("Create Character", systemImage: "plus")
                }
            }

            Section("Characters (\(settingsStore.assistants.filter { !$0.isDeleted }.count))") {
                ForEach(Array(settingsStore.assistants.enumerated()), id: \.element.id) { idx, assistant in
                    if !assistant.isDeleted {
                        NavigationLink {
                            CharacterDetailEditorView(
                                assistant: Binding(
                                    get: { settingsStore.assistants[idx] },
                                    set: { settingsStore.assistants[idx] = $0 }
                                ),
                                lorebooks: settingsStore.lorebooks,
                                cardCodec: cardCodec,
                                memoryManager: memoryManager,
                                onStartChat: {
                                    Task { _ = await chatService.createNewConversation(assistantId: assistant.id) }
                                }
                            )
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(assistant.effectiveDisplayName)
                                        .font(.headline)
                                    Text(assistant.isDefault ? "Default Generic Assistant" : (assistant.creator ?? "Character"))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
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
                    if !parsed.embeddedRegexes.isEmpty {
                        // Store any card regexes in global list via SettingsStore if missing
                        for rule in parsed.embeddedRegexes where !settingsStore.globalRegexes.contains(where: { $0.id == rule.id }) {
                            settingsStore.globalRegexes.append(rule)
                        }
                    }
                    settingsStore.assistants.append(parsed.assistant)
                }
                haptics.perform(.success, enabled: settingsStore.displaySetting.enableUIHaptics)
            } catch {
                importError = error.localizedDescription
                haptics.perform(.error, enabled: settingsStore.displaySetting.enableUIHaptics)
            }
        }
        .sheet(isPresented: $showNewCharacterSheet) {
            NavigationStack {
                Form {
                    TextField("Character Name", text: $newName)
                    TextField("System Prompt / Card", text: $newSystemPrompt, axis: .vertical)
                        .lineLimit(4...10)
                }
                .navigationTitle("New Character")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showNewCharacterSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") {
                            let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            let profile = AssistantProfile(
                                name: trimmed,
                                systemPrompt: newSystemPrompt
                            )
                            settingsStore.assistants.append(profile)
                            newName = ""
                            newSystemPrompt = ""
                            showNewCharacterSheet = false
                        }
                    }
                }
            }
        }
    }
}

private struct CharacterDetailEditorView: View {
    @Binding var assistant: AssistantProfile
    let lorebooks: [Lorebook]
    let cardCodec: any CharacterCardCodecProtocol
    let memoryManager: any MemoryManaging
    let onStartChat: () -> Void

    var body: some View {
        Form {
            Section {
                Button("Start New Chat with \(assistant.effectiveDisplayName)", action: onStartChat)
                NavigationLink("Memories & Recall") {
                    MemorySettingsView(
                        assistant: assistant,
                        memoryManager: memoryManager,
                        onToggleMemory: { assistant.enableMemory = $0 }
                    )
                }
            }

            Section("Identity") {
                TextField("Name", text: $assistant.name)
                TextField("System Prompt", text: $assistant.systemPrompt, axis: .vertical)
                    .lineLimit(4...10)
                TextField("First Greeting", text: $assistant.firstMessage, axis: .vertical)
                    .lineLimit(3...8)
            }

            if !lorebooks.isEmpty {
                Section("Attached Lorebooks") {
                    ForEach(lorebooks) { lb in
                        Toggle(lb.name, isOn: Binding(
                            get: { assistant.enabledLorebookIds.contains(lb.id) },
                            set: { on in
                                if on {
                                    assistant.enabledLorebookIds.insert(lb.id)
                                } else {
                                    assistant.enabledLorebookIds.remove(lb.id)
                                }
                            }
                        ))
                    }
                }
            }

            if let exported = try? cardCodec.exportCharacterCardV2JSON(assistant) {
                Section("Export") {
                    ShareLink(item: exported, preview: SharePreview("\(assistant.name)_card_v2.json")) {
                        Label("Export V2 Character Card (.json)", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .navigationTitle(assistant.effectiveDisplayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}
