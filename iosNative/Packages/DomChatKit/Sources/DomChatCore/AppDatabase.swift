import Foundation
import GRDB
import DomChatContracts

public enum AppDatabaseError: LocalizedError, Sendable {
    case corruptMessageNodes(conversationId: String, underlying: String)

    public var errorDescription: String? {
        switch self {
        case .corruptMessageNodes(let cid, let underlying):
            return "Failed to decode message history for conversation \(cid): \(underlying)"
        }
    }
}

public struct ConversationRecord: Codable, FetchableRecord, PersistableRecord, Sendable {
    public static let databaseTableName = "conversations"

    public var id: String
    public var assistantId: String
    public var title: String
    public var messageNodesJson: String
    public var truncateIndex: Int
    public var isPinned: Bool
    public var enabledLorebookIdsJson: String?
    public var activeChatPresetId: String?
    public var perChatContextBudgetJson: String?
    public var authorNote: String
    public var authorNoteDepth: Int
    public var overrideWallpaperPath: String?
    public var overrideWallpaperDim: Double?
    public var overrideWallpaperBlur: Double?
    public var overrideWallpaperBlurStyle: String?
    public var overrideWallpaperBlurHeightFraction: Double?
    public var overrideTemperature: Double?
    public var overrideTopP: Double?
    public var overrideTopK: Int?
    public var overrideMinP: Double?
    public var overrideFrequencyPenalty: Double?
    public var overridePresencePenalty: Double?
    public var overrideRepetitionPenalty: Double?
    public var compactedSummary: String?
    public var compactedUpToIndex: Int
    public var isCompacting: Bool
    public var quickSuggestionsJson: String?
    public var lastSpontaneousAtMs: Int64?
    public var createdAtMs: Int64
    public var updatedAtMs: Int64
    public var isFork: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case assistantId = "assistant_id"
        case title
        case messageNodesJson = "message_nodes_json"
        case truncateIndex = "truncate_index"
        case isPinned = "is_pinned"
        case enabledLorebookIdsJson = "enabled_lorebook_ids_json"
        case activeChatPresetId = "active_chat_preset_id"
        case perChatContextBudgetJson = "per_chat_context_budget_json"
        case authorNote = "author_note"
        case authorNoteDepth = "author_note_depth"
        case overrideWallpaperPath = "override_wallpaper_path"
        case overrideWallpaperDim = "override_wallpaper_dim"
        case overrideWallpaperBlur = "override_wallpaper_blur"
        case overrideWallpaperBlurStyle = "override_wallpaper_blur_style"
        case overrideWallpaperBlurHeightFraction = "override_wallpaper_blur_height_fraction"
        case overrideTemperature = "override_temperature"
        case overrideTopP = "override_top_p"
        case overrideTopK = "override_top_k"
        case overrideMinP = "override_min_p"
        case overrideFrequencyPenalty = "override_frequency_penalty"
        case overridePresencePenalty = "override_presence_penalty"
        case overrideRepetitionPenalty = "override_repetition_penalty"
        case compactedSummary = "compacted_summary"
        case compactedUpToIndex = "compacted_up_to_index"
        case isCompacting = "is_compacting"
        case quickSuggestionsJson = "quick_suggestions_json"
        case lastSpontaneousAtMs = "last_spontaneous_at_ms"
        case createdAtMs = "created_at_ms"
        case updatedAtMs = "updated_at_ms"
        case isFork = "is_fork"
    }
}

