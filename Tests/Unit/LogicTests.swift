import XCTest
import SwiftUI
import Security
@testable import SINotify

// Addresses, links, dates, error wording and display choices.
final class AddressTests: XCTestCase {
    func testAddressWithoutSchemeIsSecureUnlessChosen() {
        XCTAssertEqual(serverAddress("example.com")?.absoluteString, "https://example.com")
        XCTAssertEqual(serverAddress("  192.168.1.5:8787 ", defaultScheme: "http")?.absoluteString, "http://192.168.1.5:8787")
        XCTAssertEqual(serverAddress("http://example.com")?.absoluteString, "http://example.com")
    }

    func testOtherProtocolsAndEmptyAddressesAreRefused() {
        for bad in ["", "   ", "ftp://example.com", "file:///etc/hosts", "https://"] {
            XCTAssertNil(serverAddress(bad), bad)
        }
        XCTAssertNil(serverAddress("javascript:alert(1)"))
    }

    func testSwitchingSchemeKeepsTheRest() {
        let url = URL(string: "https://example.com:8443/base")!
        XCTAssertEqual(withScheme("http", url).absoluteString, "http://example.com:8443/base")
        XCTAssertTrue(isUnsecure(withScheme("http", url)))
        XCTAssertFalse(isUnsecure(url))
        XCTAssertFalse(isUnsecure(URL(string: "HTTPS://example.com")!))
    }

    func testSettingsAreKeptInTheKeychain() {
        let before = Settings.load()
        defer { if let before { before.save() } else { Settings.clear() } }
        Settings(serverURL: URL(string: "https://unit.test")!, pairCode: "unit-code").save()
        XCTAssertEqual(Settings.load()?.serverURL.absoluteString, "https://unit.test")
        XCTAssertEqual(Settings.load()?.pairCode, "unit-code")
        Settings.clear()
        XCTAssertNil(Settings.load())
    }
}

// The weaknesses found in the 2026-12-04 security review.
final class SecurityTests: XCTestCase {
    private let account = "pairCode"

