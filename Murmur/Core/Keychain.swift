import Foundation
import Security

/// Keeps secrets (the Claude API key, the Mac connection's token) in the iOS Keychain,
/// never in UserDefaults, files or logs.
/// "After first unlock, this device only": readable in the background (so the
/// shortcut works while the phone is locked), never synced to iCloud or backups.
enum Keychain {
    private static let service = "murmur.anthropic"
    private static let account = "api-key"

    static let macTokenAccount = "mac-token"

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func save(_ secret: String, account: String) -> Bool {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return false }
        SecItemDelete(query(account) as CFDictionary)
        var add = query(account)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    static func read(account: String) -> String? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }

    static func saveAPIKey(_ key: String) -> Bool { save(key, account: account) }
    static func readAPIKey() -> String? { read(account: account) }
    static var hasAPIKey: Bool { readAPIKey() != nil }
    static func deleteAPIKey() { delete(account: account) }
}
