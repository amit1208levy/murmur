import Foundation
import Observation

struct Turn: Codable, Identifiable, Hashable {
    var id = UUID()
    let date: Date
    let question: String
    let answer: String
}

/// The last 50 questions and answers, kept only on this device, in the app's own
/// sandbox with iOS file protection.
@MainActor
@Observable
final class ConversationStore {
    static let shared = ConversationStore()

    private(set) var turns: [Turn] = []
    private let maxTurns = 50

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("conversation.json")
    }

    private init() {
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([Turn].self, from: data) {
            turns = saved
        }
    }

    func append(question: String, answer: String) {
        turns.append(Turn(date: Date(), question: question, answer: answer))
        if turns.count > maxTurns { turns.removeFirst(turns.count - maxTurns) }
        save()
    }

    func clear() {
        turns = []
        save()
    }

    /// Earlier turns to send along, if the last one was recent enough.
    func recentContext(withinMinutes minutes: Double) -> [ChatMessage] {
        guard minutes > 0, let last = turns.last,
              Date().timeIntervalSince(last.date) < minutes * 60 else { return [] }
        let cutoff = Date().addingTimeInterval(-minutes * 60 * 3)
        return turns.suffix(6)
            .filter { $0.date > cutoff }
            .flatMap { [ChatMessage(role: "user", content: $0.question),
                        ChatMessage(role: "assistant", content: $0.answer)] }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(turns) else { return }
        // Written while the phone may be locked (the shortcut runs in the background),
        // so the strongest protection that still allows that.
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
