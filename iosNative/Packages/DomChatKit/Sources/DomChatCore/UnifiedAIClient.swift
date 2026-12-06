import Foundation
import PDFKit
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
        maxTokens: Int?,
        samplers: PresetSamplers? = nil
    ) -> AsyncThrowingStream<StreamDelta, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmedKey.isEmpty && !Self.allowsEmptyKey(baseURL: provider.baseURL) {
                        throw AIProviderError.missingApiKey(providerName: provider.name)
                    }

                    let effTemp = (samplers?.enabled == true ? samplers?.temperature : nil) ?? temperature
                    let effTopP = (samplers?.enabled == true ? samplers?.topP : nil) ?? topP
                    let effMaxTokens = (samplers?.enabled == true ? samplers?.maxResponseTokens : nil) ?? maxTokens

                    switch provider.kind {
                    case .openai:
                        try await streamOpenAI(
                            provider: provider,
                            model: model,
                            apiKey: trimmedKey,
                            messages: messages,
                            systemPrompt: systemPrompt,
                            temperature: effTemp,
                            topP: effTopP,
                            maxTokens: effMaxTokens,
                            samplers: samplers,
                            continuation: continuation
                        )
                    case .claude:
                        try await streamClaude(
                            provider: provider,
                            model: model,
                            apiKey: trimmedKey,
                            messages: messages,
                            systemPrompt: systemPrompt,
                            temperature: effTemp,
                            topP: effTopP,
                            maxTokens: effMaxTokens,
                            samplers: samplers,
                            continuation: continuation
                        )
                    case .google:
                        try await streamGoogle(
                            provider: provider,
                            model: model,
                            apiKey: trimmedKey,
                            messages: messages,
                            systemPrompt: systemPrompt,
                            temperature: effTemp,
                            topP: effTopP,
                            maxTokens: effMaxTokens,
                            samplers: samplers,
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

    // MARK: - Model Catalog Auto-Fetch

    public func fetchModels(provider: AIProviderConfig, apiKey: String) async throws -> [AIModel] {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let urlString: String
        switch provider.kind {
        case .openai, .claude:
            urlString = "\(base)/models"
        case .google:
            urlString = "\(base)/models"
        }
        guard let url = URL(string: urlString) else {
            throw AIProviderError.invalidURL(urlString)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        switch provider.kind {
        case .openai:
            if !trimmedKey.isEmpty { request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization") }
        case .claude:
            if !trimmedKey.isEmpty { request.setValue(trimmedKey, forHTTPHeaderField: "x-api-key") }
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        case .google:
            if !trimmedKey.isEmpty { request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key") }
        }
        for (hKey, hVal) in provider.customHeaders {
            request.setValue(hVal, forHTTPHeaderField: hKey)
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "Failed to fetch models"
            throw AIProviderError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0, message: Self.extractErrorMessage(errText))
        }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }

        if let dataArr = root["data"] as? [[String: Any]] {
            return dataArr.compactMap { item in
                guard let id = item["id"] as? String, !id.isEmpty else { return nil }
                let disp = (item["display_name"] as? String) ?? (item["name"] as? String) ?? id
                let ctx = (item["context_length"] as? NSNumber)?.intValue ?? 131_072
                return AIModel(modelId: id, displayName: disp, contextWindowTokens: ctx)
            }
        }
        if let modelsArr = root["models"] as? [[String: Any]] {
            return modelsArr.compactMap { item in
                guard let rawName = item["name"] as? String, !rawName.isEmpty else { return nil }
                let cleanId = rawName.hasPrefix("models/") ? String(rawName.dropFirst(7)) : rawName
                let disp = (item["displayName"] as? String) ?? cleanId
                let ctx = (item["inputTokenLimit"] as? NSNumber)?.intValue ?? 1_048_576
                return AIModel(modelId: cleanId, displayName: disp, contextWindowTokens: ctx)
            }
        }
        return []
    }

    // MARK: - Vector Embeddings (OpenAI / Gemini)

    public func generateEmbedding(text: String, provider: AIProviderConfig, model: AIModel, apiKey: String) async throws -> [Double] {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        switch provider.kind {
        case .google:
            let modelPath = model.modelId.hasPrefix("models/") ? model.modelId : "models/\(model.modelId)"
            guard let url = URL(string: "\(base)/\(modelPath):embedContent") else {
                throw AIProviderError.invalidURL("\(base)/\(modelPath):embedContent")
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "content": ["parts": [["text": text]]]
            ])
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let emb = obj["embedding"] as? [String: Any],
                  let values = emb["values"] as? [NSNumber] else {
                return []
            }
            return values.map(\.doubleValue)

        case .openai, .claude:
            guard let url = URL(string: "\(base)/embeddings") else {
                throw AIProviderError.invalidURL("\(base)/embeddings")
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if !apiKey.isEmpty { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": model.modelId,
                "input": text,
            ])
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let arr = obj["data"] as? [[String: Any]],
                  let values = arr.first?["embedding"] as? [NSNumber] else {
                return []
            }
            return values.map(\.doubleValue)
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
        samplers: PresetSamplers?,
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
        for msg in messages {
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
            let docText = Self.extractDocumentContext(for: msg)
            let textContent = [msg.plainText, docText].filter { !$0.isEmpty }.joined(separator: "\n\n")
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
        if samplers?.enabled == true {
            if let fp = samplers?.frequencyPenalty, fp != 0 { body["frequency_penalty"] = fp }
            if let pp = samplers?.presencePenalty, pp != 0 { body["presence_penalty"] = pp }
            if let stops = samplers?.stopSequences, !stops.isEmpty { body["stop"] = stops }
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        for (k, v) in provider.customHeaders {
            request.setValue(v, forHTTPHeaderField: k)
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
        samplers: PresetSamplers?,
        continuation: AsyncThrowingStream<StreamDelta, Error>.Continuation
    ) async throws {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/messages") else {
            throw AIProviderError.invalidURL("\(base)/messages")
        }

        var extraSystemLines: [String] = []
        if let sys = systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !sys.isEmpty {
            extraSystemLines.append(sys)
        }
        var apiMessages: [[String: Any]] = []
        for msg in messages {
            if msg.role == .system {
                let t = msg.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { extraSystemLines.append(t) }
                continue
            }
            let roleStr = msg.role == .assistant ? "assistant" : "user"
            var contentBlocks: [[String: Any]] = []
            for part in msg.parts {
                if case .image(_, let pathOrURL, let mime) = part {
                    if pathOrURL.hasPrefix("http://") || pathOrURL.hasPrefix("https://") {
                        contentBlocks.append([
                            "type": "image",
                            "source": [
                                "type": "url",
                                "url": pathOrURL,
                            ],
                        ])
                    } else if let data = try? Data(contentsOf: URL(fileURLWithPath: pathOrURL)) {
                        contentBlocks.append([
                            "type": "image",
                            "source": [
                                "type": "base64",
                                "media_type": mime,
                                "data": data.base64EncodedString(),
                            ],
                        ])
                    }
                }
            }
            let docText = Self.extractDocumentContext(for: msg)
            let text = [msg.plainText, docText].filter { !$0.isEmpty }.joined(separator: "\n\n")
            if contentBlocks.isEmpty {
                if !text.isEmpty {
                    apiMessages.append(["role": roleStr, "content": text])
                }
            } else {
                if !text.isEmpty {
                    contentBlocks.append(["type": "text", "text": text])
                }
                apiMessages.append(["role": roleStr, "content": contentBlocks])
            }
        }

        var body: [String: Any] = [
            "model": model.modelId,
            "messages": apiMessages,
            "max_tokens": maxTokens ?? 4096,
            "stream": true,
        ]
        if !extraSystemLines.isEmpty {
            body["system"] = extraSystemLines.joined(separator: "\n\n")
        }
        // Claude 4+ rejects sending both temperature and top_p together
        if let temperature {
            body["temperature"] = temperature
        } else if let topP {
            body["top_p"] = topP
        }
        if samplers?.enabled == true, let tk = samplers?.topK, tk > 0 {
            body["top_k"] = tk
        }
        if samplers?.enabled == true, let stops = samplers?.stopSequences, !stops.isEmpty {
            body["stop_sequences"] = stops
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        for (k, v) in provider.customHeaders {
            request.setValue(v, forHTTPHeaderField: k)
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
        samplers: PresetSamplers?,
        continuation: AsyncThrowingStream<StreamDelta, Error>.Continuation
    ) async throws {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let modelPath = model.modelId.hasPrefix("models/") ? model.modelId : "models/\(model.modelId)"
        guard let url = URL(string: "\(base)/\(modelPath):streamGenerateContent?alt=sse") else {
            throw AIProviderError.invalidURL("\(base)/\(modelPath)")
        }

        var systemLines: [String] = []
        if let sys = systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !sys.isEmpty {
            systemLines.append(sys)
        }
        var contents: [[String: Any]] = []
        for msg in messages {
            if msg.role == .system {
                let t = msg.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { systemLines.append(t) }
                continue
            }
            let role = msg.role == .assistant ? "model" : "user"
            var parts: [[String: Any]] = []
            let docText = Self.extractDocumentContext(for: msg)
            let text = [msg.plainText, docText].filter { !$0.isEmpty }.joined(separator: "\n\n")
            if !text.isEmpty { parts.append(["text": text]) }
            for part in msg.parts {
                if case .image(_, let pathOrURL, let mime) = part,
                   !pathOrURL.hasPrefix("http://"), !pathOrURL.hasPrefix("https://"),
                   let data = try? Data(contentsOf: URL(fileURLWithPath: pathOrURL)) {
                    parts.append([
                        "inlineData": [
                            "mimeType": mime,
                            "data": data.base64EncodedString(),
                        ],
                    ])
                }
            }
            if !parts.isEmpty {
                contents.append(["role": role, "parts": parts])
            }
        }

        var genConfig: [String: Any] = [:]
        if let temperature { genConfig["temperature"] = temperature }
        if let topP { genConfig["topP"] = topP }
        if let maxTokens, maxTokens > 0 { genConfig["maxOutputTokens"] = maxTokens }
        if samplers?.enabled == true {
            if let tk = samplers?.topK, tk > 0 { genConfig["topK"] = tk }
            if let stops = samplers?.stopSequences, !stops.isEmpty { genConfig["stopSequences"] = stops }
        }

        var body: [String: Any] = [
            "contents": contents,
            "generationConfig": genConfig,
        ]
        if !systemLines.isEmpty {
            body["systemInstruction"] = ["parts": [["text": systemLines.joined(separator: "\n\n")]]]
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        for (k, v) in provider.customHeaders {
            request.setValue(v, forHTTPHeaderField: k)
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

    private static func extractDocumentContext(for message: ChatMessage) -> String {
        var chunks: [String] = []
        for part in message.parts {
            if case .document(_, let localPath, let fileName, _) = part {
                let url = URL(fileURLWithPath: localPath)
                if url.pathExtension.lowercased() == "pdf",
                   let pdf = PDFDocument(url: url),
                   let extracted = pdf.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !extracted.isEmpty {
                    chunks.append("[Attached PDF: \(fileName)]\n\(String(extracted.prefix(16_000)))")
                } else if let data = try? Data(contentsOf: url),
                          let txt = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !txt.isEmpty {
                    chunks.append("[Attached File: \(fileName)]\n\(String(txt.prefix(16_000)))")
                }
            }
        }
        return chunks.joined(separator: "\n\n")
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
