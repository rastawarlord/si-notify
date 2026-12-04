import Foundation

// One message as the si-notify server returns it.
struct ServerMessage: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let body: String
    let createdAt: String
    let acked: Bool
    var source: String? = nil
    var secure: Bool? = nil  // false: it reached the server without encryption.
    var deletedAt: String? = nil  // Set while it is in the trash.

    // "27 days left" before the trash deletes it for good.
    func trashTimeLeft(keepDays: Int = ServerMessage.keepDays, now: Date = Date()) -> String {
        guard let deleted = deletedAt.flatMap(parseISODate) else { return "" }
        let days = max(1, Int((deleted.addingTimeInterval(Double(keepDays) * 86400).timeIntervalSince(now) / 86400).rounded(.up)))
        return days == 1 ? "1 day left" : "\(days) days left"
    }

    static let keepDays = 30  // How long the server keeps trash.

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
    var trash: Int? = nil  // How many are in the trash. Missing from servers that have none.
}

struct TrashResponse: Codable {
    let messages: [ServerMessage]
}

struct RestoreReply: Codable {
    let restored: Int
    let kept: Int  // Left in the trash because the inbox is full.
}

// The computer the server runs on, and the health of its address.
struct ServerInfo: Codable, Equatable {
    struct Tunnel: Codable, Equatable {
        let mode: String   // quick, external or none
        let state: String  // up, starting, down or off
        var checkedAt: String? = nil
        var perMinute: Int? = nil  // Requests through it in the last minute. Missing from older servers.

        // How busy to draw it: 0 nothing, 1 light, 2 busy, 3 heavy.
        var traffic: Int {
            guard state == "up", let count = perMinute, count > 0 else { return 0 }
            return count < 10 ? 1 : count < 30 ? 2 : 3
        }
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

// Talks to the si-notify server. Phase 1 uses the pairing code; device secrets come with APNs.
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

    // Moves these messages to the trash.
    func clearMessages(ids: [String]) async throws {
        _ = try await post("api/messages/clear", ["ids": ids])
    }

    func fetchTrash() async throws -> [ServerMessage] {
        var request = URLRequest(url: settings.serverURL.appendingPathComponent("api/trash"))
        request.timeoutInterval = 15
        request.setValue(settings.pairCode, forHTTPHeaderField: "x-pair-code")
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try JSONDecoder().decode(TrashResponse.self, from: data).messages
    }

    func restore(ids: [String]) async throws -> RestoreReply {
        var total = RestoreReply(restored: 0, kept: 0)
        for part in parts(ids) {
            let data = try await post("api/trash/restore", ["ids": part])
            let reply = try JSONDecoder().decode(RestoreReply.self, from: data)
            total = RestoreReply(restored: total.restored + reply.restored, kept: total.kept + reply.kept)
        }
        return total
    }

    // There is no way back from this.
    func deleteForever(ids: [String]) async throws {
        for part in parts(ids) {
            _ = try await post("api/trash/delete", ["ids": part])
        }
    }

    // The server limits the size of a request, so a very long list goes in parts.
    private func parts(_ ids: [String]) -> [[String]] {
        stride(from: 0, to: ids.count, by: 500).map { Array(ids[$0..<min($0 + 500, ids.count)]) }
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
