import XCTest
@testable import SuperIntelligentPush

// Answers requests to stub.test, so these tests need no server.
final class StubServer: URLProtocol {
    static var status = 200
    static var headers: [String: String] = [:]
    static var failure: URLError.Code?
    static var bodies: [String: String] = [:]  // Answers for particular paths.
    static var hosts: Set<String> = []         // Other names it answers to, besides stub.test.
    static var proofKey: Finder?               // Signs /api/hello with this.
    static var requests: [(path: String, code: String?, body: String)] = []

    static func reset() {
        status = 200
        headers = [:]
        failure = nil
        bodies = [:]
        hosts = []
        proofKey = nil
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
        model = AppModel(settings: Settings(serverURL: URL(string: "https://stub.test")!, pairCode: "code-1"), finder: nil)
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

    func testClearAllAsksTheServerThenReloads() async throws {
        model.clearMessages()
        for _ in 0..<100 where StubServer.requests.count < 2 {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(StubServer.requests.map(\.path), ["/api/messages/clear", "/api/messages"])
        XCTAssertTrue(StubServer.requests[0].body.contains("code-1"))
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
}
