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
        startNewConversation()
    }

    /// Claude forgets what came before; the history on screen stays.
    func startNewConversation() {
        UserDefaults.standard.set(Date(), forKey: AppSettings.Keys.conversationStart)
    }

    /// The turns of the current conversation that Claude should see again.
    func currentConversation(maxTurns: Int = 10) -> [Turn] {
        let start = UserDefaults.standard.object(forKey: AppSettings.Keys.conversationStart) as? Date ?? .distantPast
        let inConversation = turns.filter { $0.date > start }
        if AppSettings.continuousChat {
            return Array(inConversation.suffix(maxTurns))
        }
        let minutes = AppSettings.contextMinutes
        guard minutes > 0, let last = inConversation.last,
              Date().timeIntervalSince(last.date) < minutes * 60 else { return [] }
        let cutoff = Date().addingTimeInterval(-minutes * 60 * 3)
        return inConversation.suffix(6).filter { $0.date > cutoff }
    }

    /// Earlier turns to send along to the API.
    func recentContext() -> [ChatMessage] {
        currentConversation().flatMap {
            [ChatMessage(role: "user", content: $0.question.isEmpty ? "…" : $0.question),
             ChatMessage(role: "assistant", content: $0.answer)]
        }
    }

    /// The message for the Claude app's Ask Claude: the conversation so far, then the
    /// new message. Each Ask Claude starts a fresh chat, so Murmur carries the thread.
    func promptWithConversation(_ question: String) -> String {
        let earlier = currentConversation()
        guard !earlier.isEmpty else { return question }
        var budget = 12_000
        var lines: [String] = []
        for turn in earlier.reversed() {
            let block = "Me: \(turn.question.isEmpty ? "…" : String(turn.question.prefix(1500)))\nYou: \(String(turn.answer.prefix(1500)))"
            guard budget - block.count > 0 else { break }
            budget -= block.count
            lines.insert(block, at: 0)
        }
        return """
        This continues our conversation. What we said so far:

        \(lines.joined(separator: "\n\n"))

        My new message (answer only this, in its language, keeping the conversation in mind):
        \(question)
        """
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(turns) else { return }
        // Written while the phone may be locked (the shortcut runs in the background),
        // so the strongest protection that still allows that.
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
