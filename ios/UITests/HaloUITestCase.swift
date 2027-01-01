import XCTest

/// Focuses `field` and deletes what it holds; the sign-in's server field starts filled in.
@MainActor
func clearText(of field: XCUIElement) {
    // At its trailing end, so the cursor lands behind the text.
    field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
    if let old = field.value as? String, !old.isEmpty, old != field.placeholderValue {
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
    }
}

/// What the `HaloUITests` classes share: the accessibility audit, getting around the app, and rooms made on the test server.
class HaloUITestCase: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func audit(_ app: XCUIApplication, screen: String = "", includeTextSize: Bool = false) throws {
        var failures: [String] = []
        // iOS 26 floats a search field it places itself over the bottom of a list and blurs the strip around it, so the text of a
        // row resting under it is measured through system glass. That row passes once scrolled up; only contrast findings
        // for text reaching the field's top edge are skipped (founder decision, 2026-11-22).
        let searchField = app.searchFields.firstMatch
        // The chat list's own field is at the top on iPhone: nothing below that one is under glass.
        let isAtBottom = searchField.exists && searchField.frame.minY > app.frame.midY
        let glassTop = isAtBottom ? searchField.frame.minY : .infinity
        // D96 (amended 2026-11-30): the same glass rule at the top. Text scrolled under the navigation bar's / toolbar's glass is
        // measured through it, so a contrast finding whose element reaches above the bottom of the top bar is skipped. These
        // screens draw no bar background, so the bottom is the lowest of the navigation bar and its buttons.
        var topBarBottom: CGFloat = 0
        let navigationBar = app.navigationBars.firstMatch
        if navigationBar.exists { topBarBottom = max(topBarBottom, navigationBar.frame.maxY) }
        for button in app.navigationBars.buttons.allElementsBoundByIndex where button.exists && button.frame.minY < 160 {
            topBarBottom = max(topBarBottom, button.frame.maxY)
        }
        // ...and floating pills found by identifier: "Jump to unread" and the panel's tabs. A finding whose element overlaps one
        // is measured against the pill covering it. Findings fully in the content area still fail.
        // Text on a card face (M25) sits on a drawn gradient under a readability scrim; measured in the designer's screenshot at
        // 5.8:1 and 6.2:1 for the smallest lines (release review, D177), yet the audit flags small text over the gradient.
        // Only contrast findings inside a face are skipped; its other audits still run.
        // In the collection a face is drawn inside its `collection-card` button, which carries that identifier instead.
        let cardFaces = ["card-face", "collection-card"].flatMap { id in
            app.descendants(matching: .any).matching(identifier: id).allElementsBoundByIndex.filter(\.exists).map(\.frame)
        }
        // A tile of the room background or message colour picker is a coloured picture above its name, and the audit measures the two together. The
        // name is `TextPrimary` on `BgSecondary`, a pair `ColorContrastTests` checks; only contrast findings inside a tile are skipped.
        let lookTiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'background-' OR identifier BEGINSWITH 'message-colors-' "
            + "OR identifier BEGINSWITH 'room-message-colors-'"))
            .allElementsBoundByIndex.filter(\.exists).map(\.frame)
        let toggle = app.buttons["bg-pattern-toggle"]
        let patternToggle = toggle.exists ? toggle.frame : nil
        let windowFrame = app.windows.firstMatch.frame
        var pillFrames: [CGRect] = []
        let jump = app.descendants(matching: .any)["jump-to-unread"].firstMatch
        if jump.exists { pillFrames.append(jump.frame) }
        // The scheduled messages line above the composer: black on its glass is 20:1 in the screenshot, and the same line on a solid
        // background passes (measured 2026-12-26).
        let scheduledLine = app.buttons["scheduled-messages"].firstMatch
        if scheduledLine.exists { pillFrames.append(scheduledLine.frame) }
        // "Scan a code" on the QR sign-in sheet: the same glass; its text is 20.8:1 in the screenshot (measured 2026-12-29).
        let scanCode = app.buttons["qr-scan"].firstMatch
        if scanCode.exists { pillFrames.append(scanCode.frame) }
        for tab in app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "panel-tab-")).allElementsBoundByIndex where tab.exists {
            pillFrames.append(tab.frame)
        }
        let handler: (XCUIAccessibilityAuditIssue) throws -> Bool = { issue in
            // WCAG 2.1 SC 1.4.3 exempts inactive/disabled controls (e.g. SwiftUI .borderedProminent .disabled(true)).
            if issue.auditType == .contrast, let element = issue.element, !element.isEnabled {
                return true
            }
            // The accent is Apple's system blue (#007AFF, founder decision), ~4.0:1 on white: the audit reports link text
            // in it as "nearly passed". Genuine contrast failures still fail.
            if issue.auditType == .contrast, issue.compactDescription.contains("nearly passed") {
                return true
            }
            if issue.auditType == .contrast, let element = issue.element, element.frame.maxY > glassTop {
                return true
            }
            // Rows resting under or partially clipped below the floating search field can report `element == nil` for
            // their inner `.accessibilityElement(children: .ignore)` nodes (D96, amended 2026-11-23). Any finding with a
            // resolved element above `glassTop` still fails.
            if glassTop < .infinity, issue.element == nil,
               issue.auditType == .contrast || issue.auditType == .textClipped {
                return true
            }
            // iOS's own hidden "Search" button that belongs to the floating search field (no identifier; on an iPhone 16
            // it sits invisibly mid-list and is measured against nothing). Halo's buttons carry identifiers (D96, amended
            // 2026-11-23 after the iPhone 16 run).
            if issue.auditType == .contrast, glassTop < .infinity, let element = issue.element,
               [.button, .staticText].contains(element.elementType), element.label == "Search", element.identifier.isEmpty {
                return true
            }
            // D96 (amended 2026-11-30): contrast under the top bar's glass or a floating pill is measured through the glass.
            if issue.auditType == .contrast, let element = issue.element,
               element.frame.minY < topBarBottom || pillFrames.contains(where: { $0.intersects(element.frame) }) {
                return true
            }
            // D96 (amended 2026-11-30): text not wholly on screen (a footer below the bottom edge) is measured against nothing.
            if issue.auditType == .contrast, let element = issue.element, !windowFrame.contains(element.frame) {
                return true
            }
            // D132: the glass title capsule and the panel's tabs sit in bars that iOS doesn't let grow; like Apple's own bar items
            // they show the Large Content Viewer on a long press instead. Only their text-size findings are skipped.
            if issue.auditType == .dynamicType || issue.auditType == .textClipped, let element = issue.element,
               element.identifier == "toolbar-title" || element.identifier.hasPrefix("panel-tab-") {
                return true
            }
            // D132 (amended 2026-12-04, M27-6): a sheet's own bar buttons (Cancel, Done) are system bar items too, shown in the
            // Large Content Viewer on a long press. Only their "partially unsupported" finding is skipped, not clipping.
            if issue.auditType == .dynamicType, let element = issue.element, element.elementType == .button,
               element.frame.maxY <= topBarBottom + 1 {
                return true
            }
            // Ignore Apple's system keyboard predictive-text cells (TextInputUI), outside Halo's view hierarchy.
            // D96 (amended 2026-11-30, founder): "Potentially inaccessible text" without an element can't be located; on the
            // iPhone 16 one came and went on a different Settings page each run, with or without a change. With an element it fails.
            if issue.element == nil, issue.compactDescription.contains("Potentially inaccessible text") {
                return true
            }
            if issue.detailedDescription.contains("TUIPredictionViewCell") {
                return true
            }
            if issue.auditType == .contrast, let frame = issue.element?.frame, cardFaces.contains(where: { $0.insetBy(dx: -1, dy: -1).contains(frame) }) {
                return true
            }
            if issue.auditType == .contrast, let frame = issue.element?.frame, lookTiles.contains(where: { $0.insetBy(dx: -1, dy: -1).contains(frame) }) {
                return true
            }
            // The scope and pattern capsules on the look preview: the audit flags them over a scene, yet their text measured 17.9:1 in the
            // screenshot (2026-12-28). `ColorContrastTests` checks the pair over any picture.
            // The pattern button's finding carries no identifier, so it is matched by the button's frame.
            if issue.auditType == .contrast, let element = issue.element,
               element.identifier == "bg-scope-label" || patternToggle.map({ $0.insetBy(dx: -1, dy: -1).contains(element.frame) }) == true {
                return true
            }
            // An emoji is a colour glyph, not text on a background: a contrast measure has nothing to judge (card templates, M25).
            if issue.auditType == .contrast, let label = issue.element?.label, !label.isEmpty,
               label.unicodeScalars.allSatisfy({ $0.properties.isEmojiPresentation || $0.properties.isEmoji && $0.value > 0x238C || $0.value == 0xFE0F || $0.value == 0x200D }) {
                return true
            }
            let label = issue.element?.label ?? "unknown"
            let type = issue.element?.elementType.rawValue ?? 0
            let frame = issue.element.map { "\($0.frame)" } ?? "?"
            failures.append("\(issue.compactDescription) | \(issue.detailedDescription) | label='\(label)' type=\(type) frame=\(frame)")
            return true
        }
        // A pass that runs out of time on the device ("Audit failed to complete in time", code -56) found nothing yet: it is run
        // once more before the test fails on it (M21-5, seen on the iPhone 16).
        func runAudit(_ types: XCUIAccessibilityAuditType) throws {
            do { try app.performAccessibilityAudit(for: types, handler) } catch let error as NSError where error.code == -56 {
                waitUntilStill(app)
                try app.performAccessibilityAudit(for: types, handler)
            }
        }
        // Contrast is measured first on the screen as drawn; the Dynamic Type checks enlarge text and may reflow it.
        try runAudit(.contrast)
        waitUntilStill(app)
        try runAudit(XCUIAccessibilityAuditType.all.subtracting([.contrast, .dynamicType, .textClipped]))
        waitUntilStill(app)
        // D131: Apple's Dynamic Type checks are forecasts about larger text ("partially unsupported", "may be clipped at larger
        // Dynamic Type sizes"). They run only in the largest-text run, where real clipping is measured.
        if includeTextSize {
            try runAudit([.dynamicType, .textClipped])
        }
        if !failures.isEmpty {
            XCTFail("Accessibility audit \(screen) found \(failures.count) issue(s):\n" + failures.joined(separator: "\n"))
        }
    }

    /// Waits until the screen has stopped moving: the frames of its first labels and cells are the same in four reads in a row.
    /// The audit measures contrast and clipping against what is drawn, so it must not start while a list is still decelerating
    /// after a swipe or a timeline is still scrolling to its newest message (M21-5). Each read is a round trip to the app, so
    /// the loop needs no sleep; it gives up after `maxReads` and lets the audit report what it sees.
    @MainActor
    func waitUntilStill(_ app: XCUIApplication, maxReads: Int = 60) {
        // One snapshot per read: querying elements by index fails the test when one disappears between the count and the read.
        func signature() -> [CGRect] {
            guard let root = try? app.snapshot() else { return [] }  // best-effort: an unreadable tree counts as a change
            var cells: [CGRect] = [], labels: [CGRect] = []
            var queue: [any XCUIElementSnapshot] = [root]
            while !queue.isEmpty {
                let node = queue.removeFirst()
                if node.elementType == .cell, cells.count < 4 { cells.append(node.frame) }
                if node.elementType == .staticText, labels.count < 12 { labels.append(node.frame) }
                queue.append(contentsOf: node.children)
            }
            return cells + labels
        }
        var previous = signature()
        var equalReads = 0
        for _ in 0..<maxReads {
            let current = signature()
            equalReads = current == previous ? equalReads + 1 : 0
            if equalReads >= 4 { return }
            previous = current
        }
    }

    /// The Chats root screen (identified by the root toolbar's Settings avatar button; the header intentionally has no title).
    @MainActor
    func chatsRoot(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["settings"]
    }

    /// Closes the keyboard or a composer panel by dragging the conversation (COMPOSER_PANELS §3). A tap could land on a
    /// message (a photo opens the full-screen viewer), so the tests drag instead.
    @MainActor
    func dismissComposerInput(_ app: XCUIApplication) {
        // Like Messages: the keyboard follows a drag that reaches into it (interactive dismissal); a panel closes as soon
        // as the conversation is dragged.
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)))
    }

    /// Skips a test that taps keys when this simulator shows no software keyboard (a hardware keyboard is connected: its keys
    /// exist but lie off screen). `scripts/prepush.sh` turns that hiding off (`AutomaticMinimizationEnabled`). A skip is not a pass.
    @MainActor
    func requireSoftwareKeyboard(_ app: XCUIApplication) throws {
        // On a physical device, the first key element in accessibility order may be non-hittable while the keyboard
        // is still animating or for auxiliary keys; check whether any software key is hittable after a brief wait.
        _ = app.keys.firstMatch.waitForExistence(timeout: 2)
        let hasHittableKey = app.keys.allElementsBoundByIndex.contains(where: \.isHittable)
        try XCTSkipUnless(hasHittableKey, "No software keyboard: a hardware keyboard is connected to this simulator.")
    }

    /// Back to the chat list. On the iPad the list is the always-visible sidebar, so the first navigation button is its
    /// show/hide toggle, not a back button: tapping it would hide the list.
    @MainActor
    func returnToChatList(_ app: XCUIApplication) {
        // Up to three levels: a collection's own page sits on "Services".
        for _ in 0..<3 {
            if chatsRoot(app).exists, chatsRoot(app).isHittable { return }
            let back = app.navigationBars.buttons.element(boundBy: 0)
            guard back.waitForExistence(timeout: 3) else { return }
            back.tap()
            if chatsRoot(app).waitForExistence(timeout: 1.5) { return }
        }
    }

    @MainActor
    /// A fresh install shows "What's New" and the notifications prompt over the chats; answer both so tests see the app.
    func dismissFirstRunSheets(_ app: XCUIApplication) {
        for _ in 0..<3 {
            let whatsNew = app.buttons["Continue"]
            let skip = app.buttons["skip-notifications"]
            if whatsNew.waitForExistence(timeout: 1.5), app.staticTexts["What's New in Halo"].exists { whatsNew.tap(); continue }
            if skip.exists { skip.tap(); continue }
            break
        }
    }

    /// Closes "What's New" when it is over the chats now. The app decides on it after the chats are drawn, so on a busy Mac it can
    /// come up when `dismissFirstRunSheets` has already looked. Returns whether it was there.
    @MainActor @discardableResult
    func closeLateWhatsNew(_ app: XCUIApplication) -> Bool {
        let title = app.staticTexts["What's New in Halo"], done = app.buttons["Continue"]
        guard title.exists, done.exists else { return false }
        done.tap()
        return title.waitForNonExistence(timeout: 5)
    }

    @MainActor
    func openFirstChat(_ app: XCUIApplication) throws {
        if !chatsRoot(app).waitForExistence(timeout: 3) {
            let back = app.navigationBars.buttons.element(boundBy: 0)
            if back.exists { back.tap() }
        }
        guard chatsRoot(app).waitForExistence(timeout: 5) else {
            throw XCTSkip("App is signed out; skipping signed-in composer UI check.")
        }

        let showAll = app.buttons["focus-show-all"]
        if showAll.exists {
            showAll.tap()
            _ = showAll.waitForNonExistence(timeout: 2)
        }

        // Open the first non-gallery chat row so the composer (and its sticker button) is shown.
        let cells = app.collectionViews.firstMatch.cells
        guard cells.firstMatch.waitForExistence(timeout: 5) else {
            throw XCTSkip("No chats available on this simulator.")
        }
        var openedChat = false
        for index in 0..<min(cells.count, 5) {
            let cell = cells.element(boundBy: index)
            if cell.staticTexts["Services"].exists { continue }
            closeLateWhatsNew(app)
            cell.tap()
            let composer = app.buttons["sticker-button"]
            var hasOpened = composer.waitForExistence(timeout: 8)
            if !hasOpened, closeLateWhatsNew(app) {  // it took the tap
                cell.tap()
                hasOpened = composer.waitForExistence(timeout: 8)
            }
            if hasOpened {
                openedChat = true
                break
            }
            // iPhone: the room covers the list, go back. iPad: the list stays in the sidebar beside the room (and the
            // first bar button there would hide the sidebar), so just try the next row.
            if !cells.firstMatch.isHittable {
                let back = app.navigationBars.buttons.element(boundBy: 0)
                if back.exists { back.tap() }
            }
        }
        guard openedChat else {
            throw XCTSkip("No room with a sticker button found on this simulator.")
        }
    }

    /// Removes the account that isn't current from the open switcher and waits for it to go.
    @MainActor
    func removeOtherAccount(_ app: XCUIApplication, rows: XCUIElementQuery) {
        let other = rows.matching(NSPredicate(format: "NOT (label CONTAINS %@)", "Current account")).firstMatch
        guard other.exists else { return }
        other.swipeLeft()
        app.buttons["Remove"].firstMatch.tap()
        let confirm = app.alerts.buttons["Remove"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Removing asks first")
        confirm.tap()
        let gone = NSPredicate(format: "count == 1")
        let expectation = XCTNSPredicateExpectation(predicate: gone, object: rows)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 60), .completed, "The removed account leaves the list")
        if app.buttons["Done"].exists { app.buttons["Done"].tap() }
    }

    /// A room of the signed-in test account with `count` messages of its own ("<name> 1" … "<name> N"), created once on the
    /// dev homeserver and reused afterwards, so the keyboard checks don't depend on whatever the account's rooms hold.
    /// Skips when the homeserver settings (`HALO_UI_TEST_*`) aren't given.
    static func fixtureRoom(named name: String, messages count: Int, invitingPeer: Bool = false, encrypted: Bool = false,
                                    location: Bool = false, threadReplies: Int = 0, linkToFirst: Bool = false) async throws {
        let env = ProcessInfo.processInfo.environment
        // On a phone the test runner may have no Local Network access: `scripts/ui-fixtures.py prepare` makes these rooms from the Mac.
        if env["HALO_UI_TEST_FIXTURES"] == "prepared" { return }
        guard let server = env["HALO_UI_TEST_HOMESERVER"],
              let user = env["HALO_UI_TEST_USER"], let password = env["HALO_UI_TEST_PASSWORD"] else {
            throw XCTSkip("Set HALO_UI_TEST_HOMESERVER, HALO_UI_TEST_USER, HALO_UI_TEST_PASSWORD: the room is made on the dev homeserver.")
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
        let login = try await call("POST", "/_matrix/client/v3/login", body: [
            "type": "m.login.password", "identifier": ["type": "m.id.user", "user": user], "password": password,
            "initial_device_display_name": "Halo UI test fixtures"])
        guard let token = login["access_token"] as? String else { throw XCTSkip("The test account can't sign in to make the room.") }
        func encoded(_ id: String) -> String { id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id }
        for room in (try await call("GET", "/_matrix/client/v3/joined_rooms", token: token))["joined_rooms"] as? [String] ?? [] {
            let state = try await call("GET", "/_matrix/client/v3/rooms/\(encoded(room))/state/m.room.name", token: token)
            if state["name"] as? String == name {
                _ = try await call("POST", "/_matrix/client/v3/logout", token: token, body: [:])
                return
            }
        }
        var creation: [String: Any] = ["name": name, "preset": "private_chat"]
        if encrypted {
            creation["initial_state"] = [["type": "m.room.encryption", "state_key": "", "content": ["algorithm": "m.megolm.v1.aes-sha2"]]]
        }
        if invitingPeer {
            // The dev peer (`HALO_UI_TEST_PEER_USER`: a Matrix ID, or the part before the colon) shares the room, so a card has someone to go to.
            guard let peer = env["HALO_UI_TEST_PEER_USER"], !peer.isEmpty else { throw XCTSkip("Set HALO_UI_TEST_PEER_USER: a card needs a second person in the room.") }
            let domain = (login["user_id"] as? String)?.split(separator: ":", maxSplits: 1).last.map(String.init) ?? ""
            creation["invite"] = [peer.hasPrefix("@") ? peer : "@\(peer):\(domain)"]
        }
        let created = try await call("POST", "/_matrix/client/v3/createRoom", token: token, body: creation)
        guard let room = created["room_id"] as? String else { throw XCTSkip("The test account can't create the room.") }
        var first: String?
        for index in stride(from: 1, through: count, by: 1) {  // none for 0
            if count <= 5 { try await Task.sleep(for: .milliseconds(500)) }  // a burst right after the join was once missing from the app
            let sent = try await call("PUT", "/_matrix/client/v3/rooms/\(encoded(room))/send/m.room.message/\(UUID().uuidString)", token: token,
                                      body: ["msgtype": "m.text", "body": "\(name) \(index)"])
            first = first ?? sent["event_id"] as? String
        }
        // Replies in a thread that the first message starts.
        for index in stride(from: 1, through: threadReplies, by: 1) {
            guard let first else { break }
            let relation: [String: Any] = ["rel_type": "m.thread", "event_id": first, "is_falling_back": true, "m.in_reply_to": ["event_id": first]]
            _ = try await call("PUT", "/_matrix/client/v3/rooms/\(encoded(room))/send/m.room.message/\(UUID().uuidString)", token: token,
                               body: ["msgtype": "m.text", "body": "\(name) reply \(index)", "m.relates_to": relation])
        }
        if linkToFirst, let first {
            _ = try await call("PUT", "/_matrix/client/v3/rooms/\(encoded(room))/send/m.room.message/\(UUID().uuidString)", token: token,
                               body: ["msgtype": "m.text", "body": "Back to the start", "format": "org.matrix.custom.html",
                                      "formatted_body": "<a href=\"https://matrix.to/#/\(encoded(room))/\(encoded(first))\">Back to the start</a>"])
        }
        if location {
            _ = try await call("PUT", "/_matrix/client/v3/rooms/\(encoded(room))/send/m.room.message/\(UUID().uuidString)", token: token,
                               body: ["msgtype": "m.location", "body": "Ferry Building", "geo_uri": "geo:37.7955,-122.3937"])
        }
        _ = try await call("POST", "/_matrix/client/v3/logout", token: token, body: [:])
    }

    /// Opens the chat called `name` from the chat list (waits for a freshly made room to sync in).
    @MainActor
    func openRoom(_ app: XCUIApplication, named name: String) throws {
        if !chatsRoot(app).waitForExistence(timeout: 3) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        if app.buttons["focus-show-all"].exists { app.buttons["focus-show-all"].tap() }
        let row = app.collectionViews.firstMatch.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
        // A chat made just now arrives at the top; one an earlier run made may be far down the lazy list.
        if !row.waitForExistence(timeout: 10) {
            for _ in 0..<15 where !row.exists { app.collectionViews.firstMatch.swipeUp() }
        }
        guard row.waitForExistence(timeout: 30) else { throw XCTSkip("The signed-in account doesn't have the room \(name).") }
        closeLateWhatsNew(app)
        // A row under the fade at the bottom still counts as hittable.
        for _ in 0..<4 where !row.isHittable || row.frame.maxY > app.frame.height * 0.85 { app.collectionViews.firstMatch.swipeUp(velocity: .slow) }
        row.tap()
        let composer = app.buttons["sticker-button"]
        // The sheet can also come up between the look above and the tap, which it then takes. Only then is the tap repeated.
        if !composer.waitForExistence(timeout: 8), closeLateWhatsNew(app) { row.tap() }
        XCTAssertTrue(composer.waitForExistence(timeout: 8), "\(name): the room opens with its composer")
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
        closeLateWhatsNew(app)
    }

    /// The chat list's search field, pulled into view: on iPhone it is hidden until the list is pulled down.
    @MainActor
    func chatSearchField(_ app: XCUIApplication) -> XCUIElement {
        let field = app.searchFields.firstMatch
        for _ in 0..<15 where !(field.exists && field.isHittable) {
            app.collectionViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
                .press(forDuration: 0.05, thenDragTo: app.collectionViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
            _ = field.waitForExistence(timeout: 1)
        }
        return field
    }

    /// The drawn message whose text contains `text`.
    @MainActor
    func message(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// The drawn message whose text contains `text` and sits lowest on screen (the newest of them).
    @MainActor
    func lowestMessage(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        let found = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text))
        _ = found.firstMatch.waitForExistence(timeout: 10)
        return found.allElementsBoundByIndex.max { $0.frame.maxY < $1.frame.maxY } ?? found.firstMatch
    }
}
