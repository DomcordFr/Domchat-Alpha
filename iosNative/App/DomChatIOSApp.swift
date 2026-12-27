import SwiftUI
import UIKit
import BackgroundTasks
import UserNotifications
import DomChatContracts
import DomChatCore
import DomChatDesignSystem
import DomChatFeatures

@MainActor
final class LiveAppContainer: AppContainerProtocol {
    let keychain: any KeychainStoring
    let settingsStore: any SettingsStoring
    let chatService: any ChatServiceProtocol
    let aiClient: any AIStreamingClientProtocol
    let haptics: any HapticPerforming
    let presetCodec: any PresetCodecProtocol
    let regexCodec: any RegexCodecProtocol
    let characterCardCodec: any CharacterCardCodecProtocol
    let lorebookCodec: any LorebookCodecProtocol
    let memoryManager: any MemoryManaging
    let characterHub: any CharacterHubFetching
    let statsProvider: any StatsProviding
    let imageGenerator: any ImageGenerating
    let speechSynthesizer: any SpeechSynthesizing
    let backupImporter: any BackupImporting
    let initialRoute: AppScreenRoute?
    let initialDrawerOpen: Bool
    let databaseError: String?

    init() {
        let args = ProcessInfo.processInfo.arguments
        let isDemoMode = args.contains("--seed-demo")

        let kc: any KeychainStoring = isDemoMode ? InMemoryKeychainStore() : IOSKeychainStore()
        let settings: SettingsStore
        let database: AppDatabase
        var dbBootError: String? = nil

        if isDemoMode {
            let demoSuite = "com.domchat.demo.\(UUID().uuidString)"
            let demoDefaults = UserDefaults(suiteName: demoSuite) ?? .standard
            let tmpSettingsURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("domchat-demo-\(UUID().uuidString).json")
            settings = SettingsStore(settingsURL: tmpSettingsURL, defaults: demoDefaults)
            database = (try? AppDatabase(path: nil)) ?? {
                let p = FileManager.default.temporaryDirectory
                    .appendingPathComponent("domchat-demo-\(UUID().uuidString).sqlite").path
                return try! AppDatabase(path: p)
            }()
            settings.hasCompletedOnboarding = true
            settings.createNewConversationOnStart = false
            Self.seedDemoData(settings: settings, database: database, args: args)
        } else {
            settings = SettingsStore()
            var opened: AppDatabase? = nil
            var lastErr: Error? = nil
            for attempt in 0..<2 {
                do {
                    opened = try AppDatabase.makePersistent()
                    break
                } catch {
                    lastErr = error
                    if attempt == 0 { Thread.sleep(forTimeInterval: 0.25) }
                }
            }
            if let opened {
                database = opened
            } else {
                dbBootError = lastErr?.localizedDescription ?? "Unable to open persistent database."
                // Keep app alive with in-memory DB so error screen renders safely (never silently write to /tmp!)
                database = try! AppDatabase(path: nil)
            }
            if dbBootError == nil && settings.createNewConversationOnStart {
                settings.primeColdStartDefaultAssistant()
            }
        }

        if args.contains("--skip-onboarding") {
            settings.hasCompletedOnboarding = true
        }
        Self.applyVisualArgs(args, to: settings)

        let haptics = DomChatHaptics()
        let presetCodec = SillyTavernPresetCodec()
        let regexCodec = SillyTavernRegexCodec()
        let cardCodec = PNGCharacterCardCodec()
        let lbCodec = LorebookEngine()
        let liveAIClient = UnifiedAIClient()
        let memoryEngine = MemoryEngine(database: database)
        let statsEngine = StatsEngine(database: database)
        let backupImp = AndroidBackupImporter(database: database, settingsStore: settings, keychain: kc)

        let (route, drawerOpen) = Self.parseInitialNavigation(from: args)
        self.initialRoute = route
        self.initialDrawerOpen = drawerOpen
        self.databaseError = dbBootError

        self.keychain = kc
        self.settingsStore = settings
        self.haptics = haptics
        self.presetCodec = presetCodec
        self.regexCodec = regexCodec
        self.characterCardCodec = cardCodec
        self.lorebookCodec = lbCodec
        self.aiClient = liveAIClient
        self.memoryManager = memoryEngine
        self.characterHub = CharacterHubClient()
        self.statsProvider = statsEngine
        self.imageGenerator = ImageGenerationClient()
        self.speechSynthesizer = IOSSpeechSynthesizer()
        self.backupImporter = backupImp
        self.chatService = ChatService(
            database: database,
            settingsStore: settings,
            keychain: kc,
            aiClient: liveAIClient,
            haptics: haptics,
            regexCodec: regexCodec,
            memoryManager: memoryEngine
        )
    }

