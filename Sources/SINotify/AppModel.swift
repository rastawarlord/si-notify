import Foundation
import Observation

// The app's single source of truth: what the server last said, and every action that changes it.
// Home, Messages, Trash, Archive and Settings all read from here. Actions send one request, then ask
// the server again, so the screens only ever show what the server really holds.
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
    private(set) var trashNotice = ""  // Something the Trash or Archive screen needs to say.
    private(set) var listNotice = ""   // Something the Messages screen needs to say.
    var hasTrash: Bool { trashCount != nil }
    private(set) var archiveCount: Int?  // nil: this server has no archive (and no pins).
    private(set) var archive: [ServerMessage] = []
    var hasArchive: Bool { archiveCount != nil }
    private(set) var muting: Muting?     // nil: this server can't mute.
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
            archiveCount = response.archive
            muting = response.muting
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
        notice = String(localized: "Looking for a new address…")
        if let url = await finder.findServer(insteadOf: settings.serverURL) {
            notice = ""
            onMoved?(url)
        } else {
            notice = String(localized: "No new address found.")
        }
    }

    func setFinder(_ on: Bool) async {
        do {
            let reply = try await APIClient(settings: settings).finder(enabled: on)
            use(reply.finder)
            notice = ""
            await refresh()
        } catch {
            notice = String(localized: "The finder setting wasn't changed. \(connectionProblem(error))")
        }
    }

    // Restarts the server's tunnel, then watches for where it went.
    func requestNewAddress(wait: Duration = .seconds(15), tries: Int = 12) async {
        do {
            try await APIClient(settings: settings).requestNewAddress()
        } catch {
            notice = String(localized: "No new address was made. \(connectionProblem(error))")
            return
        }
        var moved = false
        let report = onMoved
        onMoved = { url in moved = true; report?(url) }
        defer { onMoved = report }
        for _ in 0..<tries where !moved {
            notice = String(localized: "Waiting for the new address…")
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
    // With a filter on, only the messages it shows are cleared. Pinned messages are never included.
    func prepareClear(matching filter: MessageFilter = MessageFilter()) async -> ClearRequest? {
        await refresh()
        let found = filter.apply(messages)
        let going = found.filter { !$0.isPinned }
        guard error.isEmpty, !going.isEmpty, hasTrash || !filter.isOn else { return nil }
        let staying = found.count - going.count
        // Unfiltered with nothing pinned, the server's own unread count is the truest.
        let unread = !filter.isOn && staying == 0 ? unacked : going.filter { !$0.acked }.count
        return ClearRequest(ids: going.map(\.id), unread: unread, hasTrash: hasTrash, shownOnly: filter.isOn,
                            pinsStaying: staying)
    }

    func clearMessages(_ request: ClearRequest) {
        Task { await remove(ids: request.ids, offerUndo: request.hasTrash) }
    }

    // Deletes the chosen messages. If any is unread or pinned it returns the question to ask first;
    // otherwise they go straight to the trash, where Undo can bring them back.
    func deleteSelected(_ chosen: [ServerMessage]) -> ClearRequest? {
        guard hasTrash, !chosen.isEmpty else { return nil }
        let request = ClearRequest(ids: chosen.map(\.id), unread: chosen.filter { !$0.acked }.count, selected: true,
                                   pinned: chosen.filter(\.isPinned).count)
        if request.unread > 0 || request.pinned > 0 { return request }
        clearMessages(request)
        return nil
    }

    // One message, to the trash. A pinned one is asked about first: the question is returned.
    @discardableResult
    func delete(_ message: ServerMessage) -> ClearRequest? {
        guard hasTrash else { return nil }
        if message.isPinned { return deleteSelected([message]) }
        Task { await remove(ids: [message.id], offerUndo: true) }
        return nil
    }

    // MARK: Pins

    func setPinned(_ ids: [String], _ pinned: Bool) async {
        guard hasArchive, !ids.isEmpty else { return }
        do {
            let reply = try await APIClient(settings: settings).pin(ids: ids, pinned: pinned)
            var notes: [String] = []
            if reply.refused > 0 { notes.append(String(localized: "No more pins: \(reply.refused) not pinned.")) }
            if reply.trashed > 0 { notes.append(String(localized: "The inbox is full. \(reply.trashed) moved to Trash.")) }
            listNotice = joinSentences(notes)
            await refresh()
        } catch {
            fail(error)
        }
    }

    // MARK: Archive

    func archive(ids: [String]) async {
        guard hasArchive, !ids.isEmpty else { return }
        do {
            let reply = try await APIClient(settings: settings).archive(ids: ids)
            listNotice = reply.kept == 0 ? "" : String(localized: "The archive is full. \(reply.kept) stayed in Messages.")
            if reply.archived > 0 { undo = UndoOffer(ids: ids, archived: true) }
            await refresh()
        } catch {
            fail(error)
        }
    }

    func loadArchive() async {
        await refresh()
        guard error.isEmpty else { return }
        do {
            archive = try await APIClient(settings: settings).fetchArchive()
        } catch {
            fail(error)
        }
    }

    func unarchive(ids: [String]) async {
        do {
            let reply = try await APIClient(settings: settings).restoreArchived(ids: ids)
            trashNotice = reply.kept == 0 ? "" : String(localized: "The inbox is full. \(reply.kept) stayed in Archive.")
            undo = nil
            await loadArchive()
        } catch {
            fail(error)
        }
    }

    // From the archive to the trash.
    func deleteArchived(ids: [String]) async {
        do {
            try await APIClient(settings: settings).deleteArchived(ids: ids)
            trashNotice = ""
            await loadArchive()
        } catch {
            fail(error)
        }
    }

    func clearNotices() {
        listNotice = ""
        trashNotice = ""
    }

    // MARK: Mute and quiet hours

    func isMuted(_ sender: String) -> Bool { muting?.senders.contains(sender) == true }

    func setMuted(_ sender: String, _ muted: Bool) async {
        do {
            muting = try await APIClient(settings: settings).mute(sender: sender, muted: muted)
            listNotice = muted ? String(localized: "\(sender) is muted. Its messages arrive without a notification.") : ""
        } catch {
            fail(error)
        }
    }

    // The phone's time zone goes with the times, so "22:00" means this phone's evening.
    func setQuiet(on: Bool, start: String, end: String, timeZone: String = TimeZone.current.identifier) async {
        guard start != end else {
            listNotice = String(localized: "Quiet hours need different start and end times.")
            return
        }
        do {
            muting = try await APIClient(settings: settings).setQuiet(QuietHours(on: on, start: start, end: end, timeZone: timeZone))
            listNotice = ""
        } catch {
            fail(error)
        }
    }

    // Every sender worth offering to mute: connections, senders of listed messages, and muted ones.
    var knownSenders: [String] {
        var names = Set(connections.map(\.name) + messages.compactMap(\.source) + (muting?.senders ?? []))
        names.remove("")
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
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
        if offer.archived {
            do {
                _ = try await APIClient(settings: settings).restoreArchived(ids: offer.ids)
                await refresh()
            } catch {
                fail(error)
            }
        } else {
            await restore(ids: offer.ids)
        }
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
            trashNotice = reply.kept == 0 ? "" : String(localized: "The inbox is full. \(reply.kept) stayed in Trash.")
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
    var pinned = 0         // Pinned messages among the chosen ones.
    var pinsStaying = 0    // Pinned messages that Clear all leaves behind.

    var title: String {
        if unread > 0 { return String(localized: "Warning: unread messages") }
        if pinned > 0 { return String(localized: "Warning: pinned messages") }
        return shownOnly ? String(localized: "Clear the messages shown?") : String(localized: "Clear all messages?")
    }

    // Whole sentences, so each can be translated as it stands.
    var message: String {
        let one = ids.count == 1 && (selected || shownOnly)
        let moving: String
        if selected {
            moving = one ? String(localized: "The selected message moves") : String(localized: "The \(ids.count) selected messages move")
        } else if shownOnly {
            moving = one ? String(localized: "The message shown moves") : String(localized: "The \(ids.count) messages shown move")
        } else {
            moving = pinsStaying > 0 ? String(localized: "All other messages move") : String(localized: "All messages move")
        }
        let fate: String
        if !hasTrash {
            fate = String(localized: "This server has no Trash. The messages are deleted forever and you can never get them back.")
        } else if one {
            fate = String(localized: "\(moving) to Trash. You can restore it for \(ServerMessage.keepDays) days.")
        } else {
            fate = String(localized: "\(moving) to Trash. You can restore them for \(ServerMessage.keepDays) days.")
        }
        var text: [String] = []
        if unread == 1 { text.append(String(localized: "You haven't read 1 message.")) }
        if unread > 1 { text.append(String(localized: "You haven't read \(unread) messages.")) }
        if pinned == 1 { text.append(String(localized: "1 is pinned.")) }
        if pinned > 1 { text.append(String(localized: "\(pinned) are pinned.")) }
        text.append(fate)
        if pinsStaying == 1 { text.append(String(localized: "1 pinned message stays.")) }
        if pinsStaying > 1 { text.append(String(localized: "\(pinsStaying) pinned messages stay.")) }
        return joinSentences(text)
    }

    var button: String {
        if unread > 0 {
            if selected { return String(localized: "Delete, including unread") }
            return shownOnly ? String(localized: "Clear shown, including unread") : String(localized: "Clear all, including unread")
        }
        if pinned > 0 {
            if selected { return String(localized: "Delete, including pinned") }
            return shownOnly ? String(localized: "Clear shown, including pinned") : String(localized: "Clear all, including pinned")
        }
        if selected { return String(localized: "Delete") }
        return shownOnly ? String(localized: "Clear shown") : String(localized: "Clear all")
    }
}

// A delete that can still be taken back.
struct UndoOffer: Identifiable, Equatable {
    let id = UUID()
    let ids: [String]
    var archived = false  // Moved to the archive rather than the trash.

    var text: String {
        let place = archived ? String(localized: "Archive") : String(localized: "Trash")
        return ids.count == 1 ? String(localized: "1 message moved to \(place)") : String(localized: "\(ids.count) messages moved to \(place)")
    }
}
