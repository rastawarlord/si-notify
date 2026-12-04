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
    private(set) var server: ServerInfo?
    private(set) var finder: Finder?
    private(set) var notice = ""  // What the finder is doing.
    var onMoved: ((URL) -> Void)?  // The server was found at another address.
    private var lastSearch = Date.distantPast
    // Automatic checks wait until then, so a rejected code doesn't use up the server's tries.
    private(set) var pausedUntil = Date.distantPast
    var isPaused: Bool { pausedUntil > Date() }
    // Blocked for a set time, as opposed to waiting for a corrected code.
    var isBlocked: Bool { isPaused && pausedUntil != .distantFuture }

    init(settings: Settings, finder: Finder? = Finder.load()) {
        self.settings = settings
        self.finder = finder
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
            server = response.server
            await keepFinderCurrent()
        } catch {
            fail(error)
            // No answer from this address, as opposed to a refusal: it may have moved.
            if !isPaused { await findServer() }
        }
    }

    // Looks for the server at a new address. Unforced searches run at most once a minute.
    func findServer(forced: Bool = false) async {
        guard let finder, forced || Date().timeIntervalSince(lastSearch) > 60 else { return }
        lastSearch = Date()
        notice = "Looking for a new address…"
        if let url = await finder.findServer(insteadOf: settings.serverURL) {
            notice = ""
            onMoved?(url)
        } else {
            notice = "No new address found."
        }
    }

    func setFinder(_ on: Bool) async {
        do {
            let reply = try await APIClient(settings: settings).finder(enabled: on)
            use(reply.finder)
            notice = ""
            await refresh()
        } catch {
            notice = "The finder setting wasn't changed. \(connectionProblem(error))"
        }
    }

    // Restarts the server's tunnel, then watches for where it went.
    func requestNewAddress(wait: Duration = .seconds(15), tries: Int = 12) async {
        do {
            try await APIClient(settings: settings).requestNewAddress()
        } catch {
            notice = "No new address was made. \(connectionProblem(error))"
            return
        }
        var moved = false
        let report = onMoved
        onMoved = { url in moved = true; report?(url) }
        defer { onMoved = report }
        for _ in 0..<tries where !moved {
            notice = "Waiting for the new address…"
            try? await Task.sleep(for: wait)
            if Task.isCancelled { return }
            await findServer(forced: true)
        }
    }

    // Matches the stored key to the server's setting, for example after it was turned on elsewhere.
    private func keepFinderCurrent() async {
        guard let state = server?.finder else { return }
        if state.enabled && finder == nil {
            use(try? await APIClient(settings: settings).finder().finder)
        } else if !state.enabled && finder != nil {
            use(nil)
        }
    }

    private func use(_ new: Finder?) {
        finder = new
        if let new { new.save() } else { Finder.clear() }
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

    func clearMessages() {
        Task {
            do {
                try await APIClient(settings: settings).clearMessages()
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