    private static func applyVisualArgs(_ args: [String], to settings: SettingsStore) {
        if let modeArg = args.first(where: { $0.hasPrefix("--surface-mode=") }) {
            let val = modeArg.replacingOccurrences(of: "--surface-mode=", with: "").lowercased()
            settings.updateDisplaySetting { d in
                switch val {
                case "oled":
                    d.uiSurfaceTier = .oled
                    d.bubbleSurfaceTier = .oled
                case "frosted":
                    d.uiSurfaceTier = .frosted
                    d.bubbleSurfaceTier = .frosted
                    d.glassAlpha = 0.24
                case "liquid":
                    d.uiSurfaceTier = .liquidGlass
                    d.bubbleSurfaceTier = .liquidGlass
                    d.glassAlpha = 0.16
                default:
                    break
                }
            }
        }
        if let schemeArg = args.first(where: { $0.hasPrefix("--color-scheme=") }) {
            let val = schemeArg.replacingOccurrences(of: "--color-scheme=", with: "").lowercased()
            settings.updateDisplaySetting { d in
                if val == "light" { d.colorScheme = .light }
                else if val == "dark" { d.colorScheme = .dark }
            }
        }
    }

    private static func parseInitialNavigation(from args: [String]) -> (AppScreenRoute?, Bool) {
        guard let arg = args.first(where: { $0.hasPrefix("--open-route=") }) else {
            return (nil, false)
        }
        let val = arg.replacingOccurrences(of: "--open-route=", with: "")
        switch val {
        case "drawer": return (nil, true)
        case "characterHub": return (.localCharacterHub, false)
        case "janitorHub": return (.characterHub, false)
        case "settings": return (.settings, false)
        case "allChats": return (.allChats, false)
        case "display": return (.displaySettings, false)
        case "providers": return (.providersSettings, false)
        case "presets": return (.presetsSettings, false)
        case "stats": return (.stats, false)
        case "about": return (.about, false)
        default: return (nil, false)
        }
    }

