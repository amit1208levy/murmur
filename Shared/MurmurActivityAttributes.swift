import ActivityKit
import Foundation

/// What the Dynamic Island shows while Claude is working and right after it answers.
/// Shared by the app (which starts the activity) and the widget extension (which draws it).
struct MurmurActivityAttributes: ActivityAttributes {
    enum Phase: String, Codable, Hashable {
        case listening, thinking, answered, failed
    }

    struct ContentState: Codable, Hashable {
        var phase: Phase
        var text: String
    }

    /// The question, cut short, so the expanded island can show what was asked.
    var question: String
}