public final class AppDatabase: @unchecked Sendable {
    private let dbQueue: DatabaseQueue
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(path: String? = nil) throws {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .millisecondsSince1970
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .millisecondsSince1970
        self.decoder = dec

        var config = Configuration()
        config.prepareDatabase { db in
            try db.execute(sql: "PRAGMA foreign_keys = ON")
            try db.execute(sql: "PRAGMA busy_timeout = 5000")
            if path != nil {
                try db.execute(sql: "PRAGMA journal_mode = WAL")
            }
        }

        if let path {
            let url = URL(fileURLWithPath: path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            self.dbQueue = try DatabaseQueue(path: path, configuration: config)
        } else {
            self.dbQueue = try DatabaseQueue(configuration: config)
        }

        try migrate()
    }

    public static func makePersistent() throws -> AppDatabase {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dbURL = support.appendingPathComponent("DomChat/domchat.sqlite")
        return try AppDatabase(path: dbURL.path)
    }

    private func migrate() throws {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1_initial_schema") { db in
            try db.create(table: "conversations", ifNotExists: true) { t in
                t.column("id", .text).primaryKey()
                t.column("assistant_id", .text).notNull().indexed()
                t.column("title", .text).notNull().defaults(to: "")
                t.column("message_nodes_json", .text).notNull().defaults(to: "[]")
                t.column("truncate_index", .integer).notNull().defaults(to: -1)
                t.column("is_pinned", .boolean).notNull().defaults(to: false)
                t.column("enabled_lorebook_ids_json", .text)
                t.column("active_chat_preset_id", .text)
                t.column("per_chat_context_budget_json", .text)
                t.column("created_at_ms", .integer).notNull()
                t.column("updated_at_ms", .integer).notNull().indexed()
                t.column("is_fork", .boolean).notNull().defaults(to: false)
            }
        }
        migrator.registerMigration("v2_memories_table") { db in
            try db.create(table: "memories", ifNotExists: true) { t in
                t.column("id", .text).primaryKey()
                t.column("assistant_id", .text).notNull().indexed()
                t.column("content", .text).notNull()
                t.column("kind", .integer).notNull().defaults(to: 0)
                t.column("created_at_ms", .integer).notNull()
                t.column("last_accessed_at_ms", .integer).notNull()
            }
        }
        migrator.registerMigration("v3_memory_embedding_column") { db in
            try db.alter(table: "memories") { t in
                t.add(column: "embedding_json", .text)
            }
        }
        migrator.registerMigration("v4_conversation_full_fields") { db in
            try db.alter(table: "conversations") { t in
                t.add(column: "author_note", .text).notNull().defaults(to: "")
                t.add(column: "author_note_depth", .integer).notNull().defaults(to: 2)
                t.add(column: "override_wallpaper_path", .text)
                t.add(column: "override_wallpaper_dim", .double)
                t.add(column: "override_wallpaper_blur", .double)
                t.add(column: "override_wallpaper_blur_style", .text)
                t.add(column: "override_wallpaper_blur_height_fraction", .double)
                t.add(column: "override_temperature", .double)
                t.add(column: "override_top_p", .double)
                t.add(column: "override_top_k", .integer)
                t.add(column: "override_min_p", .double)
                t.add(column: "override_frequency_penalty", .double)
                t.add(column: "override_presence_penalty", .double)
                t.add(column: "override_repetition_penalty", .double)
                t.add(column: "compacted_summary", .text)
                t.add(column: "compacted_up_to_index", .integer).notNull().defaults(to: 0)
                t.add(column: "is_compacting", .boolean).notNull().defaults(to: false)
                t.add(column: "quick_suggestions_json", .text)
                t.add(column: "last_spontaneous_at_ms", .integer)
            }
            try db.execute(sql: "CREATE INDEX IF NOT EXISTS idx_conversations_pinned_updated ON conversations (is_pinned DESC, updated_at_ms DESC)")
        }
        try migrator.migrate(dbQueue)
    }

