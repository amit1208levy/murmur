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
        "Shows Claude as thinking in the Dynamic Island. Put it before the Claude app's Ask Claude action.")
    static let openAppWhenRun = false

    @Parameter(title: "Question")
    var question: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Show Claude thinking about \(\.$question)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await LiveActivityController.endAll()
        let text = InputGuard.cleanAnswer(question ?? "")
        _ = LiveActivityController.start(question: text)
        return .result()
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
        let text = InputGuard.cleanAnswer(answer)
        let asked = InputGuard.cleanAnswer(question ?? "")
        let activity = LiveActivityController.current ?? LiveActivityController.start(question: asked)
        LiveActivityController.finish(activity, text: text.isEmpty ? "לא התקבלה תשובה." : text, failed: text.isEmpty)
        if !text.isEmpty {
            ConversationStore.shared.append(question: asked, answer: text)
        }
        return .result(value: text)
    }
}
