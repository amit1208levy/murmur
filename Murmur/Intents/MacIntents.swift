import AppIntents

/// Press, speak, and Claude on your Mac answers in the Dynamic Island: the same
/// running conversation every time, on your Claude plan. Put it on the Action button.
struct TalkToMacIntent: AudioRecordingIntent {
    static let title: LocalizedStringResource = "Talk to Claude on My Computer"
    static let description = IntentDescription(
        "Listens to you, sends it to Claude Code on your computer, and shows the answer in the Dynamic Island.")
    static let openAppWhenRun = false
    // Only from an unlocked phone: this reaches your Mac.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let answer = try await MacEngine.listenAndAsk()
        return .result(value: answer)
    }
}

/// The same with text, for Shortcuts, the Share Sheet, or a lip-reading keyboard.
struct AskMacIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Ask Claude on My Computer"
    static let description = IntentDescription(
        "Sends text to Claude Code on your computer and shows the answer in the Dynamic Island.")
    static let openAppWhenRun = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Message", requestValueDialog: "מה לשאול?")
    var message: String

    static var parameterSummary: some ParameterSummary {
        Summary("Ask Claude on my computer \(\.$message)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let answer = try await MacEngine.ask(message)
        return .result(value: answer)
    }
}

