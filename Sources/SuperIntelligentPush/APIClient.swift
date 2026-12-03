import Foundation

// One message as the super-intelligent-push server returns it.
struct ServerMessage: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let body: String
    let createdAt: String
    let acked: Bool
    var source: String? = nil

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
}

// An AI tool or script that has reported in to the server.
struct Connection: Codable, Identifiable, Hashable {
    let name: String
    let status: String
    let lastSeen: String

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

    var errorDescription: String? {
        switch self {
        case .http(403): return "Wrong pairing code, or the server refused it."
        case .http(let code): return "Server returned HTTP \(code)."
        }
    }
}

// Talks to the super-intelligent-push server. Phase 1 uses the pairing code; device secrets come with APNs.
struct APIClient {
    let settings: Settings

    func fetchMessages() async throws -> MessagesResponse {
        if settings.isDemo { return await DemoStore.shared.fetch() }
        var request = URLRequest(url: settings.serverURL.appendingPathComponent("api/messages"))
        request.timeoutInterval = 15
        request.setValue(settings.pairCode, forHTTPHeaderField: "x-pair-code")
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try JSONDecoder().decode(MessagesResponse.self, from: data)
    }

    func acknowledge(ids: [String] = [], all: Bool = false) async throws {
        if settings.isDemo { return await DemoStore.shared.acknowledge(ids: ids, all: all) }
        var request = URLRequest(url: settings.serverURL.appendingPathComponent("api/messages/ack"))
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["pairCode": settings.pairCode, "ids": ids, "all": all]
        )
        let (_, response) = try await URLSession.shared.data(for: request)
        try check(response)
    }

    private func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw APIError.http(-1) }
        guard (200..<300).contains(http.statusCode) else { throw APIError.http(http.statusCode) }
    }
}

// Sample messages for demo mode. Kept in memory only, so they reset when the app restarts.
actor DemoStore {
    static let shared = DemoStore()
    private var messages = DemoStore.samples

    private static func ago(minutes: Int) -> String {
        ISO8601DateFormatter().string(from: Date(timeIntervalSinceNow: TimeInterval(-60 * minutes)))
    }

    private static var samples: [ServerMessage] { [
        ServerMessage(id: "demo-1", title: "Build finished", body: "The app built with no errors.", createdAt: ago(minutes: 20), acked: false),
        ServerMessage(id: "demo-2", title: "Tests passed", body: "All checks completed successfully.", createdAt: ago(minutes: 55), acked: false),
        ServerMessage(id: "demo-3", title: "Backup complete", body: "Your project folder was backed up.", createdAt: ago(minutes: 26 * 60), acked: true),
    ] }

    private static var sampleConnections: [Connection] {
        [
            Connection(name: "Code Helper", status: "working", lastSeen: ago(minutes: 1)),
            Connection(name: "Research Agent", status: "waiting", lastSeen: ago(minutes: 4)),
            Connection(name: "Test Runner", status: "error", lastSeen: ago(minutes: 8)),
            Connection(name: "Backup Bot", status: "ok", lastSeen: ago(minutes: 26 * 60)),
        ]
    }

    func reset() { messages = Self.samples }

    func fetch() -> MessagesResponse {
        MessagesResponse(ok: true, unacked: messages.filter { !$0.acked }.count, messages: messages, connections: Self.sampleConnections)
    }

    func acknowledge(ids: [String], all: Bool) {
        messages = messages.map { m in
            guard all || ids.contains(m.id) else { return m }
            return ServerMessage(id: m.id, title: m.title, body: m.body, createdAt: m.createdAt, acked: true)
        }
    }
}
