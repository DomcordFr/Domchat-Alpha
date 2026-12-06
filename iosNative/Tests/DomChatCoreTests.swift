import XCTest
import ZIPFoundation
@testable import DomChatContracts
@testable import DomChatCore
@testable import DomChatDesignSystem

final class DomChatCoreTests: XCTestCase {

    // MARK: - Think Tag Extraction

    func testThinkTagExtractorHandlesSplitChunkBoundaries() {
        var extractor = ThinkTagStreamExtractor()
        let c1 = extractor.feed("Hello <thi")
        let c2 = extractor.feed("nk>secret thought</thi")
        let c3 = extractor.feed("nk> world!")
        let flushed = extractor.flush()

        let all = c1 + c2 + c3 + flushed
        let text = all.compactMap { if case .text(let s) = $0 { return s }; return nil }.joined()
        let thought = all.compactMap { if case .reasoning(let s) = $0 { return s }; return nil }.joined()

        XCTAssertEqual(thought, "secret thought")
        XCTAssertEqual(text, "Hello  world!")
    }

    // MARK: - SillyTavern & Tavo ZIP Regex Codec

    func testTavoZipNaturalOrderBomJunkAndUpsert() throws {
        let archive = try Archive(accessMode: .create)
        let rule2 = Data(#"{"id":"r2","scriptName":"Second Rule","findRegex":"/foo/g","replaceString":"bar","placement":[2],"markdownOnly":true}"#.utf8)
        let rule1 = Data(("\u{FEFF}" + #"{"id":"r1","scriptName":"First Strip","findRegex":"/<internal_states>[^]*?<\\/internal_states>/gi","replaceString":"","placement":[2],"markdownOnly":true}"#).utf8)
        let macJunk = Data("appledouble".utf8)

        try archive.addEntry(with: "0002.json", type: .file, uncompressedSize: Int64(rule2.count)) { pos, size in
            rule2.subdata(in: Int(pos)..<(Int(pos) + size))
        }
        try archive.addEntry(with: "__MACOSX/._0001.json", type: .file, uncompressedSize: Int64(macJunk.count)) { pos, size in
            macJunk.subdata(in: Int(pos)..<(Int(pos) + size))
        }
        try archive.addEntry(with: "0001.json", type: .file, uncompressedSize: Int64(rule1.count)) { pos, size in
            rule1.subdata(in: Int(pos)..<(Int(pos) + size))
        }

        let zipData = archive.data ?? Data()
        XCTAssertTrue(SillyTavernRegexCodec.isZipPayload(zipData, fileName: "Tavo-Fix.zip"))

        let codec = SillyTavernRegexCodec()
        let parsed = try codec.parseRegexes(from: [(name: "Tavo-Fix.Vexa.v1.0.zip", data: zipData)])
        XCTAssertEqual(parsed.map(\.scriptName), ["First Strip", "Second Rule"])

        let transformed = codec.applyRegexRules(
            text: "Hello foo\n<internal_states>\nhidden\n</internal_states>",
            rules: parsed,
            placement: 2,
            stage: .display,
            depth: 0,
            charName: "Vexa",
            userName: "User"
        )
        XCTAssertEqual(transformed, "Hello bar\n")

        // Verify upsert deduplicates by id and normalized scriptName
        let updated = PresetRegexRule(id: "new-uuid", scriptName: " first strip ", findRegex: "/x/", replaceString: "y")
        let merge = codec.mergeRegexRules(existing: parsed, incoming: [updated])
        XCTAssertEqual(merge.merged.count, 2)
        XCTAssertEqual(merge.addedCount, 0)
        XCTAssertEqual(merge.updatedCount, 1)
        XCTAssertEqual(merge.merged[0].id, "r1")
    }

    func testJsLookbehindNormalizationCompiles() throws {
        let pattern = #"/<bullet>(?<=<fired>[\s\S]*<bullet>)[^<]*<\/bullet>/gi"#
        let (body, opts, isGlobal) = SillyTavernRegexCodec.splitJsRegexLiteral(pattern)
        XCTAssertTrue(isGlobal)
        XCTAssertTrue(opts.contains(.caseInsensitive))
        XCTAssertNoThrow(try NSRegularExpression(pattern: body, options: opts))
    }

    // MARK: - SillyTavern Preset Codec Round-Trip

    func testPresetParseAndExportWithBundledRegexAndNilDepths() throws {
        let rawPreset = """
        \u{FEFF}{
          "name": "Vexa Test",
          "temperature": 0.85,
          "top_p": 0.92,
          "openai_max_tokens": 2048,
          "prompts": [
            {"identifier": "main", "name": "Main Prompt", "role": "system", "content": "Be creative.", "enabled": true, "system_prompt": true},
            {"identifier": "charDescription", "name": "Char Desc", "marker": true, "system_prompt": true, "enabled": true},
            {"identifier": "chatHistory", "name": "Chat History", "marker": true, "system_prompt": true, "enabled": true}
          ],
          "prompt_order": [
            {"character_id": 100001, "order": [
              {"identifier": "main", "enabled": true},
              {"identifier": "charDescription", "enabled": true},
              {"identifier": "chatHistory", "enabled": true}
            ]}
          ],
          "extensions": {
            "regex_scripts": [
              {"id": "rx1", "scriptName": "Hide Think", "findRegex": "/<think>[\\\\s\\\\S]*?<\\\\/think>/gi", "replaceString": "", "placement": [2], "markdownOnly": true, "minDepth": null, "maxDepth": null}
            ]
          }
        }
        """
        let codec = SillyTavernPresetCodec()
        let preset = try codec.parseSillyTavernPreset(rawJSON: rawPreset, fileName: "vexa.json")
        XCTAssertEqual(preset.name, "Vexa Test")
        XCTAssertEqual(preset.prompts.count, 3)
        XCTAssertEqual(preset.regexes.count, 1)
        XCTAssertEqual(preset.samplers.maxResponseTokens, 2048)

        let exported = try codec.exportToSillyTavernJSON(preset: preset)
        XCTAssertFalse(exported.isEmpty)
        let reparsed = try codec.parseSillyTavernPreset(rawJSON: exported, fileName: "roundtrip.json")
        XCTAssertEqual(reparsed.regexes.count, 1)
        XCTAssertEqual(reparsed.prompts.count, 3)
    }

    // MARK: - GRDB Database & ChatService Integration

    func testDatabaseSaveFetchPinAndDelete() throws {
        let db = try AppDatabase()
        let id1 = UUID()
        let id2 = UUID()
        let c1 = Conversation(id: id1, title: "First Chat", isPinned: false, updatedAt: Date(timeIntervalSince1970: 1000))
        let c2 = Conversation(id: id2, title: "Pinned Chat", isPinned: true, updatedAt: Date(timeIntervalSince1970: 500))
        try db.saveConversation(c1)
        try db.saveConversation(c2)

        let summaries = try db.fetchConversationSummaries()
        XCTAssertEqual(summaries.count, 2)
        XCTAssertEqual(summaries.first?.id, id2) // Pinned first

        let loaded = try db.fetchConversation(id: id1)
        XCTAssertEqual(loaded?.title, "First Chat")

        try db.deleteConversation(id: id1)
        XCTAssertEqual(try db.fetchConversationSummaries().count, 1)
    }

    @MainActor
    func testChatServiceColdStartGenericalAndForking() async throws {
        let db = try AppDatabase()
        let suiteName = "domchat.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("settings-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let store = SettingsStore(settingsURL: tempURL, defaults: defaults)
        let otherChar = AssistantProfile(name: "Sera")
        store.assistants.append(otherChar)
        store.selectedAssistantId = otherChar.id

        let kc = InMemoryKeychainStore()
        try kc.saveSecret("test-key", forKey: "provider.\(store.providers[0].id.uuidString)")

        let service = ChatService(
            database: db,
            settingsStore: store,
            keychain: kc,
            aiClient: MockStreamingClient(),
            haptics: NoopHaptics(),
            regexCodec: SillyTavernRegexCodec()
        )

        await service.loadInitialConversation(createNewOnStart: true)
        XCTAssertEqual(service.activeConversation.assistantId, DomChatDefaults.defaultAssistantID)
        XCTAssertEqual(store.selectedAssistantId, DomChatDefaults.defaultAssistantID)

        await service.sendUserMessage("Hi Generical", attachments: [])
        XCTAssertEqual(service.activeConversation.messageNodes.count, 2)
        XCTAssertEqual(service.activeConversation.currentMessages[1].plainText, "Hello from Swift!")

        // Regenerate creates branch 2
        await service.regenerateLastResponse()
        XCTAssertEqual(service.activeConversation.messageNodes[1].messages.count, 2)
        XCTAssertEqual(service.activeConversation.messageNodes[1].selectIndex, 1)

        await service.switchVersion(nodeId: service.activeConversation.messageNodes[1].id, delta: -1)
        XCTAssertEqual(service.activeConversation.messageNodes[1].selectIndex, 0)

        let firstMsgId = service.activeConversation.currentMessages[0].id
        let forked = await service.forkConversation(upToMessageId: firstMsgId)
        XCTAssertTrue(forked.isFork)
        XCTAssertEqual(forked.messageNodes.count, 1)
    }

    func testOledThemeOverrideForcesPureBlack() {
        let palette = DomChatThemePalette.resolve(id: .seafoamMint, dark: true, isOled: true)
        XCTAssertEqual(palette.background, .black)
        XCTAssertEqual(palette.surface, .black)
    }
}

private final class MockStreamingClient: AIStreamingClientProtocol, Sendable {
    func streamCompletion(
        provider: AIProviderConfig,
        model: AIModel,
        apiKey: String,
        messages: [ChatMessage],
        systemPrompt: String?,
        temperature: Double?,
        topP: Double?,
        maxTokens: Int?
    ) -> AsyncThrowingStream<StreamDelta, Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(.text("Hello "))
            continuation.yield(.text("from Swift!"))
            continuation.yield(.usage(TokenUsage(promptTokens: 50, completionTokens: 4, totalTokens: 54)))
            continuation.yield(.finished)
            continuation.finish()
        }
    }
}
