import Foundation
import GRDB
import DomChatContracts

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

        if let path {
            let url = URL(fileURLWithPath: path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            self.dbQueue = try DatabaseQueue(path: path)
        } else {
            self.dbQueue = try DatabaseQueue()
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
        try dbQueue.read { db in
            let records = try ConversationRecord.fetchAll(db)
            return records.compactMap { try? decodeConversation(from: $0) }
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
            createdAtMs: Int64(conv.createdAt.timeIntervalSince1970 * 1000.0),
            updatedAtMs: Int64(conv.updatedAt.timeIntervalSince1970 * 1000.0),
            isFork: conv.isFork
        )
    }

    private func decodeConversation(from record: ConversationRecord) throws -> Conversation {
        let id = UUID(uuidString: record.id) ?? UUID()
        let assistantId = UUID(uuidString: record.assistantId) ?? DomChatDefaults.defaultAssistantID

        let nodesData = Data(record.messageNodesJson.utf8)
        let nodes = (try? decoder.decode([MessageNode].self, from: nodesData)) ?? []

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
            createdAt: Date(timeIntervalSince1970: Double(record.createdAtMs) / 1000.0),
            updatedAt: Date(timeIntervalSince1970: Double(record.updatedAtMs) / 1000.0),
            isFork: record.isFork
        )
    }
}
