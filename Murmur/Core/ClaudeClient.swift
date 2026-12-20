import Foundation

enum ClaudeModel: String, CaseIterable, Identifiable {
    case opus = "claude-opus-5-5"
    case sonnet = "claude-sonnet-5-5"
    case haiku = "claude-haiku-5-5"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .opus: return "Claude Opus 5.5 — הכי חכם"
        case .sonnet: return "Claude Sonnet 5.5 — מהיר יותר"
        case .haiku: return "Claude Haiku 5.5 — הכי מהיר וזול"
        }
    }
}

struct ChatMessage: Codable, Hashable {
    let role: String      // "user" or "assistant"
    let content: String
}

/// Errors shown to the user. The wording is deliberately generic: no status codes,
/// response bodies or keys ever reach the screen or the log.
enum ClaudeError: LocalizedError {
    case missingKey, badKey, rateLimited, refused, unavailable, network, empty, invalidInput

    var errorDescription: String? {
        switch self {
        case .missingKey: return "לא הוגדר מפתח API. פתח את Murmur ← הגדרות."
        case .badKey: return "מפתח ה-API לא התקבל. בדוק אותו בהגדרות."
        case .rateLimited: return "יותר מדי בקשות כרגע. נסה שוב עוד רגע."
        case .refused: return "Claude לא יכול לעזור בבקשה הזו."
        case .unavailable: return "השירות לא זמין כרגע. נסה שוב."
        case .network: return "אין חיבור לרשת."
        case .empty: return "לא התקבלה תשובה."
        case .invalidInput: return "הטקסט ריק או ארוך מדי."
        }
    }
}

/// The parts of a Messages API response that Murmur reads. Unknown block types
/// (thinking, fallback, …) decode fine and are ignored.
struct ClaudeResponse: Decodable {
    struct Block: Decodable {
        let type: String
        let text: String?
        let name: String?
        let input: [String: String]?
    }

    let content: [Block]
    let stop_reason: String?

    func answerText() throws -> String {
        if stop_reason == "refusal" { throw ClaudeError.refused }
        let text = content.compactMap { $0.type == "text" ? $0.text : nil }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ClaudeError.empty }
        return text
    }

    var firstToolUse: Block? { content.first { $0.type == "tool_use" } }
}

/// Calls the Claude Messages API over HTTPS. Swift has no official Anthropic SDK,
/// so this is the raw REST call.
struct ClaudeClient {
    let apiKey: String
    let model: ClaudeModel

    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    func send(system: String,
              messages: [ChatMessage],
              tools: [[String: Any]]? = nil,
              maxTokens: Int = 2048) async throws -> ClaudeResponse {
        var body: [String: Any] = [
            "model": model.rawValue,
            "max_tokens": maxTokens,
            "system": system,
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
            // Short answers for the Dynamic Island: low effort keeps it quick.
            "output_config": ["effort": "low"],
            // If a safety check declines on this model, the API retries on a suitable one.
            "fallbacks": "default",
        ]
        if let tools, !tools.isEmpty { body["tools"] = tools }

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw ClaudeError.network
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200: break
        case 401, 403: throw ClaudeError.badKey
        case 429: throw ClaudeError.rateLimited
        default: throw ClaudeError.unavailable
        }

        do {
            return try JSONDecoder().decode(ClaudeResponse.self, from: data)
        } catch {
            throw ClaudeError.empty
        }
    }
}
