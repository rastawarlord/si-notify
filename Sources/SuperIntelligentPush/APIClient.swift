import Foundation

// One message as the super-intelligent-push server returns it.
struct ServerMessage: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let body: String
    let createdAt: String
    let acked: Bool
    var source: String? = nil
    var secure: Bool? = nil  // false: it reached the server without encryption.

    // "Today at 2:15 PM" from the server's ISO 8601 time. Shows the raw text if it can't be read.
    var displayDate: String {
        guard let date = parseISODate(createdAt) else { return createdAt }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: date)
    }
}

struct MessagesResponse: Codable {
    let ok: Bool
    let unacked: Int
    let messages: [ServerMessage]
    var connections: [Connection]? = nil  // Missing from older servers.
    var server: ServerInfo? = nil
}

// The computer the server runs on, and the health of its address.
struct ServerInfo: Codable, Equatable {
    struct Tunnel: Codable, Equatable {
        let mode: String   // quick, external or none
        let state: String  // up, starting, down or off
        var checkedAt: String? = nil
    }
    struct FinderState: Codable, Equatable {
        let enabled: Bool
        let available: Bool
    }
    let name: String
    let keepsAwake: Bool
    let tunnel: Tunnel
    let finder: FinderState

    // "Up · 5:20 PM"
    var tunnelText: String {
        let checked = tunnel.checkedAt.flatMap(parseISODate)
        return [tunnel.state.capitalized, checked?.formatted(date: .omitted, time: .shortened)]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

struct FinderReply: Codable {
    let enabled: Bool
    var url: String? = nil
    var key: String? = nil

    var finder: Finder? {
        guard enabled, let url, let mailbox = URL(string: url), let key, let data = Data(base64Encoded: key) else { return nil }
        return Finder(mailbox: mailbox, key: data)
    }
}

// An AI tool or script that has reported in to the server.
struct Connection: Codable, Identifiable, Hashable {
    let name: String
    let status: String
    let lastSeen: String
    var secure: Bool? = nil

    var id: String { name }
    var lastSeenDate: Date? { parseISODate(lastSeen) }
}

// Reads ISO 8601 times with or without fractions of a second.
func parseISODate(_ text: String) -> Date? {
    let parser = ISO8601DateFormatter()
    parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = parser.date(from: text) { return date }
    parser.formatOptions = [.withInternetDateTime]
    return parser.date(from: text)
}

enum APIError: LocalizedError {
    case http(Int)
    case blocked(seconds: Int)  // Too many wrong pairing codes.

    var errorDescription: String? {
        switch self {
        case .http(403):
            return "Wrong pairing code, or the server refused it. After 5 wrong tries the server blocks this address for 5 hours."
        case .http(let code): return "Server returned HTTP \(code)."
        case .blocked(let seconds):
            let until = Date().addingTimeInterval(TimeInterval(seconds))
            return "Too many wrong pairing codes. The server blocks this address until \(until.formatted(date: .omitted, time: .shortened))."
        }
    }
}

// What went wrong, in words that point at the fix.
func connectionProblem(_ error: Error) -> String {
    switch (error as? URLError)?.code {
    case .secureConnectionFailed:
        return "Secure connection failed (TLS error). This address didn't answer with https."
    case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot,
         .serverCertificateNotYetValid:
        return "The server's https certificate isn't trusted."
    default:
        return error.localizedDescription
    }
}

// Talks to the super-intelligent-push server. Phase 1 uses the pairing code; device secrets come with APNs.
struct APIClient {
    let settings: Settings

    func fetchMessages() async throws -> MessagesResponse {
        var request = URLRequest(url: settings.serverURL.appendingPathComponent("api/messages"))
        request.timeoutInterval = 15
        request.setValue(settings.pairCode, forHTTPHeaderField: "x-pair-code")
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try JSONDecoder().decode(MessagesResponse.self, from: data)
    }

    func acknowledge(ids: [String] = [], all: Bool = false) async throws {
        _ = try await post("api/messages/ack", ["ids": ids, "all": all])
    }

    // Deletes every message on the server.
    func clearMessages() async throws {
        _ = try await post("api/messages/clear", [:])
    }

    // Turns the address finder on or off; nil only asks how it is set.
    func finder(enabled: Bool? = nil) async throws -> FinderReply {
        let data = try await post("api/finder", enabled.map { ["enabled": $0] } ?? [:])
        return try JSONDecoder().decode(FinderReply.self, from: data)
    }

    func requestNewAddress() async throws {
        _ = try await post("api/tunnel/restart", [:])
    }

    private func post(_ path: String, _ fields: [String: Any]) async throws -> Data {
        var request = URLRequest(url: settings.serverURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        var body = fields
        body["pairCode"] = settings.pairCode
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return data
    }

    private func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw APIError.http(-1) }
        if http.statusCode == 429, let seconds = http.value(forHTTPHeaderField: "retry-after").flatMap(Int.init) {
            throw APIError.blocked(seconds: seconds)
        }
        guard (200..<300).contains(http.statusCode) else { throw APIError.http(http.statusCode) }
    }
}
