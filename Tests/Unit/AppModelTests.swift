import XCTest
@testable import SINotify

// Answers requests to stub.test, so these tests need no server.
final class StubServer: URLProtocol {
    static var status = 200
    static var headers: [String: String] = [:]
    static var failure: URLError.Code?
    static var bodies: [String: String] = [:]  // Answers for particular paths.
    static var hosts: Set<String> = []         // Other names it answers to, besides stub.test.
    static var proofKey: Finder?               // Signs /api/hello with this.
    static var redirect: URL?                  // Every stub.test request is sent on to here.
    static var requests: [(path: String, code: String?, body: String)] = []

    static func reset() {
        status = 200
        headers = [:]
        failure = nil
        bodies = [:]
        hosts = []
        proofKey = nil
        redirect = nil
        requests = []
    }

    static let reply = #"{"ok":true,"unacked":2,"messages":[{"id":"a","title":"Done","body":"","createdAt":"2026-12-03T15:00:00Z","acked":false}],"connections":[{"name":"Bot","status":"ok","lastSeen":"2026-12-03T15:00:00Z"}]}"#

    override class func canInit(with request: URLRequest) -> Bool {
        guard let host = request.url?.host else { return false }
        return host == "stub.test" || hosts.contains(host)
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                body.append(buffer, count: count)
            }
            stream.close()
        }
        Self.requests.append((request.url!.path, request.value(forHTTPHeaderField: "x-pair-code"),
                              String(decoding: body, as: UTF8.self)))
        if let failure = Self.failure {
            client?.urlProtocol(self, didFailWithError: URLError(failure))
            return
        }
        if let target = Self.redirect, request.url?.host == "stub.test" {
            let moved = HTTPURLResponse(url: request.url!, statusCode: 307, httpVersion: nil,
                                        headerFields: ["Location": target.absoluteString])!
            var next = request
            next.url = target
            client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: moved)
            client?.urlProtocol(self, didReceive: moved, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: Self.headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        var answer = Self.bodies[request.url!.path] ?? Self.reply
        if request.url!.path == "/api/hello", let signer = Self.proofKey,
           let nonce = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first?.value {
            answer = "{\"proof\":\"\(signer.proof(for: nonce))\"}"
        }
        client?.urlProtocol(self, didLoad: Data(answer.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor
final class AppModelTests: XCTestCase {
    private var model: AppModel!

    override func setUp() async throws {
        StubServer.reset()
        URLProtocol.registerClass(StubServer.self)
        model = AppModel(settings: Settings(serverURL: URL(string: "https://stub.test")!, pairCode: "code-1"), finder: nil, checks: CheckLog(file: nil))
    }

    override func tearDown() async throws {
        URLProtocol.unregisterClass(StubServer.self)
    }

    func testRefreshFillsTheScreens() async {
        await model.refresh()
        XCTAssertEqual(model.unacked, 2)
        XCTAssertEqual(model.messages.map(\.title), ["Done"])
        XCTAssertEqual(model.connections.map(\.name), ["Bot"])
        XCTAssertEqual(model.error, "")
        XCTAssertNotNil(model.lastUpdated)
        XCTAssertEqual(StubServer.requests.first?.path, "/api/messages")
        XCTAssertEqual(StubServer.requests.first?.code, "code-1")
    }

    func testRejectedCodeStopsAutomaticChecks() async {
        StubServer.status = 403
        await model.poll()
        XCTAssertTrue(model.isPaused)
        XCTAssertFalse(model.isBlocked)
        await model.poll()
        await model.poll()
        XCTAssertEqual(StubServer.requests.count, 1, "automatic checks must not use up tries")
        await model.refresh()
        XCTAssertEqual(StubServer.requests.count, 2, "pulling to refresh still tries")
        StubServer.status = 200
        await model.refresh()
        XCTAssertFalse(model.isPaused)
    }

    func testBlockedAddressWaits() async {
        StubServer.status = 429
        StubServer.headers = ["retry-after": "18000"]
        await model.refresh()
        XCTAssertTrue(model.isBlocked)
        XCTAssertEqual(model.pausedUntil.timeIntervalSinceNow, 18000, accuracy: 10)
        await model.poll()
        XCTAssertEqual(StubServer.requests.count, 1)
    }

    func testOtherFailuresKeepChecking() async {
        StubServer.status = 500
        await model.poll()
        StubServer.failure = .secureConnectionFailed
        await model.poll()
        XCTAssertEqual(StubServer.requests.count, 2)
        XCTAssertFalse(model.isPaused)
        XCTAssertTrue(model.error.contains("TLS error"))
    }

    func testClearWarnsOnlyWhenSomethingIsUnread() {
        let read = ClearRequest(ids: ["a"], unread: 0)
        XCTAssertEqual(read.title, "Clear all messages?")
        XCTAssertEqual(read.button, "Clear all")
        let one = ClearRequest(ids: ["a"], unread: 1)
        XCTAssertEqual(one.title, "Warning: unread messages")
        XCTAssertTrue(one.message.hasPrefix("You haven't read 1 message."))
        XCTAssertEqual(one.button, "Clear all, including unread")
        XCTAssertTrue(ClearRequest(ids: [], unread: 3).message.contains("3 messages"))
    }

    func testClearAllAsksTheServerThenReloads() async throws {
        model.clearMessages(ClearRequest(ids: ["a", "b"], unread: 1))
        for _ in 0..<100 where StubServer.requests.count < 2 {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(StubServer.requests.map(\.path), ["/api/messages/clear", "/api/messages"])
        XCTAssertTrue(StubServer.requests[0].body.contains("code-1"))
        let sent = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(StubServer.requests[0].body.utf8)) as? [String: Any])
        XCTAssertEqual(sent["ids"] as? [String], ["a", "b"])
    }

    func testAcknowledgeSendsTheCodeAndChoice() async throws {
        model.acknowledge(ids: ["a"])
        for _ in 0..<100 where StubServer.requests.count < 2 {
            try await Task.sleep(for: .milliseconds(50))
        }
        let sent = try XCTUnwrap(StubServer.requests.first)
        XCTAssertEqual(sent.path, "/api/messages/ack")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(sent.body.utf8)) as? [String: Any])
        XCTAssertEqual(body["pairCode"] as? String, "code-1")
        XCTAssertEqual(body["ids"] as? [String], ["a"])
        XCTAssertEqual(body["all"] as? Bool, false)
        XCTAssertEqual(StubServer.requests.last?.path, "/api/messages")
    }

    // MARK: Trash

    private static let withTrash = #"{"ok":true,"unacked":0,"messages":[{"id":"a","title":"Done","body":"","createdAt":"2026-12-03T15:00:00Z","acked":true}],"trash":2}"#

    private func waitForRequests(_ count: Int) async throws {
        for _ in 0..<100 where StubServer.requests.count < count {
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    private func sentIDs(_ path: String) throws -> [String]? {
        let sent = try XCTUnwrap(StubServer.requests.first { $0.path == path })
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(sent.body.utf8)) as? [String: Any])
        XCTAssertEqual(body["pairCode"] as? String, "code-1")
        return body["ids"] as? [String]
    }

    func testAServerWithoutTrashIsNotPromisedOne() async throws {
        let asked = await model.prepareClear()
        let request = try XCTUnwrap(asked)
        XCTAssertFalse(model.hasTrash)
        XCTAssertFalse(request.hasTrash)
        XCTAssertTrue(request.message.contains("deleted forever"))
        model.clearMessages(request)
        try await waitForRequests(3)
        XCTAssertNil(model.undo, "nothing to undo")
    }

    func testDeletingOffersUndoAndUndoRestores() async throws {
        StubServer.bodies["/api/messages"] = Self.withTrash
        StubServer.bodies["/api/trash/restore"] = #"{"ok":true,"restored":1,"kept":0}"#
        StubServer.bodies["/api/trash"] = #"{"ok":true,"messages":[]}"#
        await model.refresh()
        XCTAssertEqual(model.trashCount, 2)
        model.delete(try XCTUnwrap(model.messages.first))
        try await waitForRequests(3)
        XCTAssertEqual(try sentIDs("/api/messages/clear"), ["a"])
        XCTAssertEqual(model.undo?.text, "1 message moved to Trash")
        await model.undoDelete()
        XCTAssertEqual(try sentIDs("/api/trash/restore"), ["a"])
        XCTAssertNil(model.undo)
    }

    func testTrashListsAndDeletesForever() async throws {
        StubServer.bodies["/api/messages"] = Self.withTrash
        StubServer.bodies["/api/trash"] = #"{"ok":true,"messages":[{"id":"x","title":"Old","body":"","createdAt":"2026-12-03T15:00:00Z","acked":true,"deletedAt":"2026-12-03T16:00:00.000Z"}]}"#
        await model.loadTrash()
        XCTAssertEqual(model.trash.map(\.title), ["Old"])
        await model.deleteForever(ids: ["x"])
        XCTAssertEqual(try sentIDs("/api/trash/delete"), ["x"])
    }

    func testAFullInboxIsReported() async {
        StubServer.bodies["/api/messages"] = Self.withTrash
        StubServer.bodies["/api/trash/restore"] = #"{"ok":true,"restored":0,"kept":3}"#
        StubServer.bodies["/api/trash"] = #"{"ok":true,"messages":[]}"#
        await model.restore(ids: ["x"])
        XCTAssertEqual(model.trashNotice, "The inbox is full. 3 stayed in Trash.")
    }

    // MARK: Selecting several

    private static let several = #"{"ok":true,"unacked":1,"messages":[{"id":"a","title":"One","body":"","createdAt":"2026-12-03T15:00:00Z","acked":true},{"id":"b","title":"Two","body":"","createdAt":"2026-12-03T14:00:00Z","acked":false},{"id":"c","title":"Three","body":"","createdAt":"2026-12-03T13:00:00Z","acked":true}],"trash":0}"#

    func testSelectionTakesAnyMessagesInAnyOrder() async {
        StubServer.bodies["/api/messages"] = Self.several
        await model.refresh()
        var selection = Selection()
        selection.start()
        selection.toggle("c")
        selection.toggle("a")
        selection.toggle("gone")
        XCTAssertEqual(selection.chosen(from: model.messages).map(\.id), ["a", "c"], "list order, only what is still there")
        selection.toggle("a")
        XCTAssertEqual(selection.chosen(from: model.messages).map(\.id), ["c"])
        selection.choose(model.messages)
        XCTAssertEqual(selection.chosen(from: model.messages).count, 3)
        selection.stop()
        XCTAssertTrue(selection.ids.isEmpty)
    }

    func testDeletingSelectedReadMessagesGoesStraightToTrash() async throws {
        StubServer.bodies["/api/messages"] = Self.several
        await model.refresh()
        let chosen = model.messages.filter { $0.id != "b" }
        XCTAssertNil(model.deleteSelected(chosen))
        try await waitForRequests(3)
        XCTAssertEqual(try sentIDs("/api/messages/clear"), ["a", "c"])
        XCTAssertEqual(model.undo?.text, "2 messages moved to Trash")
    }

    func testDeletingSelectedUnreadMessagesAsksFirst() async throws {
        StubServer.bodies["/api/messages"] = Self.several
        await model.refresh()
        let question = try XCTUnwrap(model.deleteSelected(model.messages.filter { $0.id != "c" }))
        XCTAssertEqual(question.title, "Warning: unread messages")
        XCTAssertEqual(question.message, "You haven't read 1 message. The 2 selected messages move to Trash. You can restore them for 30 days.")
        XCTAssertEqual(question.button, "Delete, including unread")
        XCTAssertEqual(StubServer.requests.count, 1, "nothing is deleted before the answer")
    }

    func testChosenMessagesAreNeverDeletedWithoutATrash() async {
        await model.refresh()
        XCTAssertNil(model.deleteSelected(model.messages))
        XCTAssertEqual(StubServer.requests.count, 1)
    }

    func testAVeryLongListIsSentInParts() async throws {
        StubServer.bodies["/api/trash/delete"] = #"{"ok":true}"#
        try await APIClient(settings: model.settings).deleteForever(ids: (0..<1201).map(String.init))
        let sizes = try StubServer.requests.map {
            (try XCTUnwrap(JSONSerialization.jsonObject(with: Data($0.body.utf8)) as? [String: Any])["ids"] as? [String])?.count
        }
        XCTAssertEqual(sizes, [500, 500, 201])
    }

    func testChecksAreKeptByDay() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let log = CheckLog(file: file)
        let noon = try XCTUnwrap(Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()))
        log.add(ok: true, at: noon.addingTimeInterval(-40 * 86400))
        log.add(ok: true, at: noon.addingTimeInterval(-86400))
        log.add(ok: true, at: noon)
        log.add(ok: false, at: noon.addingTimeInterval(20))
        let reread = CheckLog(file: file)
        XCTAssertEqual(reread.checks(on: noon).map(\.ok), [false, true], "newest first")
        XCTAssertEqual(reread.checks(on: noon.addingTimeInterval(-86400)).count, 1)
        XCTAssertEqual(reread.checks(on: noon.addingTimeInterval(-40 * 86400)).count, 0, "older than 30 days is dropped")
        reread.clear()
        XCTAssertEqual(CheckLog(file: file).checks(on: noon), [])
    }

    func testRefreshIsRecorded() async {
        await model.refresh()
        StubServer.status = 500
        await model.refresh()
        XCTAssertEqual(model.checks.checks(on: Date()).map(\.ok), [false, true])
    }

    func testTrafficLevels() {
        func level(_ state: String, _ count: Int?) -> Int {
            ServerInfo.Tunnel(mode: "quick", state: state, perMinute: count).traffic
        }
        XCTAssertEqual([level("up", nil), level("up", 0), level("up", 3), level("up", 10), level("up", 30)], [0, 0, 1, 2, 3])
        XCTAssertEqual([level("down", 50), level("starting", 50)], [0, 0])
    }

    func testTimeLeftInTheTrash() throws {
        var message = ServerMessage(id: "x", title: "t", body: "", createdAt: "", acked: true)
        message.deletedAt = "2026-12-03T12:00:00Z"
        let deleted = try XCTUnwrap(parseISODate("2026-12-03T12:00:00Z"))
        XCTAssertEqual(message.trashTimeLeft(now: deleted), "30 days left")
        XCTAssertEqual(message.trashTimeLeft(now: deleted.addingTimeInterval(29.5 * 86400)), "1 day left")
    }

    // MARK: Search and filter

    private func note(_ id: String, _ title: String, _ body: String = "", from source: String? = nil, read: Bool = false) -> ServerMessage {
        ServerMessage(id: id, title: title, body: body, createdAt: "", acked: read, source: source)
    }

    private var inbox: [ServerMessage] {
        [note("1", "Build finished", "All tests passed", from: "Mac - Builder"),
         note("2", "Backup failed", "Disk is full", from: "Linux - Backup", read: true),
         note("3", "Café order", from: "Mac - Builder", read: true),
         note("4", "No sender")]
    }

    private func found(_ filter: MessageFilter) -> [String] { filter.apply(inbox).map(\.id) }

    func testNoFilterShowsEverything() {
        XCTAssertFalse(MessageFilter().isOn)
        XCTAssertFalse(MessageFilter(text: "  \n ").isOn, "spaces alone are not a search")
        XCTAssertEqual(found(MessageFilter(text: "   ")), ["1", "2", "3", "4"])
    }

    func testSearchLooksAtTitleTextAndSender() {
        XCTAssertEqual(found(MessageFilter(text: "finished")), ["1"])
        XCTAssertEqual(found(MessageFilter(text: "disk")), ["2"])
        XCTAssertEqual(found(MessageFilter(text: "builder")), ["1", "3"])
        XCTAssertEqual(found(MessageFilter(text: "nothing like this")), [])
    }

    func testSearchIgnoresCapitalsAndAccentsAndNeedsEveryWord() {
        XCTAssertEqual(found(MessageFilter(text: "CAFE")), ["3"])
        XCTAssertEqual(found(MessageFilter(text: "passed  build")), ["1"], "any order, in different places")
        XCTAssertEqual(found(MessageFilter(text: "build full")), [])
    }

    func testFiltersCombine() {
        XCTAssertEqual(found(MessageFilter(unreadOnly: true)), ["1", "4"])
        XCTAssertEqual(found(MessageFilter(sender: "Mac - Builder")), ["1", "3"])
        XCTAssertEqual(found(MessageFilter(unreadOnly: true, sender: "Mac - Builder")), ["1"])
        XCTAssertEqual(found(MessageFilter(text: "order", unreadOnly: true, sender: "Mac - Builder")), [])
    }

    func testSenderMenuListsEachOnceAndKeepsTheChosenOne() {
        XCTAssertEqual(MessageFilter().senders(in: inbox), ["Linux - Backup", "Mac - Builder"])
        XCTAssertEqual(MessageFilter(sender: "Gone").senders(in: inbox), ["Gone", "Linux - Backup", "Mac - Builder"])
    }

    func testSelectionNeverReachesHiddenMessages() {
        var selection = Selection()
        selection.start()
        selection.choose(inbox)
        XCTAssertEqual(selection.chosen(from: MessageFilter(sender: "Mac - Builder").apply(inbox)).map(\.id), ["1", "3"])
    }

    func testClearingWhileFilteredTouchesOnlyWhatIsShown() async throws {
        StubServer.bodies["/api/messages"] = Self.several
        await model.refresh()
        let title = try XCTUnwrap(model.messages.first { $0.id == "c" }).title
        let prepared = await model.prepareClear(matching: MessageFilter(text: title))
        let request = try XCTUnwrap(prepared)
        XCTAssertEqual(request.ids, ["c"])
        XCTAssertEqual(request.title, "Clear the messages shown?")
        XCTAssertEqual(request.message, "The message shown moves to Trash. You can restore it for 30 days.")
        XCTAssertEqual(request.button, "Clear shown")
    }

    func testClearingUnreadShownMessagesWarns() {
        let request = ClearRequest(ids: ["1", "4"], unread: 2, shownOnly: true)
        XCTAssertEqual(request.title, "Warning: unread messages")
        XCTAssertEqual(request.message, "You haven't read 2 messages. The 2 messages shown move to Trash. You can restore them for 30 days.")
        XCTAssertEqual(request.button, "Clear shown, including unread")
    }

    func testNothingToClearWhenNothingMatchesOrThereIsNoTrash() async {
        await model.refresh()
        let unmatched = await model.prepareClear(matching: MessageFilter(text: "zzz"))
        XCTAssertNil(unmatched)
        let withoutTrash = await model.prepareClear(matching: MessageFilter(text: "Done"))
        XCTAssertNil(withoutTrash, "an old server is never asked to clear part of the list")
    }
}
