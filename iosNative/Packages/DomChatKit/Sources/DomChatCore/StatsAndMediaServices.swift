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
        let cal = Calendar.current
        var totalConversations = 0
        var totalMessages = 0
        var totalTokens = 0
        var inputTokens = 0
        var outputTokens = 0
        var cachedTokens = 0
        var countsByDay: [Date: Int] = [:]

        try database.forEachConversationForStats { conv in
            autoreleasepool {
                totalConversations += 1
                for node in conv.messageNodes {
                    let msg = node.currentMessage
                    totalMessages += 1
                    if let usage = msg.usage {
                        inputTokens += usage.promptTokens
                        outputTokens += usage.completionTokens
                        cachedTokens += usage.cachedTokens ?? 0
                        totalTokens += usage.totalTokens > 0 ? usage.totalTokens : (usage.promptTokens + usage.completionTokens)
                    }
                    let day = cal.startOfDay(for: msg.createdAt)
                    countsByDay[day, default: 0] += 1
                }
            }
        }

        // Real trailing 365-day (12-month) calendar series ending today
        let today = cal.startOfDay(for: Date())
        var daily: [StatsDailyActivity] = []
        for offset in stride(from: -364, through: 0, by: 1) {
            if let date = cal.date(byAdding: .day, value: offset, to: today) {
                daily.append(StatsDailyActivity(date: date, count: countsByDay[date, default: 0]))
            }
        }

        // Consecutive active days ending today (or yesterday if today hasn't had a message yet)
        var streak = 0
        for (idxFromEnd, item) in daily.reversed().enumerated() {
            if item.count > 0 {
                streak += 1
            } else if idxFromEnd == 0 {
                continue
            } else {
                break
            }
        }

        return StatsSummary(
            totalConversations: totalConversations,
            totalMessages: totalMessages,
            totalTokens: totalTokens,
            inputTokens: inputTokens,
            outputTokens: outputTokens,
            cachedTokens: cachedTokens,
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
        let filename = "\(id.uuidString).png"
        let outURL = galleryDir.appendingPathComponent(filename)
        try imageData.write(to: outURL, options: .atomic)
        // Store relative path so iOS container UUID changes never break gallery assets
        return GeneratedImageItem(id: id, prompt: prompt, filePath: "gallery/\(filename)", createdAt: Date())
    }
}

// MARK: - Hybrid Apple System Voice + Cloud TTS Engine (OpenAI / Gemini / ElevenLabs / etc.)

