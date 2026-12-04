import Foundation
import Security

// What the app keeps between launches: the server address, the pairing code and the finder's key, all in
// the device's Keychain. Also the rules for server addresses: only http and https, and https is assumed
// when none is typed.

// Stores the server address and pairing code in the Keychain, never in files or the repo.
enum Keychain {
    private static let service = "local.sinotify"

    static func save(_ value: String, account: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        // Readable after the first unlock (for background checks) and never moved to another device by a backup.
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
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

    // Items saved by an earlier version could travel in backups. This moves them to this device only.
    static func keepOnThisDevice() {
        let all: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        let change: [String: Any] = [kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        SecItemUpdate(all as CFDictionary, change as CFDictionary)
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

// Turns what the user typed into a server address. http and https are both accepted.
// An address typed without a scheme gets the chosen one (https unless the user picks http).
func serverAddress(_ text: String, defaultScheme: String = "https") -> URL? {
    let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if typed.isEmpty { return nil }
    let full = typed.contains("://") ? typed : defaultScheme + "://" + typed
    guard let url = URL(string: full), let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https",
          let host = url.host, !host.isEmpty else { return nil }
    return url
}

// The same address with another scheme.
func withScheme(_ scheme: String, _ url: URL) -> URL {
    var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
    parts?.scheme = scheme
    return parts?.url ?? url
}

// Anything but https can be read or changed by others on the way.
func isUnsecure(_ url: URL) -> Bool {
    url.scheme?.lowercased() != "https"
}

// Connection settings for the si-notify server.
struct Settings {
    var serverURL: URL
    var pairCode: String

    static func load() -> Settings? {
        Keychain.keepOnThisDevice()
        guard let raw = Keychain.load(account: "serverURL"),
              let url = serverAddress(raw),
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
        Finder.clear()
    }
}
