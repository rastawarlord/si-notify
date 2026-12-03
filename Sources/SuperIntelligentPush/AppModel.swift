import Foundation
import Observation

// Message state shared by the Home and Messages tabs.
@MainActor
@Observable
final class AppModel {
    let settings: Settings
    private(set) var messages: [ServerMessage] = []
    private(set) var unacked = 0
    private(set) var connections: [Connection] = []
    private(set) var error = ""
    private(set) var lastUpdated: Date?
    // Automatic checks wait until then, so a rejected code doesn't use up the server's tries.
    private(set) var pausedUntil = Date.distantPast
    var isPaused: Bool { pausedUntil > Date() }
    // Blocked for a set time, as opposed to waiting for a corrected code.
    var isBlocked: Bool { isPaused && pausedUntil != .distantFuture }

    init(settings: Settings) {
        self.settings = settings
    }

    // The timed check. Pulling to refresh calls refresh() and always tries.
    func poll() async {
        if !isPaused { await refresh() }
    }

    func refresh() async {
        do {
            let response = try await APIClient(settings: settings).fetchMessages()
            messages = response.messages
            unacked = response.unacked
            connections = response.connections ?? []
            error = ""
            lastUpdated = Date()
            pausedUntil = .distantPast
        } catch {
            fail(error)
        }
    }

    func acknowledge(ids: [String] = [], all: Bool = false) {
        Task {
            do {
                try await APIClient(settings: settings).acknowledge(ids: ids, all: all)
                await refresh()
            } catch {
                fail(error)
            }
        }
    }

    private func fail(_ problem: Error) {
        error = connectionProblem(problem)
        switch problem as? APIError {
        case .http(403): pausedUntil = .distantFuture
        case .blocked(let seconds): pausedUntil = Date().addingTimeInterval(TimeInterval(seconds))
        default: break
        }
    }
}
