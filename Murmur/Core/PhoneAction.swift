import Foundation

/// The only things Claude can make the phone do. iOS lets an app open links and run
/// your own Shortcuts, nothing more, and Murmur narrows that further: a Shortcut must
/// be on your list in Settings, and every link is built here, never taken from Claude
/// as a raw URL.
struct PhoneAction {
    let url: URL
    let confirmText: String

    static func toolDefinitions(allowedShortcuts: [String]) -> [[String: Any]] {
        var tools: [[String: Any]] = [[
            "name": "open_link",
            "description": "Start a phone call, a text message, an email, a maps search or open a web page.",
            "strict": true,
            "input_schema": [
                "type": "object",
                "properties": [
                    "kind": ["type": "string", "enum": ["call", "message", "email", "maps", "web"]],
                    "target": ["type": "string",
                               "description": "Phone number, email address, place to search, or https web address."],
                    "body": ["type": "string",
                             "description": "Text for a message or email; empty otherwise."],
                ],
                "required": ["kind", "target", "body"],
                "additionalProperties": false,
            ],
        ]]
        if !allowedShortcuts.isEmpty {
            tools.append([
                "name": "run_shortcut",
                "description": "Run one of the user's own Shortcuts by name, optionally passing it text.",
                "strict": true,
                "input_schema": [
                    "type": "object",
                    "properties": [
                        "shortcut": ["type": "string", "enum": allowedShortcuts],
                        "text": ["type": "string", "description": "Text input for the shortcut; may be empty."],
                    ],
                    "required": ["shortcut", "text"],
                    "additionalProperties": false,
                ],
            ])
        }
        return tools
    }

    init?(toolName: String?, input: [String: String], allowedShortcuts: [String]) {
        switch toolName {
        case "run_shortcut":
            guard let name = input["shortcut"], allowedShortcuts.contains(name) else { return nil }
            var parts = URLComponents(string: "shortcuts://run-shortcut")!
            parts.queryItems = [URLQueryItem(name: "name", value: name)]
            if let text = input["text"], !text.isEmpty {
                parts.queryItems! += [URLQueryItem(name: "input", value: "text"),
                                      URLQueryItem(name: "text", value: String(text.prefix(2000)))]
            }
            guard let url = parts.url else { return nil }
            self.url = url
            self.confirmText = "להפעיל את הקיצור \"\(name)\"?"

        case "open_link":
            guard let kind = input["kind"], let target = input["target"]?.trimmingCharacters(in: .whitespaces),
                  !target.isEmpty else { return nil }
            let body = input["body"] ?? ""
            switch kind {
            case "call":
                let digits = Self.phoneDigits(target)
                guard !digits.isEmpty, let url = URL(string: "tel:\(digits)") else { return nil }
                self.url = url
                self.confirmText = "להתקשר ל-\(digits)?"
            case "message":
                let digits = Self.phoneDigits(target)
                guard !digits.isEmpty else { return nil }
                var parts = URLComponents()
                parts.scheme = "sms"
                parts.path = digits
                if !body.isEmpty { parts.queryItems = [URLQueryItem(name: "body", value: body)] }
                guard let url = parts.url else { return nil }
                self.url = url
                self.confirmText = "לפתוח הודעה ל-\(digits)?"  // Messages opens with the text; you press send.
            case "email":
                guard target.contains("@"), !target.contains(where: { $0 == "?" || $0 == "&" || $0 == " " }) else { return nil }
                var parts = URLComponents()
                parts.scheme = "mailto"
                parts.path = target
                if !body.isEmpty { parts.queryItems = [URLQueryItem(name: "body", value: body)] }
                guard let url = parts.url else { return nil }
                self.url = url
                self.confirmText = "לפתוח מייל ל-\(target)?"
            case "maps":
                var parts = URLComponents(string: "maps://")!
                parts.queryItems = [URLQueryItem(name: "q", value: target)]
                guard let url = parts.url else { return nil }
                self.url = url
                self.confirmText = "לחפש במפות: \(target)?"
            case "web":
                guard let url = URL(string: target), url.scheme?.lowercased() == "https", url.host != nil else { return nil }
                self.url = url
                self.confirmText = "לפתוח את \(url.host!)?"
            default:
                return nil
            }

        default:
            return nil
        }
    }

    private static func phoneDigits(_ s: String) -> String {
        String(s.filter { $0.isNumber || $0 == "+" }.prefix(20))
    }
}
