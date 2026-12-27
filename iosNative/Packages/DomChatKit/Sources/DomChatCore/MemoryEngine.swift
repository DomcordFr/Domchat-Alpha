import Foundation
import NaturalLanguage
import DomChatContracts

/// Persistent Memory & hybrid Vector RAG / Adaptive claim extraction engine backed by GRDB SQLite.
public final class MemoryEngine: MemoryManaging, Sendable {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func fetchMemories(assistantId: UUID) throws -> [AssistantMemory] {
        try database.fetchMemories(assistantId: assistantId)
    }

    @discardableResult
    public func addMemory(
        assistantId: UUID,
        content: String,
        kind: MemoryKind = .core,
        embedding: [Double]? = nil
    ) throws -> AssistantMemory {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw CodecError.invalidJSON("Memory content cannot be empty.")
        }
        let memory = AssistantMemory(
            id: UUID(),
            assistantId: assistantId,
            content: trimmed,
            kind: kind,
            embedding: embedding,
            createdAt: Date(),
            lastAccessedAt: Date()
        )
        try database.insertMemory(memory)
        return memory
    }

    public func deleteMemory(id: UUID) throws {
        try database.deleteMemory(id: id)
    }

    public func searchRelevantMemories(
        assistantId: UUID,
        query: String,
        queryEmbedding: [Double]? = nil,
        limit: Int = 10,
        minScore: Double = 0.0
    ) throws -> [AssistantMemory] {
        let all = try database.fetchMemories(assistantId: assistantId)
        guard !all.isEmpty else { return [] }
        let queryTokens = tokenize(query)
        let hasEmbeddingQuery = (queryEmbedding?.isEmpty == false)

        if queryTokens.isEmpty && !hasEmbeddingQuery {
            return Array(all.prefix(limit))
        }

        let scored: [(memory: AssistantMemory, score: Double)] = all.map { memory in
            var score = memory.kind == .core ? 0.12 : 0.0

            // Cosine similarity when embeddings exist
            if let qVec = queryEmbedding, let mVec = memory.embedding, !qVec.isEmpty, qVec.count == mVec.count {
                score += max(0.0, Self.cosineSimilarity(qVec, mVec)) * 0.75
            }

            // Keyword Jaccard + substring boost
            let memTokens = tokenize(memory.content)
            if !queryTokens.isEmpty && !memTokens.isEmpty {
                let overlap = queryTokens.intersection(memTokens).count
                let unionCount = queryTokens.union(memTokens).count
                if unionCount > 0 {
                    score += (Double(overlap) / Double(unionCount)) * 0.45
                }
            }
            if !query.isEmpty && memory.content.localizedCaseInsensitiveContains(query) {
                score += 0.30
            }

            return (memory, score)
        }

        return scored
            .filter { $0.score >= minScore }
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                return $0.memory.createdAt > $1.memory.createdAt
            }
            .prefix(limit)
            .map(\.memory)
    }

    /// Adaptive deterministic claim/preference extraction for `.adaptive` memory mode.
    public func extractAdaptiveClaims(assistantId: UUID, userText: String, assistantText: String) throws -> [AssistantMemory] {
        let combined = userText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard combined.count >= 12 else { return [] }

        let cues = [
            "my name is ", "i prefer ", "i like ", "i love ", "i hate ",
            "i am ", "i'm ", "remember that ", "always call me ", "we agreed ",
        ]
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = combined
        var sentences: [String] = []
        tokenizer.enumerateTokens(in: combined.startIndex..<combined.endIndex) { range, _ in
            let s = String(combined[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if s.count >= 10 && s.count <= 220 {
                sentences.append(s)
            }
            return true
        }

        let existing = (try? fetchMemories(assistantId: assistantId)) ?? []
        var created: [AssistantMemory] = []
        for sentence in sentences {
            let lower = sentence.lowercased()
            guard cues.contains(where: { lower.contains($0) }) else { continue }
            guard !existing.contains(where: { $0.content.localizedCaseInsensitiveContains(sentence) }) else { continue }
            if let added = try? addMemory(assistantId: assistantId, content: sentence, kind: .episodic) {
                created.append(added)
            }
            if created.count >= 2 { break }
        }
        _ = assistantText
        return created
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

    public static func cosineSimilarity(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot = 0.0
        var magA = 0.0
        var magB = 0.0
        for i in a.indices {
            dot += a[i] * b[i]
            magA += a[i] * a[i]
            magB += b[i] * b[i]
        }
        let denom = sqrt(magA) * sqrt(magB)
        return denom > 0 ? (dot / denom) : 0
    }

    private func tokenize(_ text: String) -> Set<String> {
        let cleaned = text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
        return Set(cleaned.filter { $0.count >= 2 })
    }
}
