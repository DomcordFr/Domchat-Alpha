import XCTest
import SwiftUI
@testable import DomChatContracts
@testable import DomChatCore
@testable import DomChatDesignSystem
@testable import DomChatFeatures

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
        let rule2 = Data(#"{"id":"r2","scriptName":"Second Rule","findRegex":"/foo/g","replaceString":"bar","placement":[2],"markdownOnly":true}"#.utf8)
        let rule1 = Data(("\u{FEFF}" + #"{"id":"r1","scriptName":"First Strip","findRegex":"/<internal_states>[^]*?<\\/internal_states>/gi","replaceString":"","placement":[2],"markdownOnly":true}"#).utf8)
        let macJunk = Data("appledouble".utf8)

        let zipData = try SillyTavernRegexCodec.createZipArchive(entries: [
            (path: "0002.json", data: rule2),
            (path: "__MACOSX/._0001.json", data: macJunk),
            (path: "0001.json", data: rule1),
        ])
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

    // MARK: - SillyTavern Preset Codec + Roleplay Assembler

    func testPresetParseAndExportWithBundledRegexAndNilDepths() throws {
        let rawPreset = """
        \u{FEFF}{
          "name": "Vexa Test",
          "temperature": 0.85,
          "top_p": 0.92,
          "openai_max_tokens": 2048,
          "assistant_prefill": "[Scene Start]",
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
        XCTAssertEqual(preset.formatting.assistantPrefill, "[Scene Start]")

        let exported = try codec.exportToSillyTavernJSON(preset: preset)
        let reparsed = try codec.parseSillyTavernPreset(rawJSON: exported, fileName: "roundtrip.json")
        XCTAssertEqual(reparsed.regexes.count, 1)
        XCTAssertEqual(reparsed.prompts.count, 3)
    }

    func testRoleplayPromptAssemblerMacrosVariablesAndDepthInjection() {
        let ctx = RoleplayPromptAssembler.MacroContext(charName: "Vexa", userName: "Alex", userPronouns: "they/them/their/theirs")
        let evaluated = RoleplayPromptAssembler.evaluatePresetMacros(
            "{{// secret comment}}{{setvar::hp::10}}{{incvar::hp}} {{char}} meets {{user}} ({{sub}}/{{obj}}).{{trim}} ",
            ctx: ctx
        )
        XCTAssertTrue(evaluated.contains("11 Vexa meets Alex (they/them)."))
        XCTAssertFalse(evaluated.contains("secret comment"))

        let block = PresetPromptBlock(
            identifier: "note",
            name: "Author Note",
            role: .system,
            content: "Stay atmospheric",
            enabled: true,
            injectionPosition: .depth,
            injectionDepth: 1
        )
        let preset = ChatPreset(name: "Test", prompts: [
            PresetPromptBlock(identifier: "chatHistory", name: "History", marker: true, systemPrompt: true),
            block,
        ])
        let history = [
            ChatMessage(role: .user, parts: [.text(id: UUID(), text: "M1")]),
            ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: "M2")]),
        ]
        let compiledSemiStrict = RoleplayPromptAssembler.compilePresetMessages(
            input: .init(preset: preset, historyMessages: history),
            ctx: ctx
        )
        // Default semi-strict demotes middle system injection to user and merges consecutive user messages
        XCTAssertEqual(compiledSemiStrict.messages.count, 2)
        XCTAssertTrue(compiledSemiStrict.messages[0].plainText.contains("Stay atmospheric"))
        XCTAssertEqual(compiledSemiStrict.messages[1].plainText, "M2")

        var rawPreset = preset
        rawPreset.formatting.postProcessing = .none
        let compiledRaw = RoleplayPromptAssembler.compilePresetMessages(
            input: .init(preset: rawPreset, historyMessages: history),
            ctx: ctx
        )
        XCTAssertEqual(compiledRaw.messages.count, 3)
        XCTAssertEqual(compiledRaw.messages[1].plainText, "Stay atmospheric")
    }

    // MARK: - GRDB Database, Display Regexes & ChatService Integration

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
        XCTAssertEqual(summaries.first?.id, id2)

        let loaded = try db.fetchConversation(id: id1)
        XCTAssertEqual(loaded?.title, "First Chat")

        try db.deleteConversation(id: id1)
        XCTAssertEqual(try db.fetchConversationSummaries().count, 1)
    }

    @MainActor
    func testChatServiceColdStartGenericalDisplayRegexAndUndo() async throws {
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
        store.globalRegexes = [
            PresetRegexRule(
                scriptName: "Vexa Card",
                findRegex: #"/<card>(.*?)<\/card>/g"#,
                replaceString: "<div>$1</div>",
                placement: [2],
                markdownOnly: true
            )
        ]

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
        let reply = service.activeConversation.currentMessages[1]
        XCTAssertEqual(service.displayText(for: reply, messageIndexFromEnd: 0), "Hello <div>Vexa</div>!")

        // Regenerate creates branch 2
        await service.regenerateLastResponse()
        XCTAssertEqual(service.activeConversation.messageNodes[1].messages.count, 2)

        await service.switchVersion(nodeId: service.activeConversation.messageNodes[1].id, delta: -1)
        XCTAssertEqual(service.activeConversation.messageNodes[1].selectIndex, 0)

        let deletedId = service.activeConversation.id
        await service.deleteConversation(id: deletedId)
        XCTAssertFalse(service.deletedHistory.isEmpty)
        await service.restoreDeletedConversation(id: deletedId)
        XCTAssertEqual(service.activeConversation.id, deletedId)
    }

    func testOledThemeOverrideForcesPureBlack() {
        let palette = DomChatThemePalette.resolve(id: .seafoamMint, dark: true, isOled: true)
        XCTAssertEqual(palette.background, .black)
        XCTAssertEqual(palette.surface, .black)
    }

    // MARK: - PNG V2 Character Card Round-Trip

    func testPngCharacterCardInjectAndParse() throws {
        let basePng = Data([
            0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
            0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
            0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
            0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
            0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
            0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
            0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
            0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
            0x42, 0x60, 0x82
        ])
        let assistant = AssistantProfile(
            name: "Lyra",
            systemPrompt: "Archivist of starlight.",
            firstMessage: "Welcome to the observatory."
        )
        let codec = PNGCharacterCardCodec()
        let cardPng = try codec.exportCharacterCardPNG(assistant, basePNGData: basePng)
        let parsed = try codec.parseCharacterCard(data: cardPng, fileName: "lyra.png")
        XCTAssertEqual(parsed.assistant.name, "Lyra")
        XCTAssertEqual(parsed.assistant.firstMessage, "Welcome to the observatory.")
        XCTAssertNotNil(parsed.avatarImageData)
    }

    // MARK: - Lorebooks & Selective Logic

    func testLorebookWorldInfoParseAndKeywordScan() throws {
        let worldInfo = """
        {
          "name": "Aethelgard",
          "entries": {
            "0": {
              "comment": "Citadel",
              "key": ["citadel", "keep"],
              "keysecondary": ["ruin"],
              "selectiveLogic": 2,
              "content": "The Obsidian Citadel stands on the cliff.",
              "order": 10
            }
          }
        }
        """
        let engine = LorebookEngine()
        let book = try engine.parseLorebook(data: Data(worldInfo.utf8), fileName: "world.json")
        XCTAssertEqual(book.name, "Aethelgard")
        XCTAssertEqual(book.entries.count, 1)

        let msgMatch = [ChatMessage(role: .user, parts: [.text(id: UUID(), text: "Walk toward the citadel.")])]
        XCTAssertEqual(LorebookEngine.selectTriggeredEntries(lorebooks: [book], messages: msgMatch, tokenBudget: 2048).count, 1)

        let msgBlocked = [ChatMessage(role: .user, parts: [.text(id: UUID(), text: "The citadel is in ruin.")])]
        XCTAssertEqual(LorebookEngine.selectTriggeredEntries(lorebooks: [book], messages: msgBlocked, tokenBudget: 2048).count, 0)
    }

    // MARK: - Memory Vector RAG, Adaptive Claims, Stats Streak & Android Backup Messages

    func testMemoryVectorRagAdaptiveExtractionAndStats() throws {
        let db = try AppDatabase()
        let memoryEngine = MemoryEngine(database: db)
        let aid = UUID()
        let m1 = try memoryEngine.addMemory(assistantId: aid, content: "User loves espresso.", kind: .core, embedding: [1.0, 0.0, 0.0])
        _ = try memoryEngine.addMemory(assistantId: aid, content: "Visited Kyoto.", kind: .episodic, embedding: [0.0, 1.0, 0.0])

        let hits = try memoryEngine.searchRelevantMemories(assistantId: aid, query: "", queryEmbedding: [0.95, 0.05, 0.0], limit: 5)
        XCTAssertEqual(hits.first?.id, m1.id)

        let extracted = try memoryEngine.extractAdaptiveClaims(assistantId: aid, userText: "My name is Alex and I prefer dark roast.", assistantText: "Noted.")
        XCTAssertEqual(extracted.count, 1)

        try db.saveConversation(Conversation(
            assistantId: aid,
            messageNodes: [MessageNode(messages: [ChatMessage(role: .user, parts: [.text(id: UUID(), text: "Hi")])])]
        ))
        let stats = try StatsEngine(database: db).computeStats()
        XCTAssertEqual(stats.totalConversations, 1)
        XCTAssertEqual(stats.totalMessages, 1)
        XCTAssertEqual(stats.activeStreakDays, 1)
        XCTAssertEqual(stats.dailyActivity.count, 365)
    }

    @MainActor
    func testAndroidBackupImporterDecodesRoomNodesAndExportRoundTrips() async throws {
        let db = try AppDatabase()
        let suiteName = "domchat.backup.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempSettingsURL = FileManager.default.temporaryDirectory.appendingPathComponent("settings-bkp-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempSettingsURL) }
        let store = SettingsStore(settingsURL: tempSettingsURL, defaults: defaults)
        let kc = InMemoryKeychainStore()

        // Create synthetic Android Room rikka_hub SQLite DB with ConversationEntity.nodes
        let convId = UUID().uuidString
        let aid = DomChatDefaults.defaultAssistantID.uuidString
        let nodesJson = #"[{"id":"11111111-1111-1111-1111-111111111111","selectIndex":0,"messages":[{"id":"22222222-2222-2222-2222-222222222222","role":"USER","parts":[{"type":"me.lucid.ai.ui.UIMessagePart.Text","text":"Imported Android hello"}]}]}]"#
        let escapedNodes = nodesJson.replacingOccurrences(of: "'", with: "''")
        let roomBytes = try AppDatabase.makeSQLiteBytes(setupSQL: [
            "CREATE TABLE ConversationEntity (id TEXT PRIMARY KEY, assistant_id TEXT, title TEXT, nodes TEXT, truncate_index INTEGER, is_pinned INTEGER, create_at INTEGER, update_at INTEGER)",
            "INSERT INTO ConversationEntity VALUES ('\(convId)', '\(aid)', 'Android Chat', '\(escapedNodes)', -1, 1, 1700000000000, 1700000000000)",
        ])
        let zipData = try SillyTavernRegexCodec.createZipArchive(entries: [
            (path: "settings.json", data: Data(#"{"assistants":[]}"#.utf8)),
            (path: "rikka_hub", data: roomBytes),
        ])

        let importer = AndroidBackupImporter(database: db, settingsStore: store, keychain: kc)
        let report = try await importer.importAndroidBackupZip(data: zipData)
        XCTAssertEqual(report.importedConversations, 1)
        XCTAssertEqual(report.importedMessages, 1)
        let loaded = try db.fetchConversation(id: UUID(uuidString: convId)!)
        XCTAssertEqual(loaded?.currentMessages.first?.plainText, "Imported Android hello")
    }

    func testCharacterHubExtractsJanitorUUIDFromURL() {
        let url = "https://janitorai.com/bots/12345678-1234-1234-1234-123456789abc_some-character"
        XCTAssertEqual(CharacterHubClient.extractJanitorUUID(from: url), "12345678-1234-1234-1234-123456789abc")
    }

    @MainActor
    func testDisplayCacheInvalidatesWhenRegexPatternChanges() async throws {
        let db = try AppDatabase()
        let suiteName = "domchat.regexcache.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("settings-rc-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }
        let store = SettingsStore(settingsURL: tempURL, defaults: defaults)
        store.globalRegexes = [
            PresetRegexRule(scriptName: "Wrap", findRegex: #"/<card>(.*?)<\/card>/g"#, replaceString: "<div>$1</div>", placement: [2], markdownOnly: true)
        ]
        let service = ChatService(
            database: db,
            settingsStore: store,
            keychain: InMemoryKeychainStore(),
            aiClient: MockStreamingClient(),
            haptics: NoopHaptics(),
            regexCodec: SillyTavernRegexCodec()
        )
        let msg = ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: "A <card>One</card>")])
        XCTAssertEqual(service.displayText(for: msg, messageIndexFromEnd: 0), "A <div>One</div>")
        store.globalRegexes[0].replaceString = "<span>$1</span>"
        XCTAssertEqual(service.displayText(for: msg, messageIndexFromEnd: 0), "A <span>One</span>")
    }

    @MainActor
    func testAndroidNodeTimestampPreservedWhenImporting() throws {
        let convId = UUID().uuidString
        let aid = DomChatDefaults.defaultAssistantID.uuidString
        let nodesJson = #"[{"id":"11111111-1111-1111-1111-111111111111","selectIndex":0,"messages":[{"id":"22222222-2222-2222-2222-222222222222","role":"USER","createdAt":"2024-05-01T12:00:00Z","parts":[{"type":"me.lucid.ai.ui.UIMessagePart.Text","text":"Old msg"}]}]}]"#
        let nodes = AndroidBackupImporter.decodeAndroidMessageNodesJSON(nodesJson)
        XCTAssertEqual(nodes.count, 1)
        let createdAt = nodes[0].currentMessage.createdAt
        XCTAssertLessThan(createdAt.timeIntervalSinceNow, -86400)
        _ = convId; _ = aid
    }

    func testStatsEngineStreakIsZeroWhenTodayAndYesterdayEmpty() throws {
        let db = try AppDatabase()
        let cal = Calendar.current
        let threeDaysAgo = cal.date(byAdding: .day, value: -3, to: Date())!
        let conv = Conversation(
            assistantId: DomChatDefaults.defaultAssistantID,
            title: "Older",
            messageNodes: [
                MessageNode(messages: [
                    ChatMessage(role: .user, parts: [.text(id: UUID(), text: "Hi")], createdAt: threeDaysAgo)
                ])
            ],
            createdAt: threeDaysAgo,
            updatedAt: threeDaysAgo
        )
        try db.saveConversation(conv)
        let stats = try StatsEngine(database: db).computeStats()
        XCTAssertEqual(stats.activeStreakDays, 0)
    }

    // MARK: - Phase 1 Regression Tests

    func testAppDatabasePreservesAll19ConversationFieldsAndGuardsCorruptJSON() throws {
        let db = try AppDatabase(path: nil)
        let now = Date(timeIntervalSince1970: 1_735_000_000)
        let conv = Conversation(
            id: UUID(),
            assistantId: DomChatDefaults.defaultAssistantID,
            title: "Full Roundtrip",
            messageNodes: [
                MessageNode(messages: [ChatMessage(role: .user, parts: [.text(id: UUID(), text: "Hello world")], createdAt: now)])
            ],
            truncateIndex: 1,
            isPinned: true,
            enabledLorebookIds: [UUID()],
            activeChatPresetId: "preset-1",
            perChatContextBudget: ContextBudgetConfig(maxContextTokens: 65_536, maxResponseTokens: 2_048),
            authorNote: "Keep tone dramatic",
            authorNoteDepth: 5,
            overrideWallpaperPath: "/tmp/wp.jpg",
            overrideWallpaperDim: 0.65,
            overrideWallpaperBlur: 12.0,
            overrideWallpaperBlurStyle: .bottomFade,
            overrideWallpaperBlurHeightFraction: 0.6,
            overrideTemperature: 0.9,
            overrideTopP: 0.92,
            overrideTopK: 40,
            overrideMinP: 0.05,
            overrideFrequencyPenalty: 0.2,
            overridePresencePenalty: 0.3,
            overrideRepetitionPenalty: 1.08,
            compactedSummary: "Summary text",
            compactedUpToIndex: 4,
            isCompacting: false,
            createdAt: now,
            updatedAt: now,
            isFork: true,
            quickSuggestions: ["Ask more", "Step back"],
            lastSpontaneousAt: now.addingTimeInterval(-300)
        )
        try db.saveConversation(conv)

        let loaded = try XCTUnwrap(try db.fetchConversation(id: conv.id))
        XCTAssertEqual(loaded.authorNote, "Keep tone dramatic")
        XCTAssertEqual(loaded.authorNoteDepth, 5)
        XCTAssertEqual(loaded.overrideWallpaperPath, "/tmp/wp.jpg")
        XCTAssertEqual(loaded.overrideWallpaperDim, 0.65)
        XCTAssertEqual(loaded.overrideWallpaperBlur, 12.0)
        XCTAssertEqual(loaded.overrideWallpaperBlurStyle, .bottomFade)
        XCTAssertEqual(loaded.overrideWallpaperBlurHeightFraction, 0.6)
        XCTAssertEqual(loaded.overrideTemperature, 0.9)
        XCTAssertEqual(loaded.overrideTopP, 0.92)
        XCTAssertEqual(loaded.overrideTopK, 40)
        XCTAssertEqual(loaded.overrideMinP, 0.05)
        XCTAssertEqual(loaded.overrideFrequencyPenalty, 0.2)
        XCTAssertEqual(loaded.overridePresencePenalty, 0.3)
        XCTAssertEqual(loaded.overrideRepetitionPenalty, 1.08)
        XCTAssertEqual(loaded.compactedSummary, "Summary text")
        XCTAssertEqual(loaded.compactedUpToIndex, 4)
        XCTAssertEqual(loaded.quickSuggestions, ["Ask more", "Step back"])
        XCTAssertEqual(loaded.isFork, true)
        XCTAssertNotNil(loaded.lastSpontaneousAt)

        // Verify corrupt JSON throws instead of silently returning []
        let corruptBytes = try AppDatabase.makeSQLiteBytes(setupSQL: [
            "CREATE TABLE conversations (id TEXT PRIMARY KEY, assistant_id TEXT NOT NULL, title TEXT NOT NULL, message_nodes_json TEXT NOT NULL, truncate_index INTEGER NOT NULL, is_pinned INTEGER NOT NULL, enabled_lorebook_ids_json TEXT, active_chat_preset_id TEXT, per_chat_context_budget_json TEXT, created_at_ms INTEGER NOT NULL, updated_at_ms INTEGER NOT NULL, is_fork INTEGER NOT NULL);",
            "INSERT INTO conversations VALUES ('\(conv.id.uuidString)', '\(DomChatDefaults.defaultAssistantID.uuidString)', 'Corrupt', '{bad-json', -1, 0, NULL, NULL, NULL, 1000, 1000, 0);",
        ])
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("corrupt_\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: tmp) }
        try corruptBytes.write(to: tmp)
        let corruptDb = try AppDatabase(path: tmp.path)
        XCTAssertThrowsError(try corruptDb.fetchConversation(id: conv.id))
    }

    @MainActor
    func testBackupExportRespectsPresetsWithoutSettingsAndTemporaryChatDoesNotPersist() async throws {
        let db = try AppDatabase(path: nil)
        let settings = MockSettingsStore()
        let kc = InMemoryKeychainStore()
        let preset = ChatPreset(name: "Standalone Preset")
        settings.chatPresets = [preset]
        let prov = settings.providers[0]
        try kc.saveSecret("sk-test-secret", forKey: "provider.\(prov.id.uuidString)")

        let importer = AndroidBackupImporter(database: db, settingsStore: settings, keychain: kc)
        let zipData = try await importer.exportBackupZip(options: BackupExportOptions(
            includeAssistants: false,
            includeConversations: false,
            includePresets: true,
            includeLorebooks: false,
            includeSettings: false,
            includeApiKeys: true
        ))

        let targetDb = try AppDatabase(path: nil)
        let targetSettings = MockSettingsStore()
        targetSettings.chatPresets = []
        let targetKc = InMemoryKeychainStore()
        let targetImporter = AndroidBackupImporter(database: targetDb, settingsStore: targetSettings, keychain: targetKc)
        let report = try await targetImporter.importAndroidBackupZip(data: zipData)
        XCTAssertEqual(report.importedPresets, 1)
        XCTAssertEqual(report.importedApiKeys, 1)
        XCTAssertEqual(targetSettings.chatPresets.first?.name, "Standalone Preset")

        // Temporary chat must not persist to SQLite
        let service = ChatService(database: db, settingsStore: settings, keychain: kc, aiClient: MockStreamingClient(), haptics: NoopHaptics())
        let tempConv = await service.createNewConversation(assistantId: DomChatDefaults.defaultAssistantID)
        await service.sendUserMessage("Secret ephemeral note", attachments: [], persist: false)
        XCTAssertNil(try db.fetchConversation(id: tempConv.id))

        // updateActiveConversation & fork preserve authorNote & overrides
        service.updateActiveConversation {
            $0.authorNote = "Keep eerie tone"
            $0.authorNoteDepth = 3
            $0.overrideTemperature = 0.77
        }
        let msgId = try XCTUnwrap(service.activeConversation.currentMessages.first?.id)
        let forked = await service.forkConversation(upToMessageId: msgId)
        XCTAssertTrue(forked.isFork)
        XCTAssertEqual(forked.authorNote, "Keep eerie tone")
        XCTAssertEqual(forked.authorNoteDepth, 3)
        XCTAssertEqual(forked.overrideTemperature, 0.77)

        // deleteMessageVersion removes active swipe only when multiple versions exist
        let nodeId = UUID()
        let multiNode = MessageNode(
            id: nodeId,
            messages: [
                ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: "Swipe 1")]),
                ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: "Swipe 2")]),
            ],
            selectIndex: 1
        )
        service.updateActiveConversation { $0.messageNodes.append(multiNode) }
        await service.deleteMessageVersion(nodeId: nodeId)
        let remaining = try XCTUnwrap(service.activeConversation.messageNodes.first(where: { $0.id == nodeId }))
        XCTAssertEqual(remaining.messages.count, 1)
        XCTAssertEqual(remaining.currentMessage.plainText, "Swipe 1")
    }

    func testSvgPathParserHandlesEncodedQuotesShapesStrokesAndBadges() throws {
        for slug in ["reka", "helicone", "monsterapi", "openpipe", "predibase", "portkey", "writer"] {
            let svg = try XCTUnwrap(DomChatCatalog.shared.loadIconSVG(slug: slug), "Missing SVG \(slug)")
            let parsed = SvgPathParser.parseSVG(svg)
            XCTAssertFalse(parsed.path.isEmpty, "Parsed empty path for \(slug)")
            if slug == "helicone" {
                XCTAssertTrue(parsed.isStrokedOnly)
            }
            if slug == "monsterapi" {
                XCTAssertEqual(parsed.badgeText, "M")
                XCTAssertTrue(parsed.isStrokedOnly)
            }
        }
    }

    func testMemoryEngineMinScoreFiltersLowRelevanceMatches() throws {
        let db = try AppDatabase(path: nil)
        let engine = MemoryEngine(database: db)
        let aid = UUID()
        try engine.addMemory(assistantId: aid, content: "The user loves dark espresso every morning", kind: .episodic)
        try engine.addMemory(assistantId: aid, content: "The ancient gate opens at midnight", kind: .episodic)

        let strictHits = try engine.searchRelevantMemories(assistantId: aid, query: "espresso", limit: 10, minScore: 0.25)
        XCTAssertEqual(strictHits.count, 1)
        XCTAssertTrue(strictHits[0].content.contains("espresso"))
    }

    // MARK: - Phase 2 Regression Tests

    func testSvgPathParserHandlesPackedArcFlagsWithinViewBox() throws {
        let geminiSvg = try XCTUnwrap(DomChatCatalog.shared.loadIconSVG(slug: "gemini"))
        let parsed = SvgPathParser.parseSVG(geminiSvg)
        let bounds = parsed.path.boundingRect
        XCTAssertFalse(parsed.path.isEmpty)
        XCTAssertGreaterThanOrEqual(bounds.minX, -0.5)
        XCTAssertGreaterThanOrEqual(bounds.minY, -0.5)
        XCTAssertLessThanOrEqual(bounds.maxX, 24.5)
        XCTAssertLessThanOrEqual(bounds.maxY, 24.5)

        for slug in ["claude", "openai", "deepseek"] {
            if let svg = DomChatCatalog.shared.loadIconSVG(slug: slug) {
                let p = SvgPathParser.parseSVG(svg)
                XCTAssertFalse(p.path.isEmpty, "Empty path for \(slug)")
            }
        }
    }

    func testThinkTagExtractorHandlesUnicodePrefixAndSplitChunks() {
        var extractor = ThinkTagStreamExtractor()
        let deltas = extractor.feed("Café 🚀✨ <thi") + extractor.feed("nk>plan 🌙</th") + extractor.feed("ink> done!") + extractor.flush()
        let text = deltas.compactMap { if case .text(let s) = $0 { return s }; return nil }.joined()
        let reasoning = deltas.compactMap { if case .reasoning(let s) = $0 { return s }; return nil }.joined()
        XCTAssertEqual(text, "Café 🚀✨  done!")
        XCTAssertEqual(reasoning, "plan 🌙")
    }

    func testUnifiedAIClientCapabilityGuardsAndPayloads() throws {
        // Local & LAN hosts allow empty keys
        XCTAssertTrue(UnifiedAIClient.allowsEmptyKey(baseURL: "http://localhost:11434/v1"))
        XCTAssertTrue(UnifiedAIClient.allowsEmptyKey(baseURL: "http://192.168.1.42:1234/v1"))
        XCTAssertTrue(UnifiedAIClient.allowsEmptyKey(baseURL: "http://172.20.0.5:8080/v1"))
        XCTAssertTrue(UnifiedAIClient.allowsEmptyKey(baseURL: "http://my-mac.local:11434/v1"))
        XCTAssertTrue(UnifiedAIClient.allowsEmptyKey(baseURL: "http://[::1]:11434/v1"))
        XCTAssertFalse(UnifiedAIClient.allowsEmptyKey(baseURL: "https://api.openai.com/v1"))

        // Reasoning model detection
        XCTAssertTrue(UnifiedAIClient.isReasoningModel("o3-mini"))
        XCTAssertTrue(UnifiedAIClient.isReasoningModel("openai/gpt-5"))
        XCTAssertFalse(UnifiedAIClient.isReasoningModel("gpt-4o-mini"))
        XCTAssertFalse(UnifiedAIClient.shouldSendStreamOptions(baseURL: "https://api.mistral.ai/v1"))

        let msg = [ChatMessage(role: .user, parts: [.text(id: UUID(), text: "Hi")])]
        var samplers = PresetSamplers()
        samplers.topK = 40
        samplers.minP = 0.05
        samplers.repetitionPenalty = 1.1

        // OpenAI reasoning model omits temperature & uses max_completion_tokens
        let o3Prov = AIProviderConfig(kind: .openai, name: "OpenAI", baseURL: "https://api.openai.com/v1")
        let o3Model = AIModel(modelId: "o3-mini", reasoningEffort: "high")
        let o3Body = UnifiedAIClient.buildOpenAIBody(provider: o3Prov, model: o3Model, messages: msg, systemPrompt: "Sys", temperature: 0.7, topP: 0.9, maxTokens: 1024, samplers: samplers)
        XCTAssertNil(o3Body["temperature"])
        XCTAssertNil(o3Body["top_p"])
        XCTAssertEqual(o3Body["max_completion_tokens"] as? Int, 1024)
        XCTAssertEqual(o3Body["reasoning_effort"] as? String, "high")

        // OpenAI-compatible RP proxy sends top_k, min_p, repetition_penalty & customBodies
        let relayProv = AIProviderConfig(kind: .openai, name: "Relay", baseURL: "https://openrouter.ai/api/v1")
        let relayModel = AIModel(modelId: "deepseek/deepseek-chat", customBodies: #"{"provider":{"sort":"throughput"}}"#)
        let relayBody = UnifiedAIClient.buildOpenAIBody(provider: relayProv, model: relayModel, messages: msg, systemPrompt: nil, temperature: 0.8, topP: 0.95, maxTokens: 512, samplers: samplers)
        XCTAssertEqual(relayBody["top_k"] as? Int, 40)
        XCTAssertEqual(relayBody["min_p"] as? Double, 0.05)
        XCTAssertEqual(relayBody["repetition_penalty"] as? Double, 1.1)
        XCTAssertNotNil(relayBody["provider"])

        // Gemini safetySettings OFF + thinkingConfig
        let gemModel = AIModel(modelId: "gemini-2.5-pro", reasoningEffort: "medium")
        let gemBody = UnifiedAIClient.buildGoogleBody(model: gemModel, messages: msg, systemPrompt: "RP", temperature: 0.7, topP: 0.9, maxTokens: 2048, samplers: nil)
        let safety = try XCTUnwrap(gemBody["safetySettings"] as? [[String: String]])
        XCTAssertEqual(safety.count, 5)
        XCTAssertTrue(safety.allSatisfy { $0["threshold"] == "OFF" })
        let genCfg = try XCTUnwrap(gemBody["generationConfig"] as? [String: Any])
        let thinkingCfg = try XCTUnwrap(genCfg["thinkingConfig"] as? [String: Any])
        XCTAssertEqual(thinkingCfg["thinkingBudget"] as? Int, 4096)

        // Claude custom chatPath + extended thinking omits temperature
        let claudeProv = AIProviderConfig(kind: .claude, name: "ClaudeProxy", baseURL: "https://proxy.example.com", chatPath: "/custom/messages")
        XCTAssertEqual(UnifiedAIClient.buildClaudeURL(provider: claudeProv)?.absoluteString, "https://proxy.example.com/custom/messages")
        let claudeModel = AIModel(modelId: "claude-sonnet-4", reasoningEffort: "low")
        let claudeBody = UnifiedAIClient.buildClaudeBody(model: claudeModel, messages: msg, systemPrompt: "Sys", temperature: 0.7, topP: 0.9, maxTokens: 1024, samplers: nil)
        XCTAssertNil(claudeBody["temperature"])
        XCTAssertNotNil(claudeBody["thinking"])
        XCTAssertGreaterThan(claudeBody["max_tokens"] as? Int ?? 0, 2048)
    }

    func testSillyTavernPresetCodecRoundTripsExtrasTopAStopAndLegacyModes() throws {
        let raw = #"""
        {
          "name": "Test ST Preset",
          "temperature": 0.9,
          "top_a": 0.25,
          "custom_stopping_strings": "[\"###\",\"END\"]",
          "prompt_post_processing": 3,
          "my_custom_flag": true,
          "extensions": {
            "custom_ext": { "hello": "world" },
            "regex_scripts": [
              { "id": "rx1", "scriptName": "Strip", "findRegex": "foo", "replaceString": "bar", "placement": [2] }
            ]
          },
          "prompts": [
            { "identifier": "main", "name": "Main", "role": "system", "content": "Be vivid." }
          ]
        }
        """#
        let codec = SillyTavernPresetCodec()
        let preset = try codec.parseSillyTavernPreset(rawJSON: raw)
        XCTAssertEqual(preset.samplers.topA, 0.25)
        XCTAssertEqual(preset.samplers.stopSequences, ["###", "END"])
        XCTAssertEqual(preset.formatting.postProcessing, .strict)
        XCTAssertTrue(preset.prompts.contains(where: { $0.identifier == "chatHistory" && $0.marker }))
        XCTAssertEqual(preset.preservedExtraJson["my_custom_flag"], "true")
        XCTAssertFalse(preset.preservedExtraJson["extensions"]?.contains("regex_scripts") ?? false)

        let exported = try codec.exportToSillyTavernJSON(preset: preset)
        let reRoot = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(exported.utf8)) as? [String: Any])
        XCTAssertEqual(reRoot["top_a"] as? Double, 0.25)
        XCTAssertEqual(reRoot["my_custom_flag"] as? Bool, true)
        XCTAssertEqual(reRoot["prompt_post_processing"] as? String, "strict")
    }

    func testLorebookEngineSupportsStickyCooldownRecursionAndAtDepth() throws {
        let child = LorebookEntry(name: "Keystone", prompt: "The Keystone opens Vault III.", keywords: ["keystone"], excludeRecursion: false)
        let parent = LorebookEntry(name: "Vault", prompt: "Inside lies the keystone.", keywords: ["vault"], sticky: 1, cooldown: 2, preventRecursion: false)
        let book = Lorebook(name: "Archive", entries: [parent, child])

        // Turn 0 triggers parent -> recurses into child
        let t0 = [ChatMessage(role: .user, parts: [.text(id: UUID(), text: "Open the vault.")])]
        let hits0 = LorebookEngine.selectTriggeredEntries(lorebooks: [book], messages: t0, tokenBudget: 4096, rollProbability: false)
        XCTAssertEqual(Set(hits0.map(\.name)), Set(["Vault", "Keystone"]))

        // Turn 1 (distance 1 <= sticky 1): parent stays active even without keyword!
        let t1 = t0 + [ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: "Silence fills the hall.")])]
        let hits1 = LorebookEngine.selectTriggeredEntries(lorebooks: [book], messages: t1, tokenBudget: 4096, rollProbability: false)
        XCTAssertTrue(hits1.contains(where: { $0.name == "Vault" }))

        // Turn 2 (distance 2, sticky expired, within cooldown 1+2=3): blocked even if mentioned again!
        let t2 = t1 + [ChatMessage(role: .user, parts: [.text(id: UUID(), text: "The vault again.")])]
        let hits2 = LorebookEngine.selectTriggeredEntries(lorebooks: [book], messages: t2, tokenBudget: 4096, rollProbability: false)
        XCTAssertFalse(hits2.contains(where: { $0.name == "Vault" }))

        // Position parsing
        XCTAssertEqual(LorebookEngine.parsePosition(4), .atDepth)
        XCTAssertEqual(LorebookEngine.parsePosition("before_char"), .beforeSystem)
        XCTAssertEqual(LorebookEngine.parsePosition(5), .topOfChat)
    }

    func testContextBudgetCalculatorAccountsForCJKMemoryLoreAndAuthorNote() {
        let cjkTok = ContextBudgetCalculator.estimateTokens("你好世界")
        let asciiTok = ContextBudgetCalculator.estimateTokens("abcd")
        XCTAssertGreaterThan(cjkTok, asciiTok)

        let lb = Lorebook(name: "World", entries: [LorebookEntry(name: "City", prompt: String(repeating: "Marble spire ", count: 20), keywords: ["city"])])
        let assistant = AssistantProfile(name: "Sera", systemPrompt: "Archivist", enabledLorebookIds: [lb.id], enableMemory: true, memoryMode: .adaptive)
        let conv = Conversation(
            assistantId: assistant.id,
            messageNodes: [MessageNode(messages: [ChatMessage(role: .user, parts: [.text(id: UUID(), text: "Tell me about the city"), .image(id: UUID(), localPathOrURL: "/tmp/a.png")])])],
            authorNote: "Keep pacing slow and moody.",
            compactedSummary: "Earlier they escaped the docks."
        )
        let mem = [AssistantMemory(assistantId: assistant.id, content: "User carries a brass compass.")]
        let breakdown = ContextBudgetCalculator.calculate(
            model: AIModel(modelId: "gpt-4o-mini", contextWindowTokens: 128_000),
            conversation: conv,
            assistant: assistant,
            displaySetting: DisplaySetting(),
            activePreset: nil,
            lorebooks: [lb],
            persona: UserPersona(name: "Lucid", pronouns: "he/him", description: "Traveller"),
            memories: mem
        )
        XCTAssertGreaterThan(breakdown.lorebookAndPresetTokens, 0)
        XCTAssertGreaterThan(breakdown.memoryTokens, 0)
        XCTAssertEqual(breakdown.attachmentTokens, 1_024)
    }

    @MainActor
    func testChatServiceInjectsAuthorNoteSummaryOverridesAndTtsFilters() throws {
        let db = try AppDatabase(path: nil)
        let settings = MockSettingsStore()
        let kc = InMemoryKeychainStore()
        let service = ChatService(database: db, settingsStore: settings, keychain: kc, aiClient: MockStreamingClient(), haptics: NoopHaptics())
        service.updateActiveConversation {
            $0.authorNote = "SECRET_AUTHOR_NOTE"
            $0.authorNoteDepth = 0
            $0.compactedSummary = "SECRET_SUMMARY"
            $0.overrideTopK = 33
        }
        let assistant = AssistantProfile(name: "Test", systemPrompt: "Base", exampleDialogue: "EXAMPLE_LINE")
        let assembled = service.assemblePrompt(
            history: [ChatMessage(role: .user, parts: [.text(id: UUID(), text: "Hello")])],
            assistant: assistant,
            model: AIModel(modelId: "gpt-4o-mini")
        )
        XCTAssertTrue(assembled.systemPrompt?.contains("EXAMPLE_LINE") ?? false)
        let allMsgText = assembled.messages.map(\.plainText).joined(separator: "\n")
        XCTAssertTrue(allMsgText.contains("SECRET_AUTHOR_NOTE"))
        XCTAssertTrue(allMsgText.contains("SECRET_SUMMARY"))

        let eff = service.effectiveSamplers(for: service.activeConversation, preset: nil)
        XCTAssertEqual(eff?.topK, 33)

        let filtered = ChatService.applyTtsTextFilters("Hello *waves* world", rules: [TtsFilterRule(pattern: #"\*[^*]+\*"#, replacement: "")])
        XCTAssertEqual(filtered, "Hello  world")
    }

    // MARK: - Phase 3 Regression Tests

    func testThemePaletteOutlinesLegacyMigrationAndMotionScaling() throws {
        // Legacy nightsky_blue migrates cleanly to seafoam_mint
        let migrated = try JSONDecoder().decode(ThemePaletteID.self, from: Data(#""nightsky_blue""#.utf8))
        XCTAssertEqual(migrated, .seafoamMint)

        // All 8 presets resolve distinct light/dark palettes with non-zero outline
        for id in ThemePaletteID.allCases {
            let dark = DomChatThemePalette.resolve(id: id, dark: true, isOled: true)
            let light = DomChatThemePalette.resolve(id: id, dark: false, isOled: false)
            XCTAssertTrue(dark.isDark)
            XCTAssertFalse(light.isDark)
            XCTAssertNotEqual(dark.outline, Color.clear)
            XCTAssertNotEqual(light.outline, Color.clear)
        }

        // Neutral Black display name parity
        XCTAssertEqual(ThemePaletteID.black.displayName, "Neutral Black")

        // 4 surface tiers including fullWaterLens
        XCTAssertEqual(SurfaceTier.allCases.count, 4)
        XCTAssertTrue(SurfaceTier.allCases.contains(.fullWaterLens))

        // Motion scaling & Reduce Motion
        XCTAssertEqual(DomChatMotion.scaledDuration(0.30, speed: 2.0, reduceMotion: false), 0.15, accuracy: 0.001)
        XCTAssertEqual(DomChatMotion.scaledDuration(0.30, speed: 1.0, reduceMotion: true), 0.01, accuracy: 0.001)

        // sRGB linearized luminance check: white > 0.9, black < 0.01
        XCTAssertGreaterThan(Color.white.relativeLuminance, 0.95)
        XCTAssertLessThan(Color.black.relativeLuminance, 0.01)
    }

    // MARK: - Phase 4 Regression Tests

    func testMarkdownBlockParserAndHtmlSanitizer() {
        let md = """
        <think>hidden reasoning</think>
        # Vault Status

        Intro line here.

        ```text
        Vault III · Tide Window: 19 min
        ```

        > Watch the stairwell.

        - Brass key
        - Silver clasp

        | Key | Value |
        | --- | --- |
        | Tide | 19m |

        ---

        ![Map](https://example.com/map.png)
        """
        let blocks = MarkdownBlockParser.parse(md)
        XCTAssertTrue(blocks.contains(where: { if case .heading(1, "Vault Status") = $0 { return true }; return false }))
        XCTAssertTrue(blocks.contains(where: { if case .codeBlock("text", "Vault III · Tide Window: 19 min") = $0 { return true }; return false }))
        XCTAssertTrue(blocks.contains(where: { if case .blockquote("Watch the stairwell.") = $0 { return true }; return false }))
        XCTAssertTrue(blocks.contains(where: { if case .unorderedList(["Brass key", "Silver clasp"]) = $0 { return true }; return false }))
        XCTAssertTrue(blocks.contains(where: { if case .table(let h, let r) = $0 { return h == ["Key", "Value"] && r == [["Tide", "19m"]] }; return false }))
        XCTAssertTrue(blocks.contains(.horizontalRule))
        XCTAssertTrue(blocks.contains(where: { if case .image("Map", "https://example.com/map.png") = $0 { return true }; return false }))
        XCTAssertFalse(blocks.description.contains("hidden reasoning"))

        // Pure <style> stub must not trigger HTML WebView hijack
        XCTAssertFalse(HtmlBlockDetector.containsRenderableHtml("<style>.x{color:red;}</style>Plain text"))
        XCTAssertTrue(HtmlBlockDetector.containsRenderableHtml("<div class=\"card\">Hello</div>"))

        // Sanitizer strips dangerous tags, @import, position:fixed, and 100vh
        let dirty = #"<div style="position:fixed;height:100vh">@import url('bad');<iframe src="x"></iframe><script>alert(1)</script>Safe</div>"#
        let clean = HtmlBlockDetector.sanitize(dirty)
        XCTAssertFalse(clean.contains("<iframe"))
        XCTAssertFalse(clean.contains("<script"))
        XCTAssertFalse(clean.contains("@import"))
        XCTAssertFalse(clean.contains("position:fixed"))
        XCTAssertFalse(clean.contains("100vh"))
        XCTAssertTrue(clean.contains("Safe"))
    }

    // MARK: - Phase 5 Regression Tests

    func testStatsEngineReal12MonthWindowAndTokenBreakdown() throws {
        let db = try AppDatabase(path: nil)
        let now = Date()
        let conv = Conversation(
            assistantId: DomChatDefaults.defaultAssistantID,
            title: "Token Check",
            messageNodes: [
                MessageNode(messages: [
                    ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: "Hi")], createdAt: now, usage: TokenUsage(promptTokens: 100, completionTokens: 40, totalTokens: 140, cachedTokens: 25)),
                    ChatMessage(role: .assistant, parts: [.text(id: UUID(), text: "Alt")], createdAt: now, usage: TokenUsage(promptTokens: 999, completionTokens: 999)),
                ], selectIndex: 0)
            ]
        )
        try db.saveConversation(conv)
        let stats = try StatsEngine(database: db).computeStats()
        XCTAssertEqual(stats.dailyActivity.count, 365)
        XCTAssertEqual(stats.inputTokens, 100)
        XCTAssertEqual(stats.outputTokens, 40)
        XCTAssertEqual(stats.cachedTokens, 25)
        XCTAssertEqual(stats.totalTokens, 140)
        XCTAssertEqual(stats.activeStreakDays, 1)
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
        maxTokens: Int?,
        samplers: PresetSamplers?
    ) -> AsyncThrowingStream<StreamDelta, Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(.text("Hello "))
            continuation.yield(.text("<card>Vexa</card>!"))
            continuation.yield(.usage(TokenUsage(promptTokens: 50, completionTokens: 4, totalTokens: 54)))
            continuation.yield(.finished)
            continuation.finish()
        }
    }
}
