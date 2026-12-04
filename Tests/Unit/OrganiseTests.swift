import XCTest
@testable import SINotify

// Pins, archive, mute and quiet hours, the cheaper check history, the tunnel animation and feedback.
// Requests are answered by StubServer (see AppModelTests.swift), so no server is needed.
@MainActor
final class OrganiseTests: XCTestCase {
    private var model: AppModel!

    // Three messages: "a" pinned and read, "b" unread, "c" read. The server has pins, archive and mute.
    private static let inbox = #"{"ok":true,"unacked":1,"trash":0,"archive":0,"muting":{"senders":["Mac - Noisy"],"quiet":{"on":false,"start":"22:00","end":"07:00","timeZone":"UTC"}},"messages":[{"id":"a","title":"One","body":"","createdAt":"2026-12-04T15:00:00Z","acked":true,"pinned":true},{"id":"b","title":"Two","body":"","createdAt":"2026-12-04T14:00:00Z","acked":false,"source":"Mac - Builder"},{"id":"c","title":"Three","body":"","createdAt":"2026-12-04T13:00:00Z","acked":true,"silent":"quiet"}]}"#

    override func setUp() async throws {
        StubServer.reset()
        URLProtocol.registerClass(StubServer.self)
        StubServer.bodies["/api/messages"] = Self.inbox
        model = AppModel(settings: Settings(serverURL: URL(string: "https://stub.test")!, pairCode: "code-1"), finder: nil, checks: CheckLog(file: nil))
    }

    override func tearDown() async throws {
        URLProtocol.unregisterClass(StubServer.self)
    }

