import CryptoKit
import XCTest
@testable import SuperIntelligentPush

// The address finder: what it believes, and when it looks.
@MainActor
final class FinderTests: XCTestCase {
    private let key = Data(repeating: 7, count: 32)
    private var finder: Finder { Finder(mailbox: URL(string: "https://stub.test/box")!, key: key) }

    override func setUp() async throws {
        StubServer.reset()
        URLProtocol.registerClass(StubServer.self)
    }

    override func tearDown() async throws {
        URLProtocol.unregisterClass(StubServer.self)
        Finder.clear()
    }

    private func sealed(_ address: String, at: Int, with other: Data? = nil) throws -> String {
        let plain = Data("{\"url\":\"\(address)\",\"at\":\(at)}".utf8)
        return try XCTUnwrap(AES.GCM.seal(plain, using: SymmetricKey(data: other ?? key)).combined).base64EncodedString()
    }

    private func post(_ messages: [String]) {
        StubServer.bodies["/box/json"] = messages.map { "{\"event\":\"message\",\"message\":\"\($0)\"}" }.joined(separator: "\n")
    }

    private func answerProof(as signer: Finder) {
        // The nonce is new each time, so answer after seeing it.
        StubServer.proofKey = signer
    }

    func testOnlyTheServersKeyCanWriteAnAddress() async throws {
        post([try sealed("https://old.stub.test", at: 1), try sealed("https://new.stub.test", at: 3),
              try sealed("https://forged.stub.test", at: 9, with: Data(repeating: 1, count: 32)), "not base64"])
        let latest = await finder.latestAddress()
        XCTAssertEqual(latest?.absoluteString, "https://new.stub.test")
        XCTAssertNil(finder.open("AAAA"))
    }

    func testAnAddressMustProveItIsTheServer() async throws {
        post([try sealed("https://moved.stub.test", at: 1)])
        StubServer.hosts = ["moved.stub.test"]
        answerProof(as: Finder(mailbox: finder.mailbox, key: Data(repeating: 1, count: 32)))
        let impostor = await finder.findServer(insteadOf: URL(string: "https://stub.test")!)
        XCTAssertNil(impostor)
        answerProof(as: finder)
        let found = await finder.findServer(insteadOf: URL(string: "https://stub.test")!)
        XCTAssertEqual(found?.absoluteString, "https://moved.stub.test")
        XCTAssertFalse(StubServer.requests.contains { $0.code != nil || $0.body.contains("pairCode") }, "the code is never sent while searching")
    }

    func testNeverFromSecureToUnsecured() async throws {
        post([try sealed("http://moved.stub.test", at: 1)])
        StubServer.hosts = ["moved.stub.test"]
        answerProof(as: finder)
        let found = await finder.findServer(insteadOf: URL(string: "https://stub.test")!)
        XCTAssertNil(found)
    }

    func testLooksWhenThereIsNoAnswerButNotWhenRefused() async throws {
        let settings = Settings(serverURL: URL(string: "https://stub.test")!, pairCode: "code-1")
        StubServer.status = 403
        let refused = AppModel(settings: settings, finder: finder)
        await refused.refresh()
        XCTAssertEqual(StubServer.requests.map(\.path), ["/api/messages"])

        StubServer.reset()
        StubServer.status = 530  // What a tunnel that is gone answers.
        let lost = AppModel(settings: settings, finder: finder)
        await lost.refresh()
        await lost.refresh()
        XCTAssertEqual(StubServer.requests.filter { $0.path == "/box/json" }.count, 1, "at most once a minute")
    }

    func testKeyIsKeptAndForgottenWithTheServer() {
        finder.save()
        XCTAssertEqual(Finder.load(), finder)
        let before = Settings.load()
        Settings.clear()
        XCTAssertNil(Finder.load())
        before?.save()
    }

    func testTunnelHealthReadsPlainly() throws {
        let json = #"{"name":"studio","keepsAwake":true,"tunnel":{"mode":"quick","state":"up","checkedAt":null},"finder":{"enabled":false,"available":true}}"#
        let info = try JSONDecoder().decode(ServerInfo.self, from: Data(json.utf8))
        XCTAssertEqual(info.tunnelText, "Up")
    }

    // Against the real server code: node posts the address, Swift reads it and follows.
    func testFollowsARealServerToItsAddress() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let address = env["SI_TEST_URL"], let code = env["SI_TEST_PAIR"], let url = URL(string: address) else {
            throw XCTSkip("Run these with: python3 scripts/test.py")
        }
        URLProtocol.unregisterClass(StubServer.self)
        let real = Settings(serverURL: url, pairCode: code)
        let reply = try await APIClient(settings: real).finder(enabled: true)
        let finder = try XCTUnwrap(reply.finder)
        let lost = AppModel(settings: Settings(serverURL: URL(string: "http://127.0.0.1:1")!, pairCode: code), finder: finder)
        var moved: URL?
        lost.onMoved = { moved = $0 }
        await lost.refresh()
        XCTAssertEqual(moved, url)
        _ = try await APIClient(settings: real).finder(enabled: false)
    }
}
