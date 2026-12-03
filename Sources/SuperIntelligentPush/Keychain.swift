import Foundation
import Security

// Stores the server address and pairing code in the Keychain, never in files or the repo.
enum Keychain {
    private static let service = "local.superintelligentpush"

    static func save(_ value: String, account: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// Connection settings for the super-intelligent-push server.
struct Settings {
    var serverURL: URL
    var pairCode: String

    // Demo mode needs no server: it is marked by a demo:// address.
    static let demo = Settings(serverURL: URL(string: "demo://local")!, pairCode: "")
    var isDemo: Bool { serverURL.scheme == "demo" }

    static func load() -> Settings? {
        guard let raw = Keychain.load(account: "serverURL"),
              let url = URL(string: raw),
              let code = Keychain.load(account: "pairCode") else { return nil }
        return Settings(serverURL: url, pairCode: code)
    }

    func save() {
        Keychain.save(serverURL.absoluteString, account: "serverURL")
        Keychain.save(pairCode, account: "pairCode")
    }

    static func clear() {
        Keychain.delete(account: "serverURL")
        Keychain.delete(account: "pairCode")
    }
}
