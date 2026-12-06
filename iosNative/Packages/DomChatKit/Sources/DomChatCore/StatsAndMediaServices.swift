import Foundation
import AVFoundation
import GRDB
import Observation
import ZIPFoundation
import DomChatContracts

// MARK: - Statistics Engine

public final class StatsEngine: StatsProviding, Sendable {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func computeStats() throws -> StatsSummary {
        let conversations = try database.fetchAllConversationsForStats()
        let cal = Calendar.current
        var totalMessages = 0
        var totalTokens = 0
        var countsByDay: [Date: Int] = [:]

        for conv in conversations {
            for node in conv.messageNodes {
                let msg = node.currentMessage
                totalMessages += 1
                if let usage = msg.usage {
                    totalTokens += usage.totalTokens > 0 ? usage.totalTokens : (usage.promptTokens + usage.completionTokens)
                }
                let day = cal.startOfDay(for: msg.createdAt)
                countsByDay[day, default: 0] += 1
            }
        }

        // Build trailing 84-day (12-week) calendar series
        let today = cal.startOfDay(for: Date())
        var daily: [StatsDailyActivity] = []
        for offset in stride(from: -83, through: 0, by: 1) {
            if let date = cal.date(byAdding: .day, value: offset, to: today) {
                daily.append(StatsDailyActivity(date: date, count: countsByDay[date, default: 0]))
            }
        }

        var streak = 0
        for item in daily.reversed() {
            if item.count > 0 {
                streak += 1
            } else if streak > 0 {
                break
            }
        }

        return StatsSummary(
            totalConversations: conversations.count,
            totalMessages: totalMessages,
            totalTokens: totalTokens,
            activeStreakDays: streak,
            dailyActivity: daily
        )
    }
}

// MARK: - Image Generation Client

public final class ImageGenerationClient: ImageGenerating, Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func generateImage(
        prompt: String,
        size: String = "1024x1024",
        provider: AIProviderConfig,
        model: AIModel,
        apiKey: String
    ) async throws -> GeneratedImageItem {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/images/generations") else {
            throw AIProviderError.invalidURL("\(base)/images/generations")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model.modelId,
            "prompt": prompt,
            "size": size,
            "response_format": "b64_json",
            "n": 1,
        ])

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "Image generation failed"
            throw AIProviderError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0, message: errText)
        }

        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let arr = obj["data"] as? [[String: Any]],
              let first = arr.first else {
            throw CodecError.invalidJSON("Missing image payload in server response.")
        }

        let imageData: Data
        if let b64 = first["b64_json"] as? String, let decoded = Data(base64Encoded: b64) {
            imageData = decoded
        } else if let remoteStr = first["url"] as? String, let remoteURL = URL(string: remoteStr) {
            let (dlData, _) = try await session.data(from: remoteURL)
            imageData = dlData
        } else {
            throw CodecError.invalidJSON("Unsupported image response format.")
        }

        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let galleryDir = support.appendingPathComponent("DomChat/gallery", isDirectory: true)
        try FileManager.default.createDirectory(at: galleryDir, withIntermediateDirectories: true)
        let id = UUID()
        let outURL = galleryDir.appendingPathComponent("\(id.uuidString).png")
        try imageData.write(to: outURL, options: .atomic)
        return GeneratedImageItem(id: id, prompt: prompt, filePath: outURL.path, createdAt: Date())
    }
}

// MARK: - Native AVFoundation / AVSpeechSynthesizer Service

@MainActor
@Observable
public final class IOSSpeechSynthesizer: NSObject, SpeechSynthesizing, AVSpeechSynthesizerDelegate {
    public var isSpeaking: Bool = false
    private let synthesizer = AVSpeechSynthesizer()

    public override init() {
        super.init()
        synthesizer.delegate = self
    }

    public func speak(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    public func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.isSpeaking = false
        }
    }
}

// MARK: - Android Backup (.zip + Room SQLite) Importer

