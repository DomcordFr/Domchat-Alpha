import Foundation
import DomChatContracts

/// Persistent Memory & RAG retrieval manager backed by GRDB SQLite.
public final class MemoryEngine: MemoryManaging, Sendable {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func fetchMemories(assistantId: UUID) throws -> [AssistantMemory] {
        try database.fetchMemories(assistantId: assistantId)
    }

    @discardableResult
    public func addMemory(assistantId: UUID, content: String, kind: MemoryKind = .core) throws -> AssistantMemory {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw CodecError.invalidJSON("Memory content cannot be empty.")
        }
        let memory = AssistantMemory(
            id: UUID(),
            assistantId: assistantId,
            content: trimmed,
            kind: kind,
            createdAt: Date(),
            lastAccessedAt: Date()
        )
        try database.insertMemory(memory)
        return memory
    }

    public func deleteMemory(id: UUID) throws {
        try database.deleteMemory(id: id)
    }

    public func searchRelevantMemories(assistantId: UUID, query: String, limit: Int = 10) throws -> [AssistantMemory] {
        let all = try database.fetchMemories(assistantId: assistantId)
        guard !all.isEmpty else { return [] }
        let queryTokens = tokenize(query)
        if queryTokens.isEmpty {
            return Array(all.prefix(limit))
        }

        let scored: [(memory: AssistantMemory, score: Double)] = all.map { memory in
            let memTokens = tokenize(memory.content)
            guard !memTokens.isEmpty else { return (memory, 0.0) }
            let overlap = queryTokens.intersection(memTokens).count
            let unionCount = queryTokens.union(memTokens).count
            let jaccard = unionCount > 0 ? Double(overlap) / Double(unionCount) : 0.0
            let substringBoost = memory.content.localizedCaseInsensitiveContains(query) ? 0.35 : 0.0
            return (memory, jaccard + substringBoost)
        }

        return scored
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                return $0.memory.createdAt > $1.memory.createdAt
            }
            .prefix(limit)
            .map(\.memory)
    }

    public static func renderMemoryPrompt(memories: [AssistantMemory]) -> String {
        guard !memories.isEmpty else { return "" }
        let core = memories.filter { $0.kind == .core }
        let episodic = memories.filter { $0.kind == .episodic }
        var sections: [String] = [
            "## Memories",
            "These are memories that you can reference in future conversations.",
        ]
        if !core.isEmpty {
            sections.append("### Core Memories")
            sections.append(contentsOf: core.map { "- \($0.content)" })
        }
        if !episodic.isEmpty {
            sections.append("### Episodic Memories")
            sections.append(contentsOf: episodic.map { "- \($0.content)" })
        }
        return sections.joined(separator: "\n")
    }

    private func tokenize(_ text: String) -> Set<String> {
        let cleaned = text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
        return Set(cleaned.filter { $0.count >= 2 })
    }
}
