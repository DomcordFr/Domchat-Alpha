import Foundation
import DomChatContracts

/// Client for Domchat's Character Hub (`https://yuki.domcord.org`) supporting browse, search,
/// and direct extraction of JanitorAI / DataCat characters into iOS `HubCharacter` models.
public final class CharacterHubClient: CharacterHubFetching, Sendable {
    private static let baseURL = "https://yuki.domcord.org"
    private static let ellaCDN = "https://ella.janitorai.com/bot-avatars/"

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func browse(tab: HubBrowseTab, page: Int = 1) async throws -> [HubCharacter] {
        guard let url = URL(string: "\(Self.baseURL)/api/browse?tab=\(tab.rawValue)&page=\(page)") else {
            throw AIProviderError.invalidURL("\(Self.baseURL)/api/browse")
        }
        let (data, response) = try await session.data(from: url)
        try validateHTTP(response, data: data)
        return parseListResponse(data)
    }

    public func search(query: String) async throws -> [HubCharacter] {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        guard let url = URL(string: "\(Self.baseURL)/api/search?q=\(encoded)&sort=popular") else {
            throw AIProviderError.invalidURL("\(Self.baseURL)/api/search")
        }
        let (data, response) = try await session.data(from: url)
        try validateHTTP(response, data: data)
        return parseListResponse(data)
    }

    public func extractCharacter(id: String) async throws -> HubCharacter {
        guard let url = URL(string: "\(Self.baseURL)/api/extract") else {
            throw AIProviderError.invalidURL("\(Self.baseURL)/api/extract")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["botId": id, "characterId": id])
        let (data, response) = try await session.data(for: request)
        try validateHTTP(response, data: data)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CodecError.invalidJSON("Invalid response from Character Hub.")
        }
        return parseCharacterDict(obj, fallbackId: id)
    }

    private func validateHTTP(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw AIProviderError.httpError(statusCode: 0, message: "Invalid network response")
        }
        guard (200...299).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw AIProviderError.httpError(statusCode: http.statusCode, message: msg)
        }
    }

    private func parseListResponse(_ data: Data) -> [HubCharacter] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        let items = (obj["bots"] as? [[String: Any]])
            ?? (obj["characters"] as? [[String: Any]])
            ?? (obj["results"] as? [[String: Any]])
            ?? []
        return items.map { parseCharacterDict($0, fallbackId: UUID().uuidString) }
    }

    private func parseCharacterDict(_ obj: [String: Any], fallbackId: String) -> HubCharacter {
        let id = (obj["id"] as? String) ?? fallbackId
        let name = (obj["name"] as? String) ?? "Character"
        let creator = (obj["creator"] as? String) ?? (obj["creator_name"] as? String) ?? ""
        let creatorId = (obj["creatorId"] as? String) ?? (obj["creator_id"] as? String) ?? ""
        let avatarRaw = (obj["avatar"] as? String) ?? (obj["avatar_hash"] as? String)
        let avatarURL: String? = avatarRaw.flatMap { raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return nil }
            if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") { return trimmed }
            return Self.ellaCDN + trimmed
        }

        return HubCharacter(
            id: id,
            name: name,
            creator: creator,
            creatorId: creatorId,
            bio: (obj["bio"] as? String) ?? "",
            description: (obj["clean_description"] as? String) ?? (obj["description"] as? String) ?? "",
            scenario: obj["scenario"] as? String,
            exampleDialogue: obj["example_dialogue"] as? String,
            systemPrompt: (obj["systemPrompt"] as? String) ?? (obj["description"] as? String) ?? "",
            firstMessage: (obj["firstMessage"] as? String) ?? "",
            alternateGreetings: (obj["alternateGreetings"] as? [String]) ?? [],
            tags: (obj["tags"] as? [String]) ?? [],
            avatarURL: avatarURL,
            chatCount: (obj["chatCount"] as? NSNumber)?.intValue ?? 0,
            messageCount: (obj["messageCount"] as? NSNumber)?.intValue ?? 0,
            totalTokens: (obj["totalTokens"] as? NSNumber)?.intValue ?? 0,
            isNsfw: (obj["isNsfw"] as? Bool) ?? true
        )
    }
}
