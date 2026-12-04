import CryptoKit
import Foundation

// Following the server to a new address. A quick tunnel gets a new address every time it restarts, so the
// server can post it, sealed with AES-GCM, to a mailbox only the paired app knows.
//
// Anyone may write to such a mailbox, so nothing from it is trusted until: it opens with the key; the
// address does not downgrade https to http; and the server there signs a fresh random number with the
// same key. Only then is the pairing code sent to it.

// The mailbox address and the key come from the server over the paired connection, and stay in the Keychain.
struct Finder: Equatable {
    let mailbox: URL
    let key: Data

    static func load() -> Finder? {
        guard let raw = Keychain.load(account: "finderURL"), let url = URL(string: raw),
              let text = Keychain.load(account: "finderKey"), let key = Data(base64Encoded: text) else { return nil }
        return Finder(mailbox: url, key: key)
    }

    func save() {
        Keychain.save(mailbox.absoluteString, account: "finderURL")
        Keychain.save(key.base64EncodedString(), account: "finderKey")
    }

    static func clear() {
        Keychain.delete(account: "finderURL")
        Keychain.delete(account: "finderKey")
    }

    // A different address that proves it is the same server, or nil. Never goes from https to http.
    func findServer(insteadOf current: URL) async -> URL? {
        guard let url = await latestAddress(), url != current,
              !isUnsecure(url) || isUnsecure(current),
              await confirms(url) else { return nil }
        return url
    }

    // The newest address in the mailbox that only the server's key could have written.
    func latestAddress() async -> URL? {
        var parts = URLComponents(url: mailbox.appendingPathComponent("json"), resolvingAgainstBaseURL: false)
        parts?.queryItems = [URLQueryItem(name: "poll", value: "1"), URLQueryItem(name: "since", value: "all")]
        guard let url = parts?.url, let data = await fetch(url) else { return nil }
        return String(decoding: data, as: UTF8.self)
            .split(separator: "\n")
            .compactMap { line -> Posted? in
                guard let event = try? JSONDecoder().decode(Event.self, from: Data(line.utf8)),
                      let sealed = event.message else { return nil }
                return open(sealed)
            }
            .max { $0.at < $1.at }
            .flatMap { serverAddress($0.url) }
    }

    func open(_ sealed: String) -> Posted? {
        guard let data = Data(base64Encoded: sealed),
              let box = try? AES.GCM.SealedBox(combined: data),
              let plain = try? AES.GCM.open(box, using: SymmetricKey(data: key)) else { return nil }
        return try? JSONDecoder().decode(Posted.self, from: plain)
    }

    // Asks the address to sign a fresh number with the key, before it is ever sent the pairing code.
    func confirms(_ server: URL) async -> Bool {
        let nonce = UUID().uuidString
        var parts = URLComponents(url: server.appendingPathComponent("api/hello"), resolvingAgainstBaseURL: false)
        parts?.queryItems = [URLQueryItem(name: "nonce", value: nonce)]
        guard let url = parts?.url, let data = await fetch(url),
              let reply = try? JSONDecoder().decode(Proof.self, from: data) else { return false }
        return reply.proof == proof(for: nonce)
    }

    func proof(for nonce: String) -> String {
        HMAC<SHA256>.authenticationCode(for: Data("si-notify-hello|\(nonce)".utf8), using: SymmetricKey(data: key))
            .map { String(format: "%02x", $0) }.joined()
    }

    private func fetch(_ url: URL) async -> Data? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    struct Posted: Decodable {
        let url: String
        let at: Double
    }

    private struct Event: Decodable { let message: String? }
    private struct Proof: Decodable { let proof: String }
}
