import ActivityKit
import UIKit

/// Shows Claude in the Dynamic Island: "thinking…" while it works, then the answer
/// pops open for a few seconds and the island goes back to normal.
@MainActor
enum LiveActivityController {
    typealias State = MurmurActivityAttributes.ContentState

    static func start(question: String, listening: Bool = false) -> Activity<MurmurActivityAttributes>? {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return nil }
        let content = ActivityContent(
            state: listening ? State(phase: .listening, text: "מקשיב…") : State(phase: .thinking, text: "חושב…"),
            // If the app is ever killed mid-answer, the activity marks itself stale.
            staleDate: Date().addingTimeInterval(90))
        return try? Activity.request(
            attributes: MurmurActivityAttributes(question: String(question.prefix(80))),
            content: content,
            pushType: nil)
    }

    /// Shows the answer (or a failure), expands the island briefly, then ends it.
    /// Returns at once: the hold runs under a short background-task assertion, so the
    /// shortcut that called Murmur can carry on (for example, to speak the answer).
    static func finish(_ activity: Activity<MurmurActivityAttributes>?, text: String, failed: Bool) {
        guard let activity else { return }
        let seconds = AppSettings.holdSeconds
        let state = State(phase: failed ? .failed : .answered, text: text)
        let snippet = String(text.prefix(140))

        let hold = BackgroundHold()
        hold.begin()

        Task {
            await activity.update(
                ActivityContent(state: state, staleDate: Date().addingTimeInterval(seconds + 30)),
                alertConfiguration: AlertConfiguration(
                    title: "Claude",
                    body: LocalizedStringResource(stringLiteral: snippet),
                    sound: .default))
            try? await Task.sleep(for: .seconds(seconds))
            await activity.end(nil, dismissalPolicy: .immediate)
            hold.end()
        }
    }

    /// Moves a bubble on show to "thinking", with what you said.
    static func thinking(_ activity: Activity<MurmurActivityAttributes>?, heard: String) async {
        guard let activity else { return }
        await activity.update(ActivityContent(
            state: State(phase: .thinking, text: String(heard.prefix(140))),
            staleDate: Date().addingTimeInterval(120)))
    }

    /// The bubble already on show, for example one a Shortcut started with "Show Claude Thinking".
    static var current: Activity<MurmurActivityAttributes>? {
        Activity<MurmurActivityAttributes>.activities.first { $0.activityState == .active }
    }

    /// Clears anything left over, for example after the app was killed.
    static func endAll() async {
        for activity in Activity<MurmurActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

/// Asks iOS for a few seconds of background time while the answer is on show.
@MainActor
private final class BackgroundHold {
    private var id = UIBackgroundTaskIdentifier.invalid

    func begin() {
        id = UIApplication.shared.beginBackgroundTask(withName: "murmur.hold") { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
