import Foundation

enum AIError: LocalizedError {
    case notConfigured
    case invalidURL
    case http(code: Int, message: String)
    case timeout
    case emptyResponse
    case invalidJSON(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "尚未配置 AI 接口，请到「我的 → AI 设置」填写 Base URL 与 API Key"
        case .invalidURL: return "Base URL 格式不正确"
        case .http(let code, let message):
            if code == 401 || code == 403 { return "API Key 无效或无权限（HTTP \(code)）" }
            if code == 429 { return "请求过于频繁或额度不足（HTTP 429）" }
            return "接口返回错误（HTTP \(code)）：\(message)"
        case .timeout: return "请求超时，请检查网络或在设置中调大超时时间"
        case .emptyResponse: return "接口返回内容为空"
        case .invalidJSON(let detail): return "AI 返回内容无法解析为预期 JSON：\(detail)"
        case .network(let msg): return "网络请求失败：\(msg)"
        }
    }
}

struct AIMessage: Codable {
    let role: String
    let content: String
}

struct AIChatResult {
    let text: String
    let promptTokens: Int?
    let completionTokens: Int?
    let latencyMs: Int
}

protocol AIProvider {
    var providerId: String { get }
    var modelName: String { get }
    func chat(messages: [AIMessage], temperature: Double, maxTokens: Int, timeout: Double, jsonMode: Bool) async throws -> AIChatResult
    func testConnection() async throws -> AIChatResult
}

struct OpenAICompatibleProvider: AIProvider {
    let baseURL: String
    let apiKey: String
    let model: String

    var providerId: String {
        let lower = baseURL.lowercased()
        if lower.contains("deepseek") { return "deepseek" }
        return "openai-compatible"
    }

    var modelName: String { model }

    private func endpoint() -> URL? {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        if base.hasSuffix("/chat/completions") {
            return URL(string: base)
        }
        return URL(string: base + "/chat/completions")
    }

    func chat(messages: [AIMessage], temperature: Double, maxTokens: Int, timeout: Double, jsonMode: Bool) async throws -> AIChatResult {
        guard let url = endpoint() else { throw AIError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        var body: [String: Any] = [
            "model": model,
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
            "temperature": temperature,
            "max_tokens": maxTokens,
            "stream": false
        ]
        if jsonMode {
            body["response_format"] = ["type": "json_object"]
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 10
        let session = URLSession(configuration: config)

        let start = Date()
        do {
            let (data, response) = try await session.data(for: request)
            let latency = Int(Date().timeIntervalSince(start) * 1000)
            guard let http = response as? HTTPURLResponse else { throw AIError.network("无 HTTP 响应") }
            guard (200...299).contains(http.statusCode) else {
                let text = String(data: data, encoding: .utf8) ?? ""
                throw AIError.http(code: http.statusCode, message: String(text.prefix(300)))
            }
            let decoded = try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
            guard let content = decoded.choices?.first?.message?.content, !content.isEmpty else {
                throw AIError.emptyResponse
            }
            return AIChatResult(
                text: content,
                promptTokens: decoded.usage?.prompt_tokens,
                completionTokens: decoded.usage?.completion_tokens,
                latencyMs: latency
            )
        } catch let error as AIError {
            throw error
        } catch let error as URLError {
            if error.code == .timedOut { throw AIError.timeout }
            throw AIError.network(error.localizedDescription)
        } catch {
            throw AIError.network(error.localizedDescription)
        }
    }

    func testConnection() async throws -> AIChatResult {
        try await chat(
            messages: [AIMessage(role: "user", content: "请只回复：ok")],
            temperature: 0,
            maxTokens: 16,
            timeout: 30,
            jsonMode: false
        )
    }
}

private struct ChatCompletionResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable { let content: String? }
        let message: Message?
    }
    struct Usage: Decodable {
        let prompt_tokens: Int?
        let completion_tokens: Int?
    }
    let choices: [Choice]?
    let usage: Usage?
}

final class AIService {
    let db: SQLiteDatabase
    var settings: AISettings
    private let logRepo: LogRepo

    init(db: SQLiteDatabase, settings: AISettings) {
        self.db = db
        self.settings = settings
        self.logRepo = LogRepo(db: db)
    }

    func makeProvider() throws -> AIProvider {
        guard settings.isConfigured else { throw AIError.notConfigured }
        return OpenAICompatibleProvider(baseURL: settings.baseURL, apiKey: settings.apiKey, model: settings.model)
    }