@MainActor
public final class AndroidBackupImporter: BackupImporting {
    private let database: AppDatabase
    private let settingsStore: any SettingsStoring
    private let keychain: any KeychainStoring
    private let presetCodec = SillyTavernPresetCodec()
    private let regexCodec = SillyTavernRegexCodec()
    private let lorebookEngine = LorebookEngine()

    public init(
        database: AppDatabase,
        settingsStore: any SettingsStoring,
        keychain: any KeychainStoring
    ) {
        self.database = database
        self.settingsStore = settingsStore
        self.keychain = keychain
    }

    @MainActor
    public func importAndroidBackupZip(data: Data) async throws -> BackupImportReport {
        let archive = try Archive(data: data, accessMode: .read)
        var settingsData: Data? = nil
        var dbBytes: Data? = nil
        var warnings: [String] = []

        for entry in archive where entry.type == .file {
            let name = URL(fileURLWithPath: entry.path).lastPathComponent
            if entry.path == "settings.json" {
                var buf = Data()
                _ = try archive.extract(entry) { buf.append($0) }
                settingsData = buf
            } else if name == "rikka_hub" || name == "rikka_hub.db" {
                var buf = Data()
                _ = try archive.extract(entry) { buf.append($0) }
                dbBytes = buf
            }
        }

        var importedAssistants = 0
        var importedPresets = 0
        var importedLorebooks = 0
        var importedProviders = 0
        var importedKeys = 0

        if let settingsData,
           let root = (try? JSONSerialization.jsonObject(with: settingsData)) as? [String: Any] {
            // 1. Assistants
            if let rawAssistants = root["assistants"] as? [[String: Any]] {
                for a in rawAssistants {
                    guard let idStr = a["id"] as? String,
                          let id = UUID(uuidString: idStr),
                          !settingsStore.assistants.contains(where: { $0.id == id }) else { continue }
                    let profile = AssistantProfile(
                        id: id,
                        name: (a["name"] as? String) ?? "Character",
                        displayName: a["display_name"] as? String,
                        chatName: a["chat_name"] as? String,
                        systemPrompt: (a["systemPrompt"] as? String) ?? "",
                        alternateGreetings: (a["alternateGreetings"] as? [String]) ?? [],
                        scenario: a["scenario"] as? String,
                        exampleDialogue: a["exampleDialogue"] as? String,
                        creatorNotes: a["creatorNotes"] as? String,
                        creator: a["creator"] as? String
                    )
                    settingsStore.assistants.append(profile)
                    importedAssistants += 1
                }
            }

            // 2. Presets & Global Regexes & Lorebooks inside displaySetting
            if let disp = root["displaySetting"] as? [String: Any] {
                if let presets = disp["chatPresets"] as? [[String: Any]] {
                    for pDict in presets {
                        if let pData = try? JSONSerialization.data(withJSONObject: pDict),
                           let pStr = String(data: pData, encoding: .utf8),
                           let parsed = try? presetCodec.parseSillyTavernPreset(rawJSON: pStr, fileName: nil),
                           !settingsStore.chatPresets.contains(where: { $0.name == parsed.name }) {
                            settingsStore.chatPresets.append(parsed)
                            importedPresets += 1
                        }
                    }
                }
                if let regArr = disp["globalRegexes"] as? [[String: Any]],
                   let rData = try? JSONSerialization.data(withJSONObject: regArr),
                   let rStr = String(data: rData, encoding: .utf8),
                   let rules = try? regexCodec.parseSingleJSON(rStr) {
                    let merge = regexCodec.mergeRegexRules(existing: settingsStore.globalRegexes, incoming: rules)
                    settingsStore.globalRegexes = merge.merged
                }
            }

            if let rawLorebooks = root["lorebooks"] as? [[String: Any]] {
                for lbDict in rawLorebooks {
                    let lb = lorebookEngine.parseTavernBookDict(lbDict, fallbackName: "Android Lorebook")
                    if !lb.entries.isEmpty && !settingsStore.lorebooks.contains(where: { $0.name == lb.name }) {
                        settingsStore.lorebooks.append(lb)
                        importedLorebooks += 1
                    }
                }
            }

            // 3. Providers + Secrets straight to Keychain
            if let rawProviders = root["providers"] as? [[String: Any]] {
                for pDict in rawProviders {
                    guard let idStr = pDict["id"] as? String,
                          let pid = UUID(uuidString: idStr) else { continue }
                    let name = (pDict["name"] as? String) ?? "Imported Provider"
                    let typeStr = (pDict["type"] as? String) ?? "openai"
                    let kind: ProviderKind = switch typeStr {
                    case "claude": .claude
                    case "google": .google
                    default: .openai
                    }
                    let baseUrl = (pDict["baseUrl"] as? String) ?? "https://api.openai.com/v1"
                    if let key = (pDict["apiKey"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
                        try? keychain.saveSecret(key, forKey: "provider.\(pid.uuidString)")
                        importedKeys += 1
                    }
                    if !settingsStore.providers.contains(where: { $0.id == pid }) {
                        let rawModels = (pDict["models"] as? [[String: Any]]) ?? []
                        let models = rawModels.compactMap { mDict -> AIModel? in
                            guard let midStr = mDict["modelId"] as? String else { return nil }
                            let id = (mDict["id"] as? String).flatMap(UUID.init(uuidString:)) ?? UUID()
                            let dispName = (mDict["displayName"] as? String) ?? midStr
                            return AIModel(id: id, modelId: midStr, displayName: dispName)
                        }
                        settingsStore.providers.append(AIProviderConfig(
                            id: pid,
                            kind: kind,
                            name: name,
                            enabled: (pDict["enabled"] as? Bool) ?? true,
                            baseURL: baseUrl,
                            models: models
                        ))
                        importedProviders += 1
                    }
                }
            }
        } else {
            warnings.append("No settings.json found in backup archive.")
        }

        // 4. Conversations from Room SQLite DB (rikka_hub)
        var importedConversations = 0
        if let dbBytes {
            let tmpDB = FileManager.default.temporaryDirectory.appendingPathComponent("android_backup_\(UUID().uuidString).sqlite")
            defer { try? FileManager.default.removeItem(at: tmpDB) }
            try dbBytes.write(to: tmpDB)
            if let sourceQueue = try? DatabaseQueue(path: tmpDB.path) {
                let rows = (try? sourceQueue.read { db in
                    try Row.fetchAll(db, sql: "SELECT id, assistant_id, title, is_pinned, create_at, update_at FROM ConversationEntity")
                }) ?? []
                for row in rows {
                    let cidStr: String? = row["id"]
                    let aidStr: String? = row["assistant_id"]
                    let titleVal: String? = row["title"]
                    let pinnedInt: Int? = row["is_pinned"]
                    let createMs: Int64? = row["create_at"]
                    let updateMs: Int64? = row["update_at"]
                    if let cid = UUID(uuidString: cidStr ?? ""),
                       let aid = UUID(uuidString: aidStr ?? "") {
                        let conv = Conversation(
                            id: cid,
                            assistantId: aid,
                            title: titleVal ?? "",
                            isPinned: pinnedInt == 1,
                            createdAt: Date(timeIntervalSince1970: Double(createMs ?? 0) / 1000.0),
                            updatedAt: Date(timeIntervalSince1970: Double(updateMs ?? 0) / 1000.0)
                        )
                        try? database.saveConversation(conv)
                        importedConversations += 1
                    }
                }
            }
        }

        return BackupImportReport(
            importedAssistants: importedAssistants,
            importedConversations: importedConversations,
            importedPresets: importedPresets,
            importedLorebooks: importedLorebooks,
            importedProviders: importedProviders,
            importedApiKeys: importedKeys,
            warnings: warnings
        )
    }
}