    public func fetchConversationSummaries() throws -> [ConversationSummary] {
        try dbQueue.read { db in
            let sql = """
                SELECT id, assistant_id, title, is_pinned, created_at_ms, updated_at_ms, is_fork
                FROM conversations
                ORDER BY is_pinned DESC, updated_at_ms DESC
            """
            let rows = try Row.fetchAll(db, sql: sql)
            return rows.compactMap { row in
                guard let id = UUID(uuidString: row["id"]),
                      let assistantId = UUID(uuidString: row["assistant_id"]) else {
                    return nil
                }
                let createdMs: Int64 = row["created_at_ms"]
                let updatedMs: Int64 = row["updated_at_ms"]
                return ConversationSummary(
                    id: id,
                    assistantId: assistantId,
                    title: row["title"],
                    isPinned: row["is_pinned"],
                    createdAt: Date(timeIntervalSince1970: Double(createdMs) / 1000.0),
                    updatedAt: Date(timeIntervalSince1970: Double(updatedMs) / 1000.0),
                    isFork: row["is_fork"]
                )
            }
        }
    }

    public func fetchConversation(id: UUID) throws -> Conversation? {
        try dbQueue.read { db in
            guard let record = try ConversationRecord.fetchOne(db, key: id.uuidString) else {
                return nil
            }
            return try decodeConversation(from: record)
        }
    }

    public func saveConversation(_ conversation: Conversation) throws {
        let record = try encodeConversation(conversation)
        try dbQueue.write { db in
            try record.save(db)
        }
    }

    public func deleteConversation(id: UUID) throws {
        _ = try dbQueue.write { db in
            try ConversationRecord.deleteOne(db, key: id.uuidString)
        }
    }

    public func fetchAllConversationsForStats() throws -> [Conversation] {
        var collected: [Conversation] = []
        try forEachConversationForStats { collected.append($0) }
        return collected
    }

    /// Streams conversations row-by-row via GRDB cursor so large libraries don't spike RAM.
    public func forEachConversationForStats(_ body: (Conversation) -> Void) throws {
        try dbQueue.read { db in
            let cursor = try ConversationRecord.fetchCursor(db)
            while let record = try cursor.next() {
                do {
                    body(try decodeConversation(from: record))
                } catch {
                    #if DEBUG
                    print("[AppDatabase] Skipping corrupt conversation \(record.id): \(error.localizedDescription)")
                    #endif
                }
            }
        }
    }

