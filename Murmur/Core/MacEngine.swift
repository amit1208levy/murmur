import ActivityKit
import Foundation

/// One turn with Claude on your Mac: show it in the Dynamic Island, send it, show the answer.
@MainActor
enum MacEngine {
    typealias Bubble = Activity<MurmurActivityAttributes>

    /// Listens for your voice (the island shows "listening"), then asks the Mac.
    static func listenAndAsk() async throws -> String {
        guard MacBridge.isConnected else { throw MacBridge.Failure.notConnected }
        await LiveActivityController.endAll()
        let bubble = LiveActivityController.start(question: "", listening: true)
        let heard: String
        do {
            heard = try await VoiceListener().listen()
        } catch {
            fail(bubble, error)
            throw error
        }
        guard !heard.isEmpty else {
            LiveActivityController.finish(bubble, text: "לא שמעתי כלום.", failed: true)
            return ""
        }
        return try await ask(heard, bubble: bubble)
    }

    /// Asks the Mac; the island shows "thinking" with what you said, then the answer.
    static func ask(_ raw: String, bubble existing: Bubble? = nil) async throws -> String {
        let text = try InputGuard.clean(raw)
        guard MacBridge.isConnected else { throw MacBridge.Failure.notConnected }
        let bubble: Bubble?
        if let existing {
            bubble = existing
            await LiveActivityController.thinking(existing, heard: text)
        } else {
            await LiveActivityController.endAll()
            bubble = LiveActivityController.start(question: text)
        }
        do {
            let reply = try await MacBridge.ask(text)
            let answer = show(reply, question: text, bubble: bubble)
            return answer
        } catch {
            fail(bubble, error)
            throw error
        }
    }

    /// Picks up an answer that came after the phone stopped waiting.
    static func collectPending() async {
        guard let id = MacBridge.pendingJob, let reply = try? await MacBridge.job(id) else { return }
        if reply.isDone || reply.status == "failed" {
            MacBridge.pendingJob = nil
            if let answer = reply.answer.map(InputGuard.plainText), !answer.isEmpty {
                ConversationStore.shared.append(question: "", answer: answer + actionsNote(reply))
            }
        }
    }

    private static func show(_ reply: MacBridge.Reply, question: String, bubble: Bubble?) -> String {
        if reply.isWorking {
            let note = "עוד עובד על זה ב-Mac. התשובה תחכה לך ב-Murmur."
            LiveActivityController.finish(bubble, text: note, failed: false)
            ConversationStore.shared.append(question: question, answer: note)
            return note
        }
        guard reply.isDone, let raw = reply.answer else {
            let message = MacBridge.Failure.failed.errorDescription ?? ""
            LiveActivityController.finish(bubble, text: message, failed: true)
            return message
        }
        let answer = InputGuard.plainText(raw)
        LiveActivityController.finish(bubble, text: answer, failed: false)
        ConversationStore.shared.append(question: question, answer: answer + actionsNote(reply))
        return answer
    }

    /// What Claude did on the Mac, for the history in the app.
    private static func actionsNote(_ reply: MacBridge.Reply) -> String {
        guard let actions = reply.actions, !actions.isEmpty else { return "" }
        let list = actions.prefix(8).map { "• " + $0 }.joined(separator: "\n")
        return "\n\nמה נעשה ב-Mac:\n" + list
    }

    private static func fail(_ bubble: Bubble?, _ error: Error) {
        let message = (error as? LocalizedError)?.errorDescription ?? MacBridge.Failure.failed.errorDescription ?? ""
        LiveActivityController.finish(bubble, text: message, failed: true)
    }
}
