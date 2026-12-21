import AppIntents

/// "Ask Claude": runs in the background without opening the app. While Claude thinks,
/// the Dynamic Island shows it; the answer pops open for a few seconds and disappears.
/// The answer is also returned, so a Shortcut can pass it on (speak it, copy it, …).
///
/// LiveActivityIntent lets it start the Dynamic Island activity from the background,
/// and makes it run in the app's process.
struct AskClaudeIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Ask Claude with API Key"
    static let description = IntentDescription(
        "Sends text to Claude and shows the answer in the Dynamic Island. Feed it from Dictate Text, Ask for Input (any keyboard, including a lip-reading one), Get Clipboard, or another app.")
    static let openAppWhenRun = false

    @Parameter(title: "Question", requestValueDialog: "מה לשאול את Claude?")
    var question: String

    static var parameterSummary: some ParameterSummary {
        Summary("Ask Claude with API key: \(\.$question)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let answer = try await AskEngine.shared.ask(question)
        return .result(value: answer)
    }
}
