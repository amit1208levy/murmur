import Foundation

/// Plain settings (nothing secret: the API key lives in the Keychain).
enum AppSettings {
    enum Keys {
        static let model = "model"
        static let holdSeconds = "holdSeconds"
        static let contextMinutes = "contextMinutes"
        static let allowedShortcuts = "allowedShortcuts"
        static let engine = "engine"
        static let bridgeShortcut = "bridgeShortcut"
        static let confirmActions = "confirmActions"
        static let continuousChat = "continuousChat"
        static let conversationStart = "conversationStart"
        static let pendingQuestion = "pendingQuestion"
    }

    /// Who answers: the official Claude app (your claude.ai plan, through a Shortcut)
    /// or the Claude API (your own API key, billed per use).
    enum Engine: String, CaseIterable, Identifiable {
        case mac, claudeApp, api
        var id: String { rawValue }
        var label: String {
            switch self {
            case .mac: return "ה-Mac שלי (Claude Code, על המנוי)"
            case .claudeApp: return "אפליקציית Claude (המנוי שלך)"
            case .api: return "מפתח API (תשלום לפי שימוש)"
            }
        }
    }

    static func useMac() {
        defaults.set(Engine.mac.rawValue, forKey: Keys.engine)
    }

    static var engine: Engine {
        Engine(rawValue: defaults.string(forKey: Keys.engine) ?? "") ?? .claudeApp
    }

    /// The Shortcut that passes text to the Claude app and back to Murmur.
    static var bridgeShortcut: String {
        let name = (defaults.string(forKey: Keys.bridgeShortcut) ?? "").trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Murmur" : name
    }

    private static var defaults: UserDefaults { .standard }

    static var model: ClaudeModel {
        ClaudeModel(rawValue: defaults.string(forKey: Keys.model) ?? "") ?? .opus
    }

    /// How long the answer stays in the Dynamic Island before it disappears.
    static var holdSeconds: Double {
        let v = defaults.double(forKey: Keys.holdSeconds)
        return v > 0 ? v : 8
    }

    /// Questions asked within this many minutes of the last one continue the same conversation.
    static var contextMinutes: Double {
        defaults.object(forKey: Keys.contextMinutes) as? Double ?? 5
    }

    /// One running conversation: every question continues the last one until you
    /// start a new conversation. On by default.
    static var continuousChat: Bool {
        defaults.object(forKey: Keys.continuousChat) as? Bool ?? true
    }

    /// Ask "are you sure?" before every action. Off by default: iOS itself still asks
    /// before a call, a message or an email only opens as a draft you send, and
    /// Shortcuts are limited to the ones you listed.
    static var confirmActions: Bool {
        defaults.bool(forKey: Keys.confirmActions)
    }

    /// The only Shortcuts Claude may run, one name per line, set by you in Settings.
    static var allowedShortcuts: [String] {
        (defaults.string(forKey: Keys.allowedShortcuts) ?? "")
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

/// Checks every piece of text before it goes to Claude, wherever it came from
/// (Siri, a Shortcut, a URL, the keyboard).
enum InputGuard {
    static let maxLength = 4000

    static func clean(_ raw: String) throws -> String {
        let filtered = raw.unicodeScalars.filter { scalar in
            scalar == "\n" || scalar == "\t" || !CharacterSet.controlCharacters.contains(scalar)
        }
        let text = String(String.UnicodeScalarView(filtered))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= maxLength else { throw ClaudeError.invalidInput }
        return text
    }

    /// Answers coming back from the Claude app: never rejected, only tidied and capped.
    static func cleanAnswer(_ raw: String) -> String {
        let filtered = raw.unicodeScalars.filter { scalar in
            scalar == "\n" || scalar == "\t" || !CharacterSet.controlCharacters.contains(scalar)
        }
        let text = String(String.UnicodeScalarView(filtered))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(text.prefix(8000))
    }

    /// The Claude app answers in Markdown; the island and the history show plain text.
    static func plainText(_ raw: String) -> String {
        let lines = cleanAnswer(raw).components(separatedBy: "\n").map { line -> String in
            var l = line
            while l.hasPrefix("#") { l.removeFirst() }
            let trimmed = l.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                l = "• " + trimmed.dropFirst(2)
            }
            for mark in ["**", "__", "`"] {
                l = l.replacingOccurrences(of: mark, with: "")
            }
            return l.trimmingCharacters(in: .whitespaces)
        }
        return lines.joined(separator: "\n")
            .replacingOccurrences(of: "\n\n\n", with: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum Prompts {
    static let ask = """
    You are Claude, summoned with a quick shortcut on the user's iPhone. Your answer \
    shows in the Dynamic Island and on screen for a few seconds, so answer in one to \
    three short sentences unless the user asks for more. Reply in the language the \
    user writes in (often Hebrew). The text may come from a lip-reading keyboard and \
    contain recognition mistakes: work out the most likely intended meaning, and only \
    if it is truly unclear, ask one short clarifying question.
    """

    static let command = """
    You turn a short request from the user's iPhone into one action, using the tools. \
    The text may come from a lip-reading keyboard and contain recognition mistakes: \
    work out the most likely intended meaning. Use run_shortcut only with a shortcut \
    from its list. Use open_link for calls, messages, email, maps and web pages. If no \
    tool fits, or the request is unclear, answer in one short sentence instead of \
    guessing, in the user's language (often Hebrew).
    """
}
