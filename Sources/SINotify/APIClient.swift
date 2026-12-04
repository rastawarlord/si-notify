import Foundation

// Everything the app says to the si-notify server, and the shapes of what comes back.
//
// The server speaks small JSON requests. Reading uses GET with the pairing code in the "x-pair-code"
// header; changing something uses POST with the code inside the body. Fields that newer servers add are
// optional here, so the app keeps working with an older server and simply hides what it can't do.
// Replies may arrive compressed (gzip); URLSession unpacks them by itself.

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
    var pinned: Bool? = nil       // true: kept at the top, safe from Clear all and from the inbox limit.
    var silent: String? = nil     // "muted" or "quiet": it arrived without a notification.
    var archivedAt: String? = nil // Set while it is in the archive.

    var isPinned: Bool { pinned == true }

    // Why no notification was sent for it, in words, or nil if one was.
    var silentText: String? {
        switch silent {
        case "muted": String(localized: "Silent: muted sender")
        case "quiet": String(localized: "Silent: quiet hours")
        default: nil
        }
    }

    // "27 days left" before the trash deletes it for good.
    func trashTimeLeft(keepDays: Int = ServerMessage.keepDays, now: Date = Date()) -> String {
        guard let deleted = deletedAt.flatMap(parseISODate) else { return "" }
        let days = max(1, Int((deleted.addingTimeInterval(Double(keepDays) * 86400).timeIntervalSince(now) / 86400).rounded(.up)))
        return days == 1 ? String(localized: "1 day left") : String(localized: "\(days) days left")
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

    // The same time for text that leaves the app: never "Today", which is wrong on another day.
    var fullDate: String {
        guard let date = parseISODate(createdAt) else { return createdAt }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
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
    var archive: Int? = nil  // How many are archived. Missing from servers without an archive.
    var muting: Muting? = nil  // Muted senders and quiet hours. Missing from servers without them.
}

// Which senders and which hours stay silent. The server keeps this, because it sends the notifications.
struct Muting: Codable, Equatable {
    var senders: [String]
    var quiet: QuietHours
}

// A daily window with no notifications, except for errors. start and end are "HH:mm" in timeZone.
struct QuietHours: Codable, Equatable {
    var on: Bool
    var start: String
    var end: String
    var timeZone: String

    // A time of day as a Date today, for the time pickers.
    static func date(from clock: String, calendar: Calendar = .current) -> Date {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return Date() }
        return calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: Date()) ?? Date()
    }

    // The "HH:mm" the server expects, from a picked time.
    static func clock(from date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}

// What pinning did. refused: over the limit of pins. trashed: pushed out of a full inbox by unpinning.
struct PinReply: Codable {
    let changed: Int
    let refused: Int
    let trashed: Int
}

// What archiving did. kept: left in the inbox because the archive is full.
struct ArchiveReply: Codable {
    let archived: Int
    let kept: Int
}

private struct MutingReply: Codable {
    let muting: Muting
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

    // The server's state codes, in the user's language.
    static func word(for state: String) -> String {
        switch state {
        case "up": String(localized: "Up")
        case "starting": String(localized: "Starting")
        case "down": String(localized: "Down")
        case "off": String(localized: "Off")
        default: state.capitalized
        }
    }

    // "Up · 5:20 PM"
    var tunnelText: String {
        let checked = tunnel.checkedAt.flatMap(parseISODate)
        return [Self.word(for: tunnel.state), checked?.formatted(date: .omitted, time: .shortened)]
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
            return String(localized: "Wrong pairing code, or the server refused it. After 5 wrong tries the server blocks this address for 5 hours.")
        case .http(let code): return String(localized: "Server returned HTTP \(code).")
        case .blocked(let seconds):
            let until = Date().addingTimeInterval(TimeInterval(seconds))
            return String(localized: "Too many wrong pairing codes. The server blocks this address until \(until.formatted(date: .omitted, time: .shortened)).")
        }
    }
}

