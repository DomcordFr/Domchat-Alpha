import Foundation
import DomChatContracts

public enum AIProviderError: LocalizedError, Sendable {
    case missingApiKey(providerName: String)
    case invalidURL(String)
    case httpError(statusCode: Int, message: String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .missingApiKey(let name):
            return "Missing API key for \(name). Add one in Settings → Providers."
        case .invalidURL(let url):
            return "Invalid provider endpoint URL: \(url)"
        case .httpError(let code, let message):
            return "HTTP \(code): \(message)"
        case .cancelled:
            return "Generation cancelled."
        }
    }
}

public final class UnifiedAIClient: AIStreamingClientProtocol, Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func streamCompletion(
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
            let task = Task {
                do {
                    let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmedKey.isEmpty && !Self.allowsEmptyKey(baseURL: provider.baseURL) {
                        throw AIProviderError.missingApiKey(providerName: provider.name)
                    }

                    switch provider.kind {
                    case .openai:
                        try await streamOpenAI(
                            provider: provider,
                            model: model,
                            apiKey: trimmedKey,
                            messages: messages,
                            systemPrompt: systemPrompt,
                            temperature: temperature,
                            topP: topP,
                            maxTokens: maxTokens,
                            continuation: continuation
                        )
                    case .claude:
                        try await streamClaude(
                            provider: provider,
                            model: model,
                            apiKey: trimmedKey,
                            messages: messages,
                            systemPrompt: systemPrompt,
                            temperature: temperature,
                            topP: topP,
                            maxTokens: maxTokens,
                            continuation: continuation
                        )
                    case .google:
                        try await streamGoogle(
                            provider: provider,
                            model: model,
                            apiKey: trimmedKey,
                            messages: messages,
                            systemPrompt: systemPrompt,
                            temperature: temperature,
                            topP: topP,
                            maxTokens: maxTokens,
                            continuation: continuation
                        )
                    }
                    continuation.yield(.finished)
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private static func allowsEmptyKey(baseURL: String) -> Bool {
        let lower = baseURL.lowercased()
        return lower.contains("localhost") || lower.contains("127.0.0.1") || lower.contains("10.0.")
    }

    // MARK: - OpenAI Compatible SSE

    private func streamOpenAI(
        provider: AIProviderConfig,
        model: AIModel,
        apiKey: String,
        messages: [ChatMessage],
        systemPrompt: String?,
        temperature: Double?,
        topP: Double?,
        maxTokens: Int?,
        continuation: AsyncThrowingStream<StreamDelta, Error>.Continuation
    ) async throws {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let path = provider.chatPath.hasPrefix("/") ? provider.chatPath : "/\(provider.chatPath)"
        guard let url = URL(string: base + path) else {
            throw AIProviderError.invalidURL(base + path)
        }

        var apiMessages: [[String: Any]] = []
        if let sys = systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !sys.isEmpty {
            apiMessages.append(["role": "system", "content": sys])
        }
        for msg in messages where msg.role != .system {
            let roleStr: String = switch msg.role {
            case .system: "system"
            case .user: "user"
            case .assistant: "assistant"
            case .tool: "tool"
            }
            let imageParts = msg.parts.compactMap { part -> [String: Any]? in
                if case .image(_, let pathOrURL, let mime) = part {
                    if pathOrURL.hasPrefix("http://") || pathOrURL.hasPrefix("https://") || pathOrURL.hasPrefix("data:") {
                        return ["type": "image_url", "image_url": ["url": pathOrURL]]
                    } else if let data = try? Data(contentsOf: URL(fileURLWithPath: pathOrURL)) {
                        let b64 = data.base64EncodedString()
                        return ["type": "image_url", "image_url": ["url": "data:\(mime);base64,\(b64)"]]
                    }
                }
                return nil
            }
            let textContent = msg.plainText
            if imageParts.isEmpty {
                if !textContent.isEmpty {
                    apiMessages.append(["role": roleStr, "content": textContent])
                }
            } else {
                var contentArr: [[String: Any]] = []
                if !textContent.isEmpty {
                    contentArr.append(["type": "text", "text": textContent])
                }
                contentArr.append(contentsOf: imageParts)
                apiMessages.append(["role": roleStr, "content": contentArr])
            }
        }

        var body: [String: Any] = [
            "model": model.modelId,
            "messages": apiMessages,
            "stream": true,
            "stream_options": ["include_usage": true],
        ]
        if let temperature { body["temperature"] = temperature }
        if let topP { body["top_p"] = topP }
        if let maxTokens, maxTokens > 0 { body["max_tokens"] = maxTokens }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        if base.contains("openrouter.ai") {
            request.setValue("https://domchat.app", forHTTPHeaderField: "HTTP-Referer")
            request.setValue("DomChat iOS", forHTTPHeaderField: "X-Title")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIProviderError.httpError(statusCode: 0, message: "Invalid HTTP response")
        }
        guard (200...299).contains(http.statusCode) else {
            let errText = try await collectErrorBody(from: bytes)
            throw AIProviderError.httpError(statusCode: http.statusCode, message: Self.extractErrorMessage(errText))
        }

        var thinkExtractor = ThinkTagStreamExtractor()
        for try await line in bytes.lines {
            try Task.checkCancellation()
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("data:") else { continue }
            let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let data = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }
            if let usage = json["usage"] as? [String: Any] {
                let prompt = (usage["prompt_tokens"] as? NSNumber)?.intValue ?? 0
                let comp = (usage["completion_tokens"] as? NSNumber)?.intValue ?? 0
                let total = (usage["total_tokens"] as? NSNumber)?.intValue ?? (prompt + comp)
                let details = usage["prompt_tokens_details"] as? [String: Any]
                let cached = (details?["cached_tokens"] as? NSNumber)?.intValue
                continuation.yield(.usage(TokenUsage(
                    promptTokens: prompt,
                    completionTokens: comp,
                    totalTokens: total,
                    cachedTokens: cached
                )))
            }
            if let choices = json["choices"] as? [[String: Any]], let first = choices.first,
               let delta = first["delta"] as? [String: Any] {
                if let reasoning = (delta["reasoning_content"] as? String) ?? (delta["reasoning"] as? String), !reasoning.isEmpty {
                    continuation.yield(.reasoning(reasoning))
                }
                if let content = delta["content"] as? String, !content.isEmpty {
                    for event in thinkExtractor.feed(content) {
                        continuation.yield(event)
                    }
                }
            }
        }
        for event in thinkExtractor.flush() {
            continuation.yield(event)
        }
    }

    // MARK: - Anthropic Claude SSE

    private func streamClaude(
        provider: AIProviderConfig,
        model: AIModel,
        apiKey: String,
        messages: [ChatMessage],
        systemPrompt: String?,
        temperature: Double?,
        topP: Double?,
        maxTokens: Int?,
        continuation: AsyncThrowingStream<StreamDelta, Error>.Continuation
    ) async throws {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/messages") else {
            throw AIProviderError.invalidURL("\(base)/messages")
        }

        var apiMessages: [[String: Any]] = []
        for msg in messages where msg.role != .system {
            let roleStr = msg.role == .assistant ? "assistant" : "user"
            let text = msg.plainText
            if !text.isEmpty {
                apiMessages.append(["role": roleStr, "content": text])
            }
        }

        var body: [String: Any] = [
            "model": model.modelId,
            "messages": apiMessages,
            "max_tokens": maxTokens ?? 4096,
            "stream": true,
        ]
        if let sys = systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !sys.isEmpty {
            body["system"] = sys
        }
        if let temperature { body["temperature"] = temperature }
        if let topP { body["top_p"] = topP }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIProviderError.httpError(statusCode: 0, message: "Invalid HTTP response")
        }
        guard (200...299).contains(http.statusCode) else {
            let errText = try await collectErrorBody(from: bytes)
            throw AIProviderError.httpError(statusCode: http.statusCode, message: Self.extractErrorMessage(errText))
        }

        var promptTok = 0
        var cachedTok = 0
        var completionTok = 0

        for try await line in bytes.lines {
            try Task.checkCancellation()
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("data:") else { continue }
            let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
            guard let data = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let type = json["type"] as? String else {
                continue
            }

            switch type {
            case "message_start":
                if let msgObj = json["message"] as? [String: Any],
                   let usage = msgObj["usage"] as? [String: Any] {
                    promptTok = (usage["input_tokens"] as? NSNumber)?.intValue ?? promptTok
                    cachedTok = (usage["cache_read_input_tokens"] as? NSNumber)?.intValue ?? cachedTok
                }
            case "content_block_delta":
                if let delta = json["delta"] as? [String: Any] {
                    if let text = delta["text"] as? String, !text.isEmpty {
                        continuation.yield(.text(text))
                    } else if let thinking = delta["thinking"] as? String, !thinking.isEmpty {
                        continuation.yield(.reasoning(thinking))
                    }
                }
            case "message_delta":
                if let usage = json["usage"] as? [String: Any] {
                    completionTok = (usage["output_tokens"] as? NSNumber)?.intValue ?? completionTok
                    continuation.yield(.usage(TokenUsage(
                        promptTokens: promptTok,
                        completionTokens: completionTok,
                        totalTokens: promptTok + completionTok,
                        cachedTokens: cachedTok > 0 ? cachedTok : nil
                    )))
                }
            default:
                break
            }
        }
    }

    // MARK: - Google Gemini SSE

    private func streamGoogle(
        provider: AIProviderConfig,
        model: AIModel,
        apiKey: String,
        messages: [ChatMessage],
        systemPrompt: String?,
        temperature: Double?,
        topP: Double?,
        maxTokens: Int?,
        continuation: AsyncThrowingStream<StreamDelta, Error>.Continuation
    ) async throws {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let modelPath = model.modelId.hasPrefix("models/") ? model.modelId : "models/\(model.modelId)"
        guard let url = URL(string: "\(base)/\(modelPath):streamGenerateContent?alt=sse") else {
            throw AIProviderError.invalidURL("\(base)/\(modelPath)")
        }

        var contents: [[String: Any]] = []
        for msg in messages where msg.role != .system {
            let role = msg.role == .assistant ? "model" : "user"
            let text = msg.plainText
            if !text.isEmpty {
                contents.append(["role": role, "parts": [["text": text]]])
            }
        }

        var genConfig: [String: Any] = [:]
        if let temperature { genConfig["temperature"] = temperature }
        if let topP { genConfig["topP"] = topP }
        if let maxTokens, maxTokens > 0 { genConfig["maxOutputTokens"] = maxTokens }

        var body: [String: Any] = [
            "contents": contents,
            "generationConfig": genConfig,
        ]
        if let sys = systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !sys.isEmpty {
            body["systemInstruction"] = ["parts": [["text": sys]]]
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIProviderError.httpError(statusCode: 0, message: "Invalid HTTP response")
        }
        guard (200...299).contains(http.statusCode) else {
            let errText = try await collectErrorBody(from: bytes)
            throw AIProviderError.httpError(statusCode: http.statusCode, message: Self.extractErrorMessage(errText))
        }

        for try await line in bytes.lines {
            try Task.checkCancellation()
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("data:") else { continue }
            let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
            guard let data = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }

            if let usage = json["usageMetadata"] as? [String: Any] {
                let prompt = (usage["promptTokenCount"] as? NSNumber)?.intValue ?? 0
                let comp = (usage["candidatesTokenCount"] as? NSNumber)?.intValue ?? 0
                let total = (usage["totalTokenCount"] as? NSNumber)?.intValue ?? (prompt + comp)
                let cached = (usage["cachedContentTokenCount"] as? NSNumber)?.intValue
                continuation.yield(.usage(TokenUsage(
                    promptTokens: prompt,
                    completionTokens: comp,
                    totalTokens: total,
                    cachedTokens: cached
                )))
            }

            if let candidates = json["candidates"] as? [[String: Any]],
               let content = candidates.first?["content"] as? [String: Any],
               let parts = content["parts"] as? [[String: Any]] {
                for part in parts {
                    let isThought = (part["thought"] as? Bool) ?? false
                    if let text = part["text"] as? String, !text.isEmpty {
                        continuation.yield(isThought ? .reasoning(text) : .text(text))
                    }
                }
            }
        }
    }

    private func collectErrorBody(from bytes: URLSession.AsyncBytes) async throws -> String {
        var collected = ""
        for try await line in bytes.lines {
            collected.append(line)
            if collected.count > 2000 { break }
        }
        return collected
    }

    private static func extractErrorMessage(_ raw: String) -> String {
        guard let data = raw.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return raw.isEmpty ? "Unknown server error" : raw
        }
        if let err = json["error"] as? [String: Any], let msg = err["message"] as? String {
            return msg
        }
        if let msg = json["message"] as? String {
            return msg
        }
        return raw
    }
}
