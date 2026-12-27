import Foundation
import PDFKit
#if canImport(UIKit)
import UIKit
#endif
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

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let cfg = URLSessionConfiguration.default
            // Extended timeouts so thinking/reasoning models (Claude 4.5, o3, Gemini Pro, R1) don't hit 60s -1001 timeouts
            cfg.timeoutIntervalForRequest = 180
            cfg.timeoutIntervalForResource = 600
            self.session = URLSession(configuration: cfg)
        }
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
                        if provider.useResponseApi {
                            try await streamOpenAIResponses(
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
                        } else {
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
                        }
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
        let urlString = "\(base)/models"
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
                if let methods = item["supportedGenerationMethods"] as? [String],
                   !methods.isEmpty,
                   !methods.contains(where: { $0 == "generateContent" || $0 == "embedContent" }) {
                    return nil
                }
                let cleanId = rawName.hasPrefix("models/") ? String(rawName.dropFirst(7)) : rawName
                let disp = (item["displayName"] as? String) ?? cleanId
                let ctx = (item["inputTokenLimit"] as? NSNumber)?.intValue ?? 1_048_576
                let isEmbedding = (item["supportedGenerationMethods"] as? [String])?.contains("embedContent") == true
                    && !((item["supportedGenerationMethods"] as? [String])?.contains("generateContent") == true)
                return AIModel(modelId: cleanId, displayName: disp, type: isEmbedding ? .embedding : .chat, contextWindowTokens: ctx)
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
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                let errText = String(data: data, encoding: .utf8) ?? "Embedding request failed"
                throw AIProviderError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0, message: Self.extractErrorMessage(errText))
            }
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let emb = obj["embedding"] as? [String: Any],
                  let values = emb["values"] as? [NSNumber] else {
                throw AIProviderError.httpError(statusCode: http.statusCode, message: "Malformed embedding response from Gemini.")
            }
            return values.map(\.doubleValue)

        case .openai:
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
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                let errText = String(data: data, encoding: .utf8) ?? "Embedding request failed"
                throw AIProviderError.httpError(statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0, message: Self.extractErrorMessage(errText))
            }
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let arr = obj["data"] as? [[String: Any]],
                  let values = arr.first?["embedding"] as? [NSNumber] else {
                throw AIProviderError.httpError(statusCode: http.statusCode, message: "Malformed embedding response.")
            }
            return values.map(\.doubleValue)

        case .claude:
            throw AIProviderError.httpError(
                statusCode: 400,
                message: "Anthropic Claude does not support vector embeddings. Select an OpenAI or Gemini embedding model."
            )
        }
    }

    // MARK: - Capability & Compatibility Helpers

    static func allowsEmptyKey(baseURL: String) -> Bool {
        let lower = baseURL.lowercased()
        let host = URL(string: lower)?.host ?? lower
        if host == "localhost" || host == "127.0.0.1" || host == "::1" || host == "[::1]" || host.hasSuffix(".local") {
            return true
        }
        if host.hasPrefix("10.") || host.hasPrefix("192.168.") {
            return true
        }
        if host.hasPrefix("172.") {
            let parts = host.split(separator: ".")
            if parts.count >= 2, let second = Int(parts[1]), (16...31).contains(second) {
                return true
            }
        }
        return false
    }

    static func isReasoningModel(_ modelId: String) -> Bool {
        let leaf = modelId.lowercased().split(separator: "/").last.map(String.init) ?? modelId.lowercased()
        let prefixes = ["o1", "o3", "o4", "gpt-5"]
        return prefixes.contains { p in
            leaf == p || leaf.hasPrefix("\(p)-") || leaf.hasPrefix("\(p).")
        }
    }

    static func shouldSendStreamOptions(baseURL: String) -> Bool {
        let lower = baseURL.lowercased()
        let incompatibleHosts = ["api.mistral.ai", "open.bigmodel.cn"]
        return !incompatibleHosts.contains { lower.contains($0) }
    }

    static func mergeCustomBody(_ body: inout [String: Any], rawJSON: String) {
        let trimmed = rawJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let data = trimmed.data(using: .utf8),
              let extra = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        for (k, v) in extra {
            body[k] = v
        }
    }

    private static func applyMergedHeaders(
        to request: inout URLRequest,
        provider: AIProviderConfig,
        model: AIModel
    ) {
        for (k, v) in provider.customHeaders {
            let tk = k.trimmingCharacters(in: .whitespacesAndNewlines)
            if !tk.isEmpty { request.setValue(v, forHTTPHeaderField: tk) }
        }
        for (k, v) in model.customHeaders {
            let tk = k.trimmingCharacters(in: .whitespacesAndNewlines)
            if !tk.isEmpty { request.setValue(v, forHTTPHeaderField: tk) }
        }
    }

    private static func claudeThinkingBudget(for effort: String?) -> Int? {
        guard let raw = effort?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty else {
            return nil
        }
        if let numeric = Int(raw), numeric > 0 { return max(1024, numeric) }
        switch raw {
        case "none", "off", "0": return nil
        case "minimal", "low": return 2048
        case "medium": return 8192
        case "high", "xhigh", "max": return 16384
        default: return nil
        }
    }

    private static func geminiThinkingConfig(for modelId: String, effort: String?) -> [String: Any]? {
        guard let raw = effort?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty else {
            return nil
        }
        let lower = modelId.lowercased()
        let isGemini3 = lower.contains("gemini-3")
        if isGemini3 {
            switch raw {
            case "none", "off", "0": return ["thinkingLevel": "MINIMAL"]
            case "minimal": return ["thinkingLevel": "MINIMAL"]
            case "low": return ["thinkingLevel": "LOW"]
            case "medium": return ["thinkingLevel": "MEDIUM"]
            case "high", "xhigh", "max": return ["thinkingLevel": "HIGH"]
            default: return nil
            }
        }
        if let numeric = Int(raw), numeric >= 0 {
            return ["thinkingBudget": numeric]
        }
        switch raw {
        case "none", "off": return ["thinkingBudget": 0]
        case "minimal", "low": return ["thinkingBudget": 1024]
        case "medium": return ["thinkingBudget": 4096]
        case "high", "xhigh", "max": return ["thinkingBudget": 8192]
        default: return nil
        }
    }

    private static func geminiSafetySettingsOff() -> [[String: String]] {
        [
            ["category": "HARM_CATEGORY_HARASSMENT", "threshold": "OFF"],
            ["category": "HARM_CATEGORY_HATE_SPEECH", "threshold": "OFF"],
            ["category": "HARM_CATEGORY_SEXUALLY_EXPLICIT", "threshold": "OFF"],
            ["category": "HARM_CATEGORY_DANGEROUS_CONTENT", "threshold": "OFF"],
            ["category": "HARM_CATEGORY_CIVIC_INTEGRITY", "threshold": "OFF"],
        ]
    }

    private func openStreamWithRetry(for request: URLRequest) async throws -> (URLSession.AsyncBytes, HTTPURLResponse) {
        let maxRetries = 2
        var attempt = 0
        while true {
            try Task.checkCancellation()
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw AIProviderError.httpError(statusCode: 0, message: "Invalid HTTP response")
            }
            if (200...299).contains(http.statusCode) {
                return (bytes, http)
            }
            let errText = try await collectErrorBody(from: bytes)
            let retryable = http.statusCode == 429 || http.statusCode == 502 || http.statusCode == 503 || http.statusCode == 504
            if retryable && attempt < maxRetries {
                attempt += 1
                let retryAfterSec = http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)
                let delaySec = min(8.0, retryAfterSec ?? (attempt == 1 ? 0.5 : 1.2))
                try await Task.sleep(nanoseconds: UInt64(delaySec * 1_000_000_000))
                continue
            }
            throw AIProviderError.httpError(statusCode: http.statusCode, message: Self.extractErrorMessage(errText))
        }
    }

    // MARK: - OpenAI Compatible Request Builder & SSE

    static func buildOpenAIBody(
        provider: AIProviderConfig,
        model: AIModel,
        messages: [ChatMessage],
        systemPrompt: String?,
        temperature: Double?,
        topP: Double?,
        maxTokens: Int?,
        samplers: PresetSamplers?
    ) -> [String: Any] {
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
                    } else if let encoded = encodeOutboundImage(path: pathOrURL, fallbackMime: mime) {
                        return ["type": "image_url", "image_url": ["url": "data:\(encoded.mime);base64,\(encoded.b64)"]]
                    }
                }
                return nil
            }
            let docText = extractDocumentContext(for: msg)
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

        let isReasoning = isReasoningModel(model.modelId)
        let isOfficialOpenAI = provider.baseURL.lowercased().contains("api.openai.com")

        var body: [String: Any] = [
            "model": model.modelId,
            "messages": apiMessages,
            "stream": true,
        ]
        if shouldSendStreamOptions(baseURL: provider.baseURL) {
            body["stream_options"] = ["include_usage": true]
        }
        if isReasoning {
            if let maxTokens, maxTokens > 0 { body["max_completion_tokens"] = maxTokens }
            if let effort = model.reasoningEffort?.trimmingCharacters(in: .whitespacesAndNewlines), !effort.isEmpty {
                body["reasoning_effort"] = effort
            }
        } else {
            if let temperature { body["temperature"] = temperature }
            if let topP { body["top_p"] = topP }
            if let maxTokens, maxTokens > 0 { body["max_tokens"] = maxTokens }
        }
        if samplers?.enabled == true {
            if let fp = samplers?.frequencyPenalty, fp != 0 { body["frequency_penalty"] = fp }
            if let pp = samplers?.presencePenalty, pp != 0 { body["presence_penalty"] = pp }
            if !isOfficialOpenAI && !isReasoning {
                if let tk = samplers?.topK, tk > 0 { body["top_k"] = tk }
                if let mp = samplers?.minP, mp > 0 { body["min_p"] = mp }
                if let rp = samplers?.repetitionPenalty, rp != 1.0, rp > 0 { body["repetition_penalty"] = rp }
            }
            if let stops = samplers?.stopSequences, !stops.isEmpty { body["stop"] = stops }
        }
        mergeCustomBody(&body, rawJSON: model.customBodies)
        return body
    }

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

        let body = Self.buildOpenAIBody(
            provider: provider,
            model: model,
            messages: messages,
            systemPrompt: systemPrompt,
            temperature: temperature,
            topP: topP,
            maxTokens: maxTokens,
            samplers: samplers
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        Self.applyMergedHeaders(to: &request, provider: provider, model: model)
        if base.lowercased().contains("openrouter.ai") {
            request.setValue("https://github.com/DomcordFr/Domchat", forHTTPHeaderField: "HTTP-Referer")
            request.setValue("Domchat", forHTTPHeaderField: "X-Title")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, _) = try await openStreamWithRetry(for: request)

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
            if let errObj = json["error"] as? [String: Any] {
                let code = (errObj["code"] as? NSNumber)?.intValue ?? 500
                let msg = (errObj["message"] as? String) ?? "Provider stream error"
                throw AIProviderError.httpError(statusCode: code, message: msg)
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

    // MARK: - OpenAI Responses API SSE

    private func streamOpenAIResponses(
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
        guard let url = URL(string: "\(base)/responses") else {
            throw AIProviderError.invalidURL("\(base)/responses")
        }

        var inputItems: [[String: Any]] = []
        for msg in messages {
            let roleStr = msg.role == .assistant ? "assistant" : (msg.role == .system ? "developer" : "user")
            let docText = Self.extractDocumentContext(for: msg)
            let textContent = [msg.plainText, docText].filter { !$0.isEmpty }.joined(separator: "\n\n")
            if !textContent.isEmpty {
                inputItems.append([
                    "role": roleStr,
                    "content": [["type": msg.role == .assistant ? "output_text" : "input_text", "text": textContent]],
                ])
            }
        }

        var body: [String: Any] = [
            "model": model.modelId,
            "input": inputItems,
            "stream": true,
        ]
        if let sys = systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !sys.isEmpty {
            body["instructions"] = sys
        }
        if let maxTokens, maxTokens > 0 { body["max_output_tokens"] = maxTokens }
        if !Self.isReasoningModel(model.modelId) {
            if let temperature { body["temperature"] = temperature }
            if let topP { body["top_p"] = topP }
        } else if let effort = model.reasoningEffort?.trimmingCharacters(in: .whitespacesAndNewlines), !effort.isEmpty {
            body["reasoning"] = ["effort": effort]
        }
        Self.mergeCustomBody(&body, rawJSON: model.customBodies)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if !apiKey.isEmpty { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        Self.applyMergedHeaders(to: &request, provider: provider, model: model)
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, _) = try await openStreamWithRetry(for: request)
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
            if let errObj = json["error"] as? [String: Any] {
                throw AIProviderError.httpError(
                    statusCode: (errObj["code"] as? NSNumber)?.intValue ?? 500,
                    message: (errObj["message"] as? String) ?? "Responses API error"
                )
            }
            let type = json["type"] as? String ?? ""
            switch type {
            case "response.output_text.delta":
                if let delta = json["delta"] as? String, !delta.isEmpty {
                    for event in thinkExtractor.feed(delta) {
                        continuation.yield(event)
                    }
                }
            case "response.reasoning_summary_text.delta", "response.reasoning.delta":
                if let delta = json["delta"] as? String, !delta.isEmpty {
                    continuation.yield(.reasoning(delta))
                }
            case "response.completed":
                if let resp = json["response"] as? [String: Any],
                   let usage = resp["usage"] as? [String: Any] {
                    let prompt = (usage["input_tokens"] as? NSNumber)?.intValue ?? 0
                    let comp = (usage["output_tokens"] as? NSNumber)?.intValue ?? 0
                    let cached = (usage["input_tokens_details"] as? [String: Any]).flatMap { ($0["cached_tokens"] as? NSNumber)?.intValue }
                    continuation.yield(.usage(TokenUsage(
                        promptTokens: prompt,
                        completionTokens: comp,
                        totalTokens: prompt + comp,
                        cachedTokens: cached
                    )))
                }
            default:
                break
            }
        }
        for event in thinkExtractor.flush() {
            continuation.yield(event)
        }
    }

    // MARK: - Anthropic Claude Request Builder & SSE

    static func buildClaudeURL(provider: AIProviderConfig) -> URL? {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let customPath = provider.chatPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedPath: String
        if customPath.isEmpty || customPath == "/chat/completions" {
            resolvedPath = "/messages"
        } else {
            resolvedPath = customPath.hasPrefix("/") ? customPath : "/\(customPath)"
        }
        return URL(string: base + resolvedPath)
    }

    static func buildClaudeBody(
        model: AIModel,
        messages: [ChatMessage],
        systemPrompt: String?,
        temperature: Double?,
        topP: Double?,
        maxTokens: Int?,
        samplers: PresetSamplers?
    ) -> [String: Any] {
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
                            "source": ["type": "url", "url": pathOrURL],
                        ])
                    } else if let encoded = encodeOutboundImage(path: pathOrURL, fallbackMime: mime) {
                        contentBlocks.append([
                            "type": "image",
                            "source": [
                                "type": "base64",
                                "media_type": encoded.mime,
                                "data": encoded.b64,
                            ],
                        ])
                    }
                }
            }
            let docText = extractDocumentContext(for: msg)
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

        let thinkingBudget = claudeThinkingBudget(for: model.reasoningEffort)
        var effectiveMax = maxTokens ?? 4096
        if let thinkingBudget, effectiveMax <= thinkingBudget {
            effectiveMax = thinkingBudget + 2048
        }

        var body: [String: Any] = [
            "model": model.modelId,
            "messages": apiMessages,
            "max_tokens": effectiveMax,
            "stream": true,
        ]
        if !extraSystemLines.isEmpty {
            body["system"] = extraSystemLines.joined(separator: "\n\n")
        }
        if let thinkingBudget {
            body["thinking"] = [
                "type": "enabled",
                "budget_tokens": thinkingBudget,
            ]
        } else {
            // Claude 4+ rejects sending both temperature and top_p together
            if let temperature {
                body["temperature"] = temperature
            } else if let topP {
                body["top_p"] = topP
            }
            if samplers?.enabled == true, let tk = samplers?.topK, tk > 0 {
                body["top_k"] = tk
            }
        }
        if samplers?.enabled == true, let stops = samplers?.stopSequences, !stops.isEmpty {
            body["stop_sequences"] = stops
        }
        mergeCustomBody(&body, rawJSON: model.customBodies)
        return body
    }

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
        guard let url = Self.buildClaudeURL(provider: provider) else {
            throw AIProviderError.invalidURL("\(provider.baseURL)/messages")
        }

        let body = Self.buildClaudeBody(
            model: model,
            messages: messages,
            systemPrompt: systemPrompt,
            temperature: temperature,
            topP: topP,
            maxTokens: maxTokens,
            samplers: samplers
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        Self.applyMergedHeaders(to: &request, provider: provider, model: model)
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, _) = try await openStreamWithRetry(for: request)

        var promptTok = 0
        var cachedReadTok = 0
        var cacheCreateTok = 0
        var completionTok = 0
        var thinkExtractor = ThinkTagStreamExtractor()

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
            case "error":
                let errObj = json["error"] as? [String: Any]
                throw AIProviderError.httpError(
                    statusCode: 500,
                    message: (errObj?["message"] as? String) ?? "Anthropic stream error"
                )
            case "message_start":
                if let msgObj = json["message"] as? [String: Any],
                   let usage = msgObj["usage"] as? [String: Any] {
                    promptTok = (usage["input_tokens"] as? NSNumber)?.intValue ?? promptTok
                    cachedReadTok = (usage["cache_read_input_tokens"] as? NSNumber)?.intValue ?? cachedReadTok
                    cacheCreateTok = (usage["cache_creation_input_tokens"] as? NSNumber)?.intValue ?? cacheCreateTok
                }
            case "content_block_delta":
                if let delta = json["delta"] as? [String: Any] {
                    if let text = delta["text"] as? String, !text.isEmpty {
                        for event in thinkExtractor.feed(text) {
                            continuation.yield(event)
                        }
                    } else if let thinking = delta["thinking"] as? String, !thinking.isEmpty {
                        continuation.yield(.reasoning(thinking))
                    }
                }
            case "message_delta":
                if let usage = json["usage"] as? [String: Any] {
                    completionTok = (usage["output_tokens"] as? NSNumber)?.intValue ?? completionTok
                    let totalPrompt = promptTok + cachedReadTok + cacheCreateTok
                    continuation.yield(.usage(TokenUsage(
                        promptTokens: totalPrompt,
                        completionTokens: completionTok,
                        totalTokens: totalPrompt + completionTok,
                        cachedTokens: cachedReadTok > 0 ? cachedReadTok : nil
                    )))
                }
            default:
                break
            }
        }
        for event in thinkExtractor.flush() {
            continuation.yield(event)
        }
    }

    // MARK: - Google Gemini Request Builder & SSE

    static func buildGoogleBody(
        model: AIModel,
        messages: [ChatMessage],
        systemPrompt: String?,
        temperature: Double?,
        topP: Double?,
        maxTokens: Int?,
        samplers: PresetSamplers?
    ) -> [String: Any] {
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
            let docText = extractDocumentContext(for: msg)
            let text = [msg.plainText, docText].filter { !$0.isEmpty }.joined(separator: "\n\n")
            if !text.isEmpty { parts.append(["text": text]) }
            for part in msg.parts {
                if case .image(_, let pathOrURL, let mime) = part {
                    if pathOrURL.hasPrefix("data:"), let comma = pathOrURL.firstIndex(of: ",") {
                        let b64 = String(pathOrURL[pathOrURL.index(after: comma)...])
                        parts.append(["inlineData": ["mimeType": mime, "data": b64]])
                    } else if !pathOrURL.hasPrefix("http://"), !pathOrURL.hasPrefix("https://"),
                              let encoded = encodeOutboundImage(path: pathOrURL, fallbackMime: mime) {
                        parts.append(["inlineData": ["mimeType": encoded.mime, "data": encoded.b64]])
                    }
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
        if let thinking = geminiThinkingConfig(for: model.modelId, effort: model.reasoningEffort) {
            genConfig["thinkingConfig"] = thinking
        }

        var body: [String: Any] = [
            "contents": contents,
            "generationConfig": genConfig,
            "safetySettings": geminiSafetySettingsOff(),
        ]
        if !systemLines.isEmpty {
            body["systemInstruction"] = ["parts": [["text": systemLines.joined(separator: "\n\n")]]]
        }
        mergeCustomBody(&body, rawJSON: model.customBodies)
        return body
    }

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

        let body = Self.buildGoogleBody(
            model: model,
            messages: messages,
            systemPrompt: systemPrompt,
            temperature: temperature,
            topP: topP,
            maxTokens: maxTokens,
            samplers: samplers
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        Self.applyMergedHeaders(to: &request, provider: provider, model: model)
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, _) = try await openStreamWithRetry(for: request)
        var thinkExtractor = ThinkTagStreamExtractor()

        for try await line in bytes.lines {
            try Task.checkCancellation()
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("data:") else { continue }
            let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
            guard let data = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }
            if let errObj = json["error"] as? [String: Any] {
                throw AIProviderError.httpError(
                    statusCode: (errObj["code"] as? NSNumber)?.intValue ?? 500,
                    message: (errObj["message"] as? String) ?? "Gemini stream error"
                )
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
                        if isThought {
                            continuation.yield(.reasoning(text))
                        } else {
                            for event in thinkExtractor.feed(text) {
                                continuation.yield(event)
                            }
                        }
                    }
                }
            }
        }
        for event in thinkExtractor.flush() {
            continuation.yield(event)
        }
    }

    private static func encodeOutboundImage(path: String, fallbackMime: String, maxLongEdge: CGFloat = 1536) -> (b64: String, mime: String)? {
        let resolvedURL = SettingsStore.resolveAssetURL(path)
        guard let rawData = try? Data(contentsOf: resolvedURL) else { return nil }
        #if canImport(UIKit)
        if let image = UIImage(data: rawData) {
            let size = image.size
            let longEdge = max(size.width, size.height)
            let targetImage: UIImage
            if longEdge > maxLongEdge && longEdge > 0 {
                let scale = maxLongEdge / longEdge
                let newSize = CGSize(width: round(size.width * scale), height: round(size.height * scale))
                let renderer = UIGraphicsImageRenderer(size: newSize)
                targetImage = renderer.image { _ in
                    image.draw(in: CGRect(origin: .zero, size: newSize))
                }
            } else {
                targetImage = image
            }
            if let jpeg = targetImage.jpegData(compressionQuality: 0.82), jpeg.count < rawData.count || longEdge > maxLongEdge {
                return (jpeg.base64EncodedString(), "image/jpeg")
            }
        }
        #endif
        return (rawData.base64EncodedString(), fallbackMime)
    }

    private static func extractDocumentContext(for message: ChatMessage) -> String {
        var chunks: [String] = []
        let maxReadBytes = 256 * 1024
        for part in message.parts {
            if case .document(_, let localPath, let fileName, _) = part {
                let url = SettingsStore.resolveAssetURL(localPath)
                if url.pathExtension.lowercased() == "pdf",
                   let pdf = PDFDocument(url: url),
                   let extracted = pdf.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !extracted.isEmpty {
                    chunks.append("[Attached PDF: \(fileName)]\n\(String(extracted.prefix(16_000)))")
                } else if let handle = try? FileHandle(forReadingFrom: url) {
                    defer { try? handle.close() }
                    let slice = (try? handle.read(upToCount: maxReadBytes)) ?? Data()
                    if let txt = String(data: slice, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !txt.isEmpty {
                        chunks.append("[Attached File: \(fileName)]\n\(String(txt.prefix(16_000)))")
                    }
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
