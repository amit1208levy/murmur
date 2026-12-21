import AppIntents
import UIKit

// Phone control on your claude.ai plan, through the official Claude app. In a Shortcut:
//
//   1. Get Claude Command Prompt  (Murmur)  ← your request
//   2. Ask Claude                 (Claude)  ← the prompt from step 1
//   3. Run Claude Command         (Murmur)  ← Claude's response
//
// Claude only proposes. Murmur accepts nothing but the actions below, builds every
// link itself, runs a Shortcut only if it is on your list, and asks you first.

enum ClaudeCommand {
    static func prompt(for request: String, allowedShortcuts: [String]) -> String {
        let shortcuts = allowedShortcuts.isEmpty
            ? "(none: do not use \"shortcut\")"
            : allowedShortcuts.map { "\"\($0)\"" }.joined(separator: ", ")
        return """
        You control the user's iPhone through the Murmur app. Turn the request at the end \
        into exactly one action. Reply with ONLY one line of JSON and nothing else, no code fence:
        {"action": "...", "target": "...", "text": "..."}

        action is one of:
        - "call": target = a phone number, or the contact's name exactly as the user said it
        - "message": target = a phone number or contact name; text = the message to send
        - "email": target = an email address; text = the email body
        - "maps": target = a place or address to search
        - "web": target = a full https:// address
        - "shortcut": target = exactly one of these Shortcut names: \(shortcuts); text = input for it, or ""
        - "reply": text = a short answer, when no action fits or the request is unclear

        The request may come from a lip-reading keyboard and contain mistakes: work out the \
        most likely meaning. Write any text in the user's language (often Hebrew).

        Request: \(request)
        """
    }

    /// Finds the JSON object in Claude's reply, even if wrapped in a code fence or prose.
    static func parse(_ reply: String) -> [String: String]? {
        guard let start = reply.firstIndex(of: "{"), let end = reply.lastIndex(of: "}"), start < end,
              let data = String(reply[start...end]).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var command: [String: String] = [:]
        for key in ["action", "target", "text"] {
            if let value = object[key] { command[key] = String(describing: value) }
        }
        return command["action"] == nil ? nil : command
    }
}

/// Builds the message to give the Claude app's Ask Claude action.
struct GetCommandPromptIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Claude Command Prompt"
    static let description = IntentDescription(
        "Turns your request into instructions for the Claude app's Ask Claude action, listing only the actions Murmur allows.")
    static let openAppWhenRun = false

    @Parameter(title: "Request")
    var request: String

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let clean = try InputGuard.clean(request)
        return .result(value: ClaudeCommand.prompt(for: clean, allowedShortcuts: AppSettings.allowedShortcuts))
    }
}

/// Checks the command Claude returned against your allowlist, then does it.
struct RunClaudeCommandIntent: AppIntent, LiveActivityIntent, ForegroundContinuableIntent {
    static let title: LocalizedStringResource = "Run Claude Command"
    static let description = IntentDescription(
        "Runs the action that the Claude app chose (call, message, email, maps, web or one of your allowed Shortcuts). A plain answer is shown in the Dynamic Island.")
    static let openAppWhenRun = false

    @Parameter(title: "Claude's response")
    var reply: String

    @MainActor
    func perform() async throws -> some IntentResult {
        let text = InputGuard.cleanAnswer(reply)

        guard let command = ClaudeCommand.parse(text) else {
            showInIsland(text.isEmpty ? "לא התקבלה תשובה." : text, failed: text.isEmpty)
            return .result()
        }
        if command["action"] == "reply" {
            showInIsland(command["text"] ?? "", failed: false)
            return .result()
        }
        guard let action = PhoneAction(command: command, allowedShortcuts: AppSettings.allowedShortcuts) else {
            showInIsland("לא הצלחתי לבצע את זה. אם זה איש קשר, אשר ל-Murmur גישה לאנשי קשר בהגדרות.", failed: true)
            return .result()
        }

        LiveActivityController.current.map { LiveActivityController.finish($0, text: action.confirmText, failed: false) }
        if AppSettings.confirmActions {
            try await requestConfirmation(actionName: .go, dialog: IntentDialog(stringLiteral: action.confirmText))
        }
        try await openInForeground(action.url, dialog: action.confirmText)
        return .result()
    }

    @MainActor
    private func showInIsland(_ text: String, failed: Bool) {
        let activity = LiveActivityController.current ?? LiveActivityController.start(question: "")
        LiveActivityController.finish(activity, text: text, failed: failed)
    }
}

extension ForegroundContinuableIntent {
    /// Opening a link needs Murmur in front for a moment. On iOS 26 that happens without
    /// an extra "continue in Murmur?" prompt when you have used Murmur recently.
    @MainActor
    func openInForeground(_ url: URL, dialog: String) async throws {
        if #available(iOS 26.0, *) {
            try await continueInForeground(IntentDialog(stringLiteral: dialog), alwaysConfirm: false)
            _ = await UIApplication.shared.open(url)
        } else {
            throw needsToContinueInForegroundError(IntentDialog(stringLiteral: dialog)) {
                UIApplication.shared.open(url)
            }
        }
    }
}
