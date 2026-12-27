import Foundation
import DomChatContracts

/// Client for Domchat's Character Hub (`https://yuki.domcord.org`) supporting paginated browse,
/// search, direct JanitorAI URL extraction, Creator profiles, and DataCat Deleted-creator detection.
public final class CharacterHubClient: CharacterHubFetching, Sendable {
    private static let baseURL = "https://yuki.domcord.org"
    private static let ellaCDN = "https://ella.janitorai.com/bot-avatars/"

    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let cfg = URLSessionConfiguration.default
            cfg.timeoutIntervalForRequest = 20
            cfg.timeoutIntervalForResource = 45
            cfg.waitsForConnectivity = false
            self.session = URLSession(configuration: cfg)
        }
    }

    private func fetchWithRetry(url: URL, retries: Int = 2) async throws -> (Data, URLResponse) {
        var attempt = 0
        while true {
            try Task.checkCancellation()
            do {
                let (data, response) = try await session.data(from: url)
                if let http = response as? HTTPURLResponse,
                   (http.statusCode == 429 || http.statusCode >= 500),
                   attempt < retries {
                    attempt += 1
                    try await Task.sleep(nanoseconds: UInt64(attempt) * 450_000_000)
                    continue
                }
                return (data, response)
            } catch is CancellationError {
                throw CancellationError()
            } catch let urlErr as URLError where urlErr.code == .cancelled {
                throw CancellationError()
            } catch {
                if attempt < retries {
                    attempt += 1
                    try await Task.sleep(nanoseconds: UInt64(attempt) * 450_000_000)
                    continue
                }
                throw error
            }
        }
    }

    public func browse(
        tab: HubBrowseTab,
        tag: String? = nil,
        sort: HubSortOption = .popular,
        includeNsfw: Bool = true,
        page: Int = 1
    ) async throws -> HubBrowseResult {
        var components = URLComponents(string: "\(Self.baseURL)/api/browse")
        var items = [
            URLQueryItem(name: "tab", value: tab.rawValue),
            URLQueryItem(name: "sort", value: sort.rawValue),
            URLQueryItem(name: "page", value: "\(max(1, page))"),
            URLQueryItem(name: "nsfw", value: includeNsfw ? "true" : "false"),
        ]
        if let tag, !tag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            items.append(URLQueryItem(name: "tags", value: tag))
            items.append(URLQueryItem(name: "min_count", value: "20"))
        }
        components?.queryItems = items
        guard let url = components?.url else {
            throw AIProviderError.invalidURL("\(Self.baseURL)/api/browse")
        }
        let (data, response) = try await fetchWithRetry(url: url)
        try validateHTTP(response, data: data)
        var parsed = parseBrowseResult(data, currentPage: page)
        if !includeNsfw {
            parsed = HubBrowseResult(items: parsed.items.filter { !$0.isNsfw }, hasMore: parsed.hasMore, nextPage: parsed.nextPage)
        }
        return parsed
    }

    public func search(
        query: String,
        sort: HubSortOption = .popular,
        includeNsfw: Bool = true,
        page: Int = 1
    ) async throws -> HubBrowseResult {
        var components = URLComponents(string: "\(Self.baseURL)/api/search")
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "sort", value: sort.rawValue),
            URLQueryItem(name: "page", value: "\(max(1, page))"),
            URLQueryItem(name: "nsfw", value: includeNsfw ? "true" : "false"),
        ]
        guard let url = components?.url else {
            throw AIProviderError.invalidURL("\(Self.baseURL)/api/search")
        }
        let (data, response) = try await fetchWithRetry(url: url)
        try validateHTTP(response, data: data)
        var parsed = parseBrowseResult(data, currentPage: page)
        if !includeNsfw {
            parsed = HubBrowseResult(items: parsed.items.filter { !$0.isNsfw }, hasMore: parsed.hasMore, nextPage: parsed.nextPage)
        }
        return parsed
    }

    public func searchCreators(query: String, page: Int = 1) async throws -> [SavedJanitorCreator] {
        var components = URLComponents(string: "\(Self.baseURL)/api/creators")
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "page", value: "\(max(1, page))"),
        ]
        guard let url = components?.url else {
            throw AIProviderError.invalidURL("\(Self.baseURL)/api/creators")
        }
        let (data, response) = try await fetchWithRetry(url: url)
        try validateHTTP(response, data: data)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        let arr = (obj["creators"] as? [[String: Any]]) ?? (obj["results"] as? [[String: Any]]) ?? []
        return arr.compactMap { item in
            guard let id = item["id"] as? String, !id.isEmpty else { return nil }
            let name = (item["name"] as? String) ?? id
            return SavedJanitorCreator(
                id: id,
                name: name,
                avatarURL: resolveAvatarString((item["avatar"] as? String) ?? ""),
                isVerified: (item["isVerified"] as? Bool) ?? false
            )
        }
    }

    public func fetchFollowingFeed(creatorIds: [String], page: Int = 1) async throws -> HubBrowseResult {
        guard !creatorIds.isEmpty else { return HubBrowseResult(items: [], hasMore: false, nextPage: 2) }
        guard let url = URL(string: "\(Self.baseURL)/api/following") else {
            throw AIProviderError.invalidURL("\(Self.baseURL)/api/following")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "creatorIds": creatorIds,
            "page": max(1, page),
        ])
        let (data, response) = try await session.data(for: request)
        try validateHTTP(response, data: data)
        return parseBrowseResult(data, currentPage: page)
    }

    public func extractCharacter(idOrUrl: String) async throws -> HubCharacter {
        let resolvedId = Self.extractJanitorUUID(from: idOrUrl) ?? idOrUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !resolvedId.isEmpty else {
            throw CodecError.invalidJSON("Enter a valid JanitorAI URL or Character UUID.")
        }
        guard let url = URL(string: "\(Self.baseURL)/api/extract") else {
            throw AIProviderError.invalidURL("\(Self.baseURL)/api/extract")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "botId": resolvedId,
            "bot_id": resolvedId,
            "characterId": resolvedId,
            "character_id": resolvedId,
        ])
        let (data, response) = try await session.data(for: request)
        try validateHTTP(response, data: data)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CodecError.invalidJSON("Invalid response from Character Hub.")
        }
        return parseCharacterDict(obj, fallbackId: resolvedId)
    }

    public func fetchCreatorProfile(
        creatorId: String,
        sort: HubSortOption = .latest,
        page: Int = 1
    ) async throws -> JanitorCreatorProfile {
        var components = URLComponents(string: "\(Self.baseURL)/api/creator")
        components?.queryItems = [
            URLQueryItem(name: "id", value: creatorId),
            URLQueryItem(name: "sort", value: sort.rawValue),
            URLQueryItem(name: "page", value: "\(max(1, page))"),
        ]
        guard let url = components?.url else {
            throw AIProviderError.invalidURL("\(Self.baseURL)/api/creator")
        }
        let (data, response) = try await fetchWithRetry(url: url)
        try validateHTTP(response, data: data)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CodecError.invalidJSON("Invalid creator profile response.")
        }
        let botsRaw = (obj["bots"] as? [[String: Any]]) ?? (obj["recentBots"] as? [[String: Any]]) ?? []
        let bots = botsRaw.map { parseCharacterDict($0, fallbackId: UUID().uuidString) }
        return JanitorCreatorProfile(
            id: (obj["id"] as? String) ?? creatorId,
            name: (obj["name"] as? String) ?? "Creator",
            avatarURL: resolveAvatarString((obj["avatar"] as? String) ?? ""),
            aboutMe: (obj["cleanBio"] as? String) ?? (obj["aboutMe"] as? String) ?? "",
            followersCount: (obj["followersCount"] as? NSNumber)?.intValue ?? 0,
            isVerified: (obj["isVerified"] as? Bool) ?? false,
            botCount: (obj["botCount"] as? NSNumber)?.intValue ?? bots.count,
            totalChats: (obj["totalChats"] as? NSNumber)?.intValue ?? 0,
            totalMessages: (obj["totalMessages"] as? NSNumber)?.intValue ?? 0,
            bots: bots
        )
    }

    public func resolveCreator(rawCreator: String) async -> CreatorBackendResolution {
        let trimmed = rawCreator.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .unavailable }
        if trimmed.lowercased() == "deleted" || trimmed.lowercased() == "[deleted]" {
            return .deleted
        }
        let cleanId = Self.extractJanitorUUID(from: trimmed) ?? trimmed.replacingOccurrences(of: "@", with: "")
        var components = URLComponents(string: "\(Self.baseURL)/api/creator")
        components?.queryItems = [
            URLQueryItem(name: "id", value: cleanId),
            URLQueryItem(name: "sort", value: "latest"),
            URLQueryItem(name: "page", value: "1"),
        ]
        guard let url = components?.url else { return .unavailable }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse else { return .unavailable }
            if http.statusCode == 404 || http.statusCode == 410 {
                return .deleted
            }
            guard (200...299).contains(http.statusCode),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return .unavailable
            }
            let name = ((obj["name"] as? String) ?? cleanId).trimmingCharacters(in: .whitespacesAndNewlines)
            if name.lowercased() == "deleted" || name.isEmpty {
                return .deleted
            }
            return .resolved(
                SavedJanitorCreator(
                    id: (obj["id"] as? String) ?? cleanId,
                    name: name,
                    avatarURL: resolveAvatarString((obj["avatar"] as? String) ?? ""),
                    isVerified: (obj["isVerified"] as? Bool) ?? false
                )
            )
        } catch {
            return .unavailable
        }
    }

    public static func extractJanitorUUID(from text: String) -> String? {
        let pattern = "[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else {
            return nil
        }
        return String(text[range])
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

    private func parseBrowseResult(_ data: Data, currentPage: Int) -> HubBrowseResult {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return HubBrowseResult(items: [], hasMore: false, nextPage: currentPage + 1)
        }
        let itemsRaw = (obj["bots"] as? [[String: Any]])
            ?? (obj["characters"] as? [[String: Any]])
            ?? (obj["results"] as? [[String: Any]])
            ?? []
        let items = itemsRaw.map { parseCharacterDict($0, fallbackId: UUID().uuidString) }
        let hasMore = (obj["hasMore"] as? Bool) ?? (!items.isEmpty)
        let next = (obj["nextPage"] as? NSNumber)?.intValue ?? (currentPage + 1)
        return HubBrowseResult(items: items, hasMore: hasMore, nextPage: max(currentPage + 1, next))
    }

    private func parseCharacterDict(_ obj: [String: Any], fallbackId: String) -> HubCharacter {
        let id = (obj["id"] as? String) ?? fallbackId
        let name = (obj["name"] as? String) ?? "Character"
        let creator = (obj["creator"] as? String) ?? (obj["creator_name"] as? String) ?? ""
        let creatorId = (obj["creatorId"] as? String) ?? (obj["creator_id"] as? String) ?? ""
        let avatarRaw = (obj["avatar"] as? String) ?? (obj["avatar_hash"] as? String) ?? ""
        let avatarURL = resolveAvatarString(avatarRaw)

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
            avatarURL: avatarURL.isEmpty ? nil : avatarURL,
            chatCount: (obj["chatCount"] as? NSNumber)?.intValue ?? 0,
            messageCount: (obj["messageCount"] as? NSNumber)?.intValue ?? 0,
            totalTokens: (obj["totalTokens"] as? NSNumber)?.intValue ?? 0,
            isNsfw: (obj["isNsfw"] as? Bool) ?? (obj["is_nsfw"] as? Bool) ?? false,
            creatorVerified: (obj["creatorVerified"] as? Bool) ?? false
        )
    }

    private func resolveAvatarString(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "" }
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") { return trimmed }
        return Self.ellaCDN + trimmed
    }
}
