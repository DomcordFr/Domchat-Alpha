import SwiftUI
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

    init() {
        let kc = IOSKeychainStore()
        let settings = SettingsStore()
        let haptics = DomChatHaptics()
        let presetCodec = SillyTavernPresetCodec()
        let regexCodec = SillyTavernRegexCodec()
        let cardCodec = PNGCharacterCardCodec()
        let lbCodec = LorebookEngine()
        let liveAIClient = UnifiedAIClient()

        let database: AppDatabase
        if let persistent = try? AppDatabase.makePersistent() {
            database = persistent
        } else {
            let fallbackPath = FileManager.default.temporaryDirectory
                .appendingPathComponent("domchat-fallback-\(UUID().uuidString).sqlite").path
            if let tmpDb = try? AppDatabase(path: fallbackPath) {
                database = tmpDb
            } else {
                fatalError("Unable to initialize SQLite storage.")
            }
        }

        let memoryEngine = MemoryEngine(database: database)
        let statsEngine = StatsEngine(database: database)
        let backupImp = AndroidBackupImporter(database: database, settingsStore: settings, keychain: kc)

        // Cold start generic assistant guard on synchronous launch if new conversation on start is enabled
        if settings.createNewConversationOnStart {
            settings.primeColdStartDefaultAssistant()
        }
        if ProcessInfo.processInfo.arguments.contains("--skip-onboarding") {
            settings.hasCompletedOnboarding = true
        }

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
            let content = UNMutableNotificationContent()
            content.title = "DomChat"
            content.body = "Your character is waiting for your next reply."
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

    init() {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            LiveAppContainer.registerBackgroundTasks()
            LiveAppContainer.scheduleNextBackgroundRefreshes()
        }
    }

    var body: some Scene {
        WindowGroup {
            DomChatRootView(container: container)
        }
    }
}