@MainActor
@Observable
public final class IOSSpeechSynthesizer: NSObject, SpeechSynthesizing, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    public var isSpeaking: Bool = false

    public var lastTTSError: String? = nil

    private let synthesizer = AVSpeechSynthesizer()
    private var audioPlayer: AVAudioPlayer?
    private var cloudTask: Task<Void, Never>?

    public override init() {
        super.init()
        synthesizer.delegate = self
    }

    public func speak(
        _ text: String,
        provider: TTSProviderConfig? = nil,
        apiKey: String? = nil,
        rate: Double = 0.5,
        pitch: Double = 1.0
    ) {
        let trimmed = Self.sanitizeForSpeech(text)
        guard !trimmed.isEmpty else { return }
        stop()
        lastTTSError = nil

        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        if let provider, provider.kind != .system,
           let cleanKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines),
           !cleanKey.isEmpty {
            isSpeaking = true
            cloudTask = Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    let audioData = try await Self.fetchCloudAudio(text: trimmed, provider: provider, apiKey: cleanKey)
                    guard !Task.isCancelled else { return }
                    let player = try AVAudioPlayer(data: audioData)
                    player.delegate = self
                    player.prepareToPlay()
                    self.audioPlayer = player
                    player.play()
                } catch {
                    if !Task.isCancelled {
                        self.lastTTSError = error.localizedDescription
                        self.speakWithSystemVoice(trimmed, voiceId: provider.voiceId, rate: rate, pitch: pitch)
                    }
                }
            }
            return
        }

        speakWithSystemVoice(trimmed, voiceId: provider?.voiceId, rate: rate, pitch: pitch)
    }

    public func stop() {
        cloudTask?.cancel()
        cloudTask = nil
        audioPlayer?.stop()
        audioPlayer = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
    }

    private func speakWithSystemVoice(_ text: String, voiceId: String?, rate: Double, pitch: Double) {
        let utterance = AVSpeechUtterance(string: text)
        if let voiceId, !voiceId.isEmpty, let voice = AVSpeechSynthesisVoice(identifier: voiceId) {
            utterance.voice = voice
        }
        let clampedRate = Float(max(Double(AVSpeechUtteranceMinimumSpeechRate), min(Double(AVSpeechUtteranceMaximumSpeechRate), rate)))
        utterance.rate = clampedRate
        utterance.pitchMultiplier = Float(max(0.5, min(2.0, pitch)))
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    private static func sanitizeForSpeech(_ raw: String) -> String {
        raw.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"[*_`~#>]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func fetchCloudAudio(text: String, provider: TTSProviderConfig, apiKey: String) async throws -> Data {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        switch provider.kind {
        case .elevenlabs:
            let encodedVoice = provider.voiceId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? provider.voiceId
            guard let url = URL(string: "\(base)/text-to-speech/\(encodedVoice)") else {
                throw AIProviderError.invalidURL(base)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "text": text,
                "model_id": provider.modelId.isEmpty ? "eleven_multilingual_v2" : provider.modelId,
            ])
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw AIProviderError.httpError(statusCode: (resp as? HTTPURLResponse)?.statusCode ?? 0, message: "ElevenLabs TTS failed")
            }
            return data

        case .gemini:
            let model = provider.modelId.isEmpty ? "gemini-2.5-flash-preview-tts" : provider.modelId
            guard let url = URL(string: "\(base)/models/\(model):generateContent") else {
                throw AIProviderError.invalidURL(base)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "contents": [["parts": [["text": text]]]],
                "generationConfig": [
                    "responseModalities": ["AUDIO"],
                    "speechConfig": [
                        "voiceConfig": [
                            "prebuiltVoiceConfig": ["voiceName": provider.voiceId.isEmpty ? "Kore" : provider.voiceId]
                        ]
                    ],
                ],
            ])
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let cands = obj["candidates"] as? [[String: Any]],
                  let content = cands.first?["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]],
                  let inline = parts.first?["inlineData"] as? [String: Any],
                  let b64 = inline["data"] as? String,
                  let decoded = Data(base64Encoded: b64) else {
                throw AIProviderError.httpError(statusCode: (resp as? HTTPURLResponse)?.statusCode ?? 0, message: "Gemini TTS failed")
            }
            let mime = (inline["mimeType"] as? String)?.lowercased() ?? ""
            if mime.contains("pcm") || mime.contains("l16") || !Self.hasAudioContainerHeader(decoded) {
                let sampleRate = Self.parseSampleRate(from: mime) ?? 24_000
                return Self.wrapPCMInWAV(pcmData: decoded, sampleRate: sampleRate, channels: 1, bitsPerSample: 16)
            }
            return decoded

        case .fishAudio:
            guard let url = URL(string: "\(base.isEmpty ? "https://api.fish.audio" : base)/v1/tts") else {
                throw AIProviderError.invalidURL(base)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            var body: [String: Any] = ["text": text, "format": "mp3"]
            if !provider.voiceId.isEmpty { body["reference_id"] = provider.voiceId }
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw AIProviderError.httpError(statusCode: (resp as? HTTPURLResponse)?.statusCode ?? 0, message: "Fish Audio TTS failed")
            }
            return data

        case .cartesia:
            guard let url = URL(string: "\(base.isEmpty ? "https://api.cartesia.ai" : base)/tts/bytes") else {
                throw AIProviderError.invalidURL(base)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
            req.setValue("2026-03-01", forHTTPHeaderField: "Cartesia-Version")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "model_id": provider.modelId.isEmpty ? "sonic-2" : provider.modelId,
                "transcript": text,
                "voice": ["mode": "id", "id": provider.voiceId],
                "output_format": ["container": "mp3", "sample_rate": 44100],
            ])
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw AIProviderError.httpError(statusCode: (resp as? HTTPURLResponse)?.statusCode ?? 0, message: "Cartesia TTS failed")
            }
            return data

        case .minimax:
            guard let url = URL(string: "\(base.isEmpty ? "https://api.minimaxi.chat" : base)/v1/t2a_v2") else {
                throw AIProviderError.invalidURL(base)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": provider.modelId.isEmpty ? "speech-02-hd" : provider.modelId,
                "text": text,
                "voice_setting": ["voice_id": provider.voiceId.isEmpty ? "male-qn-qingse" : provider.voiceId],
                "audio_setting": ["format": "mp3"],
            ])
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let dObj = obj["data"] as? [String: Any],
                  let hexAudio = dObj["audio"] as? String,
                  let decoded = Self.dataFromHex(hexAudio) else {
                throw AIProviderError.httpError(statusCode: (resp as? HTTPURLResponse)?.statusCode ?? 0, message: "MiniMax TTS failed")
            }
            return decoded

        case .qwen:
            let baseUrl = base.isEmpty ? "https://dashscope.aliyuncs.com/api/v1" : base
            guard let url = URL(string: "\(baseUrl)/services/aigc/text2audio/generation") else {
                throw AIProviderError.invalidURL(baseUrl)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": provider.modelId.isEmpty ? "qwen-tts" : provider.modelId,
                "input": ["text": text, "voice": provider.voiceId.isEmpty ? "Cherry" : provider.voiceId],
            ])
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw AIProviderError.httpError(statusCode: (resp as? HTTPURLResponse)?.statusCode ?? 0, message: "Qwen TTS failed")
            }
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let output = obj["output"] as? [String: Any],
               let audio = output["audio"] as? [String: Any],
               let urlStr = audio["url"] as? String,
               let audioUrl = URL(string: urlStr) {
                let (dlData, _) = try await URLSession.shared.data(from: audioUrl)
                return dlData
            }
            return data

        case .playht:
            let baseUrl = base.isEmpty ? "https://api.play.ht/api/v2" : base
            guard let url = URL(string: "\(baseUrl)/tts/stream") else {
                throw AIProviderError.invalidURL(baseUrl)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("audio/mpeg", forHTTPHeaderField: "Accept")
            req.setValue(apiKey, forHTTPHeaderField: "Authorization")
            if !provider.userId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                req.setValue(provider.userId.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "X-USER-ID")
            }
            var body: [String: Any] = [
                "text": text,
                "voice_engine": provider.modelId.isEmpty ? "PlayDialog" : provider.modelId,
                "output_format": "mp3",
            ]
            if !provider.voiceId.isEmpty { body["voice"] = provider.voiceId }
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw AIProviderError.httpError(statusCode: (resp as? HTTPURLResponse)?.statusCode ?? 0, message: "PlayHT TTS failed")
            }
            return data

        case .groq:
            let baseUrl = base.isEmpty ? "https://api.groq.com/openai/v1" : base
            guard let url = URL(string: "\(baseUrl)/audio/speech") else {
                throw AIProviderError.invalidURL(baseUrl)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": provider.modelId.isEmpty ? "playai-tts" : provider.modelId,
                "voice": provider.voiceId.isEmpty ? "Fritz-PlayAI" : provider.voiceId,
                "input": text,
                "response_format": "wav",
            ])
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw AIProviderError.httpError(statusCode: (resp as? HTTPURLResponse)?.statusCode ?? 0, message: "Groq TTS failed")
            }
            return data

        case .openrouter:
            let baseUrl = base.isEmpty ? "https://openrouter.ai/api/v1" : base
            guard let url = URL(string: "\(baseUrl)/chat/completions") else {
                throw AIProviderError.invalidURL(baseUrl)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": provider.modelId.isEmpty ? "openai/gpt-4o-audio-preview" : provider.modelId,
                "modalities": ["text", "audio"],
                "audio": [
                    "voice": provider.voiceId.isEmpty ? "alloy" : provider.voiceId,
                    "format": "wav",
                ],
                "messages": [["role": "user", "content": "Read aloud verbatim: \(text)"]],
            ])
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = obj["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any],
                  let audio = message["audio"] as? [String: Any],
                  let b64 = audio["data"] as? String,
                  let decoded = Data(base64Encoded: b64) else {
                throw AIProviderError.httpError(statusCode: (resp as? HTTPURLResponse)?.statusCode ?? 0, message: "OpenRouter TTS failed")
            }
            return decoded

        default:
            guard let url = URL(string: "\(base.isEmpty ? "https://api.openai.com/v1" : base)/audio/speech") else {
                throw AIProviderError.invalidURL(base)
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": provider.modelId.isEmpty ? "gpt-4o-mini-tts" : provider.modelId,
                "voice": provider.voiceId.isEmpty ? "alloy" : provider.voiceId,
                "input": text,
                "response_format": "mp3",
            ])
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw AIProviderError.httpError(statusCode: (resp as? HTTPURLResponse)?.statusCode ?? 0, message: "Cloud TTS failed")
            }
            return data
        }
    }

    private static func hasAudioContainerHeader(_ data: Data) -> Bool {
        guard data.count >= 4 else { return false }
        let b = Array(data.prefix(4))
        // RIFF (WAV), ID3 (MP3), fLaC, OggS, or MP3 frame sync (0xFF 0xFB/0xF3/0xF2)
        if b == [0x52, 0x49, 0x46, 0x46] { return true }
        if b[0] == 0x49 && b[1] == 0x44 && b[2] == 0x33 { return true }
        if b == [0x66, 0x4C, 0x61, 0x43] { return true }
        if b == [0x4F, 0x67, 0x67, 0x53] { return true }
        if b[0] == 0xFF && (b[1] & 0xE0) == 0xE0 { return true }
        return false
    }

    private static func parseSampleRate(from mime: String) -> UInt32? {
        guard let r = mime.range(of: #"rate=(\d+)"#, options: .regularExpression) else { return nil }
        let digits = mime[r].replacingOccurrences(of: "rate=", with: "")
        return UInt32(digits)
    }

    private static func wrapPCMInWAV(pcmData: Data, sampleRate: UInt32, channels: UInt16, bitsPerSample: UInt16) -> Data {
        var header = Data()
        let byteRate = sampleRate * UInt32(channels) * UInt32(bitsPerSample / 8)
        let blockAlign = channels * (bitsPerSample / 8)
        let dataSize = UInt32(pcmData.count)
        let chunkSize = 36 + dataSize

        header.append(contentsOf: Array("RIFF".utf8))
        header.append(littleEndian: chunkSize)
        header.append(contentsOf: Array("WAVEfmt ".utf8))
        header.append(littleEndian: UInt32(16)) // PCM subchunk size
        header.append(littleEndian: UInt16(1))  // PCM format
        header.append(littleEndian: channels)
        header.append(littleEndian: sampleRate)
        header.append(littleEndian: byteRate)
        header.append(littleEndian: blockAlign)
        header.append(littleEndian: bitsPerSample)
        header.append(contentsOf: Array("data".utf8))
        header.append(littleEndian: dataSize)
        header.append(pcmData)
        return header
    }

    private static func dataFromHex(_ hex: String) -> Data? {
        let len = hex.count
        guard len % 2 == 0, len > 0 else { return nil }
        var data = Data(capacity: len / 2)
        var idx = hex.startIndex
        while idx < hex.endIndex {
            let next = hex.index(idx, offsetBy: 2)
            guard let byte = UInt8(hex[idx..<next], radix: 16) else { return nil }
            data.append(byte)
            idx = next
        }
        return data
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.isSpeaking = false }
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in self?.isSpeaking = false }
    }

    public nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in self?.isSpeaking = false }
    }
}