    private static func seedDemoData(settings: SettingsStore, database: AppDatabase, args: [String]) {
        let seraphinaId = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let seraphina = AssistantProfile(
            id: seraphinaId,
            name: "Seraphina",
            displayName: "Seraphina",
            chatName: "Seraphina",
            avatar: .dummy,
            systemPrompt: "You are Seraphina, an arcane archivist inside the obsidian library.",
            firstMessage: "*Candlelight flickers along the carved obsidian shelves as she sets a leather-bound grimoire beside your elbow.* \"You're late. Still... the stars didn't wait for either of us.\"",
            alternateGreetings: ["*Rain drums against the leaded windows while she pours tea.* \"Sit. Before the ink dries.\""],
            creatorNotes: "Sample demo character for automated visual QA.",
            creator: "Lucid",
            tags: ["Fantasy", "Slow Burn", "Mystery", "OC"]
        )
        if !settings.assistants.contains(where: { $0.id == seraphinaId }) {
            settings.assistants.append(seraphina)
        }
        settings.selectedAssistantId = seraphinaId

        let lorebook = Lorebook(
            name: "Obsidian Archive",
            description: "Key locations and artifacts for the demo chat.",
            entries: [
                LorebookEntry(name: "The Archive", prompt: "The Obsidian Archive floats between twilight tides.", keywords: ["archive", "library"]),
                LorebookEntry(name: "Starlight Ink", prompt: "Starlight ink reveals hidden margins only after dusk.", keywords: ["grimoire", "ink"]),
            ]
        )
        settings.lorebooks = [lorebook]

        let samplePreset = ChatPreset(
            name: "Cinematic Roleplay",
            prompts: [
                PresetPromptBlock(identifier: "main", name: "System Directive", role: .system, content: "Write vivid, grounded scenes."),
                PresetPromptBlock(identifier: "chatHistory", name: "Chat History", role: .system, marker: true),
            ]
        )
        settings.chatPresets = [samplePreset]
        settings.updateDisplaySetting { d in
            d.showTokenUsage = true
            d.reasoningPreviewEnabled = true
            d.showContextStacks = true
            d.showContextTokenSummary = true
            d.enableMessageGenerationHapticEffect = false
            d.activeChatPresetId = samplePreset.id
        }

        let now = Date()
        let demoNodes: [MessageNode] = [
            MessageNode(
                messages: [
                    ChatMessage(
                        role: .assistant,
                        parts: [
                            .text(id: UUID(), text: "*Candlelight flickers along the carved obsidian shelves.* \"You found the upper gallery faster than most.\"")
                        ],
                        createdAt: now.addingTimeInterval(-360),
                        modelDisplayName: "GPT-4o Mini",
                        versionTag: "v0"
                    ),
                    ChatMessage(
                        role: .assistant,
                        parts: [
                            .text(id: UUID(), text: "*She taps the silver clasp shut as thunder rolls overhead.* \"Tell me you brought the lantern.\"")
                        ],
                        createdAt: now.addingTimeInterval(-355),
                        modelDisplayName: "GPT-4o Mini",
                        versionTag: "v1"
                    ),
                ],
                selectIndex: 0
            ),
            MessageNode(
                messages: [
                    ChatMessage(
                        role: .user,
                        parts: [
                            .text(id: UUID(), text: "*I brush rain from my coat and slide the brass key across the table.* \"Barely. Where do we start?\"")
                        ],
                        createdAt: now.addingTimeInterval(-240)
                    )
                ],
                selectIndex: 0
            ),
            MessageNode(
                messages: [
                    ChatMessage(
                        role: .assistant,
                        parts: [
                            .reasoning(id: UUID(), text: "The user brought the brass key early. Keep tone quiet, tactile, and curious without rushing the reveal.", title: "Thinking", finished: true),
                            .text(id: UUID(), text: "*Her fingers hover just above the brass teeth, breath catching.* \"With the third vault—before the tide turns.\"\n\n```text\nVault III · Tide Window: 19 min\n```\n**Objective:** Unlock the starlight ledger before midnight."),
                        ],
                        createdAt: now.addingTimeInterval(-120),
                        modelDisplayName: "GPT-4o Mini",
                        usage: TokenUsage(promptTokens: 1420, completionTokens: 86),
                        generationDurationMs: 1850,
                        versionTag: "v0",
                        usedLorebookNames: ["Obsidian Archive"],
                        usedMemoryCount: 1
                    )
                ],
                selectIndex: 0
            ),
        ]

        let mainConv = Conversation(
            id: UUID(uuidString: "aaaaaaaa-bbbb-cccc-dddd-000000000001")!,
            assistantId: seraphinaId,
            title: "Midnight in the Archive",
            messageNodes: demoNodes,
            isPinned: true,
            enabledLorebookIds: [lorebook.id],
            activeChatPresetId: samplePreset.id,
            authorNote: "Keep pacing atmospheric and concise.",
            authorNoteDepth: 2,
            createdAt: now.addingTimeInterval(-86_400),
            updatedAt: now.addingTimeInterval(-120),
            isFork: false
        )
        let branchConv = Conversation(
            id: UUID(uuidString: "aaaaaaaa-bbbb-cccc-dddd-000000000002")!,
            assistantId: seraphinaId,
            title: "Stormy Tea Alternate",
            messageNodes: Array(demoNodes.prefix(2)),
            isPinned: false,
            createdAt: now.addingTimeInterval(-3_600),
            updatedAt: now.addingTimeInterval(-300),
            isFork: true
        )
        let genConv = Conversation(
            id: UUID(uuidString: "aaaaaaaa-bbbb-cccc-dddd-000000000003")!,
            assistantId: DomChatDefaults.defaultAssistantID,
            title: "Quick Brainstorm",
            messageNodes: [
                MessageNode(messages: [
                    ChatMessage(role: .user, parts: [.text(id: UUID(), text: "Give me three cozy rainy-day scene ideas.")], createdAt: now.addingTimeInterval(-172_800))
                ]),
                MessageNode(messages: [
                    ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: "1. Bookstore loft during a blackout.\n2. Night train dining car over mountain passes.\n3. Rooftop greenhouse listening to distant thunder.")], createdAt: now.addingTimeInterval(-172_700), usage: TokenUsage(promptTokens: 64, completionTokens: 48), generationDurationMs: 920)
                ]),
            ],
            isPinned: false,
            createdAt: now.addingTimeInterval(-172_800),
            updatedAt: now.addingTimeInterval(-172_700),
            isFork: false
        )
        try? database.saveConversation(mainConv)
        try? database.saveConversation(branchConv)
        try? database.saveConversation(genConv)
        _ = args
    }

    nonisolated static func registerBackgroundTasks() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "com.domchat.app.ios.memory.refresh",
            using: nil
        ) { task in
            scheduleNextBackgroundRefreshes()
            task.setTaskCompleted(success: true)
        }
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "com.domchat.app.ios.scheduled-message.refresh",
            using: nil
        ) { task in
            scheduleNextBackgroundRefreshes()
            // Only notify if at least one active character explicitly enables spontaneous messages
            let storeURL = SettingsStore.defaultSettingsURL()
            guard let data = try? Data(contentsOf: storeURL),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let assistants = obj["assistants"] as? [[String: Any]] else {
                task.setTaskCompleted(success: true)
                return
            }
            let eligible = assistants.first { ($0["enableSpontaneousMessages"] as? Bool) == true && ($0["isDeleted"] as? Bool) != true }
            guard let eligible, let charName = eligible["name"] as? String, !charName.isEmpty else {
                task.setTaskCompleted(success: true)
                return
            }
            let content = UNMutableNotificationContent()
            content.title = charName
            content.body = "Open DomChat to continue your conversation."
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: "domchat.spontaneous.\(UUID().uuidString)",
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
            )
            UNUserNotificationCenter.current().add(request) { _ in
                task.setTaskCompleted(success: true)
            }
        }
    }

    nonisolated static func scheduleNextBackgroundRefreshes() {
        let memReq = BGAppRefreshTaskRequest(identifier: "com.domchat.app.ios.memory.refresh")
        memReq.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
        try? BGTaskScheduler.shared.submit(memReq)

        let msgReq = BGAppRefreshTaskRequest(identifier: "com.domchat.app.ios.scheduled-message.refresh")
        msgReq.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 30)
        try? BGTaskScheduler.shared.submit(msgReq)
    }
}

@main
struct DomChatIOSApp: App {
    @State private var container = LiveAppContainer()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            LiveAppContainer.registerBackgroundTasks()
            LiveAppContainer.scheduleNextBackgroundRefreshes()
        }
    }

    var body: some Scene {
        WindowGroup {
            if let dbErr = container.databaseError {
                VStack(spacing: 14) {
                    Image(systemName: "externaldrive.badge.exclamationmark")
                        .font(.system(size: 44))
                        .foregroundStyle(.red)
                    Text("Database Unavailable")
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                    Text(dbErr)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.68))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Text("Your saved chats were not overwritten. Restart the app or check available device storage.")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.5))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.ignoresSafeArea())
            } else {
                DomChatRootView(
                    container: container,
                    initialRoute: container.initialRoute,
                    initialDrawerOpen: container.initialDrawerOpen
                )
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background || phase == .inactive {
                        (container.settingsStore as? SettingsStore)?.flushPendingSave()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
                    (container.settingsStore as? SettingsStore)?.flushPendingSave()
                }
            }
        }
    }
}