    public func fetchMemories(assistantId: UUID) throws -> [AssistantMemory] {
        try dbQueue.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: "SELECT id, assistant_id, content, kind, embedding_json, created_at_ms, last_accessed_at_ms FROM memories WHERE assistant_id = ? ORDER BY created_at_ms DESC",
                arguments: [assistantId.uuidString]
            )
            return rows.compactMap { row in
                guard let id = UUID(uuidString: row["id"]),
                      let aid = UUID(uuidString: row["assistant_id"]) else { return nil }
                let createdMs: Int64 = row["created_at_ms"]
                let accessedMs: Int64 = row["last_accessed_at_ms"]
                let kindRaw: Int = row["kind"]
                let embJson: String? = row["embedding_json"]
                let embedding: [Double]? = embJson.flatMap {
                    try? JSONDecoder().decode([Double].self, from: Data($0.utf8))
                }
                return AssistantMemory(
                    id: id,
                    assistantId: aid,
                    content: row["content"],
                    kind: MemoryKind(rawValue: kindRaw) ?? .core,
                    embedding: embedding,
                    createdAt: Date(timeIntervalSince1970: Double(createdMs) / 1000.0),
                    lastAccessedAt: Date(timeIntervalSince1970: Double(accessedMs) / 1000.0)
                )
            }
        }
    }

    public func insertMemory(_ memory: AssistantMemory) throws {
        let embJson: String? = memory.embedding.flatMap { vec in
            (try? JSONEncoder().encode(vec)).flatMap { String(data: $0, encoding: .utf8) }
        }
        try dbQueue.write { db in
            try db.execute(
                sql: "INSERT OR REPLACE INTO memories (id, assistant_id, content, kind, embedding_json, created_at_ms, last_accessed_at_ms) VALUES (?, ?, ?, ?, ?, ?, ?)",
                arguments: [
                    memory.id.uuidString,
                    memory.assistantId.uuidString,
                    memory.content,
                    memory.kind.rawValue,
                    embJson,
                    Int64(memory.createdAt.timeIntervalSince1970 * 1000.0),
                    Int64(memory.lastAccessedAt.timeIntervalSince1970 * 1000.0),
                ]
            )
        }
    }

    public func deleteMemory(id: UUID) throws {
        try dbQueue.write { db in
            try db.execute(sql: "DELETE FROM memories WHERE id = ?", arguments: [id.uuidString])
        }
    }

    public static func makeSQLiteBytes(setupSQL: [String]) throws -> Data {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("raw_\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let queue = try DatabaseQueue(path: tmp.path)
        try queue.write { db in
            for sql in setupSQL {
                try db.execute(sql: sql)
            }
        }
        return try Data(contentsOf: tmp)
    }

    /// Exports a consistent SQLite snapshot (flushing WAL transactions safely via GRDB backup).
    public func exportSnapshotBytes() throws -> Data {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("export_\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let dest = try DatabaseQueue(path: tmp.path)
        try dbQueue.backup(to: dest)
        return try Data(contentsOf: tmp)
    }

    private func encodeConversation(_ conv: Conversation) throws -> ConversationRecord {
        let nodesData = try encoder.encode(conv.messageNodes)
        let nodesJson = String(data: nodesData, encoding: .utf8) ?? "[]"

        let loreJson: String?
        if let ids = conv.enabledLorebookIds {
            let data = try encoder.encode(Array(ids.map(\.uuidString)))
            loreJson = String(data: data, encoding: .utf8)
        } else {
            loreJson = nil
        }

        let budgetJson: String?
        if let budget = conv.perChatContextBudget {
            let data = try encoder.encode(budget)
            budgetJson = String(data: data, encoding: .utf8)
        } else {
            budgetJson = nil
        }

        let suggestionsJson: String?
        if !conv.quickSuggestions.isEmpty {
            let data = try encoder.encode(conv.quickSuggestions)
            suggestionsJson = String(data: data, encoding: .utf8)
        } else {
            suggestionsJson = nil
        }

        return ConversationRecord(
            id: conv.id.uuidString,
            assistantId: conv.assistantId.uuidString,
            title: conv.title,
            messageNodesJson: nodesJson,
            truncateIndex: conv.truncateIndex,
            isPinned: conv.isPinned,
            enabledLorebookIdsJson: loreJson,
            activeChatPresetId: conv.activeChatPresetId,
            perChatContextBudgetJson: budgetJson,
            authorNote: conv.authorNote,
            authorNoteDepth: conv.authorNoteDepth,
            overrideWallpaperPath: conv.overrideWallpaperPath,
            overrideWallpaperDim: conv.overrideWallpaperDim,
            overrideWallpaperBlur: conv.overrideWallpaperBlur,
            overrideWallpaperBlurStyle: conv.overrideWallpaperBlurStyle?.rawValue,
            overrideWallpaperBlurHeightFraction: conv.overrideWallpaperBlurHeightFraction,
            overrideTemperature: conv.overrideTemperature,
            overrideTopP: conv.overrideTopP,
            overrideTopK: conv.overrideTopK,
            overrideMinP: conv.overrideMinP,
            overrideFrequencyPenalty: conv.overrideFrequencyPenalty,
            overridePresencePenalty: conv.overridePresencePenalty,
            overrideRepetitionPenalty: conv.overrideRepetitionPenalty,
            compactedSummary: conv.compactedSummary,
            compactedUpToIndex: conv.compactedUpToIndex,
            isCompacting: conv.isCompacting,
            quickSuggestionsJson: suggestionsJson,
            lastSpontaneousAtMs: conv.lastSpontaneousAt.map { Int64($0.timeIntervalSince1970 * 1000.0) },
            createdAtMs: Int64(conv.createdAt.timeIntervalSince1970 * 1000.0),
            updatedAtMs: Int64(conv.updatedAt.timeIntervalSince1970 * 1000.0),
            isFork: conv.isFork
        )
    }

    private func decodeConversation(from record: ConversationRecord) throws -> Conversation {
        guard let id = UUID(uuidString: record.id) else {
            throw AppDatabaseError.corruptMessageNodes(conversationId: record.id, underlying: "Invalid conversation UUID primary key")
        }
        let assistantId = UUID(uuidString: record.assistantId) ?? DomChatDefaults.defaultAssistantID

        let trimmedNodes = record.messageNodesJson.trimmingCharacters(in: .whitespacesAndNewlines)
        let nodes: [MessageNode]
        if trimmedNodes.isEmpty || trimmedNodes == "[]" {
            nodes = []
        } else {
            do {
                nodes = try decoder.decode([MessageNode].self, from: Data(trimmedNodes.utf8))
            } catch {
                throw AppDatabaseError.corruptMessageNodes(conversationId: record.id, underlying: error.localizedDescription)
            }
        }

        let loreIds: Set<UUID>?
        if let rawLore = record.enabledLorebookIdsJson,
           let arr = try? decoder.decode([String].self, from: Data(rawLore.utf8)) {
            loreIds = Set(arr.compactMap { UUID(uuidString: $0) })
        } else {
            loreIds = nil
        }

        let budget: ContextBudgetConfig?
        if let rawBudget = record.perChatContextBudgetJson {
            budget = try? decoder.decode(ContextBudgetConfig.self, from: Data(rawBudget.utf8))
        } else {
            budget = nil
        }

        let suggestions: [String]
        if let rawSuggestions = record.quickSuggestionsJson,
           let arr = try? decoder.decode([String].self, from: Data(rawSuggestions.utf8)) {
            suggestions = arr
        } else {
            suggestions = []
        }

        let blurStyle = record.overrideWallpaperBlurStyle.flatMap(BlurStylePreference.init(rawValue:))
        let lastSpontaneous = record.lastSpontaneousAtMs.map { Date(timeIntervalSince1970: Double($0) / 1000.0) }

        return Conversation(
            id: id,
            assistantId: assistantId,
            title: record.title,
            messageNodes: nodes,
            truncateIndex: record.truncateIndex,
            isPinned: record.isPinned,
            enabledLorebookIds: loreIds,
            activeChatPresetId: record.activeChatPresetId,
            perChatContextBudget: budget,
            authorNote: record.authorNote,
            authorNoteDepth: record.authorNoteDepth,
            overrideWallpaperPath: record.overrideWallpaperPath,
            overrideWallpaperDim: record.overrideWallpaperDim,
            overrideWallpaperBlur: record.overrideWallpaperBlur,
            overrideWallpaperBlurStyle: blurStyle,
            overrideWallpaperBlurHeightFraction: record.overrideWallpaperBlurHeightFraction,
            overrideTemperature: record.overrideTemperature,
            overrideTopP: record.overrideTopP,
            overrideTopK: record.overrideTopK,
            overrideMinP: record.overrideMinP,
            overrideFrequencyPenalty: record.overrideFrequencyPenalty,
            overridePresencePenalty: record.overridePresencePenalty,
            overrideRepetitionPenalty: record.overrideRepetitionPenalty,
            compactedSummary: record.compactedSummary,
            compactedUpToIndex: record.compactedUpToIndex,
            isCompacting: record.isCompacting,
            createdAt: Date(timeIntervalSince1970: Double(record.createdAtMs) / 1000.0),
            updatedAt: Date(timeIntervalSince1970: Double(record.updatedAtMs) / 1000.0),
            isFork: record.isFork,
            quickSuggestions: suggestions,
            lastSpontaneousAt: lastSpontaneous
        )
    }
}
