import AppIntents

/// Opens Murmur straight into the text box with the keyboard up, so you can switch to
/// a lip-reading keyboard (Silent Speak, if it offers one) and type with your lips.
/// Compiled into the app and into the widget extension, because the Control Center
/// button needs it; it always runs in the app, since it opens the app.
struct OpenComposerIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Murmur composer"
    static let description = IntentDescription("Opens Murmur with the keyboard ready to type a question.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        ComposerRouter.shared.focusComposer()
        #endif
        return .result()
    }
}
