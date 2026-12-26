import XCTest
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
        XCTAssertEqual(stats.dailyActivity.count, 84)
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
