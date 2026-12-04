import XCTest

// Drives the app on the test simulator against throwaway servers.
// scripts/test.py starts the servers and passes their addresses; without them these tests are skipped,
// so running tests from Xcode never touches a real server or your own settings.
final class SINotifyScreenTests: XCTestCase {
    private var app: XCUIApplication!
    private var server = ""
    private var lockServer = ""
    private var pairCode = ""
    private var token = ""
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        guard let main = env["SI_TEST_URL"], let lock = env["SI_TEST_LOCK_URL"],
              let code = env["SI_TEST_PAIR"], let notify = env["SI_TEST_TOKEN"] else {
            throw XCTSkip("Run these with: python3 scripts/test.py")
        }
        (server, lockServer, pairCode, token) = (main, lock, code, notify)
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        forgetServerIfSet()
    }

    // MARK: Setup and connection security

    func testSetupScreenExplainsAndChecksInput() {
        XCTAssertTrue(app.staticTexts["SI Notify"].exists)
        XCTAssertTrue(app.buttons["Secure (https)"].isSelected, "secure by default")
        app.buttons["Connect"].tap()
        XCTAssertTrue(app.staticTexts["Enter a server address that uses http or https."].waitForExistence(timeout: 5))
        type("example.com", into: app.textFields["Server address"])
        app.buttons["Connect"].tap()
        XCTAssertTrue(app.staticTexts["Enter the pairing code."].waitForExistence(timeout: 5))
        scrollTo(containing("Notifications: asked only when"))
        scrollTo(containing("Local network: asked only if"))
    }

    func testUnsecureConnectionNeedsConnectAnyway() {
        fillSetup(server, code: pairCode)
        XCTAssertTrue(app.buttons["Unsecured (http)"].isSelected, "a typed http:// moves the choice")
        XCTAssertTrue(containing("not secure and can't be trusted").exists)
        app.buttons["Connect"].tap()
        let alert = app.alerts["Unsecure connection"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(app.textFields["Server address"].exists)
        app.buttons["Connect"].tap()
        alert.buttons["Connect anyway"].tap()
        dismissSavePassword()
        XCTAssertTrue(app.staticTexts["SI Notify"].waitForExistence(timeout: 10))
        scrollTo(app.staticTexts["Connected"])
        XCTAssertTrue(containing("Not secure. This connection can't be trusted.").exists)
    }

    // MARK: Chinese

    func testTheAppWorksInSimplifiedChinese() throws {
        let title = "构建完成 " + unique()
        try post("/api/notify", ["title": title, "body": "所有检查都通过了", "source": "电脑 - 小明"])
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        type(server, into: app.textFields["服务器地址"])
        type(pairCode, into: app.secureTextFields["配对码"])
        app.buttons["连接"].tap()
        app.alerts["不安全的连接"].buttons["仍要连接"].tap()
        for later in ["以后", "Not Now"] {
            let button = springboard.buttons[later].exists ? springboard.buttons[later] : app.buttons[later]
            if button.waitForExistence(timeout: 5) { button.tap(); break }
        }
        for tab in ["首页", "消息", "设置"] {
            XCTAssertTrue(app.tabBars.buttons[tab].waitForExistence(timeout: 10), tab)
        }
        app.tabBars.buttons["消息"].tap()
        XCTAssertTrue(app.buttons["全部清除"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["全部确认"].exists)
        for place in ["消息", "归档", "废纸篓"] { XCTAssertTrue(app.segmentedControls.buttons[place].exists, place) }
        XCTAssertTrue(containing(title).waitForExistence(timeout: 10), "what the sender wrote is shown as sent")
        // Return puts the keyboard away; while it is up it covers the tabs.
        type("检查\n", into: app.textFields["搜索消息"])
        XCTAssertTrue(containing(title).waitForExistence(timeout: 5))
        openTab("设置")
        scrollTo(app.buttons["关于"])
        app.buttons["关于"].tap()
        scrollTo(containing("没有广告"))
    }

    // MARK: Home and Messages

    func testBubblesUnreadBoxAndAcknowledge() throws {
        try post("/api/notify", ["title": "Bubble check", "body": "all passed", "source": "Mac - Tester", "status": "waiting"])
        connect()
        XCTAssertTrue(containing("Mac - Tester").waitForExistence(timeout: 10))
        XCTAssertTrue(containing("Waiting").exists)
        let unread = app.buttons.matching(NSPredicate(format: "label CONTAINS 'unread'")).firstMatch
        unread.tap()
        XCTAssertTrue(app.navigationBars["Messages"].waitForExistence(timeout: 5), "the unread box opens Messages")
        XCTAssertTrue(app.staticTexts["Bubble check"].waitForExistence(timeout: 5))
        let all = app.buttons["Acknowledge all"]
        XCTAssertTrue(all.isEnabled)
        all.tap()
        wait(for: all, toSatisfy: "enabled == false")
    }

    func testSwipeAcknowledgesOneMessage() throws {
        connect()
        openTab("Messages")
        let all = app.buttons["Acknowledge all"]
        if all.waitForExistence(timeout: 5), all.isEnabled { all.tap(); wait(for: all, toSatisfy: "enabled == false") }
        try post("/api/notify", ["title": "Swipe me"])
        pullToRefresh()
        let title = app.staticTexts["Swipe me"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.swipeRight()
        let acknowledge = app.buttons["Acknowledge"]
        if acknowledge.waitForExistence(timeout: 3) { acknowledge.tap() }
        wait(for: all, toSatisfy: "enabled == false")
    }

    func testClearAllAsksFirstAndEmptiesTheList() throws {
        try post("/api/notify", ["title": "Clear me"])
        connect()
        openTab("Messages")
        let title = app.staticTexts["Clear me"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        let clear = app.buttons["Clear all"].firstMatch
        XCTAssertTrue(app.buttons["Acknowledge all"].exists, "both buttons are at the top")
        // Unread: a warning.
        clear.tap()
        let warning = app.alerts["Warning: unread messages"]
        XCTAssertTrue(warning.waitForExistence(timeout: 10))
        XCTAssertTrue(warning.staticTexts.matching(NSPredicate(format: "label CONTAINS \"haven't read\"")).firstMatch.exists)
        warning.buttons["Cancel"].tap()
        XCTAssertTrue(title.exists)
        // All read: the ordinary question.
        app.buttons["Acknowledge all"].firstMatch.tap()
        wait(for: app.buttons["Acknowledge all"].firstMatch, toSatisfy: "enabled == false")
        clear.tap()
        let alert = app.alerts["Clear all messages?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["Clear all"].tap()
        XCTAssertTrue(app.staticTexts["No messages."].waitForExistence(timeout: 10))
        wait(for: clear, toSatisfy: "enabled == false")
    }

    func testDeleteUndoRestoreAndDeleteForever() throws {
        try post("/api/notify", ["title": "Bring me back"])
        connect()
        openTab("Messages")
        let title = app.staticTexts["Bring me back"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))

        // Swipe to delete, then take it back.
        title.swipeLeft()
        let delete = app.buttons["Delete"]
        if delete.waitForExistence(timeout: 3) { delete.tap() }
        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10))

        // Clear all, then restore from the trash.
        app.buttons["Clear all"].firstMatch.tap()
        app.alerts["Warning: unread messages"].buttons["Clear all, including unread"].tap()
        XCTAssertTrue(app.staticTexts["No messages."].waitForExistence(timeout: 10))
        showPlace("Trash")
        XCTAssertTrue(app.navigationBars["Trash"].waitForExistence(timeout: 5))
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertTrue(containing("days left").exists)
        attach("Trash")
        let restoreAll = app.buttons["Restore all"]
        restoreAll.tap()
        XCTAssertTrue(app.staticTexts["Trash is empty."].waitForExistence(timeout: 10))
        showPlace("Messages")
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        attach("Messages")

        // Delete forever warns first.
        title.swipeLeft()
        if delete.waitForExistence(timeout: 3) { delete.tap() }
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        attach("Undo")
        showPlace("Trash")
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        let forever = app.buttons["Delete forever"].firstMatch
        scrollTo(forever)
        forever.tap()
        let alert = app.alerts["Delete forever?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["Delete 1 message forever? This cannot be undone."].exists)
        attach("Delete forever")
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(title.exists)
        app.buttons["Empty Trash"].tap()
        alert.buttons["Delete forever"].tap()
        XCTAssertTrue(app.staticTexts["Trash is empty."].waitForExistence(timeout: 10))
        XCTAssertFalse(title.exists)
    }

    func testSelectingSeveralMessages() throws {
        for name in ["Pick one", "Skip this", "Pick two"] { try post("/api/notify", ["title": name]) }
        connect()
        openTab("Messages")
        let first = app.staticTexts["Pick one"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        func row(_ title: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        }
        let count = app.staticTexts.matching(identifier: "selected").firstMatch

        // Two that are not next to each other.
        app.navigationBars["Messages"].buttons["Select"].tap()
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        XCTAssertFalse(bar("Delete").isEnabled, "nothing chosen yet")
        row("Pick one").tap()
        row("Pick two").tap()
        wait(for: count, toSatisfy: "label == '2 selected'")
        XCTAssertTrue(row("Pick one").isSelected)
        XCTAssertFalse(row("Skip this").isSelected)
        attach("Two selected")

        // Unread ones are asked about first.
        bar("Delete").tap()
        let warning = app.alerts["Warning: unread messages"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        warning.buttons["Delete, including unread"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Skip this"].exists)
        wait(for: first, toSatisfy: "exists == false")

        // Both are in the Trash; take them back together.
        showPlace("Trash")
        XCTAssertTrue(app.navigationBars["Trash"].waitForExistence(timeout: 5))
        app.navigationBars["Trash"].buttons["Select"].tap()
        row("Pick one").tap()
        row("Pick two").tap()
        wait(for: count, toSatisfy: "label == '2 selected'")
        bar("Restore").tap()
        wait(for: row("Pick one"), toSatisfy: "exists == false")
        showPlace("Messages")
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Pick two"].exists)
    }

    func testSearchAndFilterMessages() throws {
        // Names of its own, so messages left by earlier runs on the same server don't count.
        let tag = String(UUID().uuidString.prefix(6)).lowercased()
        let zebraTitle = "Zebra \(tag)", yakTitle = "Yak \(tag)", yakSender = "Mac - Yak \(tag)"
        try post("/api/notify", ["title": zebraTitle, "source": "Linux - Zed \(tag)"])
        try post("/api/notify", ["title": yakTitle, "source": yakSender])
        connect()
        openTab("Messages")
        let zebra = app.staticTexts[zebraTitle].firstMatch
        let yak = app.staticTexts[yakTitle].firstMatch
        XCTAssertTrue(zebra.waitForExistence(timeout: 10))
        let search = app.textFields["Search messages"]
        let showing = app.staticTexts.matching(identifier: "showing").firstMatch

        // Search.
        type("zebra \(tag)\n", into: search)
        wait(for: yak, toSatisfy: "exists == false")
        XCTAssertTrue(zebra.exists)
        XCTAssertTrue(showing.label.hasPrefix("Showing 1 of "))
        XCTAssertTrue(app.buttons["Acknowledge shown"].exists)
        attach("Search")
        app.buttons["Clear search"].tap()
        XCTAssertTrue(yak.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Acknowledge all"].exists)

        type("nothing like this\n", into: search)
        XCTAssertTrue(app.staticTexts["No messages match."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Clear shown"].isEnabled)
        app.buttons["Clear filters"].tap()
        XCTAssertTrue(zebra.waitForExistence(timeout: 5))

        // Filter by sender.
        app.buttons["Filter"].tap()
        app.buttons[yakSender].tap()
        wait(for: zebra, toSatisfy: "exists == false")
        XCTAssertTrue(yak.exists)
        XCTAssertEqual(app.buttons["Filter"].value as? String, "On")
        attach("Filtered by sender")

        // Select all takes only what is shown.
        app.navigationBars["Messages"].buttons["Select"].tap()
        app.buttons["Select all"].tap()
        wait(for: app.staticTexts.matching(identifier: "selected").firstMatch, toSatisfy: "label == '1 selected'")
        app.navigationBars.buttons["Cancel"].tap()
        wait(for: app.buttons["Select all"], toSatisfy: "exists == false")

        // Unread only.
        app.buttons["Acknowledge shown"].tap()
        wait(for: app.buttons["Acknowledge shown"], toSatisfy: "enabled == false")
        app.buttons["Filter"].tap()
        app.buttons["Unread only"].tap()
        XCTAssertTrue(app.staticTexts["No messages match."].waitForExistence(timeout: 5))
        app.buttons["Clear filters"].tap()

        // Clear shown leaves the rest.
        type("yak \(tag)\n", into: search)
        app.buttons["Clear shown"].tap()
        let alert = app.alerts["Clear the messages shown?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["Clear shown"].tap()
        XCTAssertTrue(app.staticTexts["No messages match."].waitForExistence(timeout: 10))
        app.buttons["Clear filters"].tap()
        XCTAssertTrue(zebra.waitForExistence(timeout: 10))
        XCTAssertFalse(yak.exists)
    }

    func testHoldToSelectThenCopySwitchAndShare() throws {
        let tag = unique(), held = "Held \(tag)", other = "Other \(tag)"
        try post("/api/notify", ["title": held, "body": "all passed"])
        try post("/api/notify", ["title": other])
        connect()
        openTab("Messages")
        let title = app.staticTexts[held].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        let count = app.staticTexts.matching(identifier: "selected").firstMatch

        // Holding starts choosing, with that message chosen.
        title.press(forDuration: 1.0)
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        XCTAssertEqual(count.label, "1 selected")
        XCTAssertTrue(row(held).isSelected)
        XCTAssertFalse(row(other).isSelected)
        attach("Held")

        // Unticking the last one ends it.
        row(held).tap()
        wait(for: count, toSatisfy: "exists == false")

        // Copy says so and ends choosing.
        title.press(forDuration: 1.0)
        row(other).tap()
        bar("Copy").tap()
        XCTAssertTrue(app.staticTexts["Copied 2 messages"].waitForExistence(timeout: 3))
        wait(for: count, toSatisfy: "exists == false")

        // Changing place drops the choice.
        title.press(forDuration: 1.0)
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        showPlace("Trash")
        XCTAssertFalse(count.exists)
        showPlace("Messages")
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertFalse(count.exists)

        // Share opens the system's share sheet.
        title.press(forDuration: 1.0)
        bar("Share").tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 15))
        attach("Share sheet")
    }

    // A row in selection mode is a button holding the whole message.
    private func row(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
    }

    private func unique() -> String { String(UUID().uuidString.prefix(6)).lowercased() }

    func testPinnedMessagesStayThroughClearAll() throws {
        let tag = unique(), keep = "Keep \(tag)", drop = "Drop \(tag)"
        try post("/api/notify", ["title": keep])
        try post("/api/notify", ["title": drop])
        connect()
        openTab("Messages")
        let kept = app.staticTexts[keep].firstMatch
        XCTAssertTrue(kept.waitForExistence(timeout: 10))

        // Every action is behind the button beside the message.
        app.cells.containing(.staticText, identifier: keep).buttons["More actions"].tap()
        app.buttons["Pin message"].tap()
        XCTAssertTrue(app.images["Pinned"].firstMatch.waitForExistence(timeout: 10))
        attach("Pinned")

        app.buttons["Clear all"].firstMatch.tap()
        let warning = app.alerts["Warning: unread messages"]
        XCTAssertTrue(warning.waitForExistence(timeout: 10))
        XCTAssertTrue(warning.staticTexts.matching(NSPredicate(format: "label CONTAINS 'pinned message stays'")).firstMatch.exists)
        warning.buttons["Clear all, including unread"].tap()
        wait(for: app.staticTexts[drop].firstMatch, toSatisfy: "exists == false")
        XCTAssertTrue(kept.exists)
        XCTAssertFalse(app.buttons["Clear all"].firstMatch.isEnabled, "only the pin is left")

        // Deleting the pinned one on purpose asks first.
        app.navigationBars["Messages"].buttons["Select"].tap()
        row(keep).tap()
        bar("Delete").tap()
        let asked = app.alerts.firstMatch
        XCTAssertTrue(asked.waitForExistence(timeout: 5))
        XCTAssertTrue(asked.staticTexts.matching(NSPredicate(format: "label CONTAINS 'pinned'")).firstMatch.exists)
        asked.buttons["Cancel"].tap()
        XCTAssertTrue(row(keep).exists)

        // Unpin from the selection bar.
        bar("Unpin").tap()
        wait(for: app.images["Pinned"].firstMatch, toSatisfy: "exists == false")
    }

    func testArchiveThenSearchArchiveAndTrash() throws {
        let tag = unique(), one = "First \(tag)", two = "Second \(tag)"
        try post("/api/notify", ["title": one])
        try post("/api/notify", ["title": two])
        connect()
        openTab("Messages")
        XCTAssertTrue(app.staticTexts[one].firstMatch.waitForExistence(timeout: 10))

        // Archive two at once, take it back, archive again.
        func archiveBoth() {
            app.navigationBars["Messages"].buttons["Select"].tap()
            row(one).tap()
            row(two).tap()
            bar("Archive").tap()
            wait(for: app.staticTexts[one].firstMatch, toSatisfy: "exists == false")
        }
        archiveBoth()
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts[one].firstMatch.waitForExistence(timeout: 10))
        archiveBoth()

        showPlace("Archive")
        XCTAssertTrue(app.navigationBars["Archive"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[one].firstMatch.waitForExistence(timeout: 10))
        attach("Archive")
        type("second \(tag)\n", into: app.textFields["Search messages"])
        wait(for: app.staticTexts[one].firstMatch, toSatisfy: "exists == false")
        app.buttons["Delete shown"].tap()
        let toTrash = app.alerts["Move to Trash?"]
        XCTAssertTrue(toTrash.waitForExistence(timeout: 5))
        toTrash.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["No messages match."].waitForExistence(timeout: 10))
        app.buttons["Clear filters"].tap()
        XCTAssertTrue(app.staticTexts[one].firstMatch.waitForExistence(timeout: 5), "the hidden one was left alone")

        // In the Trash, delete only what the search shows.
        showPlace("Trash")
        XCTAssertTrue(app.navigationBars["Trash"].waitForExistence(timeout: 5))
        type("second \(tag)\n", into: app.textFields["Search messages"])
        XCTAssertTrue(app.staticTexts[two].firstMatch.waitForExistence(timeout: 10))
        attach("Trash search")
        app.buttons["Delete shown forever"].tap()
        let forever = app.alerts["Delete forever?"]
        XCTAssertTrue(forever.waitForExistence(timeout: 5))
        XCTAssertTrue(forever.staticTexts["Delete 1 message forever? This cannot be undone."].exists)
        forever.buttons["Delete forever"].tap()
        // The Trash may now be empty, or hold other messages that the search hides.
        wait(for: app.staticTexts[two].firstMatch, toSatisfy: "exists == false")
    }

    func testMuteASenderAndSetQuietHours() throws {
        let tag = unique(), sender = "Linux - Loud \(tag)", title = "Hush \(tag)"
        try post("/api/status", ["source": sender])
        connect()
        openTab("Settings")
        scrollTo(app.buttons["Mute & quiet hours"])
        app.buttons["Mute & quiet hours"].tap()
        let mute = app.switches[sender]
        scrollTo(mute)
        mute.switches.firstMatch.tap()
        wait(for: mute, toSatisfy: "value == '1'")
        attach("Muted")

        try post("/api/notify", ["title": title, "source": sender])
        openTab("Messages")
        pullToRefresh()
        XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 10), "muted messages still arrive")
        XCTAssertTrue(containing("Silent: muted sender").waitForExistence(timeout: 5))

        openTab("Settings")
        if !app.switches["Quiet hours"].exists {
            scrollTo(app.buttons["Mute & quiet hours"])
            app.buttons["Mute & quiet hours"].tap()
        }
        let quiet = app.switches["Quiet hours"]
        XCTAssertTrue(quiet.waitForExistence(timeout: 5))
        let save = app.buttons["Save quiet hours"]
        XCTAssertFalse(save.isEnabled, "nothing changed yet")
        quiet.switches.firstMatch.tap()
        XCTAssertTrue(app.datePickers.firstMatch.waitForExistence(timeout: 5))
        save.tap()
        wait(for: save, toSatisfy: "enabled == false")
        attach("Quiet hours")
        // Leave the shared test server as it was.
        quiet.switches.firstMatch.tap()
        save.tap()
        wait(for: save, toSatisfy: "enabled == false")
    }

    func testSettingsOffersFeedback() {
        connect()
        openTab("Settings")
        scrollTo(app.buttons["Report a bug"])
        scrollTo(app.buttons["Request a feature"])
        scrollTo(containing("Only the app and iOS versions"))
    }

    func testEveryTitleIsCentered() {
        connect()
        func centered(_ name: String, _ shot: String) {
            let title = app.staticTexts.matching(identifier: "title").matching(NSPredicate(format: "label == %@", name)).firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 5), name)
            XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 2, name)
            attach(shot)
        }
        centered("SI Notify", "Home")
        openTab("Messages")
        centered("Messages", "Messages empty")
        showPlace("Trash")
        centered("Trash", "Trash empty")
        openTab("Settings")
        centered("Settings", "Settings")
        app.buttons["Display & Accessibility"].tap()
        centered("Display", "Display")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        scrollTo(app.buttons["About"])
        app.buttons["About"].tap()
        centered("About", "About")
    }

    func testLinkInAMessageOpensStraightAway() throws {
        try post("/api/notify", ["title": "Link check", "body": "\(server)/api/health"])
        connect()
        openTab("Messages")
        let link = app.links.matching(NSPredicate(format: "label CONTAINS '/api/health'")).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 30), "no approval step before opening")
        app.activate()
    }

    func testScrolledHomeStaysClearOfTheClock() throws {
        for number in 1...6 { try post("/api/status", ["source": "Linux - Tool \(number)"]) }
        connect()
        XCTAssertTrue(containing("Linux - Tool 6").waitForExistence(timeout: 10))
        // A short drag puts the title where the clock is.
        drag(from: 0.7, to: 0.6)
        sleep(2)
        // Between the clock and the battery, above the title's own area, nothing but background may show.
        XCTAssertTrue(isPlain(XCUIScreen.main.screenshot().image, x: 0.28...0.72, y: 0.045...0.066))
    }

    // MARK: Settings

    func testChangingTheAddressAndTheConnectionKind() {
        connect()
        openTab("Settings")
        let change = app.buttons["Change address"]
        scrollTo(change)

        let other = server.replacingOccurrences(of: "127.0.0.1", with: "localhost")
        change.tap()
        replaceAddress(with: "ftp://example.com")
        let refused = app.alerts["Address not changed"]
        XCTAssertTrue(refused.waitForExistence(timeout: 5), "an address that can't be used is refused where you see it")
        refused.buttons["OK"].tap()

        change.tap()
        replaceAddress(with: other)
        let alert = app.alerts["Unsecure connection"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Connect anyway"].tap()
        openTab("Settings")
        // The list only builds the rows near the screen, and the address is below the first ones.
        scrollTo(containing(other))

        // Switching to https keeps the address and needs no warning.
        scrollTo(app.buttons["Secure (https)"])
        app.buttons["Secure (https)"].tap()
        openTab("Settings")
        let secured = other.replacingOccurrences(of: "http://", with: "https://")
        scrollTo(containing(secured))
        XCTAssertFalse(alert.exists)

        // Back to http asks first, and Cancel keeps https.
        scrollTo(app.buttons["Unsecured (http)"])
        app.buttons["Unsecured (http)"].tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(containing(secured).exists)

        // That https address is not really https, and the app says so.
        let home = app.tabBars.buttons["Home"]
        for _ in 0..<4 where !home.isSelected { home.tap() }
        scrollTo(containing("TLS error"))
    }

    func testAboutDisplayAndOfflineChoices() {
        connect()
        openTab("Settings")
        app.buttons["Display & Accessibility"].tap()
        for name in ["Text size", "Font", "Appearance", "Accent color"] { scrollTo(containing(name)) }
        for name in ["Bold text", "High contrast text", "Symbols on status dots", "Color-blind friendly colors", "Reduce motion"] {
            scrollTo(app.switches[name])
        }
        scrollTo(app.buttons["Reset to defaults"])
        app.buttons["Reset to defaults"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let offline = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Show offline after'")).firstMatch
        offline.tap()
        app.buttons["1 hour"].tap()
        XCTAssertTrue(containing("1 hour").waitForExistence(timeout: 5))

        scrollTo(app.buttons["About"])
        app.buttons["About"].tap()
        for text in ["Unsecured connection", "npm run unlock", "si_notify.py snippet mcp",
                     "Links in messages open when you tap them", "There are no ads"] {
            scrollTo(containing(text))
        }
    }

    func testSendTestAlert() {
        connect()
        openTab("Settings")
        let send = app.buttons["Send test alert"]
        scrollTo(send)
        send.tap()
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssertTrue(containing("Test alert sent").waitForExistence(timeout: 10))
    }

    // MARK: Server health and the address finder

    func testServerHealthAndAddressFinder() {
        connect()
        scrollTo(containing("Computer"))
        scrollTo(containing("Up · "))
        attach("Tunnel up")
        let history = app.buttons["Check history"]
        scrollTo(history)
        history.tap()
        XCTAssertTrue(app.navigationBars["Checks"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.datePickers.firstMatch.exists)
        attach("Calendar")
        scrollTo(containing("The app checks while it is open"))
        XCTAssertTrue(containing("Connected").exists)
        attach("Check times")
        app.buttons["Done"].tap()
        openTab("Settings")
        let toggle = app.switches["Follow address changes"]
        scrollTo(toggle)
        XCTAssertEqual(toggle.value as? String, "0", "off until you turn it on")
        toggle.switches.firstMatch.tap()
        wait(for: toggle, toSatisfy: "value == '1'")
        scrollTo(app.buttons["Search now"])
        scrollTo(app.buttons["Replace address"])
        app.buttons["Replace address"].tap()
        app.alerts["Replace address?"].buttons["Cancel"].tap()
        scrollTo(containing("posts its address, encrypted"))
        toggle.switches.firstMatch.tap()
        wait(for: toggle, toSatisfy: "value == '0'")
        wait(for: app.buttons["Replace address"], toSatisfy: "exists == false")
    }

    // MARK: Pairing code limit

    func testWrongCodePausesThenBlocks() {
        fillSetup(lockServer, code: "wrong-code")
        app.buttons["Connect"].tap()
        app.alerts["Unsecure connection"].buttons["Connect anyway"].tap()
        dismissSavePassword()
        let paused = containing("Automatic checks are paused. Pull down")
        XCTAssertTrue(app.staticTexts["SI Notify"].waitForExistence(timeout: 10))
        scrollTo(paused)
        let blocked = containing("Too many wrong pairing codes")
        for _ in 0..<7 where !blocked.exists {
            pullToRefresh()
            _ = blocked.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(blocked.exists)
        scrollTo(containing("run npm run unlock"))
    }

    // MARK: Helpers

    // The Messages, Archive and Trash switch under the title.
    private func showPlace(_ name: String) {
        let button = app.segmentedControls.buttons[name]
        for _ in 0..<6 where !(button.exists && button.isHittable) { drag(from: 0.4, to: 0.7) }
        XCTAssertTrue(button.waitForExistence(timeout: 5), name)
        button.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5), "\(name) did not open")
    }

    // A button in the bar for the chosen messages.
    private func bar(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "selectionBar").buttons[name].firstMatch
    }

    // Keeps a picture in the test results.
    private func attach(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    // On a simulator's first launch a tab tap can be ignored, so check the screen changed.
    private func openTab(_ name: String) {
        let tab = app.tabBars.buttons[name]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        for _ in 0..<4 {
            tab.tap()
            if app.navigationBars[name].waitForExistence(timeout: 3) { return }
        }
        XCTFail("the \(name) tab did not open")
    }

    private func containing(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)).firstMatch
    }

    private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text)
    }

    private func fillSetup(_ address: String, code: String) {
        type(address, into: app.textFields["Server address"])
        type(code, into: app.secureTextFields["Pairing code"])
    }

    private func connect() {
        fillSetup(server, code: pairCode)
        app.buttons["Connect"].tap()
        app.alerts["Unsecure connection"].buttons["Connect anyway"].tap()
        dismissSavePassword()
        XCTAssertTrue(app.staticTexts["SI Notify"].waitForExistence(timeout: 10))
    }

    private func replaceAddress(with text: String) {
        let field = app.alerts["Server address"].textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        let old = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 5) + text)
        app.alerts["Server address"].buttons["Save"].tap()
    }

    // iOS may offer to save the code a while after Connect, later still on a busy computer.
    private func dismissSavePassword() {
        let offers = [app.buttons["Not Now"], springboard.buttons["Not Now"]]
        for _ in 0..<8 {
            for offer in offers where offer.waitForExistence(timeout: 1) {
                offer.tap()
                return
            }
        }
    }

    private func forgetServerIfSet() {
        guard app.tabBars.buttons["Settings"].waitForExistence(timeout: 3) else { return }
        openTab("Settings")
        let forget = app.buttons["Forget server and code"]
        scrollTo(forget)
        forget.tap()
        XCTAssertTrue(app.textFields["Server address"].waitForExistence(timeout: 5))
    }

    private func drag(from start: CGFloat, to end: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: start))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: end)),
                   withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    private func pullToRefresh() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)))
    }

    // Scrolls down until the element is on screen.
    private func scrollTo(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        _ = element.waitForExistence(timeout: 2)
        for _ in 0..<12 where !(element.exists && element.isHittable) { drag(from: 0.7, to: 0.4) }
        XCTAssertTrue(element.exists, "not found: \(element)", file: file, line: line)
    }

    private func wait(for element: XCUIElement, toSatisfy condition: String) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: condition), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 15), .completed, condition)
    }

    private func post(_ path: String, _ fields: [String: String]) throws {
        var request = URLRequest(url: try XCTUnwrap(URL(string: server + path)))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(token, forHTTPHeaderField: "x-notify-token")
        request.httpBody = try JSONSerialization.data(withJSONObject: fields)
        let done = expectation(description: path)
        var status = 0
        URLSession.shared.dataTask(with: request) { _, response, _ in
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 10)
        XCTAssertEqual(status, 200)
    }

    // True if the part of the picture (given as fractions of its size) is a single color.
    private func isPlain(_ image: UIImage, x: ClosedRange<CGFloat>, y: ClosedRange<CGFloat>) -> Bool {
        guard let whole = image.cgImage else { return false }
        let area = CGRect(x: x.lowerBound * CGFloat(whole.width), y: y.lowerBound * CGFloat(whole.height),
                          width: (x.upperBound - x.lowerBound) * CGFloat(whole.width),
                          height: (y.upperBound - y.lowerBound) * CGFloat(whole.height)).integral
        guard let part = whole.cropping(to: area) else { return false }
        var pixels = [UInt8](repeating: 0, count: part.width * part.height * 4)
        guard let context = CGContext(data: &pixels, width: part.width, height: part.height, bitsPerComponent: 8,
                                      bytesPerRow: part.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        context.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
        return stride(from: 0, to: pixels.count, by: 4).allSatisfy { i in
            (0..<3).allSatisfy { abs(Int(pixels[i + $0]) - Int(pixels[$0])) < 12 }
        }
    }
}
