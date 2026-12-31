import XCTest

/// The iPad layout against the dev homeserver (D91, HANDOFF §5 "iPad on a device / dev homeserver" and "Keyboard shortcuts"):
/// sidebar selection, the trailing Room info inspector (button and ⌘I), rotation, Settings and Stickers in the detail column
/// and the hardware-keyboard shortcuts. Every test skips on an iPhone and when the dev account isn't passed in
/// (`TEST_RUNNER_HALO_UI_TEST_HOMESERVER`, `…_USER`, `…_PASSWORD`, read here without the prefix). Split View / Slide Over with
/// another app can't be driven by XCUITest and is not covered.
final class HaloIPadUITests: XCTestCase {
    private let env = ProcessInfo.processInfo.environment

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad layout checks")
        try XCTSkipUnless(
            env["HALO_UI_TEST_HOMESERVER"] != nil && env["HALO_UI_TEST_USER"] != nil && env["HALO_UI_TEST_PASSWORD"] != nil,
            "Set HALO_UI_TEST_HOMESERVER, HALO_UI_TEST_USER, HALO_UI_TEST_PASSWORD (as TEST_RUNNER_…) to run the iPad checks.")
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    // MARK: Helpers

    /// Launches the app and signs in when it is signed out; leaves the chat list (sidebar) with every chat shown.
    @MainActor
    private func launchSignedIn() throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        let server = app.textFields["server-field"]
        if server.waitForExistence(timeout: 6) {
            server.tap()
            server.typeText(env["HALO_UI_TEST_HOMESERVER"] ?? "")
            server.typeText("\n")
            let user = app.textFields["Username"]
            XCTAssertTrue(user.waitForExistence(timeout: 20), "The server offers password sign-in")
            user.tap()
            user.typeText(env["HALO_UI_TEST_USER"] ?? "")
            let password = app.secureTextFields["Password"]
            password.tap()
            password.typeText(env["HALO_UI_TEST_PASSWORD"] ?? "")
            app.buttons["Sign in"].tap()
        }
        for _ in 0..<80 where !app.buttons["settings"].exists {
            dismissFirstRunSheets(app)
            _ = app.buttons["settings"].waitForExistence(timeout: 0.5)
        }
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 30), "Signed in: the sidebar shows the Settings button")
        dismissFirstRunSheets(app)
        if app.buttons["focus-show-all"].waitForExistence(timeout: 1) { app.buttons["focus-show-all"].tap() }
        XCTAssertTrue(chatRows(app).firstMatch.waitForExistence(timeout: 90), "The chats arrive")
        return app
    }

    @MainActor
    private func dismissFirstRunSheets(_ app: XCUIApplication) {
        for _ in 0..<3 {
            if app.buttons["Continue"].waitForExistence(timeout: 1), app.staticTexts["What's New in Halo"].exists {
                app.buttons["Continue"].tap()
                continue
            }
            if app.buttons["skip-notifications"].exists { app.buttons["skip-notifications"].tap(); continue }
            break
        }
    }

    /// The sidebar's chat rows: the first collection view is the list.
    @MainActor
    private func chatRows(_ app: XCUIApplication) -> XCUIElementQuery {
        app.collectionViews.firstMatch.cells
    }

    /// Which chat the detail column shows: the initial of the name in the Room info button's label, `nil` when none. The avatar's
    /// own letter is drawn as a picture (Mac toolbars clip a text label), so it can't be read.
    @MainActor
    private func detailTitle(_ app: XCUIApplication) -> String? {
        let button = app.buttons["roomInfo"]
        let prefix = "Chat info for "
        guard button.exists, button.label.hasPrefix(prefix) else { return nil }
        return button.label.dropFirst(prefix.count).first.map { String($0).uppercased() }
    }

    /// Indexes of the first rows that are real chats (not the "Services" row) and can open a room with a composer.
    @MainActor
    private func openChat(_ app: XCUIApplication, at ordinal: Int) throws -> XCUIElement {
        // Favourites stand above the rows as faces, which share one cell of the list.
        let isFace = NSPredicate(format: "identifier BEGINSWITH 'sidebar-face-'")
        let faces = app.buttons.matching(isFace)
        if ordinal < faces.count {
            let face = faces.element(boundBy: ordinal)
            let initial = String(face.label.prefix(1)).uppercased()
            face.tap()
            waitForChat(app, initial: initial, ordinal: ordinal)
            return face
        }
        let cells = chatRows(app)
        var seen = faces.count
        for index in 0..<min(cells.count, 12) {
            let cell = cells.element(boundBy: index)
            // The filter chips and the "Services" row are cells of the same list.
            if cell.staticTexts["Services"].exists || cell.buttons["sidebar-filter-chip-All"].exists { continue }
            if cell.buttons.matching(isFace).firstMatch.exists { continue }
            if seen == ordinal {
                let initial = cell.staticTexts.firstMatch.label
                cell.tap()
                waitForChat(app, initial: initial, ordinal: ordinal)
                return cell
            }
            seen += 1
        }
        throw XCTSkip("The account has fewer than \(ordinal + 1) chats.")
    }

    @MainActor
    private func waitForChat(_ app: XCUIApplication, initial: String, ordinal: Int) {
        XCTAssertTrue(app.buttons["sticker-button"].waitForExistence(timeout: 15), "Chat \(ordinal) opens in the detail column")
        // A previous chat's composer is still there until the detail switches: wait for this chat's avatar.
        let deadline = Date().addingTimeInterval(10)
        while detailTitle(app) != initial, Date() < deadline { _ = app.buttons["roomInfo"].waitForExistence(timeout: 0.3) }
        XCTAssertEqual(detailTitle(app), initial, "Chat \(ordinal) is the one in the detail column")
    }

    /// Types ⌘`key` and waits for `done`; the menu's commands are validated after a focus change, so a key typed in the instant
    /// after a tap can be dropped. It is typed again (at most three times) while `done` is still false; use it only for commands
    /// that do the same thing when they arrive late (open, not toggle: the caller checks the starting state).
    @MainActor
    private func pressCommand(_ key: String, in app: XCUIApplication, until done: () -> Bool) -> Bool {
        for _ in 0..<3 {
            app.typeKey(key, modifierFlags: .command)
            let deadline = Date().addingTimeInterval(3)
            while Date() < deadline { if done() { return true }; _ = app.buttons["settings"].waitForExistence(timeout: 0.2) }
        }
        return done()
    }

    /// Whether a sidebar row reports the selected state (the row's button carries the trait).
    @MainActor
    private func isSelected(_ row: XCUIElement) -> Bool {
        row.isSelected || (row.buttons.firstMatch.exists && row.buttons.firstMatch.isSelected)
    }

    @MainActor
    private func roomInfoContent(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["roomQuickMute"]
    }

    @MainActor
    private func assertSidebarVisible(_ app: XCUIApplication, _ message: String = "The sidebar stays visible") {
        XCTAssertTrue(app.buttons["settings"].isHittable, message)
    }

    // MARK: 1. Sidebar selection

    /// The filter chips stand above the chats in the sidebar, and one tap filters the list.
    @MainActor
    func testSidebarShowsTheFilterChips() throws {
        let app = try launchSignedIn()
        let all = app.buttons["sidebar-filter-chip-All"]
        XCTAssertTrue(all.waitForExistence(timeout: 5), "The sidebar offers the filters")
        XCTAssertTrue(all.isSelected, "Every chat is shown at first")
        let people = app.buttons["sidebar-filter-chip-People"]
        people.tap()
        XCTAssertTrue(people.isSelected, "The tapped filter is on")
        XCTAssertFalse(all.isSelected)
        XCTAssertFalse(app.buttons["active-filter"].exists, "The chip marks the filter; the top bar doesn't repeat it")
        all.tap()
        XCTAssertTrue(all.isSelected)
    }

    /// A chat tapped in the sidebar shows in the detail column, the row stays selected, and another chat switches the detail.
    @MainActor
    func testSidebarSelectionShowsTheChatInTheDetail() throws {
        let app = try launchSignedIn()
        XCTAssertTrue(app.staticTexts["Select a chat"].exists, "Nothing is open at launch: the detail says so")
        let first = try openChat(app, at: 0)
        assertSidebarVisible(app, "The sidebar stays beside the chat")
        XCTAssertTrue(isSelected(first), "The open chat's row is selected in the sidebar (D145)")
        let firstTitle = detailTitle(app)
        XCTAssertNotNil(firstTitle)
        XCTAssertFalse(app.staticTexts["Select a chat"].exists)

        let second = try openChat(app, at: 1)
        assertSidebarVisible(app)
        XCTAssertTrue(isSelected(second), "The selection moved to the second row")
        XCTAssertFalse(isSelected(first), "The first row is not selected any more")
        XCTAssertNotEqual(detailTitle(app), firstTitle, "The detail switched to the other chat")
    }

    // MARK: 2. Room info inspector

    /// The inspector opens from the toolbar button and closes from it again, beside the chat and the sidebar.
    @MainActor
    func testRoomInfoInspectorOpensFromTheButton() throws {
        let app = try launchSignedIn()
        _ = try openChat(app, at: 0)
        let title = detailTitle(app)
        let button = app.buttons["roomInfo"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))

        button.tap()
        XCTAssertTrue(roomInfoContent(app).waitForExistence(timeout: 10), "The button opens Room info as a column")
        XCTAssertEqual(app.sheets.count, 0, "Room info is not a sheet on iPad")
        XCTAssertTrue(app.buttons["sticker-button"].exists, "The chat stays beside the inspector")
        assertSidebarVisible(app)
        button.tap()
        XCTAssertTrue(roomInfoContent(app).waitForNonExistence(timeout: 10), "The button closes it again")
        XCTAssertEqual(detailTitle(app), title, "The chat is still the one that was open")
    }

    /// With the info card open, another chat from the sidebar brings its own info: the card kept the first chat's.
    @MainActor
    func testTheInfoCardFollowsTheChat() throws {
        let app = try launchSignedIn()
        _ = try openChat(app, at: 0)
        app.buttons["roomInfo"].tap()
        XCTAssertTrue(roomInfoContent(app).waitForExistence(timeout: 10))
        func cardShowsTheOpenChat() -> Bool {
            let name = app.buttons["roomInfo"].label.replacingOccurrences(of: "Chat info for ", with: "")
            let page = app.descendants(matching: .any).matching(identifier: "roomDetailsPage")
            return page.staticTexts[name].firstMatch.waitForExistence(timeout: 10)
        }
        XCTAssertTrue(cardShowsTheOpenChat(), "The card is about the open chat")
        _ = try openChat(app, at: 1)
        XCTAssertTrue(cardShowsTheOpenChat(), "The card follows to the second chat")
    }

    /// A long press on a message opened its menu over the chat list: the list lifted the whole row, which runs on beneath the
    /// sidebar.
    @MainActor
    func testAMessagesMenuOpensBesideTheMessage() throws {
        let app = try launchSignedIn()
        _ = try openChat(app, at: 0)
        let chatStart = app.buttons["attachment-button"].frame.minX
        let times = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]{1,2}:[0-9]{2}.*"))
        let time = try XCTUnwrap(
            times.allElementsBoundByIndex.last { $0.frame.minX > chatStart && $0.isHittable }, "The chat has a message with its time")
        let message = time.frame
        time.press(forDuration: 1)
        let reply = app.buttons["Reply"].firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 5), "A long press opens the message's menu")
        XCTAssertGreaterThanOrEqual(reply.frame.minX, chatStart, "The menu is over the chat, not the chat list")
        XCTAssertLessThan(abs(reply.frame.midX - message.midX), 400, "The menu is beside the message")
        reply.tap()
        XCTAssertTrue(app.buttons["Cancel reply"].waitForExistence(timeout: 5), "The menu's Reply works")
    }

    /// Room info's Dashboard tab fits the inspector column, and the toolbar button closes it from there too.
    @MainActor
    func testDashboardTabInTheInspector() throws {
        let app = try launchSignedIn()
        _ = try openChat(app, at: 0)
        let button = app.buttons["roomInfo"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        let tabs = app.segmentedControls["roomDetailsTab"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10), "The inspector offers both tabs")
        tabs.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.buttons["dashboard-media"].waitForExistence(timeout: 10), "The Dashboard shows in the column")
        XCTAssertTrue(app.buttons["sticker-button"].exists, "The chat stays beside it")
        button.tap()
        XCTAssertTrue(tabs.waitForNonExistence(timeout: 10), "The button closes it from either tab")
    }

    /// ⌘I toggles Room info (D145), with the focus left in the sidebar by the tap that opened the chat.
    @MainActor
    func testCommandITogglesRoomInfo() throws {
        let app = try launchSignedIn()
        _ = try openChat(app, at: 0)
        XCTAssertTrue(pressCommand("i", in: app) { roomInfoContent(app).exists }, "⌘I opens Room info")
        app.typeKey("i", modifierFlags: .command)
        XCTAssertTrue(roomInfoContent(app).waitForNonExistence(timeout: 10), "⌘I closes it again")
    }

    /// The chat's top bar holds only Back and the chat info button, as on iPhone: the name and the search are in the info panel.
    @MainActor
    func testTheChatHeaderHasNoTitleOrSearchButton() throws {
        let app = try launchSignedIn()
        _ = try openChat(app, at: 0)
        XCTAssertFalse(app.descendants(matching: .any)["toolbar-title"].exists, "No title in the chat's top bar")
        XCTAssertFalse(app.buttons["room-search-button"].exists, "No search button in the chat's top bar")
        app.buttons["roomInfo"].tap()
        XCTAssertTrue(roomInfoContent(app).waitForExistence(timeout: 5))
        app.buttons["Search in chat"].firstMatch.tap()
        XCTAssertTrue(app.textFields["room-search-field"].waitForExistence(timeout: 5), "The info panel still opens the search")
    }

    /// With a chat open ⌘F goes to the chat's own search (it takes the composer's place), not the sidebar's field (D145).
    @MainActor
    func testCommandFSearchesInTheOpenChat() throws {
        let app = try launchSignedIn()
        _ = try openChat(app, at: 0)
        XCTAssertTrue(pressCommand("f", in: app) { app.textFields["room-search-field"].exists }, "⌘F opens the in-chat search")
        XCTAssertNotEqual(app.searchFields.firstMatch.value(forKey: "hasKeyboardFocus") as? Bool, true, "The sidebar's search field isn't the one focused")
    }

    // MARK: 3. Rotation

    /// Rotating keeps the selected chat and the sidebar selection; an open inspector stays open.
    @MainActor
    func testRotationKeepsTheChatAndTheInspector() throws {
        let app = try launchSignedIn()
        _ = try openChat(app, at: 0)
        let title = detailTitle(app)
        XCTAssertNotNil(title)

        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["sticker-button"].waitForExistence(timeout: 10), "The chat is still open in portrait")
        XCTAssertEqual(detailTitle(app), title)

        XCUIDevice.shared.orientation = .landscapeRight
        XCTAssertTrue(app.buttons["sticker-button"].waitForExistence(timeout: 10), "The chat is still open in landscape")
        XCTAssertEqual(detailTitle(app), title)

        app.buttons["roomInfo"].tap()
        XCTAssertTrue(roomInfoContent(app).waitForExistence(timeout: 10))
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["sticker-button"].waitForExistence(timeout: 10), "The chat survives the rotation with Room info open")
        XCTAssertEqual(detailTitle(app), title)
        XCTAssertTrue(roomInfoContent(app).waitForExistence(timeout: 10), "The inspector stays open in portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(roomInfoContent(app).waitForExistence(timeout: 10), "…and back in landscape")
        XCTAssertEqual(detailTitle(app), title)
    }

    // MARK: 4. Settings and Stickers in the detail column

    /// Settings and the sticker library open in the detail column (no sheet); a chat from the sidebar replaces them.
    @MainActor
    func testSettingsAndStickersOpenInTheDetailColumn() throws {
        let app = try launchSignedIn()
        _ = try openChat(app, at: 0)

        app.buttons["settings"].tap()
        let stickers = app.buttons["settings-sticker-library"]
        if !stickers.waitForExistence(timeout: 10) {
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/private/tmp/claude-501/shot2.png"))
            try? app.debugDescription.write(toFile: "/private/tmp/claude-501/dump6.txt", atomically: true, encoding: .utf8)
        }
        XCTAssertTrue(stickers.exists, "Settings opens")
        XCTAssertEqual(app.sheets.count, 0, "Settings is not a sheet on iPad")
        assertSidebarVisible(app, "The sidebar stays beside Settings")
        XCTAssertFalse(app.buttons["sticker-button"].exists, "Settings replaced the chat in the detail")

        stickers.tap()
        XCTAssertTrue(stickers.waitForNonExistence(timeout: 10), "The sticker library replaced the Settings page")
        assertSidebarVisible(app, "The sidebar stays beside the sticker library")
        XCTAssertEqual(app.sheets.count, 0)

        _ = try openChat(app, at: 0)
        XCTAssertFalse(app.buttons["settings-sticker-library"].exists, "A chat from the sidebar replaces the destination")
        XCTAssertTrue(app.buttons["sticker-button"].exists)
    }

    // MARK: 5. Keyboard shortcuts

    /// ⌘N new chat, ⌘, Settings, ⌘F focuses the sidebar search field, ⌘1–⌘6 pick the list filter.
    @MainActor
    func testKeyboardShortcutsDoWhatTheDocsSay() throws {
        let app = try launchSignedIn()

        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.textFields["newChatSearch"].waitForExistence(timeout: 5), "⌘N opens New chat")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.textFields["newChatSearch"].waitForNonExistence(timeout: 5))

        // ⌘1–⌘6 = All, Unread, People, Rooms, Favourites, Invites (the menu's order, `HaloApp.filterOptions`). The menu marks the
        // chosen filter with a checkmark in its label.
        let filters = ["All", "Unread", "People", "Rooms", "Favourites", "Invites"]
        for (index, name) in filters.enumerated().dropLast() {  // ⌘6 (Invites) is only pressed below: see the note there
            app.typeKey("\(index + 1)", modifierFlags: .command)
            let more = app.buttons["more-menu"]
            XCTAssertTrue(more.waitForExistence(timeout: 5))
            more.tap()
            // The menu's items carry no identifier; the chosen one has a checkmark image.
            let items = app.buttons.matching(NSPredicate(format: "label IN %@", filters))
            let checked = items.containing(.image, identifier: "checkmark").firstMatch
            XCTAssertTrue(checked.waitForExistence(timeout: 5), "The filter menu shows a checked filter")
            XCTAssertEqual(checked.label, name, "⌘\(index + 1) selects \(name)")
            // Dismiss the popover by tapping the empty detail column.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.9)).tap()
            XCTAssertTrue(checked.waitForNonExistence(timeout: 5), "The menu closes")
            _ = more.waitForExistence(timeout: 2)
        }
        // ⌘6 = Invites: the list shows the empty state, or invitation rows when the account has any. (The filter menu can't be
        // read back with it active, so the list itself is the evidence.)
        app.typeKey("6", modifierFlags: .command)
        let invites = app.staticTexts["No invitations"].waitForExistence(timeout: 10)
            || app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Invitation'")).firstMatch.exists
        XCTAssertTrue(invites, "⌘6 shows the Invites filter")
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(chatRows(app).firstMatch.waitForExistence(timeout: 10), "⌘1 shows every chat again")

        app.typeKey("f", modifierFlags: .command)
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "⌘F shows the search field")
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: search)
        waitForExpectations(timeout: 5)
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }

        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.buttons["settings-sticker-library"].waitForExistence(timeout: 10), "⌘, opens Settings in the detail")
        XCTAssertEqual(app.sheets.count, 0)
    }

    @MainActor
    private func attachScreen(_ app: XCUIApplication, _ name: String) -> XCTAttachment {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        return shot
    }
}
