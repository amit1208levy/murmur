import AppIntents

// Murmur's half of the bridge to the official Claude app. In a Shortcut:
//
//   1. Show Claude Thinking   (Murmur)  ← the question
//   2. Ask Claude             (Claude)  ← the question; runs on your claude.ai plan
//   3. Show Claude Answer     (Murmur)  ← Claude's response
//
// Claude does the thinking; Murmur shows it in the Dynamic Island and keeps the history.

/// Opens the Dynamic Island bubble with "thinking…" while the Claude app works.
struct ShowThinkingIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Show Claude Thinking"
    static let description = IntentDescription(
        "Shows Claude as thinking in the Dynamic Island. Its result is your message with the conversation so far: give it to the Claude app's Ask Claude so Claude remembers.")
    static let openAppWhenRun = false

    @Parameter(title: "Question")
    var question: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Show Claude thinking about \(\.$question)")
    }

    /// Returns your message with the conversation so far in front of it: give this to
    /// the Claude app's Ask Claude and every question continues the last one.
    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        await LiveActivityController.endAll()
        let text = InputGuard.cleanAnswer(question ?? "")
        _ = LiveActivityController.start(question: text)
        guard !text.isEmpty else { return .result(value: "") }
        UserDefaults.standard.set(text, forKey: AppSettings.Keys.pendingQuestion)
        return .result(value: ConversationStore.shared.promptWithConversation(text))
    }
}

/// Shows the Claude app's answer in the Dynamic Island for a few seconds, then it disappears.
struct ShowAnswerIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Show Claude Answer"
    static let description = IntentDescription(
        "Shows an answer in the Dynamic Island for a few seconds and saves it in Murmur's history. Put it after the Claude app's Ask Claude action.")
    static let openAppWhenRun = false

    @Parameter(title: "Answer")
    var answer: String

    @Parameter(title: "Question")
    var question: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Show \(\.$answer) in the Dynamic Island") {
            \.$question
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let text = InputGuard.plainText(answer)
        let given = InputGuard.cleanAnswer(question ?? "")
        let pending = UserDefaults.standard.string(forKey: AppSettings.Keys.pendingQuestion) ?? ""
        let asked = given.isEmpty ? pending : given
        UserDefaults.standard.removeObject(forKey: AppSettings.Keys.pendingQuestion)
        let activity = LiveActivityController.current ?? LiveActivityController.start(question: asked)
        LiveActivityController.finish(activity, text: text.isEmpty ? "לא התקבלה תשובה." : text, failed: text.isEmpty)
        if !text.isEmpty {
            ConversationStore.shared.append(question: asked, answer: text)
        }
        return .result(value: text)
    }
}

/// Puts the conversation so far in front of your new message, so the Claude app's
/// Ask Claude (which starts a fresh chat each time) continues where you left off.
struct ContinueConversationIntent: AppIntent {
    static let title: LocalizedStringResource = "Continue Claude Conversation"
    static let description = IntentDescription(
        "Adds the conversation so far to your message. Give its result to the Claude app's Ask Claude, so every question continues the last one.")
    static let openAppWhenRun = false

    @Parameter(title: "Message")
    var message: String

    static var parameterSummary: some ParameterSummary {
        Summary("Continue the conversation with \(\.$message)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let clean = try InputGuard.clean(message)
        UserDefaults.standard.set(clean, forKey: AppSettings.Keys.pendingQuestion)
        return .result(value: ConversationStore.shared.promptWithConversation(clean))
    }
}

/// Claude forgets the conversation; the next question starts fresh.
struct NewConversationIntent: AppIntent {
    static let title: LocalizedStringResource = "New Claude Conversation"
    static let description = IntentDescription("Starts a new conversation: Claude forgets what you said before.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        ConversationStore.shared.startNewConversation()
        if AppSettings.engine == .mac, MacBridge.isConnected {
            try? await MacBridge.newConversation()
        }
        return .result(dialog: "שיחה חדשה התחילה.")
    }
}
