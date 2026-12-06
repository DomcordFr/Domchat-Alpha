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

    init() {
        let kc = IOSKeychainStore()
        let settings = SettingsStore()
        let haptics = DomChatHaptics()
        let presetCodec = SillyTavernPresetCodec()
        let regexCodec = SillyTavernRegexCodec()

        let database: AppDatabase
        if let persistent = try? AppDatabase.makePersistent() {
            database = persistent
        } else {
            database = try! AppDatabase()
        }

        // Cold start generic assistant guard on synchronous launch if new conversation on start is enabled
        if settings.createNewConversationOnStart {
            settings.primeColdStartDefaultAssistant()
        }

        self.keychain = kc
        self.settingsStore = settings
        self.haptics = haptics
        self.presetCodec = presetCodec
        self.regexCodec = regexCodec
        self.chatService = ChatService(
            database: database,
            settingsStore: settings,
            keychain: kc,
            aiClient: UnifiedAIClient(),
            haptics: haptics,
            regexCodec: regexCodec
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
