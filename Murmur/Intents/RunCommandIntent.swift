import AppIntents
import UIKit

/// "Do with Claude": you say (or lip-type) what you want, Claude picks one action —
/// call, message, email, maps, a web page, or one of the Shortcuts you allowed — and
/// Murmur checks it against your allowlist before anything happens. Opening a link or a Shortcut
/// needs the app in front for a moment; iOS allows nothing else.
struct RunCommandIntent: AppIntent, ForegroundContinuableIntent {
    static let title: LocalizedStringResource = "Do with Claude (API Key)"
    static let description = IntentDescription(
        "Claude turns your request into one action on the phone (call, message, maps, web, or an allowed Shortcut).")
    static let openAppWhenRun = false

    @Parameter(title: "Request", requestValueDialog: "מה לעשות?")
    var command: String

    static var parameterSummary: some ParameterSummary {
        Summary("Do with Claude: \(\.$command)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        switch try await AskEngine.shared.plan(command) {
        case .reply(let text):
            return .result(value: text, dialog: IntentDialog(stringLiteral: text))

        case .action(let action):
            if AppSettings.confirmActions {
                try await requestConfirmation(
                    actionName: .go,
                    dialog: IntentDialog(stringLiteral: action.confirmText))
            }
            let url = action.url
            throw needsToContinueInForegroundError(IntentDialog(stringLiteral: action.confirmText), alwaysConfirm: false) {
                UIApplication.shared.open(url)
            }
        }
    }
}
