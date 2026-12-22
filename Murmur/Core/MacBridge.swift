import Foundation

/// Talks to Murmur Bridge on your Mac (see mac/install.sh), which runs Claude Code
/// signed in with your Claude plan and keeps one running conversation.
///
/// The Mac is reached over Tailscale only (an https://….ts.net address), with a
/// secret token kept in the Keychain. Nothing here is logged.
enum MacBridge {
    struct Reply: Decodable {
        let status: String
        let job: String?
        let answer: String?
        let actions: [String]?

        var isDone: Bool { status == "done" }
        var isWorking: Bool { status == "working" }
    }

    enum Failure: LocalizedError {
        case notConnected, unreachable, unauthorized, busy, failed

        var errorDescription: String? {
            switch self {
            case .notConnected: return "Murmur עוד לא מחובר ל-Mac. חבר אותו בהגדרות."
            case .unreachable: return "ה-Mac לא זמין. בדוק ש-Tailscale פועל בטלפון ושה-Mac דלוק."
            case .unauthorized: return "החיבור ל-Mac לא תקף. חבר מחדש בהגדרות."
            case .busy: return "ה-Mac עוד עובד על הבקשה הקודמת. נסה שוב עוד רגע."
            case .failed: return "Claude ב-Mac לא הצליח לענות. נסה שוב."
            }
        }
    }

    private static let urlKey = "macBridgeURL"
    private static let pendingJobKey = "macPendingJob"

    static var baseURL: URL? {
        UserDefaults.standard.string(forKey: urlKey).flatMap(URL.init(string:))
    }

    static var isConnected: Bool {
        baseURL != nil && Keychain.read(account: Keychain.macTokenAccount) != nil
    }

    /// A job that was still running when the phone stopped waiting.
    static var pendingJob: String? {
        get { UserDefaults.standard.string(forKey: pendingJobKey) }
        set { UserDefaults.standard.set(newValue, forKey: pendingJobKey) }
    }

    /// Reads the link install.sh copies: murmur://connect?url=https://….ts.net&token=…
    static func connect(link raw: String) -> Bool {
        guard let parts = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme == "murmur", parts.host == "connect",
              let urlText = parts.queryItems?.first(where: { $0.name == "url" })?.value,
              let token = parts.queryItems?.first(where: { $0.name == "token" })?.value,
              let url = URL(string: urlText), url.scheme == "https",
              let host = url.host, !host.isEmpty,
              (20...200).contains(token.count),
              token.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }),
              token.allSatisfy(\.isASCII)
        else { return false }
        guard Keychain.save(token, account: Keychain.macTokenAccount) else { return false }
        UserDefaults.standard.set("https://\(host)", forKey: urlKey)
        AppSettings.useMac()
        return true
    }

    static func disconnect() {
        Keychain.delete(account: Keychain.macTokenAccount)
        UserDefaults.standard.removeObject(forKey: urlKey)
        pendingJob = nil
    }

    static func health() async throws {
        _ = try await request("GET", "/health", body: nil, timeout: 10) as Health
    }

    /// Sends a message and waits up to `wait` seconds for the answer.
    static func ask(_ text: String, wait: Int = 25) async throws -> Reply {
        let body = try JSONSerialization.data(withJSONObject: ["text": text, "wait": wait])
        let reply: Reply = try await request("POST", "/ask", body: body, timeout: TimeInterval(wait + 15))
        pendingJob = reply.isWorking ? reply.job : nil
        return reply
    }

    /// The answer to a job that took longer than the phone waited.
    static func job(_ id: String) async throws -> Reply {
        guard id.count == 32, id.allSatisfy(\.isHexDigit) else { throw Failure.failed }
        return try await request("GET", "/jobs/\(id)", body: nil, timeout: 15)
    }

    static func newConversation() async throws {
        _ = try await request("POST", "/new", body: Data("{}".utf8), timeout: 15) as Health
    }

    private struct Health: Decodable {}

    private static func request<T: Decodable>(_ method: String, _ path: String, body: Data?,
                                              timeout: TimeInterval) async throws -> T {
        guard let base = baseURL, let token = Keychain.read(account: Keychain.macTokenAccount),
              let url = URL(string: path, relativeTo: base) else { throw Failure.notConnected }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw Failure.unreachable
        }
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: break
        case 401: throw Failure.unauthorized
        case 409: throw Failure.busy
        default: throw Failure.failed
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw Failure.failed
        }
    }
}
