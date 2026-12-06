import SwiftUI
import DomChatContracts
import DomChatDesignSystem

public enum AppScreenRoute: Hashable, Sendable {
    case settings
    case displaySettings
    case providersSettings
    case presetsSettings
    case assistantsAndPersonas
    case stats
    case imagine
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
                case .assistantsAndPersonas:
                    AssistantsAndPersonasView(
                        settingsStore: container.settingsStore,
                        chatService: container.chatService
                    )
                case .stats:
                    StatsOverviewView(chatService: container.chatService)
                case .imagine:
                    ImagineView()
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
                    Label("Characters & Personas", systemImage: "person.2")
                }
            }

            Section("Behavior") {
                Toggle(
                    "New Chat with Generical on Cold Start",
                    isOn: Binding(
                        get: { settingsStore.createNewConversationOnStart },
                        set: { settingsStore.createNewConversationOnStart = $0 }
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

    @State private var showNewCharacterSheet = false
    @State private var newName = ""
    @State private var newSystemPrompt = ""

    public init(settingsStore: any SettingsStoring, chatService: any ChatServiceProtocol) {
        self.settingsStore = settingsStore
        self.chatService = chatService
    }

    public var body: some View {
        List {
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
                }
            }

            Section("Characters") {
                ForEach(settingsStore.assistants.filter { !$0.isDeleted }) { assistant in
                    Button {
                        Task { _ = await chatService.createNewConversation(assistantId: assistant.id) }
                    } label: {
                        HStack {
                            Text(assistant.effectiveDisplayName)
                                .foregroundStyle(.primary)
                            Spacer()
                            if assistant.isDefault {
                                Text("Default").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Button {
                    showNewCharacterSheet = true
                } label: {
                    Label("Create Character", systemImage: "plus")
                }
            }
        }
        .navigationTitle("Characters & Personas")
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

public struct StatsOverviewView: View {
    private let chatService: any ChatServiceProtocol

    public init(chatService: any ChatServiceProtocol) {
        self.chatService = chatService
    }

    public var body: some View {
        List {
            Section("Overview") {
                LabeledContent("Saved Conversations", value: "\(chatService.conversations.count)")
                LabeledContent("Active Context Usage", value: "\(chatService.currentContextBreakdown.usedInputTokens.formatted()) tokens")
            }
        }
        .navigationTitle("Statistics")
        .navigationBarTitleDisplayMode(.inline)
    }
}

public struct ImagineView: View {
    public init() {}

    public var body: some View {
        ContentUnavailableView(
            "Image Generation",
            systemImage: "wand.and.stars",
            description: Text("Configure an OpenAI or Gemini image model in Sprint 3 to generate gallery art directly on iOS.")
        )
        .navigationTitle("Imagine")
    }
}
