import Foundation

/// One place that asks Claude, used by Siri, Shortcuts, the Action button, URLs and the app.
@MainActor
final class AskEngine {
    static let shared = AskEngine()
    private init() {}

    private func client() throws -> ClaudeClient {
        guard let key = Keychain.readAPIKey() else { throw ClaudeError.missingKey }
        return ClaudeClient(apiKey: key, model: AppSettings.model)
    }

    /// Asks a question and shows the answer in the Dynamic Island.
    func ask(_ raw: String) async throws -> String {
        let question = try InputGuard.clean(raw)
        let client = try client()
        let activity = LiveActivityController.start(question: question)
        do {
            let history = ConversationStore.shared.recentContext(withinMinutes: AppSettings.contextMinutes)
            let response = try await client.send(
                system: Prompts.ask,
                messages: history + [ChatMessage(role: "user", content: question)])
            let answer = try response.answerText()
            ConversationStore.shared.append(question: question, answer: answer)
            LiveActivityController.finish(activity, text: answer, failed: false)
            return answer
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? ClaudeError.unavailable.errorDescription!
            LiveActivityController.finish(activity, text: message, failed: true)
            throw error
        }
    }

    // MARK: - Commands ("do something on my phone")

    enum Plan {
        case reply(String)
        case action(PhoneAction)
    }

    /// Asks Claude which single action fits the request. Nothing runs here: the
    /// intent asks you to confirm first.
    func plan(_ raw: String) async throws -> Plan {
        let command = try InputGuard.clean(raw)
        let client = try client()
        let allowed = AppSettings.allowedShortcuts
        let response = try await client.send(
            system: Prompts.command,
            messages: [ChatMessage(role: "user", content: command)],
            tools: PhoneAction.toolDefinitions(allowedShortcuts: allowed),
            maxTokens: 1024)

        if response.stop_reason == "refusal" { throw ClaudeError.refused }
        if let tool = response.firstToolUse,
           let action = PhoneAction(toolName: tool.name, input: tool.input ?? [:], allowedShortcuts: allowed) {
            return .action(action)
        }
        return .reply(try response.answerText())
    }
}
