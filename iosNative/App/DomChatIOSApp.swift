import SwiftUI
import DomChatContracts
import DomChatCore
import DomChatDesignSystem
import DomChatFeatures

@MainActor
final class LiveAppContainer: AppContainerProtocol {
    let keychain: any KeychainStoring
    let settingsStore: any SettingsStoring
    let chatService: any ChatServiceProtocol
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

        let database: AppDatabase
        if let persistent = try? AppDatabase.makePersistent() {
            database = persistent
        } else {
            database = try! AppDatabase()
        }

        let memoryEngine = MemoryEngine(database: database)
        let statsEngine = StatsEngine(database: database)
        let backupImp = AndroidBackupImporter(database: database, settingsStore: settings, keychain: kc)

        // Cold start generic assistant guard on synchronous launch if new conversation on start is enabled
        if settings.createNewConversationOnStart {
            settings.primeColdStartDefaultAssistant()
        }

        self.keychain = kc
        self.settingsStore = settings
        self.haptics = haptics
        self.presetCodec = presetCodec
        self.regexCodec = regexCodec
        self.characterCardCodec = cardCodec
        self.lorebookCodec = lbCodec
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
            aiClient: UnifiedAIClient(),
            haptics: haptics,
            regexCodec: regexCodec,
            memoryManager: memoryEngine
        )
    }
}

@main
struct DomChatIOSApp: App {
    @State private var container = LiveAppContainer()

    var body: some Scene {
        WindowGroup {
            DomChatRootView(container: container)
        }
    }
}