    private func accessibility() -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "local.sinotify",
                                    kSecAttrAccount as String: account, kSecReturnAttributes as String: true]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return (result as? [String: Any])?[kSecAttrAccessible as String] as? String
    }

    func testThePairingCodeStaysOnThisDevice() {
        let before = Settings.load()
        defer { if let before { before.save() } else { Settings.clear() } }
        Settings(serverURL: URL(string: "https://unit.test")!, pairCode: "unit-code").save()
        XCTAssertEqual(accessibility(), kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }

    func testACodeSavedByAnEarlierVersionIsMovedToThisDeviceOnly() {
        let before = Settings.load()
        defer { if let before { before.save() } else { Settings.clear() } }
        Settings(serverURL: URL(string: "https://unit.test")!, pairCode: "unit-code").save()
        let item: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "local.sinotify",
                                   kSecAttrAccount as String: account]
        let old: [String: Any] = [kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        XCTAssertEqual(SecItemUpdate(item as CFDictionary, old as CFDictionary), errSecSuccess)
        XCTAssertEqual(Settings.load()?.pairCode, "unit-code")
        XCTAssertEqual(accessibility(), kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }

    // A redirect could carry the pairing code to another address, so none is followed.
    func testThePairingCodeIsNeverSentOnByARedirect() async {
        URLProtocol.registerClass(StubServer.self)
        defer { URLProtocol.unregisterClass(StubServer.self); StubServer.reset() }
        StubServer.reset()
        StubServer.hosts = ["elsewhere.test"]
        StubServer.redirect = URL(string: "https://elsewhere.test/api/messages")
        let client = APIClient(settings: Settings(serverURL: URL(string: "https://stub.test")!, pairCode: "unit-code"))
        _ = try? await client.fetchMessages()
        XCTAssertEqual(StubServer.requests.count, 1, "the redirect was followed")
        XCTAssertEqual(StubServer.requests.first?.path, "/api/messages")
    }
}

final class LinkTests: XCTestCase {
    private func links(_ body: String) -> [String] {
        linkedText(body).runs.compactMap { $0.link?.absoluteString }
    }

    func testEveryProtocolIsALink() {
        for link in ["https://example.com/a?b=1", "http://192.168.1.5:8787", "ftp://example.com/file",
                     "ssh://user@host", "myapp://open/thing", "tel:+15550100", "sms:+15550100",
                     "mailto:someone@example.com", "magnet:?xt=urn:btih:abc"] {
            XCTAssertEqual(links("Open \(link) now"), [link], link)
        }
    }

    func testBareWebAndEmailAddresses() {
        XCTAssertEqual(links("see www.example.com"), ["http://www.example.com"])
        XCTAssertEqual(links("write someone@example.com"), ["mailto:someone@example.com"])
    }

    func testSentencePunctuationStaysOutside() {
        XCTAssertEqual(links("Done (see ftp://example.com/log)."), ["ftp://example.com/log"])
        XCTAssertEqual(links("Report: https://example.com/r."), ["https://example.com/r"])
    }

    func testSeveralLinksAndPlainText() {
        XCTAssertEqual(links("https://a.example and https://b.example"), ["https://a.example", "https://b.example"])
        XCTAssertEqual(links("Build finished: 3 passed, 0 failed."), [])
        XCTAssertEqual(String(linkedText("keep every character https://a.example !").characters),
                       "keep every character https://a.example !")
    }
}

final class ModelTests: XCTestCase {
    func testDatesWithAndWithoutFractions() {
        XCTAssertNotNil(parseISODate("2026-12-03T15:00:00Z"))
        XCTAssertNotNil(parseISODate("2026-12-03T15:00:00.123Z"))
        XCTAssertNil(parseISODate("yesterday"))
        let message = ServerMessage(id: "1", title: "t", body: "", createdAt: "yesterday", acked: false)
        XCTAssertEqual(message.displayDate, "yesterday")
    }

    func testRepliesFromOlderServersStillRead() throws {
        let json = #"{"ok":true,"unacked":1,"messages":[{"id":"1","title":"t","body":"b","createdAt":"2026-12-03T15:00:00Z","acked":false}]}"#
        let reply = try JSONDecoder().decode(MessagesResponse.self, from: Data(json.utf8))
        XCTAssertNil(reply.connections)
        XCTAssertNil(reply.messages[0].source)
        XCTAssertNil(reply.messages[0].secure)
    }

    func testErrorsSayWhatToDo() {
        XCTAssertTrue(connectionProblem(URLError(.secureConnectionFailed)).contains("TLS error"))
        XCTAssertTrue(connectionProblem(URLError(.serverCertificateUntrusted)).contains("certificate"))
        XCTAssertTrue(connectionProblem(APIError.http(403)).contains("5 hours"))
        XCTAssertTrue(connectionProblem(APIError.blocked(seconds: 18000)).contains("blocks this address until"))
        XCTAssertEqual(connectionProblem(APIError.http(500)), "Server returned HTTP 500.")
    }
}

final class DisplayTests: XCTestCase {
    func testDarkUnlessChosenOtherwise() {
        XCTAssertEqual(Appearance.dark.colorScheme, .dark)
        XCTAssertEqual(Appearance.light.colorScheme, .light)
        XCTAssertNil(Appearance.system.colorScheme)
    }

    func testStatusHasWordsAndShapeNotOnlyColor() {
        let states = ["ok", "working", "waiting", "error"].map { StatusStyle(status: $0, colorBlind: false) }
        XCTAssertEqual(states.map(\.label), ["OK", "Working", "Waiting", "Error"])
        XCTAssertEqual(Set(states.map(\.symbol)).count, 4)
        XCTAssertNotEqual(StatusStyle(status: "error", colorBlind: true).color, StatusStyle(status: "error", colorBlind: false).color)
        XCTAssertEqual(StatusStyle(status: "unheard-of", colorBlind: false).label, "OK")
    }

    func testTextSizes() {
        XCTAssertEqual(TextSize.system.range, .xSmall ... .accessibility5)
        XCTAssertEqual(TextSize.largest.range, .accessibility5 ... .accessibility5)
        XCTAssertEqual(TextSize.allCases.count, 7)
    }

    func testResetCoversEveryDisplayChoice() {
        XCTAssertEqual(Set(Pref.all), [Pref.textSize, Pref.fontStyle, Pref.boldText, Pref.accent, Pref.highContrast,
                                       Pref.statusSymbols, Pref.colorBlind, Pref.reduceMotion, Appearance.key])
        XCTAssertTrue(OfflineAfter.choices.map(\.0).contains(OfflineAfter.standard))
    }
}
