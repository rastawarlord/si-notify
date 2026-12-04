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
    private(set) var trashCount: Int?  // nil: this server has no trash.
    private(set) var trash: [ServerMessage] = []
    private(set) var undo: UndoOffer?  // What can be taken back right now.
    private(set) var trashNotice = ""
    var hasTrash: Bool { trashCount != nil }
    let checks: CheckLog
    private var lastSearch = Date.distantPast
    // Automatic checks wait until then, so a rejected code doesn't use up the server's tries.
    private(set) var pausedUntil = Date.distantPast
    var isPaused: Bool { pausedUntil > Date() }
    // Blocked for a set time, as opposed to waiting for a corrected code.
    var isBlocked: Bool { isPaused && pausedUntil != .distantFuture }

    init(settings: Settings, finder: Finder? = Finder.load(), checks: CheckLog = .standard) {
        self.settings = settings
        self.checks = checks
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
            checks.add(ok: true)
            pausedUntil = .distantPast
            server = response.server
            trashCount = response.trash
            await keepFinderCurrent()
        } catch {
            // Leaving a screen cancels a request; that says nothing about the server.
            if (error as? URLError)?.code != .cancelled { checks.add(ok: false) }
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

    // Looks for new messages first, so the question counts what is really there.
    // With a filter on, only the messages it shows are cleared.
    func prepareClear(matching filter: MessageFilter = MessageFilter()) async -> ClearRequest? {
        await refresh()
        let found = filter.apply(messages)
        guard error.isEmpty, !found.isEmpty, hasTrash || !filter.isOn else { return nil }
        return ClearRequest(ids: found.map(\.id), unread: filter.isOn ? found.filter { !$0.acked }.count : unacked,
                            hasTrash: hasTrash, shownOnly: filter.isOn)
    }

    func clearMessages(_ request: ClearRequest) {
        Task { await remove(ids: request.ids, offerUndo: request.hasTrash) }
    }

    // Deletes the chosen messages. If any is unread it returns the question to ask first;
    // otherwise they go straight to the trash, where Undo can bring them back.
    func deleteSelected(_ chosen: [ServerMessage]) -> ClearRequest? {
        guard hasTrash, !chosen.isEmpty else { return nil }
        let request = ClearRequest(ids: chosen.map(\.id), unread: chosen.filter { !$0.acked }.count, selected: true)
        if request.unread > 0 { return request }
        clearMessages(request)
        return nil
    }

    // One message, to the trash.
    func delete(_ message: ServerMessage) {
        guard hasTrash else { return }
        Task { await remove(ids: [message.id], offerUndo: true) }
    }

    private func remove(ids: [String], offerUndo: Bool) async {
        do {
            try await APIClient(settings: settings).clearMessages(ids: ids)
            if offerUndo { undo = UndoOffer(ids: ids) }
            await refresh()
        } catch {
            fail(error)
        }
    }

    func undoDelete() async {
        guard let offer = undo else { return }
        undo = nil
        await restore(ids: offer.ids)
    }

    func dismissUndo(_ offer: UndoOffer.ID) {
        if undo?.id == offer { undo = nil }
    }

    func loadTrash() async {
        await refresh()
        guard error.isEmpty else { return }
        do {
            trash = try await APIClient(settings: settings).fetchTrash()
        } catch {
            fail(error)
        }
    }

    func restore(ids: [String]) async {
        do {
            let reply = try await APIClient(settings: settings).restore(ids: ids)
            trashNotice = reply.kept == 0 ? "" : "The inbox is full. \(reply.kept) stayed in Trash."
            undo = nil
            await loadTrash()
        } catch {
            fail(error)
        }
    }

    func deleteForever(ids: [String]) async {
        do {
            try await APIClient(settings: settings).deleteForever(ids: ids)
            trashNotice = ""
            undo = nil
            await loadTrash()
        } catch {
            fail(error)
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

// What Clear all or Delete is about to move, and how to ask. Unread messages get a warning.
struct ClearRequest {
    let ids: [String]
    let unread: Int
    var hasTrash = true
    var selected = false  // Chosen messages, not all of them.
    var shownOnly = false  // The messages a search or filter shows, not all of them.

    var title: String { unread > 0 ? "Warning: unread messages" : shownOnly ? "Clear the messages shown?" : "Clear all messages?" }

    var message: String {
        let one = ids.count == 1 && (selected || shownOnly)
        let moving: String
        if selected {
            moving = one ? "The selected message moves" : "The \(ids.count) selected messages move"
        } else if shownOnly {
            moving = one ? "The message shown moves" : "The \(ids.count) messages shown move"
        } else {
            moving = "All messages move"
        }
        let fate = hasTrash
            ? "\(moving) to Trash. You can restore \(one ? "it" : "them") for \(ServerMessage.keepDays) days."
            : "This server has no Trash. The messages are deleted forever and you can never get them back."
        guard unread > 0 else { return fate }
        return "You haven't read \(unread == 1 ? "1 message" : "\(unread) messages"). \(fate)"
    }

    var button: String {
        let action = selected ? "Delete" : shownOnly ? "Clear shown" : "Clear all"
        return unread > 0 ? "\(action), including unread" : action
    }
}

// A delete that can still be taken back.
struct UndoOffer: Identifiable, Equatable {
    let id = UUID()
    let ids: [String]

    var text: String { ids.count == 1 ? "1 message moved to Trash" : "\(ids.count) messages moved to Trash" }
}