// What went wrong, in words that point at the fix.
func connectionProblem(_ error: Error) -> String {
    switch (error as? URLError)?.code {
    case .secureConnectionFailed:
        return String(localized: "Secure connection failed (TLS error). This address didn't answer with https.")
    case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot,
         .serverCertificateNotYetValid:
        return String(localized: "The server's https certificate isn't trusted.")
    default:
        return error.localizedDescription
    }
}

// No redirect is followed: it could carry the pairing code to another address, or from https to http.
// The 3xx answer comes back as it is and is reported like any other refusal.
final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}

// Every request the app makes goes through here.
func sendWithoutRedirects(_ request: URLRequest) async throws -> (Data, URLResponse) {
    try await URLSession.shared.data(for: request, delegate: NoRedirects())
}

// Talks to the si-notify server. Phase 1 uses the pairing code; device secrets come with APNs.
struct APIClient {
    let settings: Settings

    func fetchMessages() async throws -> MessagesResponse {
        var request = URLRequest(url: settings.serverURL.appendingPathComponent("api/messages"))
        request.timeoutInterval = 15
        request.setValue(settings.pairCode, forHTTPHeaderField: "x-pair-code")
        let (data, response) = try await sendWithoutRedirects(request)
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
        let (data, response) = try await sendWithoutRedirects(request)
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

    // Pins (or unpins) these messages.
    func pin(ids: [String], pinned: Bool) async throws -> PinReply {
        var total = PinReply(changed: 0, refused: 0, trashed: 0)
        for part in parts(ids) {
            let reply = try JSONDecoder().decode(PinReply.self, from: try await post("api/messages/pin", ["ids": part, "pinned": pinned]))
            total = PinReply(changed: total.changed + reply.changed, refused: total.refused + reply.refused,
                             trashed: total.trashed + reply.trashed)
        }
        return total
    }

    // Moves these messages from the inbox to the archive.
    func archive(ids: [String]) async throws -> ArchiveReply {
        var total = ArchiveReply(archived: 0, kept: 0)
        for part in parts(ids) {
            let reply = try JSONDecoder().decode(ArchiveReply.self, from: try await post("api/messages/archive", ["ids": part]))
            total = ArchiveReply(archived: total.archived + reply.archived, kept: total.kept + reply.kept)
        }
        return total
    }

    // Newest first.
    func fetchArchive() async throws -> [ServerMessage] {
        var request = URLRequest(url: settings.serverURL.appendingPathComponent("api/archive"))
        request.timeoutInterval = 30
        request.setValue(settings.pairCode, forHTTPHeaderField: "x-pair-code")
        let (data, response) = try await sendWithoutRedirects(request)
        try check(response)
        return try JSONDecoder().decode(TrashResponse.self, from: data).messages
    }

    // Moves archived messages back to the inbox.
    func restoreArchived(ids: [String]) async throws -> RestoreReply {
        var total = RestoreReply(restored: 0, kept: 0)
        for part in parts(ids) {
            let reply = try JSONDecoder().decode(RestoreReply.self, from: try await post("api/archive/restore", ["ids": part]))
            total = RestoreReply(restored: total.restored + reply.restored, kept: total.kept + reply.kept)
        }
        return total
    }

    // Deletes archived messages. They go to the trash, not straight away for good.
    func deleteArchived(ids: [String]) async throws {
        for part in parts(ids) {
            _ = try await post("api/archive/delete", ["ids": part])
        }
    }

    func mute(sender: String, muted: Bool) async throws -> Muting {
        try JSONDecoder().decode(MutingReply.self, from: try await post("api/mute", ["sender": sender, "muted": muted])).muting
    }

    func setQuiet(_ quiet: QuietHours) async throws -> Muting {
        let data = try await post("api/quiet", ["on": quiet.on, "start": quiet.start, "end": quiet.end, "timeZone": quiet.timeZone])
        return try JSONDecoder().decode(MutingReply.self, from: data).muting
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
        let (data, response) = try await sendWithoutRedirects(request)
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