// MARK: - Android / iOS Portable Backup (.zip + Room SQLite) Importer & Exporter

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

    public func importAndroidBackupZip(data: Data) async throws -> BackupImportReport {
        let archive = try Archive(data: data, accessMode: .read)
        var settingsData: Data? = nil
        var dbBytes: Data? = nil
        var apiKeysMap: [String: String] = [:]
        var warnings: [String] = []

        for entry in archive where entry.type == .file {
            let name = URL(fileURLWithPath: entry.path).lastPathComponent
            if entry.path == "settings.json" {
                var buf = Data()
                _ = try archive.extract(entry) { buf.append($0) }
                settingsData = buf
            } else if name == "rikka_hub" || name == "rikka_hub.db" || name == "domchat.sqlite" {
                var buf = Data()
                _ = try archive.extract(entry) { buf.append($0) }
                dbBytes = buf
            } else if name == "api_keys.json" {
                var buf = Data()
                _ = try archive.extract(entry) { buf.append($0) }
                if let decoded = try? JSONDecoder().decode([String: String].self, from: buf) {
                    apiKeysMap = decoded
                }
            } else if entry.path.hasPrefix("avatars/") || entry.path.hasPrefix("wallpapers/") || entry.path.hasPrefix("gallery/") || entry.path.hasPrefix("custom_fonts/") {
                if let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) {
                    let safePath = entry.path.replacingOccurrences(of: "..", with: "")
                    let dest = support.appendingPathComponent("DomChat").appendingPathComponent(safePath)
                    try? FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                    var mediaBuf = Data()
                    _ = try archive.extract(entry) { mediaBuf.append($0) }
                    if mediaBuf.count <= 25 * 1024 * 1024 {
                        try? mediaBuf.write(to: dest, options: .atomic)
                    }
                }
            }
        }

        var importedAssistants = 0
        var importedPresets = 0
        var importedLorebooks = 0
        var importedProviders = 0
        var importedKeys = 0
        var importedPersonas = 0

        for (key, secret) in apiKeysMap where !secret.isEmpty {
            do {
                try keychain.saveSecret(secret, forKey: key)
                importedKeys += 1
            } catch {
                warnings.append("Failed to restore secret \(key): \(error.localizedDescription)")
            }
        }

        if let settingsData,
           let root = (try? JSONSerialization.jsonObject(with: settingsData)) as? [String: Any] {
            // 1. Assistants (full fields)
            if let rawAssistants = root["assistants"] as? [[String: Any]] {
                for a in rawAssistants {
                    guard let idStr = a["id"] as? String,
                          let id = UUID(uuidString: idStr),
                          !settingsStore.assistants.contains(where: { $0.id == id }) else { continue }
                    let lbIds: Set<UUID> = Set(((a["lorebookIds"] as? [String]) ?? (a["enabledLorebookIds"] as? [String]) ?? []).compactMap(UUID.init(uuidString:)))
                    let rawFirstMessage = ((a["firstMessage"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let presetFallback: String = {
                        guard rawFirstMessage.isEmpty,
                              let pMsgs = a["presetMessages"] as? [[String: Any]],
                              let first = pMsgs.first else { return rawFirstMessage }
                        if let text = first["text"] as? String, !text.isEmpty { return text }
                        if let parts = first["parts"] as? [[String: Any]] {
                            let joined = parts.compactMap { $0["text"] as? String }.joined(separator: "\n")
                            if !joined.isEmpty { return joined }
                        }
                        return ""
                    }()
                    let aName: String = (a["name"] as? String) ?? "Character"
                    let aDisplayName: String? = (a["displayName"] as? String) ?? (a["display_name"] as? String)
                    let aChatName: String? = (a["chatName"] as? String) ?? (a["chat_name"] as? String)
                    let aSystemPrompt: String = (a["systemPrompt"] as? String) ?? ""
                    let aAltGreetings: [String] = (a["alternateGreetings"] as? [String]) ?? []
                    let aScenario: String? = a["scenario"] as? String
                    let aPersonality: String? = a["personality"] as? String
                    let aExampleDialogue: String? = a["exampleDialogue"] as? String
                    let aCreatorNotes: String? = a["creatorNotes"] as? String
                    let aCreator: String? = a["creator"] as? String
                    let aTags: [String] = (a["tags"] as? [String]) ?? []
                    let aTemp: Double? = (a["temperature"] as? NSNumber)?.doubleValue
                    let aTopP: Double? = (a["topP"] as? NSNumber)?.doubleValue
                    let aMaxTokens: Int? = (a["maxTokens"] as? NSNumber)?.intValue
                    let aEnableMemory: Bool = (a["enableMemory"] as? Bool) ?? false
                    let aEnableSpontaneous: Bool = (a["enableSpontaneousMessages"] as? Bool) ?? (a["enableSpontaneous"] as? Bool) ?? false
                    let aCycleGreetings: Bool = (a["cycleGreetingsOnNewChat"] as? Bool) ?? false

                    let profile = AssistantProfile(
                        id: id,
                        name: aName,
                        displayName: aDisplayName,
                        chatName: aChatName,
                        systemPrompt: aSystemPrompt,
                        firstMessage: presetFallback,
                        alternateGreetings: aAltGreetings,
                        cycleGreetingsOnNewChat: aCycleGreetings,
                        scenario: aScenario,
                        personality: aPersonality,
                        exampleDialogue: aExampleDialogue,
                        creatorNotes: aCreatorNotes,
                        creator: aCreator,
                        tags: aTags,
                        temperature: aTemp,
                        topP: aTopP,
                        maxTokens: aMaxTokens,
                        enabledLorebookIds: lbIds,
                        enableMemory: aEnableMemory,
                        enableSpontaneousMessages: aEnableSpontaneous
                    )
                    settingsStore.assistants.append(profile)
                    importedAssistants += 1
                }
            }

            // 2. Personas, Presets & Global Regexes inside displaySetting
            if let disp = root["displaySetting"] as? [String: Any] {
                if let rawPersonas = disp["personas"] as? [[String: Any]] {
                    for p in rawPersonas {
                        let pid = (p["id"] as? String) ?? UUID().uuidString
                        let pname = (p["name"] as? String) ?? "Persona"
                        if !settingsStore.personas.contains(where: { $0.id == pid || $0.name == pname }) {
                            settingsStore.personas.append(UserPersona(
                                id: pid,
                                name: pname,
                                pronouns: (p["pronouns"] as? String) ?? "",
                                description: (p["description"] as? String) ?? "",
                                isDefault: (p["isDefault"] as? Bool) ?? false
                            ))
                            importedPersonas += 1
                        }
                    }
                }
                if let presets = disp["chatPresets"] as? [[String: Any]] {
                    for pDict in presets {
                        if let pData = try? JSONSerialization.data(withJSONObject: pDict) {
                            let dec = JSONDecoder()
                            dec.dateDecodingStrategy = .millisecondsSince1970
                            if let nativePreset = try? dec.decode(ChatPreset.self, from: pData),
                               !settingsStore.chatPresets.contains(where: { $0.name == nativePreset.name }) {
                                settingsStore.chatPresets.append(nativePreset)
                                importedPresets += 1
                                continue
                            }
                            if let pStr = String(data: pData, encoding: .utf8),
                               let parsed = try? presetCodec.parseSillyTavernPreset(rawJSON: pStr, fileName: nil),
                               !settingsStore.chatPresets.contains(where: { $0.name == parsed.name }) {
                                settingsStore.chatPresets.append(parsed)
                                importedPresets += 1
                            }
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
                    let typeStr = (pDict["type"] as? String) ?? (pDict["kind"] as? String) ?? "openai"
                    let kind: ProviderKind = switch typeStr {
                    case "claude": .claude
                    case "google": .google
                    default: .openai
                    }
                    let baseUrl = (pDict["baseUrl"] as? String) ?? (pDict["baseURL"] as? String) ?? "https://api.openai.com/v1"
                    if let key = (pDict["apiKey"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
                        try? keychain.saveSecret(key, forKey: "provider.\(pid.uuidString)")
                        importedKeys += 1
                    }
                    var importedPoolIds: [String] = []
                    if let pool = pDict["apiKeyPool"] as? [Any] {
                        for (poolIdx, item) in pool.enumerated() {
                            let rawSecret: String?
                            if let s = item as? String {
                                rawSecret = s
                            } else if let obj = item as? [String: Any] {
                                rawSecret = (obj["key"] as? String) ?? (obj["apiKey"] as? String)
                            } else {
                                rawSecret = nil
                            }
                            if let trimmed = rawSecret?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                                let keyId = "provider.\(pid.uuidString).pool.\(poolIdx)"
                                try? keychain.saveSecret(trimmed, forKey: keyId)
                                importedPoolIds.append(keyId)
                                importedKeys += 1
                            }
                        }
                    }
                    if !settingsStore.providers.contains(where: { $0.id == pid }) {
                        let rawModels = (pDict["models"] as? [[String: Any]]) ?? []
                        let models = rawModels.compactMap { mDict -> AIModel? in
                            guard let midStr = mDict["modelId"] as? String else { return nil }
                            let id = (mDict["id"] as? String).flatMap(UUID.init(uuidString:)) ?? UUID()
                            let dispName = (mDict["displayName"] as? String) ?? midStr
                            let ctx = (mDict["contextWindowTokens"] as? NSNumber)?.intValue
                                ?? (mDict["contextLength"] as? NSNumber)?.intValue
                                ?? 131_072
                            return AIModel(id: id, modelId: midStr, displayName: dispName, contextWindowTokens: ctx)
                        }
                        let rotationRaw = (pDict["keyRotationStrategy"] as? String)?.lowercased() ?? "sticky"
                        let rotation = ApiKeyRotationStrategy(rawValue: rotationRaw) ?? .sticky
                        let disabledIds = Set((pDict["disabledKeyIds"] as? [String]) ?? [])
                        settingsStore.providers.append(AIProviderConfig(
                            id: pid,
                            kind: kind,
                            name: name,
                            enabled: (pDict["enabled"] as? Bool) ?? true,
                            baseURL: baseUrl,
                            chatPath: (pDict["chatPath"] as? String) ?? "/chat/completions",
                            useResponseApi: (pDict["useResponseApi"] as? Bool) ?? false,
                            models: models,
                            keyPool: importedPoolIds,
                            disabledKeyIds: disabledIds,
                            keyRotationStrategy: rotation,
                            balanceEnabled: (pDict["balanceEnabled"] as? Bool) ?? false,
                            balanceApiPath: (pDict["balanceApiPath"] as? String) ?? "/credits",
                            balanceResultPath: (pDict["balanceResultPath"] as? String) ?? "data.total_credits - data.total_usage"
                        ))
                        importedProviders += 1
                    }
                }
            }
            if let rawTTS = root["ttsProviders"] as? [[String: Any]] {
                for tDict in rawTTS {
                    guard let idStr = tDict["id"] as? String,
                          let key = (tDict["apiKey"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !key.isEmpty else { continue }
                    try? keychain.saveSecret(key, forKey: "tts.\(idStr)")
                    importedKeys += 1
                }
            }
        } else {
            warnings.append("No settings.json found in backup archive.")
        }

        // 4. Conversations (incl. full MessageNodes!) + Memories from Room SQLite DB
        var importedConversations = 0
        var importedMessages = 0
        var importedMemories = 0
        if let dbBytes {
            let dbResult = try importSQLiteDatabase(from: dbBytes)
            importedConversations = dbResult.conversations
            importedMessages = dbResult.messages
            importedMemories = dbResult.memories
        }

        return BackupImportReport(
            importedAssistants: importedAssistants,
            importedConversations: importedConversations,
            importedMessages: importedMessages,
            importedPresets: importedPresets,
            importedLorebooks: importedLorebooks,
            importedProviders: importedProviders,
            importedApiKeys: importedKeys,
            importedPersonas: importedPersonas,
            importedMemories: importedMemories,
            warnings: warnings
        )
    }

    public func exportBackupZip(options: BackupExportOptions) async throws -> Data {
        var archiveEntries: [(path: String, data: Data)] = []
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .millisecondsSince1970

        var settingsDict: [String: Any] = [:]
        if options.includeAssistants {
            if let d = try? enc.encode(settingsStore.assistants),
               let obj = try? JSONSerialization.jsonObject(with: d) {
                settingsDict["assistants"] = obj
            }
        }
        if options.includeLorebooks {
            if let d = try? enc.encode(settingsStore.lorebooks),
               let obj = try? JSONSerialization.jsonObject(with: d) {
                settingsDict["lorebooks"] = obj
            }
        }
        if options.includeSettings || options.includeApiKeys {
            if let pData = try? enc.encode(settingsStore.providers),
               let pArr = try? JSONSerialization.jsonObject(with: pData) {
                settingsDict["providers"] = pArr
            }
        }
        var dispObj: [String: Any] = [:]
        if options.includeSettings {
            if let d = try? enc.encode(settingsStore.personas),
               let pObj = try? JSONSerialization.jsonObject(with: d) {
                dispObj["personas"] = pObj
            }
        }
        if options.includePresets {
            if let d = try? enc.encode(settingsStore.chatPresets),
               let prObj = try? JSONSerialization.jsonObject(with: d) {
                dispObj["chatPresets"] = prObj
            }
            if let d = try? enc.encode(settingsStore.globalRegexes),
               let rObj = try? JSONSerialization.jsonObject(with: d) {
                dispObj["globalRegexes"] = rObj
            }
        }
        if !dispObj.isEmpty {
            settingsDict["displaySetting"] = dispObj
        }
        if !settingsDict.isEmpty,
           let sData = try? JSONSerialization.data(withJSONObject: settingsDict, options: [.prettyPrinted]) {
            archiveEntries.append(("settings.json", sData))
        }

        if options.includeApiKeys {
            var secretMap: [String: String] = [:]
            for provider in settingsStore.providers {
                let k = "provider.\(provider.id.uuidString)"
                if let v = keychain.loadSecret(forKey: k), !v.isEmpty {
                    secretMap[k] = v
                }
                for poolKeyId in provider.keyPool {
                    if let pv = keychain.loadSecret(forKey: poolKeyId), !pv.isEmpty {
                        secretMap[poolKeyId] = pv
                    }
                }
            }
            for tts in settingsStore.ttsProviders {
                let tk = "tts.\(tts.id.uuidString)"
                if let tv = keychain.loadSecret(forKey: tk), !tv.isEmpty {
                    secretMap[tk] = tv
                }
            }
            if let kData = try? enc.encode(secretMap) {
                archiveEntries.append(("api_keys.json", kData))
            }
        }

        if options.includeConversations {
            if let dbData = try? database.exportSnapshotBytes() {
                archiveEntries.append(("domchat.sqlite", dbData))
            }
        }

        // Stream ZIP directly to a temporary file so large avatar/wallpaper libraries never OOM RAM
        let tmpZipURL = FileManager.default.temporaryDirectory.appendingPathComponent("domchat_export_\(UUID().uuidString).zip")
        defer { try? FileManager.default.removeItem(at: tmpZipURL) }
        let archive = try Archive(url: tmpZipURL, accessMode: .create)
        for entry in archiveEntries {
            try archive.addEntry(with: entry.path, type: .file, uncompressedSize: Int64(entry.data.count)) { pos, size in
                let start = Int(pos)
                let end = min(entry.data.count, start + size)
                return entry.data.subdata(in: start..<end)
            }
        }
        if let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false) {
            let domDir = support.appendingPathComponent("DomChat", isDirectory: true)
            for folder in ["avatars", "wallpapers", "gallery", "custom_fonts"] {
                let folderURL = domDir.appendingPathComponent(folder, isDirectory: true)
                if let files = try? FileManager.default.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil) {
                    for fURL in files {
                        try? archive.addEntry(with: "\(folder)/\(fURL.lastPathComponent)", relativeTo: domDir, compressionMethod: .deflate)
                    }
                }
            }
        }
        return try Data(contentsOf: tmpZipURL)
    }

    private func importSQLiteDatabase(from dbBytes: Data) throws -> (conversations: Int, messages: Int, memories: Int) {
        var importedConversations = 0
        var importedMessages = 0
        var importedMemories = 0
        let tmpDB = FileManager.default.temporaryDirectory.appendingPathComponent("android_backup_\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: tmpDB) }
        try dbBytes.write(to: tmpDB)
        guard let sourceQueue = try? DatabaseQueue(path: tmpDB.path) else {
            return (0, 0, 0)
        }

        let hasRoomTable: Bool = (try? sourceQueue.read { db in
            try Bool.fetchOne(db, sql: "SELECT COUNT(*) > 0 FROM sqlite_master WHERE type='table' AND name='ConversationEntity'") ?? false
        }) ?? false

        if hasRoomTable {
            let cols: Set<String> = Set((try? sourceQueue.read { db in
                try Row.fetchAll(db, sql: "PRAGMA table_info(ConversationEntity)").compactMap { $0["name"] as String? }
            }) ?? [])
            let selectNodes = cols.contains("nodes") ? "nodes" : "'[]' AS nodes"
            let selectTrunc = cols.contains("truncate_index") ? "truncate_index" : "-1 AS truncate_index"
            let selectPin = cols.contains("is_pinned") ? "is_pinned" : "0 AS is_pinned"
            let selectCreate = cols.contains("create_at") ? "create_at" : "0 AS create_at"
            let selectUpdate = cols.contains("update_at") ? "update_at" : "0 AS update_at"
            let sql = "SELECT id, assistant_id, title, \(selectNodes), \(selectTrunc), \(selectPin), \(selectCreate), \(selectUpdate) FROM ConversationEntity"
            let rows = (try? sourceQueue.read { db in
                try Row.fetchAll(db, sql: sql)
            }) ?? []
            for row in rows {
                let cidStr: String? = row["id"]
                let aidStr: String? = row["assistant_id"]
                let titleVal: String? = row["title"]
                let nodesRaw: String? = row["nodes"]
                let truncIdx: Int? = row["truncate_index"]
                let pinnedInt: Int? = row["is_pinned"]
                let createMs: Int64? = row["create_at"]
                let updateMs: Int64? = row["update_at"]
                if let cid = UUID(uuidString: cidStr ?? ""),
                   let aid = UUID(uuidString: aidStr ?? "") {
                    let parsedNodes = Self.decodeAndroidMessageNodesJSON(nodesRaw ?? "[]")
                    importedMessages += parsedNodes.reduce(0) { $0 + $1.messages.count }
                    let conv = Conversation(
                        id: cid,
                        assistantId: aid,
                        title: titleVal ?? "",
                        messageNodes: parsedNodes,
                        truncateIndex: truncIdx ?? -1,
                        isPinned: pinnedInt == 1,
                        createdAt: Date(timeIntervalSince1970: Double(createMs ?? 0) / 1000.0),
                        updatedAt: Date(timeIntervalSince1970: Double(updateMs ?? 0) / 1000.0)
                    )
                    try? database.saveConversation(conv)
                    importedConversations += 1
                }
            }

            let hasMemoryTable: Bool = (try? sourceQueue.read { db in
                try Bool.fetchOne(db, sql: "SELECT COUNT(*) > 0 FROM sqlite_master WHERE type='table' AND name='MemoryEntity'") ?? false
            }) ?? false
            if hasMemoryTable {
                let mRows = (try? sourceQueue.read { db in
                    try Row.fetchAll(db, sql: "SELECT assistant_id, content FROM MemoryEntity")
                }) ?? []
                for mRow in mRows {
                    let aidStr: String? = mRow["assistant_id"]
                    let content: String? = mRow["content"]
                    if let aid = UUID(uuidString: aidStr ?? ""), let content, !content.isEmpty {
                        try? database.insertMemory(AssistantMemory(assistantId: aid, content: content, kind: .core))
                        importedMemories += 1
                    }
                }
            }
        } else {
            let hasIosConvs: Bool = (try? sourceQueue.read { db in
                try Bool.fetchOne(db, sql: "SELECT COUNT(*) > 0 FROM sqlite_master WHERE type='table' AND name='conversations'") ?? false
            }) ?? false
            if hasIosConvs {
                let importedDb = try AppDatabase(path: tmpDB.path)
                let allConvs = (try? importedDb.fetchAllConversationsForStats()) ?? []
                for conv in allConvs {
                    importedMessages += conv.messageNodes.reduce(0) { $0 + $1.messages.count }
                    try? database.saveConversation(conv)
                    importedConversations += 1
                }
            }
        }
        return (importedConversations, importedMessages, importedMemories)
    }

    public func computeStorageBreakdown() -> StorageUsageBreakdown {
        let support = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false))
        let root = support?.appendingPathComponent("DomChat", isDirectory: true)
        func sizeOfFile(_ url: URL?) -> Int64 {
            guard let url, let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return 0 }
            return (attrs[.size] as? NSNumber)?.int64Value ?? 0
        }
        func sizeOfDir(_ url: URL?) -> Int64 {
            guard let url, let items = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
            var total: Int64 = 0
            for case let fileURL as URL in items {
                total += sizeOfFile(fileURL)
            }
            return total
        }
        return StorageUsageBreakdown(
            databaseBytes: sizeOfFile(root?.appendingPathComponent("domchat.sqlite")),
            avatarsBytes: sizeOfDir(root?.appendingPathComponent("avatars")),
            wallpapersBytes: sizeOfDir(root?.appendingPathComponent("wallpapers")),
            galleryBytes: sizeOfDir(root?.appendingPathComponent("gallery")),
            settingsBytes: sizeOfFile(root?.appendingPathComponent("settings.json"))
        )
    }

    public func clearCachedMedia() {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("DomChatAttachments", isDirectory: true)
        try? FileManager.default.removeItem(at: tmp)
    }

    // MARK: - Android MessageNode JSON Decoder

    public static func decodeAndroidMessageNodesJSON(_ raw: String) -> [MessageNode] {
        guard let data = raw.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return arr.compactMap { nodeDict in
            let nodeId = (nodeDict["id"] as? String).flatMap(UUID.init(uuidString:)) ?? UUID()
            let sel = (nodeDict["selectIndex"] as? NSNumber)?.intValue ?? 0
            let rawMessages = (nodeDict["messages"] as? [[String: Any]]) ?? []
            let messages: [ChatMessage] = rawMessages.map { msgDict in
                let mid = (msgDict["id"] as? String).flatMap(UUID.init(uuidString:)) ?? UUID()
                let roleStr = ((msgDict["role"] as? String) ?? "USER").lowercased()
                let role = MessageRole(rawValue: roleStr) ?? .user
                let rawParts = (msgDict["parts"] as? [[String: Any]]) ?? []
                let parts: [ChatMessagePart] = rawParts.compactMap { partDict in
                    let typeStr = ((partDict["type"] as? String) ?? "").lowercased()
                    if typeStr.hasSuffix("text") || partDict["text"] != nil {
                        return .text(id: UUID(), text: (partDict["text"] as? String) ?? "")
                    } else if typeStr.hasSuffix("reasoning") || partDict["reasoning"] != nil {
                        return .reasoning(id: UUID(), text: (partDict["reasoning"] as? String) ?? "", title: partDict["title"] as? String, finished: true)
                    } else if typeStr.hasSuffix("thinking") || partDict["thinking"] != nil {
                        return .reasoning(id: UUID(), text: (partDict["thinking"] as? String) ?? "", title: "Thinking", finished: true)
                    } else if typeStr.hasSuffix("image"), let u = partDict["url"] as? String {
                        return .image(id: UUID(), localPathOrURL: u, mimeType: "image/jpeg")
                    } else if typeStr.hasSuffix("document"), let u = partDict["url"] as? String {
                        return .document(id: UUID(), localPath: u, fileName: (partDict["fileName"] as? String) ?? "document", mimeType: (partDict["mime"] as? String) ?? "text/*")
                    }
                    return nil
                }
                let loreNames = ((msgDict["usedLorebookEntries"] as? [[String: Any]]) ?? []).compactMap { $0["lorebookName"] as? String }
                let msgDate = Self.parseAndroidDate(msgDict["createdAt"])
                let usageObj = msgDict["usage"] as? [String: Any]
                let parsedUsage: TokenUsage? = usageObj.map { u in
                    TokenUsage(
                        promptTokens: (u["promptTokens"] as? NSNumber)?.intValue ?? 0,
                        completionTokens: (u["completionTokens"] as? NSNumber)?.intValue ?? 0,
                        totalTokens: (u["totalTokens"] as? NSNumber)?.intValue ?? 0,
                        cachedTokens: (u["cachedTokens"] as? NSNumber)?.intValue
                    )
                }
                return ChatMessage(
                    id: mid,
                    role: role,
                    parts: parts,
                    createdAt: msgDate,
                    modelDisplayName: msgDict["modelName"] as? String ?? msgDict["modelDisplayName"] as? String,
                    usage: parsedUsage,
                    generationDurationMs: (msgDict["generationDurationMs"] as? NSNumber)?.int64Value,
                    versionTag: msgDict["versionTag"] as? String,
                    usedLorebookNames: Array(Set(loreNames)),
                    usedMemoryCount: (msgDict["usedMemoryCount"] as? NSNumber)?.intValue ?? 0
                )
            }
            guard !messages.isEmpty else { return nil }
            return MessageNode(id: nodeId, messages: messages, selectIndex: max(0, min(sel, messages.count - 1)))
        }
    }

    private static func parseAndroidDate(_ raw: Any?) -> Date {
        if let ms = (raw as? NSNumber)?.doubleValue, ms > 0 {
            return Date(timeIntervalSince1970: ms > 10_000_000_000 ? ms / 1000.0 : ms)
        }
        if let str = raw as? String, !str.isEmpty {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = iso.date(from: str) { return d }
            let isoBasic = ISO8601DateFormatter()
            if let d = isoBasic.date(from: str) { return d }
            // kotlinx-datetime LocalDateTime without timezone suffix
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS"
            if let d = df.date(from: str) { return d }
            df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            if let d = df.date(from: str) { return d }
        }
        return Date()
    }
}

private extension Data {
    mutating func append<T: FixedWidthInteger>(littleEndian value: T) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}
