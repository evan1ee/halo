import XCTest

/// The chat list: search, filters, sections, new chat and unread counts.
final class ChatListUITests: HaloUITestCase {
    /// Search isn't at the bottom of the chat list (founder 2027-01-01): it is hidden above it until the list is pulled down,
    /// and goes away again when the list scrolls.
    @MainActor
    func testSearchIsHiddenUntilTheListIsPulledDown() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 15) else { throw XCTSkip("App is signed out.") }
        try XCTSkipIf(app.frame.width > 600, "The sidebar on iPad always shows its field.")
        let list = app.collectionViews.firstMatch, field = app.searchFields.firstMatch
        XCTAssertTrue(list.buttons.element(boundBy: 2).waitForExistence(timeout: 15))
        waitUntilStill(app)
        XCTAssertFalse(field.exists && field.isHittable, "Nothing but the chats at first")
        XCTAssertTrue(chatSearchField(app).isHittable, "Pulling the list down shows the field")
        XCTAssertLessThan(field.frame.maxY, app.frame.height / 3, "…at the top")
        // A spinner for refreshing moved the field down and was drawn over it.
        let place = field.frame.minY
        list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            .press(forDuration: 0.05, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
        XCTAssertFalse(app.activityIndicators.firstMatch.exists, "Pulling on doesn't refresh")
        XCTAssertEqual(field.frame.minY, place, accuracy: 1, "…and leaves the field where it is")
        list.swipeUp()
        list.swipeUp()
        XCTAssertFalse(field.exists && field.isHittable, "Scrolling on hides it again")
    }

    /// Message search (MESSAGE_SEARCH §5): filters and the coverage notice, a hit opens its chat at the message, back to the newest.
    @MainActor
    func testMessageSearchOpensAHit() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 15) else { throw XCTSkip("App is signed out.") }
        let field = chatSearchField(app)
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("e")
        // Matching chats come first: with many of them the "Messages" part starts below the screen, where rows don't exist yet.
        // Rows behind the search field and the keyboard still count as hittable, so "clear" means between the two.
        func isClear(_ element: XCUIElement) -> Bool {
            let keyboard = app.keyboards.firstMatch
            return element.exists && element.frame.minY > field.frame.maxY
                && element.frame.maxY < (keyboard.exists ? keyboard.frame.minY : app.frame.maxY * 0.9)
        }
        func drag(from: Double, to: Double) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)))
        }
        let files = app.buttons["search-filter-files"]
        _ = files.waitForExistence(timeout: 5)
        for _ in 0..<24 where !isClear(files) { drag(from: 0.48, to: 0.16) }
        XCTAssertTrue(isClear(files), "Filters show with a query")
        let hits = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search-hit-'"))
        func clearHit() -> XCUIElement? { hits.allElementsBoundByIndex.first(where: isClear) }
        _ = hits.firstMatch.waitForExistence(timeout: 20)
        for _ in 0..<12 where clearHit() == nil { drag(from: 0.48, to: 0.16) }
        guard hits.firstMatch.exists else { throw XCTSkip("No message with an e on this account yet.") }
        for _ in 0..<24 where !isClear(files) { drag(from: 0.16, to: 0.48) }
        files.tap()
        XCTAssertTrue(files.isSelected)
        app.buttons["search-filter-all"].tap()
        // The matching chats are listed again above the filters, which may put the filters far below the screen.
        for _ in 0..<24 where !isClear(files) { drag(from: 0.48, to: 0.16) }
        XCTAssertTrue(isClear(files), "The filters are still there")
        for _ in 0..<24 where clearHit() == nil { drag(from: 0.48, to: 0.16) }
        try XCTUnwrap(clearHit(), "A hit shows under the search field").tap()
        XCTAssertTrue(app.descendants(matching: .any)["timeline"].waitForExistence(timeout: 10), "The hit opens its chat")
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 3), "The message is found")
    }

    /// Settings → Chats & Media → "Show Services": off takes the row out of the chat list while a search still
    /// finds each collection; on puts it back.
    @MainActor
    func testCollectionsRowHidesFromSettingsAndSearchStillFindsIt() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 4) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        let row = app.buttons["preset-collections"]

        func setShown(_ shown: Bool) {
            chatsRoot(app).tap()
            let chats = app.buttons["settings-chats"]
            XCTAssertTrue(chats.waitForExistence(timeout: 5))
            chats.tap()
            let toggle = app.switches["show-collections"].firstMatch
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            if (toggle.value as? String == "1") != shown {
                toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            }
            let isSet = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", shown ? "1" : "0"), object: toggle)
            XCTAssertEqual(XCTWaiter().wait(for: [isSet], timeout: 5), .completed)
            returnToChatList(app)
        }

        func findServicesRow() -> Bool {
            if row.waitForExistence(timeout: 3) { return true }
            let list = app.collectionViews["room-list"].firstMatch
            for _ in 0..<10 where !row.exists { list.swipeUp() }
            return row.exists
        }

        setShown(true)
        XCTAssertTrue(findServicesRow(), "the row is in the chat list")
        setShown(false)
        // Restored even when an assertion below fails: the other tests open their features from this row.
        defer {
            let close = app.buttons.matching(NSPredicate(format: "identifier == 'close' OR label == 'Close'")).firstMatch  // by where the field is
            if close.exists { close.tap() }
            setShown(true)
            XCTAssertTrue(findServicesRow(), "the row is back")
        }
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "the row is hidden")
        let search = chatSearchField(app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Daylog")
        XCTAssertTrue(app.buttons["preset-lifeshare"].waitForExistence(timeout: 5), "a search still finds a hidden collection")
        XCTAssertFalse(row.exists)
    }

    /// Text typed but not sent shows on the chat's row, which stays where it is, and goes away with the text.
    @MainActor
    func testDraftShowsOnTheChatsRow() async throws {
        let name = "Draft row chat"
        try await Self.fixtureRoom(named: name, messages: 1)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        func clear() {
            composer.tap()
            // Focusing a restored draft puts the caret before it; a tap after the text moves it to the end.
            composer.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            composer.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30))
        }
        clear()  // the chat is reused, so a run that stopped halfway leaves its draft
        composer.typeText("half a thought")
        dismissComposerInput(app)
        returnToChatList(app)
        let row = app.collectionViews.firstMatch.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        let says = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "draft: half a thought"), object: row)
        XCTAssertEqual(XCTWaiter().wait(for: [says], timeout: 5), .completed, "The row says what is typed: \(row.label)")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "draft-row"
        shot.lifetime = .keepAlways
        add(shot)

        try openRoom(app, named: name)
        clear()
        dismissComposerInput(app)
        returnToChatList(app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        let normal = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "last message"), object: row)
        XCTAssertEqual(XCTWaiter().wait(for: [normal], timeout: 5), .completed, "The newest message is back: \(row.label)")
    }

    // MARK: New chat and the active filter

    /// The sheet lists people first; a new group picks people, then asks for its name. Nothing is created here.
    @MainActor
    func testNewChatPagesAndActiveFilterCapsule() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 4) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }

        app.buttons["more-menu"].tap()
        let newChat = app.buttons["New chat"]  // menu items carry no identifier
        XCTAssertTrue(newChat.waitForExistence(timeout: 5))
        newChat.tap()
        XCTAssertTrue(app.textFields["newChatSearch"].waitForExistence(timeout: 5))
        let group = app.buttons["newGroup"]
        XCTAssertTrue(group.waitForExistence(timeout: 3))
        let person = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'newChatPerson-'")).firstMatch
        let hasPeople = person.waitForExistence(timeout: 5)
        let sheet = XCTAttachment(screenshot: app.screenshot())
        sheet.name = "new-chat"
        sheet.lifetime = .keepAlways
        add(sheet)
        group.tap()
        XCTAssertTrue(app.textFields["newGroupSearch"].waitForExistence(timeout: 5))
        if hasPeople {
            let pick = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'newGroupPerson-'")).firstMatch
            pick.tap()
            XCTAssertTrue(pick.isSelected, "a picked person is marked")
        }
        app.buttons["newGroupNext"].tap()
        let name = app.textFields["newRoomName"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["createRoom"].isEnabled, "a group needs a name")
        name.typeText("Trip")
        XCTAssertTrue(app.buttons["createRoom"].isEnabled)
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["joinWithAddress"].tap()
        XCTAssertTrue(app.textFields["joinRoomAddress"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["joinRoomButton"].isEnabled)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.textFields["newChatSearch"].waitForNonExistence(timeout: 5))

        app.buttons["more-menu"].tap()
        XCTAssertTrue(app.buttons["Unread"].waitForExistence(timeout: 5))
        app.buttons["Unread"].tap()
        let capsule = app.buttons["active-filter"]
        XCTAssertTrue(capsule.waitForExistence(timeout: 5), "the active filter shows in the header")
        XCTAssertEqual(capsule.label, "Showing only Unread")
        capsule.tap()
        XCTAssertTrue(capsule.waitForNonExistence(timeout: 5), "tapping it shows every chat again")
    }

    /// Tags the account's room called `name` `m.lowpriority` on the dev homeserver (`on`), or removes the tag; the room must exist.
    /// Skips when the homeserver settings (`HALO_UI_TEST_*`) aren't given.
    private static func tagLowPriority(room name: String, on: Bool) async throws {
        let env = ProcessInfo.processInfo.environment
        if env["HALO_UI_TEST_FIXTURES"] == "prepared" { return }  // tagged by `scripts/ui-fixtures.py prepare`, untagged by `clean`
        guard let server = env["HALO_UI_TEST_HOMESERVER"],
              let user = env["HALO_UI_TEST_USER"], let password = env["HALO_UI_TEST_PASSWORD"] else {
            throw XCTSkip("Set HALO_UI_TEST_HOMESERVER, HALO_UI_TEST_USER, HALO_UI_TEST_PASSWORD: the room is tagged on the dev homeserver.")
        }
        let base = server.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        func call(_ method: String, _ path: String, token: String? = nil, body: [String: Any]? = nil) async throws -> [String: Any] {
            guard let url = URL(string: base + path) else { throw XCTSkip("The homeserver address isn't a URL.") }
            var request = URLRequest(url: url)
            request.httpMethod = method
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
            let (data, _) = try await URLSession.shared.data(for: request)
            return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        }
        func encoded(_ id: String) -> String { id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id }
        let login = try await call("POST", "/_matrix/client/v3/login", body: [
            "type": "m.login.password", "identifier": ["type": "m.id.user", "user": user], "password": password,
            "initial_device_display_name": "Halo UI test fixtures"])
        guard let token = login["access_token"] as? String, let me = login["user_id"] as? String else { throw XCTSkip("The test account can't sign in.") }
        for room in (try await call("GET", "/_matrix/client/v3/joined_rooms", token: token))["joined_rooms"] as? [String] ?? [] {
            let state = try await call("GET", "/_matrix/client/v3/rooms/\(encoded(room))/state/m.room.name", token: token)
            guard state["name"] as? String == name else { continue }
            let path = "/_matrix/client/v3/user/\(encoded(me))/rooms/\(encoded(room))/tags/m.lowpriority"
            _ = try await call(on ? "PUT" : "DELETE", path, token: token, body: on ? ["order": 0.5] : nil)
            return
        }
        throw XCTSkip("The account doesn't have the room \(name).")
    }

    /// M20-18: a chat tagged low priority is listed in the collapsible "Low priority" section (collapsed at launch, opens and
    /// closes on a tap) and not in the main list; "Mark all read" is in the ⋯ menu and, when it has anything to do, leaves no row
    /// with an unread indicator.
    @MainActor
    func testLowPrioritySectionCollapsesAndMarkAllReadClearsUnread() async throws {
        let name = "Low priority fixture chat"
        try await Self.fixtureRoom(named: name, messages: 2)
        try await Self.tagLowPriority(room: name, on: true)
        addTeardownBlock { try? await Self.tagLowPriority(room: name, on: false) }  // the shared account keeps no tag
        let app = XCUIApplication()
        app.terminate()
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        if app.buttons["focus-show-all"].exists { app.buttons["focus-show-all"].tap() }
        let header = app.buttons["low-priority-section"]
        // The section is the last thing in the list: scroll to it (rows further up are drawn lazily).
        let deadline = Date().addingTimeInterval(60)
        while !(header.exists && header.isHittable) && Date() < deadline {
            app.collectionViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(header.exists && header.isHittable, "the Low priority section shows once the tag has synced")
        let row = app.collectionViews.firstMatch.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
        XCTAssertFalse(row.exists, "the section starts collapsed: its chats aren't listed")
        header.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5), "tapping the header lists the chat")
        let onScreen = NSPredicate { _, _ in row.exists && row.frame.maxY <= app.frame.maxY }
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: onScreen, object: nil)], timeout: 5)
        XCTAssertTrue(header.isHittable, "the header is still on screen")
        XCTAssertLessThan(header.frame.maxY, row.frame.maxY, "the chat is below its header")
        header.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "tapping it again collapses the section")
        // Back to the top, where the ⋯ menu is (a long list needs several swipes, e.g. on a phone's real account).
        for _ in 0..<15 where !(app.buttons["more-menu"].exists && app.buttons["more-menu"].isHittable) {
            app.collectionViews.firstMatch.swipeDown()
        }

        app.buttons["more-menu"].tap()
        let markAll = app.buttons["Mark all read"]  // menu items carry no identifier
        XCTAssertTrue(markAll.waitForExistence(timeout: 5), "the ⋯ menu offers Mark all read")
        if markAll.isEnabled {
            markAll.tap()
            let unread = app.collectionViews.firstMatch.buttons.matching(NSPredicate(format: "label CONTAINS 'unread messages' OR label CONTAINS 'mentions'"))
            let done = NSPredicate(format: "count == 0")
            await fulfillment(of: [XCTNSPredicateExpectation(predicate: done, object: unread)], timeout: 60)
            XCTAssertEqual(unread.count, 0, "Mark all read leaves no unread indicator")
        } else {
            // Nothing was unread: the item is disabled, which is the honest state. Close the menu by tapping outside it (the open
            // menu covers its own button).
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
            XCTAssertTrue(markAll.waitForNonExistence(timeout: 5), "the menu closes")
        }
    }

    /// The unread count SpringBoard holds for Halo's icon, 0 for none. Read from the icon's accessibility value ("3 new
    /// items"), which is there even while a Focus hides badges on the Home Screen. Halo's widget is also an "icon" labelled
    /// "Halo" and comes first; its value is "Widget". `nil` when the icon isn't on the Home Screen.
    @MainActor
    private func iconBadge() -> Int? {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icons = springboard.icons.matching(NSPredicate(format: "label == 'Halo'")).allElementsBoundByIndex
        guard let icon = icons.first(where: { ($0.value as? String) != "Widget" }) else { return nil }
        return Int((icon.value as? String ?? "").prefix(while: \.isNumber)) ?? 0
    }

    /// Verifies that the SpringBoard app icon badge never changes or disappears across repeated background/foreground and
    /// cold-relaunch cycles that read nothing. Opt-in via `HALO_RUN_DEVICE_CHECKS=1`; the account needs unread messages.
    @MainActor
    func testUnreadBadgePersistsAcrossOpenCloseCycles() throws {
        guard ProcessInfo.processInfo.environment["HALO_RUN_DEVICE_CHECKS"] == "1" else {
            throw XCTSkip("Set HALO_RUN_DEVICE_CHECKS=1 to run SpringBoard badge persistence check.")
        }
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 3) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        if app.buttons["focus-show-all"].exists { app.buttons["focus-show-all"].tap() }
        _ = app.collectionViews.firstMatch.waitForExistence(timeout: 5)
        RunLoop.current.run(until: Date().addingTimeInterval(3.0))

        XCUIDevice.shared.press(.home)
        RunLoop.current.run(until: Date().addingTimeInterval(2.0))
        guard let expected = iconBadge() else { throw XCTSkip("Halo's icon isn't on the Home Screen.") }
        guard expected > 0 else { throw XCTSkip("The account has no unread messages.") }
        var trace = ["start=\(expected)"]
        func check(_ step: String) {
            let value = iconBadge()
            trace.append("\(step)=\(value.map(String.init) ?? "none")")
            XCTAssertEqual(value, expected, "The badge changed at \(step): \(trace.joined(separator: " "))")
        }

        for cycle in 1...5 {
            app.activate()
            _ = chatsRoot(app).waitForExistence(timeout: 3)
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            XCUIDevice.shared.press(.home)
            RunLoop.current.run(until: Date().addingTimeInterval(1.2))
            check("background-\(cycle)")
        }
        // Closed again before the first sync can finish: the replica of the last run must not overwrite the icon.
        for cycle in 1...5 {
            app.terminate()
            check("terminated-\(cycle)")
            app.launch()
            RunLoop.current.run(until: Date().addingTimeInterval(0.1 * Double(cycle)))
            XCUIDevice.shared.press(.home)
            RunLoop.current.run(until: Date().addingTimeInterval(1.2))
            check("quick-close-\(cycle)")
        }
        let attachment = XCTAttachment(string: trace.joined(separator: "\n"))
        attachment.name = "icon-badge-trace"
        attachment.lifetime = .keepAlways
        add(attachment)
        print("ICON_BADGE_TRACE \(trace.joined(separator: " "))")
    }
}