    func testConnection() async throws -> String {
        let provider = try makeProvider()
        let result = try await provider.testConnection()
        try? logRepo.insert(AIRequestLog(
            id: ID.new(), provider: provider.providerId, model: provider.modelName,
            purpose: "test", requestSummary: "连通性测试", latencyMs: result.latencyMs,
            status: "success", errorMessage: nil, createdAt: Date()
        ))
        return "连接成功：模型 \(provider.modelName)，延迟 \(result.latencyMs)ms"
    }

    /// 底层调用：带一次重试与日志
    private func rawChat(purpose: Purpose, system: String, messages: [AIMessage], jsonMode: Bool, temperature: Double?) async throws -> (String, AIRequestLog) {
        let provider = try makeProvider()
        let temp = temperature ?? settings.temperature
        let start = Date()
        var lastError: Error = AIError.emptyResponse

        for attempt in 0..<2 {
            do {
                let result = try await provider.chat(
                    messages: [AIMessage(role: "system", content: system)] + messages,
                    temperature: temp,
                    maxTokens: settings.maxTokens,
                    timeout: settings.timeout,
                    jsonMode: jsonMode
                )
                let log = AIRequestLog(
                    id: ID.new(), provider: provider.providerId, model: provider.modelName,
                    purpose: purpose.rawValue,
                    requestSummary: String(messages.last?.content.prefix(200) ?? ""),
                    latencyMs: result.latencyMs, status: "success", errorMessage: nil, createdAt: Date()
                )
                try? logRepo.insert(log)
                return (result.text, log)
            } catch let error as AIError {
                lastError = error
                // 仅 429 / 5xx / 网络错误重试一次
                let retryable: Bool
                switch error {
                case .http(let code, _):
                    retryable = code == 429 || (500...599).contains(code)
                case .network, .timeout:
                    retryable = true
                default:
                    retryable = false
                }
                if !retryable || attempt == 1 { break }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            } catch {
                lastError = error
                if attempt == 1 { break }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
        }

        let latency = Int(Date().timeIntervalSince(start) * 1000)
        let log = AIRequestLog(
            id: ID.new(), provider: provider.providerId, model: provider.modelName,
            purpose: purpose.rawValue,
            requestSummary: String(messages.last?.content.prefix(200) ?? ""),
            latencyMs: latency, status: "error",
            errorMessage: lastError.localizedDescription, createdAt: Date()
        )
        try? logRepo.insert(log)
        throw lastError
    }

    /// 纯文本调用
    func chatText(purpose: Purpose, system: String, user: String, temperature: Double? = nil) async throws -> String {
        let (text, _) = try await rawChat(
            purpose: purpose, system: system,
            messages: [AIMessage(role: "user", content: user)],
            jsonMode: false, temperature: temperature
        )
        return text
    }

    /// 结构化 JSON 调用：解析失败时带错误回问一次，仍失败则抛错（不伪造）
    func chatJSON<T: Decodable>(_ type: T.Type, purpose: Purpose, system: String, user: String, temperature: Double? = nil) async throws -> T {
        let systemWithJSON = system + "\n\n你必须只输出一个合法 JSON 对象，不能包含解释文字或 markdown 代码块。"
        var messages = [AIMessage(role: "user", content: user)]
        var (text, _) = try await rawChat(purpose: purpose, system: systemWithJSON, messages: messages, jsonMode: true, temperature: temperature)
        let jsonText = AIClientJSON.extract(from: text)

        do {
            return try JSONDecoder().decode(T.self, from: Data(jsonText.utf8))
        } catch {
            // 修复重试一次
            let decodeError = error.localizedDescription
            messages.append(AIMessage(role: "assistant", content: String(text.prefix(2000))))
            messages.append(AIMessage(role: "user", content: "上面的输出无法解析为要求的 JSON（错误：\(decodeError)）。请严格按结构重新只输出合法 JSON，不要任何多余文字。"))
            (text, _) = try await rawChat(purpose: purpose, system: systemWithJSON, messages: messages, jsonMode: true, temperature: 0.2)
            let retryJSON = AIClientJSON.extract(from: text)
            do {
                return try JSONDecoder().decode(T.self, from: Data(retryJSON.utf8))
            } catch {
                throw AIError.invalidJSON(String(retryJSON.prefix(200)))
            }
        }
    }
}

enum AIClientJSON {
    static func extract(from text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("```") {
            if let firstNL = s.firstIndex(of: "\n") {
                s = String(s[s.index(after: firstNL)...])
            }
            if let r = s.range(of: "```", options: .backwards) {
                s = String(s[..<r.lowerBound])
            }
            s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = s.firstIndex(of: "{"), let end = s.lastIndex(of: "}") {
            return String(s[start...end])
        }
        if let start = s.firstIndex(of: "["), let end = s.lastIndex(of: "]") {
            return String(s[start...end])
        }
        return s
    }
}