    private func sent(_ path: String) throws -> [String: Any] {
        let request = try XCTUnwrap(StubServer.requests.last { $0.path == path }, "nothing sent to \(path)")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(request.body.utf8)) as? [String: Any])
    }

    private func message(_ id: String) throws -> ServerMessage { try XCTUnwrap(model.messages.first { $0.id == id }) }

    private func waitFor(_ path: String) async throws {
        for _ in 0..<200 where !StubServer.requests.contains(where: { $0.path == path }) {
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    // MARK: What the server says

    func testNewFieldsAreRead() async throws {
        await model.refresh()
        XCTAssertTrue(model.hasArchive)
        XCTAssertTrue(try message("a").isPinned)
        XCTAssertEqual(try message("c").silentText, "Silent: quiet hours")
        XCTAssertNil(try message("b").silentText)
        XCTAssertTrue(model.isMuted("Mac - Noisy"))
        XCTAssertEqual(model.knownSenders, ["Mac - Builder", "Mac - Noisy"])
    }

    func testAnOlderServerHidesTheNewFeatures() async {
        StubServer.bodies["/api/messages"] = nil
        await model.refresh()
        XCTAssertFalse(model.hasArchive)
        XCTAssertNil(model.muting)
        await model.setPinned(["a"], true)
        await model.archive(ids: ["a"])
        XCTAssertEqual(StubServer.requests.map(\.path), ["/api/messages"], "nothing new is asked of it")
    }

    // MARK: Pins

    func testClearAllLeavesPinnedMessages() async throws {
        await model.refresh()
        let prepared = await model.prepareClear()
        let request = try XCTUnwrap(prepared)
        XCTAssertEqual(request.ids, ["b", "c"])
        XCTAssertEqual(request.message, "You haven't read 1 message. All other messages move to Trash. You can restore them for 30 days. 1 pinned message stays.")
    }

    func testNothingToClearWhenEverythingIsPinned() async {
        StubServer.bodies["/api/messages"] = #"{"ok":true,"unacked":0,"trash":0,"archive":0,"messages":[{"id":"a","title":"One","body":"","createdAt":"2026-12-04T15:00:00Z","acked":true,"pinned":true}]}"#
        let request = await model.prepareClear()
        XCTAssertNil(request)
    }

    func testDeletingAPinnedMessageAsksFirst() async throws {
        await model.refresh()
        let question = try XCTUnwrap(model.delete(try message("a")))
        XCTAssertEqual(question.title, "Warning: pinned messages")
        XCTAssertEqual(question.message, "1 is pinned. The selected message moves to Trash. You can restore it for 30 days.")
        XCTAssertEqual(question.button, "Delete, including pinned")
        XCTAssertEqual(StubServer.requests.count, 1, "nothing is deleted before the answer")
    }

    func testDeletingAnOrdinaryMessageDoesNotAsk() async throws {
        await model.refresh()
        XCTAssertNil(model.delete(try message("c")))
        try await waitFor("/api/messages/clear")
        XCTAssertEqual(try sent("/api/messages/clear")["ids"] as? [String], ["c"])
    }

    func testPinningSendsTheChoiceAndSaysWhenTheLimitIsReached() async throws {
        await model.refresh()
        StubServer.bodies["/api/messages/pin"] = #"{"ok":true,"changed":1,"refused":1,"trashed":0}"#
        await model.setPinned(["b", "c"], true)
        XCTAssertEqual(try sent("/api/messages/pin")["pinned"] as? Bool, true)
        XCTAssertEqual(try sent("/api/messages/pin")["ids"] as? [String], ["b", "c"])
        XCTAssertEqual(model.listNotice, "No more pins: 1 not pinned.")
    }

    // MARK: Archive

    func testArchivingOffersUndo() async throws {
        await model.refresh()
        StubServer.bodies["/api/messages/archive"] = #"{"ok":true,"archived":2,"kept":0}"#
        StubServer.bodies["/api/archive/restore"] = #"{"ok":true,"restored":2,"kept":0}"#
        await model.archive(ids: ["b", "c"])
        XCTAssertEqual(model.undo?.text, "2 messages moved to Archive")
        await model.undoDelete()
        XCTAssertEqual(try sent("/api/archive/restore")["ids"] as? [String], ["b", "c"])
        XCTAssertFalse(StubServer.requests.contains { $0.path == "/api/trash/restore" })
    }

    func testAFullArchiveIsReported() async {
        await model.refresh()
        StubServer.bodies["/api/messages/archive"] = #"{"ok":true,"archived":0,"kept":2}"#
        await model.archive(ids: ["b", "c"])
        XCTAssertEqual(model.listNotice, "The archive is full. 2 stayed in Messages.")
        XCTAssertNil(model.undo)
    }

    func testTheArchiveListsMovesBackAndDeletes() async throws {
        StubServer.bodies["/api/archive"] = #"{"messages":[{"id":"z","title":"Old","body":"","createdAt":"2026-12-01T10:00:00Z","acked":true,"archivedAt":"2026-12-02T10:00:00Z"}]}"#
        StubServer.bodies["/api/archive/restore"] = #"{"ok":true,"restored":0,"kept":1}"#
        StubServer.bodies["/api/archive/delete"] = #"{"ok":true,"trashed":1}"#
        await model.loadArchive()
        XCTAssertEqual(model.archive.map(\.title), ["Old"])
        await model.unarchive(ids: ["z"])
        XCTAssertEqual(model.trashNotice, "The inbox is full. 1 stayed in Archive.")
        await model.deleteArchived(ids: ["z"])
        XCTAssertEqual(try sent("/api/archive/delete")["ids"] as? [String], ["z"])
    }

    func testTheTwoShelvesWarnInTheirOwnWords() {
        XCTAssertEqual(Shelf.trash.warning(1), "Delete 1 message forever? This cannot be undone.")
        XCTAssertEqual(Shelf.trash.warning(3), "Delete 3 messages forever? This cannot be undone.")
        XCTAssertEqual(Shelf.archive.warning(1), "This message moves to Trash for 30 days.")
        XCTAssertEqual(Shelf.archive.warning(2), "These 2 messages move to Trash for 30 days.")
        XCTAssertEqual([Shelf.trash.back, Shelf.archive.back, Shelf.archive.backAll, Shelf.archive.backShown],
                       ["Restore", "Restore", "Restore all", "Restore shown"])
        XCTAssertEqual(Shelf.trash.removeShown, "Delete shown forever")
    }

    // MARK: Choosing messages

    func testHoldingAMessageStartsChoosingWithIt() {
        var selection = Selection()
        selection.start(with: "a")
        XCTAssertTrue(selection.isOn)
        XCTAssertEqual(selection.ids, ["a"])
    }

    func testUntickingTheLastMessageStopsChoosing() {
        var selection = Selection()
        selection.start()
        XCTAssertTrue(selection.isOn, "the Select button starts with nothing chosen")
        selection.toggle("a")
        selection.toggle("b")
        selection.toggle("a")
        XCTAssertTrue(selection.isOn)
        selection.toggle("b")
        XCTAssertFalse(selection.isOn)
    }

    // MARK: Share and Copy

    func testSharedTextIsTitleBodyAndTimeWithABlankLineBetweenMessages() {
        let old = ServerMessage(id: "a", title: "Build done", body: "All passed", createdAt: "2020-03-05T12:00:00Z", acked: true,
                                source: "Mac - Builder")
        let short = ServerMessage(id: "b", title: "Waiting", body: "", createdAt: "2020-03-06T12:00:00Z", acked: false)
        XCTAssertEqual(sharedText([old, short]),
                       "Build done\nAll passed\n\(old.fullDate)\n\nWaiting\n\(short.fullDate)")
        XCTAssertEqual(sharedText([]), "")
    }

    func testTheTimeInSharedTextNeverSaysToday() {
        let now = ServerMessage(id: "a", title: "Now", body: "", createdAt: ISO8601DateFormatter().string(from: Date()), acked: true)
        // Whoever receives it may read it another day.
        XCTAssertTrue(now.fullDate.contains(String(Calendar(identifier: .gregorian).component(.year, from: Date()))), now.fullDate)
    }

    func testCopyingSaysHowManyWereCopied() {
        XCTAssertEqual(copiedNotice(1), "Copied 1 message")
        XCTAssertEqual(copiedNotice(4), "Copied 4 messages")
    }

    // MARK: Mute and quiet hours

    func testMutingASenderAsksTheServer() async throws {
        await model.refresh()
        StubServer.bodies["/api/mute"] = #"{"ok":true,"muting":{"senders":["Mac - Builder"],"quiet":{"on":false,"start":"22:00","end":"07:00","timeZone":"UTC"}}}"#
        await model.setMuted("Mac - Builder", true)
        XCTAssertEqual(try sent("/api/mute")["sender"] as? String, "Mac - Builder")
        XCTAssertTrue(model.isMuted("Mac - Builder"))
    }

    func testQuietHoursCarryTheTimeZone() async throws {
        StubServer.bodies["/api/quiet"] = #"{"ok":true,"muting":{"senders":[],"quiet":{"on":true,"start":"23:00","end":"06:30","timeZone":"America/Chicago"}}}"#
        await model.setQuiet(on: true, start: "23:00", end: "06:30", timeZone: "America/Chicago")
        XCTAssertEqual(try sent("/api/quiet")["timeZone"] as? String, "America/Chicago")
        XCTAssertEqual(model.muting?.quiet.on, true)
    }

    func testEqualStartAndEndAreRefusedBeforeAsking() async {
        await model.setQuiet(on: true, start: "08:00", end: "08:00")
        XCTAssertTrue(StubServer.requests.isEmpty)
        XCTAssertEqual(model.listNotice, "Quiet hours need different start and end times.")
    }

    func testTimesRoundTripThroughThePickers() {
        for clock in ["00:00", "07:05", "22:00", "23:59"] {
            XCTAssertEqual(QuietHours.clock(from: QuietHours.date(from: clock)), clock)
        }
    }

    // MARK: Performance

    private func historyFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).log")
    }

    func testACheckAddsOneLineInsteadOfRewritingTheFile() throws {
        let file = historyFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let log = CheckLog(file: file)
        let start = try XCTUnwrap(Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()))
        for second in 0..<50 { log.add(ok: true, at: start.addingTimeInterval(Double(second))) }
        XCTAssertEqual(log.rewrites, 1, "only to create the file")
        XCTAssertEqual(log.linesInFile, 50)
        XCTAssertEqual(CheckLog(file: file).checks(on: start).count, 50, "all of them are read back")
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8).split(separator: "\n").count, 50)
    }

    func testOutdatedLinesAreClearedNowAndThen() throws {
        let file = historyFile()
        defer { try? FileManager.default.removeItem(at: file) }
        let log = CheckLog(file: file)
        let now = Date()
        for second in 0...CheckLog.spare { log.add(ok: true, at: now.addingTimeInterval(Double(second) - 40 * 86400)) }
        log.add(ok: true, at: now)  // Everything older is now outdated.
        log.add(ok: false, at: now.addingTimeInterval(1))
        XCTAssertEqual(log.linesInFile, 2)
        XCTAssertEqual(CheckLog(file: file).checks(on: now).map(\.ok), [false, true])
    }

    func testTheEarlierHistoryFileIsCarriedOver() throws {
        let file = historyFile()
        let old = file.deletingPathExtension().appendingPathExtension("json")
        defer { [file, old].forEach { try? FileManager.default.removeItem(at: $0) } }
        let now = Date()
        try JSONEncoder().encode([now.timeIntervalSince1970]).write(to: old)
        XCTAssertEqual(CheckLog(file: file).checks(on: now).map(\.ok), [true])
        XCTAssertFalse(FileManager.default.fileExists(atPath: old.path))
        XCTAssertEqual(CheckLog(file: file).checks(on: now).count, 1)
    }

    func testTunnelDotsStopWhenSavingPower() {
        XCTAssertTrue(TunnelImage.moves(traffic: 2, still: false, lowPower: false))
        XCTAssertFalse(TunnelImage.moves(traffic: 2, still: false, lowPower: true))
        XCTAssertFalse(TunnelImage.moves(traffic: 2, still: true, lowPower: false))
        XCTAssertFalse(TunnelImage.moves(traffic: 0, still: false, lowPower: false))
    }

    // MARK: Feedback

    func testFeedbackOpensTheRightFormAndSharesOnlyVersions() throws {
        let bug = Feedback.url(.bug, appVersion: "1.0", system: "iOS 26.5")
        let items = try XCTUnwrap(URLComponents(url: bug, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(bug.host, "github.com")
        XCTAssertEqual(bug.path, "/rastawarlord/si-notify/issues/new")
        XCTAssertEqual(items.map(\.name), ["template", "app-version", "system"])
        XCTAssertEqual(items.map(\.value), ["bug_report.yml", "1.0", "iOS 26.5"])
        let feature = Feedback.url(.feature, appVersion: "1.0", system: "iOS 26.5")
        XCTAssertEqual(feature.query, "template=feature_request.yml")
    }
}
