import UIKit
import XCTest

/// An open room: where it opens, how it follows the keyboard, its messages and its info page.
final class RoomUITests: HaloUITestCase {
    /// Holding back must open nothing: iOS's history list was a long blank bubble over Halo's untitled screens. A list
    /// covers the button, so it staying hittable says none opened. A tap and the edge swipe still go back.
    @MainActor
    func testHoldingBackOpensNoMenu() async throws {
        let name = "Back button chat"
        try await Self.fixtureRoom(named: name, messages: 2, threadReplies: 2)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        let replies = app.buttons["thread-replies"].firstMatch
        XCTAssertTrue(replies.waitForExistence(timeout: 10), "The message that started the thread says so")
        replies.tap()
        let thread = app.navigationBars.staticTexts["Thread"]
        XCTAssertTrue(thread.waitForExistence(timeout: 10), "The thread is open, with two screens underneath")
        let back = app.navigationBars.buttons.element(boundBy: 0)
        // The finger leaves the button before it lifts, which would keep a list open instead of going back.
        back.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.5, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.7)))
        XCTAssertTrue(back.isHittable, "Nothing opened over the back button")
        back.tap()
        XCTAssertTrue(app.buttons["roomInfo"].waitForExistence(timeout: 10), "The tap goes back to the chat")
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 10), "A swipe from the edge goes back to the chat list")
    }

    /// Founder report (2026-11-23): opening a room without messages froze the app (seen in a room whose only event
    /// is the join). Opens the chats named "Empty…" (rooms without messages; `create-fixtures.py` makes one) and checks each shows
    /// its empty state and stays responsive.
    @MainActor
    func testEmptyRoomStaysResponsive() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 3) {
            returnToChatList(app)
        }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        if app.buttons["focus-show-all"].exists { app.buttons["focus-show-all"].tap() }
        let rows = app.collectionViews.firstMatch.cells.containing(NSPredicate(format: "label BEGINSWITH[c] 'empty'"))
        let emptyRow = app.collectionViews.firstMatch.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'empty'"))
        guard emptyRow.firstMatch.waitForExistence(timeout: 5) || rows.firstMatch.exists else { throw XCTSkip("No empty room on this account.") }
        // Names first: the list re-sorts while rooms are visited, so rows are found by name, not position.
        let names = emptyRow.allElementsBoundByIndex.map { String($0.label.split(separator: ",").first ?? "") }
        let wanted = Array(names.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(5))
        for (index, name) in wanted.enumerated() {
            let row = app.collectionViews.firstMatch.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
            guard row.waitForExistence(timeout: 5) else { XCTFail("\(name): row not found"); continue }
            let opened = Date()
            row.tap()
            let composer = app.descendants(matching: .any)["composer"].firstMatch
            XCTAssertTrue(composer.waitForExistence(timeout: 5), "\(name): the composer shows")
            let emptyState = app.descendants(matching: .any)["empty-room"].firstMatch.waitForExistence(timeout: 5)
            let note = XCTAttachment(string: String(format: "%@ opened in %.2f s", name, Date().timeIntervalSince(opened)))
            note.name = "empty-room-open"
            note.lifetime = .keepAlways
            add(note)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "empty-room-\(index)"
            shot.lifetime = .keepAlways
            add(shot)
            // Test data can gain messages (another run may post into these rooms); the empty state is checked only
            // while the room has no message rows. Responsiveness below is checked either way.
            let hasMessages = app.descendants(matching: .any)["unreadable-message"].firstMatch.exists
                || app.descendants(matching: .any).matching(identifier: "message-row").firstMatch.exists
                || app.images.firstMatch.exists  // photos (other tests post some into this room)
            if !hasMessages { XCTAssertTrue(emptyState, "\(name): an empty room says so instead of a blank list") }
            composer.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3), "\(name): the keyboard opens")
            try requireSoftwareKeyboard(app)
            // Real key taps (XCUIElement.typeText may touch the screen, which a person typing doesn't).
            app.keys.matching(NSPredicate(format: "label ==[c] 'h'")).firstMatch.tap()
            app.keys.matching(NSPredicate(format: "label ==[c] 'i'")).firstMatch.tap()
            app.buttons["sticker-button"].tap()
            XCTAssertTrue(app.buttons["panel-tab-emoji"].waitForExistence(timeout: 3), "\(name): the emoji panel opens")
            app.buttons["panel-tab-emoji"].tap()
            XCTAssertTrue(app.buttons["emoji-delete"].waitForExistence(timeout: 3))
            app.buttons["emoji-delete"].tap()
            app.buttons["emoji-delete"].tap()
            returnToChatList(app)
            XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 5), "\(name): back to the chat list")
        }
    }

    /// A picture or video filling the screen turns with an iPhone (M21-8); the rest of Halo stays portrait there.
    @MainActor
    func testMediaViewersTurnWithTheIPhone() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("An iPad turns everywhere.") }
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        returnToChatList(app)
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        defer { XCUIDevice.shared.orientation = .portrait }
        func turns(toWide wide: Bool, within seconds: TimeInterval = 5) -> Bool {
            let expected = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    let frame = app.windows.firstMatch.frame
                    return (frame.width > frame.height) == wide
                }, object: nil)
            return XCTWaiter.wait(for: [expected], timeout: seconds) == .completed
        }
        func attach(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertFalse(turns(toWide: true, within: 2), "The chat list stays portrait")
        var viewed: [String] = []
        let kinds = [("Photo", "label == 'Image' OR identifier == 'photo-slice-open'", "photo-viewer-done"), ("Video", "identifier == 'video-play-button'", "video-viewer-done")]
        for (kind, media, closeButton) in kinds {
            returnToChatList(app)
            let chat = app.collectionViews.firstMatch.buttons.matching(
                NSPredicate(format: "label CONTAINS %@ AND NOT label BEGINSWITH 'Services'", kind)).firstMatch
            guard chat.waitForExistence(timeout: 5) else { continue }
            chat.tap()
            let query = app.descendants(matching: .any).matching(NSPredicate(format: media))
            guard query.firstMatch.waitForExistence(timeout: 5) else { continue }
            /// The lowest one on screen: indices change as rows come and go, its place must not.
            func lowest() -> XCUIElement? {
                query.allElementsBoundByIndex.filter(\.isHittable).max { $0.frame.minY < $1.frame.minY }
            }
            let shown = try XCTUnwrap(lowest(), "\(kind): one is on screen")
            XCTAssertFalse(turns(toWide: true, within: 1), "\(kind): the chat stays portrait")
            let before = shown.frame
            shown.tap()
            let close = app.buttons[closeButton]
            XCTAssertTrue(close.waitForExistence(timeout: 20), "\(kind): the viewer opens")
            XCTAssertTrue(turns(toWide: true), "\(kind): the viewer turns with the phone")
            attach("\(kind)-sideways")
            if !close.isHittable { app.windows.firstMatch.tap() }  // the buttons hide on a tap
            close.tap()
            XCTAssertTrue(turns(toWide: false), "\(kind): back in the chat, portrait again while the phone is still sideways")
            XCTAssertTrue(query.firstMatch.waitForExistence(timeout: 3))
            attach("\(kind)-back")
            XCTAssertEqual(try XCTUnwrap(lowest()).frame.minY, before.minY, accuracy: 2, "\(kind): the chat didn't move behind the viewer")
            viewed.append(kind)
        }
        try XCTSkipIf(viewed.isEmpty, "No chat ending in a photo or video on this account.")
        let note = XCTAttachment(string: "Viewed: " + viewed.joined(separator: ", "))
        note.name = "viewed"
        note.lifetime = .keepAlways
        add(note)
    }

    /// Jumping to a message on the chat's last screen moves nothing, and left "Jump to bottom" over a list that was at its end.
    @MainActor
    func testJumpingToAMessageOnTheLastScreenShowsNoJumpButton() async throws {
        let name = "Keyboard long room"
        try await Self.fixtureRoom(named: name, messages: 60)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 15) else { throw XCTSkip("App is signed out.") }
        let field = chatSearchField(app)
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("\(name) 58")
        let hit = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search-hit-' AND label CONTAINS %@", "\(name) 58")).firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 20), "The message is found")
        hit.tap()
        XCTAssertTrue(app.descendants(matching: .any)["timeline"].waitForExistence(timeout: 10), "The hit opens its chat")
        let newest = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "\(name) 60")).firstMatch
        XCTAssertTrue(newest.waitForExistence(timeout: 10), "The newest message is on the same screen")
        XCTAssertTrue(app.buttons["jump-to-bottom"].waitForNonExistence(timeout: 5), "The chat is at its end: there is nothing to jump to")
        // It must not come back once the jump has settled.
        XCTAssertFalse(app.buttons["jump-to-bottom"].waitForExistence(timeout: 3))
    }

    /// A tapped notification or a link for the chat that is already open goes to its message, every time (founder 2027-01-01: the
    /// chat stayed where it was). Both open the chat the same way; a link is the one a test can tap.
    @MainActor
    func testAMessageOfTheOpenChatIsGoneToEveryTime() async throws {
        let name = "Message link fixture"
        try await Self.fixtureRoom(named: name, messages: 40, linkToFirst: true)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        let first = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "\(name) 1")).firstMatch
        for attempt in 1...2 {
            let link = message(app, "Back to the start")
            XCTAssertTrue(link.waitForExistence(timeout: 10), "The link is the newest message (\(attempt))")
            waitUntilStill(app)
            link.tap()
            XCTAssertTrue(first.waitForExistence(timeout: 10), "The chat goes to the message (\(attempt))")
            let newest = app.buttons["jump-to-bottom"]
            XCTAssertTrue(newest.waitForExistence(timeout: 5))
            newest.tap()
        }
    }

    /// In-chat search (MESSAGE_SEARCH FR-8, founder 2026-11-29): no bar at the top; the composer's field becomes "Search" with
    /// the keyboard up, the attach/emoji/mic controls give way to a close button, and closing gives the composer back with its
    /// draft. It starts from Room info: the conversation's top bar has no search button.
    @MainActor
    func testInChatSearchTakesTheComposersPlace() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openFirstChat(app)
        func shot(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        let leftover = (composer.value as? String).flatMap { $0.isEmpty || $0 == "Message" ? nil : $0 }
        // Type a draft at the end of whatever is there, so the test can take exactly its own text away again.
        composer.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.9)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        composer.typeText("zq")
        let draft = (composer.value as? String) ?? ""
        XCTAssertTrue(draft.hasSuffix("zq"), "The draft is typed")
        defer {
            let close = app.buttons["room-search-close"]
            if close.exists { close.tap() }
            if composer.waitForExistence(timeout: 3), let current = composer.value as? String, current.hasSuffix("zq") {
                composer.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.9)).tap()
                if app.keyboards.firstMatch.waitForExistence(timeout: 3) {
                    composer.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))
                }
            }
        }

        XCTAssertFalse(app.buttons["room-search-button"].exists, "No search button in the conversation's top bar")
        app.buttons["roomInfo"].tap()
        XCTAssertTrue(app.buttons["roomQuickMute"].waitForExistence(timeout: 5))
        app.buttons["Search in chat"].firstMatch.tap()
        let field = app.textFields["room-search-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 3), "The composer becomes the search field")
        XCTAssertEqual(field.placeholderValue, "Search")
        XCTAssertFalse(composer.exists, "One text field at a time")
        XCTAssertFalse(app.buttons["attachment-button"].exists)
        XCTAssertFalse(app.buttons["sticker-button"].exists)
        XCTAssertFalse(app.buttons["voice-button"].exists || app.buttons["send-button"].exists)
        XCTAssertFalse(app.buttons["room-search-done"].exists, "No search bar at the top")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3), "The keyboard stays up for the search")
        let keyboard = app.keyboards.firstMatch
        XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY + 1, "The search field sits above the keyboard")
        XCTAssertGreaterThan(field.frame.minY, app.frame.height / 3, "The search field is at the bottom, not under the top bar")
        field.typeText("e")
        XCTAssertTrue(app.descendants(matching: .any)["room-search-bar"].exists)
        // ↑ ↓ sit in the field's row, between it and ×; no match count is shown (founder, 2026-11-29).
        let previous = app.buttons["room-search-prev"], next = app.buttons["room-search-next"], close = app.buttons["room-search-close"]
        XCTAssertTrue(previous.exists && next.exists && close.exists)
        // The row still rises with the keyboard, and each frame below is read on its own: measure once it has stopped.
        var last = CGRect.null
        let stopped = NSPredicate { _, _ in
            defer { last = field.frame }
            return field.frame == last
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: stopped, object: nil)], timeout: 10), .completed)
        for button in [previous, next, close] {
            // Bottom-aligned like the composer's buttons: at large text sizes the field grows taller than them.
            XCTAssertEqual(button.frame.maxY, field.frame.maxY, accuracy: 4, "\(button.identifier) is in the search field's row")
        }
        XCTAssertLessThan(field.frame.maxX, previous.frame.minX)
        XCTAssertLessThan(previous.frame.minX, next.frame.minX)
        XCTAssertLessThan(next.frame.maxX, close.frame.minX)
        let searchBar = app.descendants(matching: .any)["room-search-bar"]
        XCTAssertEqual(searchBar.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^[0-9]+ of [0-9]+\\+?$")).count, 0, "No match count")
        shot("in-chat-search")

        app.buttons["room-search-close"].tap()
        XCTAssertTrue(composer.waitForExistence(timeout: 3), "Closing search gives the composer back")
        XCTAssertFalse(field.exists)
        XCTAssertEqual(composer.value as? String, draft, "The draft is kept")
        XCTAssertTrue(app.buttons["attachment-button"].exists && app.buttons["sticker-button"].exists)

        // Take the test's own text away again.
        composer.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.9)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        composer.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))
        XCTAssertEqual((composer.value as? String).flatMap { $0.isEmpty || $0 == "Message" ? nil : $0 }, leftover)
        dismissComposerInput(app)
    }

    /// COMPOSER_PANELS AC-CP1 / TIMELINE §6: while the keyboard opens and closes, the conversation moves with the composer on
    /// every drawn frame (no jump, no lag, no settling afterwards), at the newest message and scrolled up into history alike,
    /// so what the reader sees above the composer stays the same. Both positions come from `ComposerMotionTrace`
    /// (presentation layers, matched by display-frame time).
    @MainActor
    func testTimelineMovesWithKeyboard() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-halo.debug.composerTrace", "YES"]
        app.launch()
        dismissFirstRunSheets(app)
        try openFirstChat(app)
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["timeline-trace"].firstMatch.waitForExistence(timeout: 5))
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)

        func trace(_ id: String) -> [Int: Double] {
            let element = app.descendants(matching: .any)[id].firstMatch
            guard element.exists, let text = element.value as? String else { return [:] }
            var frames: [Int: Double] = [:]
            for sample in text.split(separator: ",") {
                let parts = sample.split(separator: "@")
                if parts.count == 2, let time = Int(parts[0]), let y = Double(parts[1]) { frames[time] = y }
            }
            return frames
        }
        var results: [(label: String, drift: Double, moved: Double)] = []
        /// The largest per-frame change in the distance between the composer and the conversation's content, against the
        /// distance at rest, over the last 240 frames (the whole keyboard movement and the settling after it).
        func measure(_ label: String) {
            let field = trace("composer-trace")
            let content = trace("timeline-trace")
            let times = Set(field.keys).intersection(content.keys).sorted()
            let gaps = times.compactMap { time -> Double? in
                guard let fieldY = field[time], let contentY = content[time] else { return nil }
                return fieldY - contentY
            }
            let fieldYs = times.compactMap { field[$0] }
            guard let settled = gaps.last, let low = fieldYs.min(), let high = fieldYs.max() else {
                results.append((label, .infinity, 0))
                return
            }
            let drift = gaps.map { abs($0 - settled) }.max() ?? 0
            results.append((label, drift, high - low))
            let frames = zip(times, gaps).map { "\($0.0): field \(String(format: "%.1f", field[$0.0] ?? 0)) gap \(String(format: "%.1f", $0.1))" }
            let note = XCTAttachment(string: "\(label): drift \(String(format: "%.1f", drift)) pt, composer moved \(String(format: "%.1f", high - low)) pt over \(times.count) frames\n" + frames.joined(separator: "\n"))
            note.name = "timeline-keyboard-\(label)"
            note.lifetime = .keepAlways
            add(note)
        }
        func openAndClose(_ label: String) {
            composer.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
            _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
            measure("\(label)-open")
            // A tap on the conversation's empty edge closes the keyboard without scrolling it.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.4)).tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
            _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
            measure("\(label)-close")
        }

        openAndClose("newest")
        // Scrolled up into history (the "jump to bottom" button shows): the same messages stay above the composer.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)))
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
        let scrolledUp = app.buttons["jump-to-bottom"].exists
        if scrolledUp { openAndClose("history") }

        for result in results {
            XCTAssertGreaterThan(result.moved, 150, "\(result.label): the composer moved with the keyboard")
            XCTAssertLessThan(result.drift, 1.5, "\(result.label): the conversation moves with the composer on every frame")
        }
        if !scrolledUp {
            let note = XCTAttachment(string: "The first chat is too short to scroll up: only the newest-message case was checked.")
            note.name = "timeline-keyboard-history-not-checked"
            note.lifetime = .keepAlways
            add(note)
        }
        returnToChatList(app)
    }

    /// A long press on a button inside a bubble opens the message menu only: lifting the finger must not also run the button
    /// (the location card opening Maps). A tap still runs it.
    @MainActor
    func testLongPressOnBubbleButtonOpensOnlyTheMessageMenu() async throws {
        let name = "Bubble press fixture chat"
        try await Self.fixtureRoom(named: name, messages: 1, location: true)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ferry Building")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "the location card is drawn")

        card.press(forDuration: 1.0)
        let menu = app.buttons["selectMessages"]
        XCTAssertTrue(menu.waitForExistence(timeout: 3), "the long press opens the message menu")
        XCTAssertFalse(app.wait(for: .runningBackground, timeout: 6), "the long press must not also open Maps")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()  // the dimmed area above the sheet closes it
        XCTAssertTrue(menu.waitForNonExistence(timeout: 5))
        card.tap()
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10), "a tap still opens the location")
        XCUIApplication(bundleIdentifier: "com.apple.Maps").terminate()
        app.activate()

        // The same bubble wrapper still passes the double tap to the row.
        let text = message(app, "\(name) 1")
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        let chip = app.buttons["👍 1"]
        let reacted = chip.exists
        text.doubleTap()
        XCTAssertTrue(reacted ? chip.waitForNonExistence(timeout: 10) : chip.waitForExistence(timeout: 10), "a double tap toggles 👍")
        text.doubleTap()  // back as it was
    }

    /// The last drawn y of a `ComposerMotionTrace` element (window points), as the debug build exposes it.
    @MainActor
    private func traceY(_ app: XCUIApplication, _ id: String) -> Double? {
        let element = app.descendants(matching: .any)[id].firstMatch
        guard element.exists, let text = element.value as? String, let last = text.split(separator: ",").last else { return nil }
        return last.split(separator: "@").last.flatMap { Double($0) }
    }

    // MARK: Keyboard follow in rooms of a known length (TIMELINE §6, COMPOSER_PANELS AC-CP1c-e)

    /// A short room (no scrolling) with the keyboard: opening it, the newest message stays just above the composer with
    /// the same gap as before, the oldest one stays on screen below the top bar (the room's top margin is recomputed from
    /// the geometry as the keyboard shrinks the space), and closing the keyboard puts everything back.
    @MainActor
    func testShortRoomStaysAboveComposerWithKeyboard() async throws {
        try await Self.fixtureRoom(named: "Keyboard short chat", messages: 3)
        let app = XCUIApplication()
        app.launchArguments += ["-halo.debug.composerTrace", "YES"]
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: "Keyboard short chat")
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["timeline-trace"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["jump-to-bottom"].exists, "The room is short: there is nothing to scroll")

        func look(_ label: String) throws -> (gap: Double, composerTop: Double) {
            _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
            let first = message(app, "Keyboard short chat 1"), last = lowestMessage(app, "Keyboard short chat ")
            _ = last.waitForExistence(timeout: 10)
            if !(first.exists && last.exists) { let tree = XCTAttachment(string: app.debugDescription); tree.name = "short-room-tree"; tree.lifetime = .keepAlways; add(tree) }
            XCTAssertTrue(first.exists && last.exists, "\(label): both ends of the room are on screen")
            let topBar = app.navigationBars.firstMatch.frame.maxY
            XCTAssertGreaterThanOrEqual(first.frame.minY, topBar - 0.5, "\(label): the oldest message isn't pushed under the top bar")
            XCTAssertLessThanOrEqual(last.frame.maxY, composer.frame.minY + 0.5, "\(label): the newest message is above the composer")
            let fieldY = try XCTUnwrap(traceY(app, "composer-trace")), contentY = try XCTUnwrap(traceY(app, "timeline-trace"))
            let note = XCTAttachment(string: String(format: "%@: composer %.1f, content end %.1f, gap %.1f; oldest message y %.1f–%.1f, newest %.1f–%.1f, top bar ends %.1f",
                                                    label, fieldY, contentY, fieldY - contentY, first.frame.minY, first.frame.maxY, last.frame.minY, last.frame.maxY, topBar))
            note.name = "short-room-\(label)"
            note.lifetime = .keepAlways
            add(note)
            return (fieldY - contentY, fieldY)
        }
        let resting = try look("closed")
        XCTAssertGreaterThanOrEqual(resting.gap, 0, "The newest message ends above the composer")
        XCTAssertLessThan(resting.gap, 40, "A short room sits just above the composer, not floating at the top")

        composer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        try requireSoftwareKeyboard(app)
        let open = try look("open")
        XCTAssertGreaterThan(resting.composerTop - open.composerTop, 150, "The composer moved up with the keyboard")
        XCTAssertEqual(open.gap, resting.gap, accuracy: 1.5, "The newest message stays just above the composer (no gap opens, nothing is covered)")
        XCTAssertLessThanOrEqual(composer.frame.maxY, app.keyboards.firstMatch.frame.minY + 0.5, "The composer is above the keyboard")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.4)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        let closed = try look("closed-again")
        XCTAssertEqual(closed.gap, resting.gap, accuracy: 1.5, "Closing the keyboard puts the room back")
        XCTAssertEqual(closed.composerTop, resting.composerTop, accuracy: 1.5)
        returnToChatList(app)
    }

    /// The message field growing to several lines while the conversation is scrolled up: the conversation stays where it was
    /// (it doesn't jump to the newest message) and the message the reader had just above the composer stays just above it.
    @MainActor
    func testGrowingMessageFieldKeepsScrolledUpMessagesInPlace() async throws {
        try await Self.fixtureRoom(named: "Keyboard long room", messages: 60)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: "Keyboard long room")
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)))
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
        XCTAssertTrue(app.buttons["jump-to-bottom"].waitForExistence(timeout: 3), "Scrolled up into history")

        composer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        try requireSoftwareKeyboard(app)
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
        // The message nearest above the composer, and how far above it.
        let rows = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Keyboard long room '"))
        func lowestAboveComposer() -> XCUIElement? {
            rows.allElementsBoundByIndex.filter { $0.exists && $0.frame.maxY <= composer.frame.minY }.max { $0.frame.maxY < $1.frame.maxY }
        }
        let reference = try XCTUnwrap(lowestAboveComposer(), "A message is on screen above the composer")
        let referenceLabel = reference.label
        let before = (gap: composer.frame.minY - reference.frame.maxY, composerTop: composer.frame.minY, messageTop: reference.frame.minY)

        composer.typeText("one\ntwo\nthree\nfour")
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
        let grown = app.staticTexts.matching(NSPredicate(format: "label == %@", referenceLabel)).firstMatch
        let note = XCTAttachment(string: "before: composer top \(before.composerTop), message \(before.messageTop), gap \(before.gap); after: composer top \(composer.frame.minY), message \(grown.exists ? "\(grown.frame.minY)" : "gone"); jump-to-bottom \(app.buttons["jump-to-bottom"].exists)")
        note.name = "growing-field"
        note.lifetime = .keepAlways
        add(note)
        defer {
            composer.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20))
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.4)).tap()
            returnToChatList(app)
        }
        XCTAssertGreaterThan(before.composerTop - composer.frame.minY, 30, "The message field grew by several lines")
        XCTAssertTrue(app.buttons["jump-to-bottom"].exists, "The conversation didn't jump to the newest message")
        XCTAssertTrue(grown.exists, "The message the reader had above the composer is still on screen")
        XCTAssertEqual(composer.frame.minY - grown.frame.maxY, before.gap, accuracy: 1.5, "It stays just as far above the composer")
    }

    /// Chat info and back: the reader is still at the message they were reading, not at the newest one.
    @MainActor
    func testComingBackFromChatInfoKeepsThePlace() async throws {
        try await Self.fixtureRoom(named: "Keyboard long room", messages: 60)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: "Keyboard long room")
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)))
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
        XCTAssertTrue(app.buttons["jump-to-bottom"].waitForExistence(timeout: 3), "Scrolled up into history")
        let rows = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Keyboard long room '"))
        let middle = try XCTUnwrap(rows.allElementsBoundByIndex.min { abs($0.frame.midY - app.frame.midY) < abs($1.frame.midY - app.frame.midY) })
        let label = middle.label, top = middle.frame.minY

        app.buttons["roomInfo"].tap()
        XCTAssertTrue(app.buttons["roomQuickMute"].waitForExistence(timeout: 10), "Chat info opens")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
        let same = app.staticTexts.matching(NSPredicate(format: "label == %@", label)).firstMatch
        XCTAssertTrue(same.exists, "The message being read is still on screen")
        XCTAssertEqual(same.frame.minY, top, accuracy: 2, "…in the same place")
        returnToChatList(app)
    }

    /// Measurable motion invariant (ROADMAP M19-9, AC-MOT-1): opening the top room, re-opening it, and opening a
    /// non-top room each render timeline content with no loading spinner and land at the newest message (no jump-to-bottom).
    @MainActor
    func testRoomOpenShowsRowsAtNewestWithoutSpinner() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 4) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        if app.buttons["focus-show-all"].exists { app.buttons["focus-show-all"].tap() }

        func verifyOpenedRoom(_ label: String) {
            XCTAssertTrue(app.buttons["sticker-button"].waitForExistence(timeout: 8), "\(label): room should open")
            let timeline = app.descendants(matching: .any)["timeline"].firstMatch
            XCTAssertTrue(timeline.waitForExistence(timeout: 3), "\(label): timeline list should appear immediately")
            XCTAssertFalse(app.staticTexts["Loading messages…"].exists, "\(label): no loading spinner on warm push")
            XCTAssertFalse(app.buttons["jump-to-bottom"].exists, "\(label): room should land at newest message (D95)")
        }

        try openFirstChat(app)
        verifyOpenedRoom("first open")
        returnToChatList(app)
        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 5))

        try openFirstChat(app)
        verifyOpenedRoom("re-open")
        returnToChatList(app)
        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 5))

        let fifthRow = app.collectionViews.firstMatch.cells.element(boundBy: 5)
        if fifthRow.waitForExistence(timeout: 2), fifthRow.isHittable {
            fifthRow.tap()
            verifyOpenedRoom("fifth room")
            returnToChatList(app)
        }
    }

    /// M20-7: another person's message offers "Report…", and the sheet says who receives the report. Nothing is submitted.
    @MainActor
    func testReportSheetNamesWhoReceivesTheReport() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 4) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        try openFirstChat(app)
        let timeline = app.descendants(matching: .any)["timeline"].firstMatch
        guard timeline.waitForExistence(timeout: 8) else { throw XCTSkip("The room shows no timeline.") }

        let report = app.buttons["reportMessage"]
        let texts = timeline.staticTexts
        var found = false
        for index in 0..<min(texts.count, 8) {
            let text = texts.element(boundBy: index)
            guard text.exists, text.isHittable else { continue }
            text.press(forDuration: 0.8)
            if report.waitForExistence(timeout: 2) { found = true; break }
            // Own message or no actions: close any sheet and try the next one.
            app.swipeDown()
        }
        guard found else { throw XCTSkip("No message from another sender in the first chat.") }

        report.tap()
        XCTAssertTrue(app.buttons["reportSubmit"].waitForExistence(timeout: 5), "the sheet offers the submit button")
        let disclosure = app.staticTexts["reportDisclosure"]
        XCTAssertTrue(disclosure.waitForExistence(timeout: 3))
        XCTAssertTrue(disclosure.label.contains("Halo doesn't see reports"), "the footer says who sees the report: \(disclosure.label)")
    }

    /// M20-16: "Select" in a message's action sheet starts selecting; a second message is ticked by tapping it; the bar counts them and Copy puts
    /// both on the pasteboard in timeline order, then selection ends.
    @MainActor
    func testSelectTwoMessagesAndCopy() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 4) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        try openFirstChat(app)
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        if let existing = composer.value as? String, !existing.isEmpty, existing != "Message" {
            composer.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.9)).tap()
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 3)
            composer.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count + 2))
        }
        let tag = String(UUID().uuidString.prefix(6))
        let first = "select one \(tag)", second = "select two \(tag)"
        for text in [first, second] {
            composer.tap()
            composer.typeText(text)
            app.buttons["send-button"].tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: 10))
        }
        func message(_ text: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }

        message(first).press(forDuration: 0.8)
        let select = app.buttons["selectMessages"]
        XCTAssertTrue(select.waitForExistence(timeout: 3), "the action sheet offers Select")
        select.tap()
        let count = app.staticTexts["selection-count"]
        XCTAssertTrue(count.waitForExistence(timeout: 3))
        XCTAssertEqual(count.label, "1 selected")
        XCTAssertFalse(composer.exists, "the selection bar takes the composer's place")

        message(second).tap()
        XCTAssertEqual(count.label, "2 selected")

        app.buttons["selection-copy"].tap()
        XCTAssertTrue(app.otherElements["selection-bar"].waitForNonExistence(timeout: 3), "selection ends after Copy")
        // The runner may not read the pasteboard, so the copied text is pasted into the message field, as a person would.
        XCTAssertTrue(composer.waitForExistence(timeout: 3))
        composer.tap()
        composer.press(forDuration: 1.0)
        let paste = app.menuItems["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 3))
        paste.tap()
        let pasted = (composer.value as? String) ?? ""
        XCTAssertTrue(pasted.contains("\(first)\n\(second)"), "the field holds both messages in order: \(pasted)")
        composer.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: pasted.count + 2))
    }

    /// "Remind me" in a message's action sheet sets a reminder and says when it is; the same message then shows it and can remove it.
    /// Threads: the chat marks the replies and counts them under the message that started them; the thread list opens the thread.
    @MainActor
    func testThreadMarkersAndThreadList() async throws {
        let name = "Thread fixture chat"
        try await Self.fixtureRoom(named: name, messages: 2, threadReplies: 2)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)

        let replies = app.buttons["thread-replies"].firstMatch
        XCTAssertTrue(replies.waitForExistence(timeout: 10), "The message that started the thread says so")
        XCTAssertEqual(replies.label, "2 replies")
        XCTAssertEqual(app.buttons.matching(identifier: "in-thread").count, 1, "Neighbouring replies are marked once")
        keepScreenshot(app, "threads-chat")
        try audit(app, screen: "chat with a thread")

        app.buttons["in-thread"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Thread"].waitForExistence(timeout: 10))
        XCTAssertTrue(message(app, "\(name) reply 2").waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["in-thread"].exists || app.buttons["thread-replies"].exists, "Nothing is marked inside the thread")
        app.navigationBars.buttons.firstMatch.tap()

        XCTAssertTrue(app.buttons["roomInfo"].waitForExistence(timeout: 10))
        app.buttons["roomInfo"].tap()
        let row = app.buttons["roomThreads"]
        XCTAssertTrue(app.buttons["roomQuickMute"].waitForExistence(timeout: 10))
        for _ in 0..<4 where !row.exists || !row.isHittable { app.swipeUp(velocity: .slow) }
        row.tap()
        let thread = app.buttons["room-thread"].firstMatch
        XCTAssertTrue(thread.waitForExistence(timeout: 15), "The list shows the thread")
        XCTAssertTrue(thread.label.contains("\(name) 1") && thread.label.contains("2 replies") && thread.label.contains("\(name) reply 2"), thread.label)
        keepScreenshot(app, "threads-list")
        try audit(app, screen: "thread list")

        thread.tap()
        XCTAssertTrue(app.navigationBars["Thread"].waitForExistence(timeout: 10), "The list opens the thread")
        XCTAssertTrue(message(app, "\(name) reply 1").waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(thread.waitForExistence(timeout: 10), "Back is the list")
        returnToChatList(app)
    }

    @MainActor
    private func keepScreenshot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testRemindMeAboutAMessageAndRemoveIt() async throws {
        let name = "Reminder fixture chat"
        try await Self.fixtureRoom(named: name, messages: 1)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        let text = message(app, "\(name) 1")
        XCTAssertTrue(text.waitForExistence(timeout: 10))

        chooseReminder(app, "Tomorrow morning", for: text)
        let notice = reminderSetNotice(app)
        XCTAssertTrue(notice.contains("9:00"), notice)

        chooseReminder(app, "Remove reminder", for: text)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Reminder removed'")).firstMatch.waitForExistence(timeout: 10))
        returnToChatList(app)
    }

    /// The day chosen can make the picker's time one that has passed; the reminder is then set for the earliest time allowed. The picker must
    /// show that time, not the one it no longer uses. (Before 9 AM nothing has passed, and the test only checks that the two agree.)
    @MainActor
    func testReminderPickerShowsTheTimeItSaves() async throws {
        let name = "Reminder fixture chat"
        try await Self.fixtureRoom(named: name, messages: 1)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        let text = message(app, "\(name) 1")
        XCTAssertTrue(text.waitForExistence(timeout: 10))

        // The picker opens on the reminder's own time: 9:00 AM tomorrow.
        chooseReminder(app, "Tomorrow morning", for: text)
        _ = reminderSetNotice(app)
        XCTAssertTrue(reminderNotice(app).waitForNonExistence(timeout: 15), "the first notice goes away")
        chooseReminder(app, "Pick a time…", for: text)
        let today = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Today, '")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        try XCTSkipUnless(today.isEnabled, "Too close to midnight: no time is left today.")
        today.tap()
        waitUntilStill(app)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "reminder picker, today"
        attachment.lifetime = .keepAlways
        add(attachment)
        let shown = try XCTUnwrap(reminderTimeShown(app), "The picker shows a time")
        app.buttons["set-reminder"].firstMatch.tap()
        let notice = reminderSetNotice(app)
        XCTAssertTrue(notice.contains(" \(shown)"), "The picker showed \(shown); \(notice)")

        chooseReminder(app, "Remove reminder", for: text)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Reminder removed'")).firstMatch.waitForExistence(timeout: 10))
        returnToChatList(app)
    }

    /// Chooses `option` from "Remind me" in the message's action sheet.
    @MainActor
    private func chooseReminder(_ app: XCUIApplication, _ option: String, for message: XCUIElement) {
        message.press(forDuration: 0.8)
        let remind = app.buttons["remind-me"].firstMatch
        XCTAssertTrue(remind.waitForExistence(timeout: 5), "the action sheet offers Remind me")
        if !remind.isHittable { app.buttons["selectMessages"].swipeUp() }
        remind.tap()
        let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", option)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "the menu offers \(option)")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "remind-me \(option)"
        attachment.lifetime = .keepAlways
        add(attachment)
        item.tap()
    }

    @MainActor
    private func reminderNotice(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Reminder s'")).firstMatch
    }

    /// What the notice says once the reminder is set. The system writes a narrow no-break space before AM and PM.
    @MainActor
    private func reminderSetNotice(_ app: XCUIApplication) -> String {
        // Only a phone that was never asked shows iOS's prompt; on others the notice comes at once and goes after a moment, so look for both.
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        let notice = reminderNotice(app)
        let deadline = Date().addingTimeInterval(20)
        while !notice.exists, Date() < deadline {
            if allow.exists { allow.tap() }
        }
        XCTAssertTrue(notice.exists, "a notice says the reminder is set")
        return notice.label.replacingOccurrences(of: "\u{202F}", with: " ")
    }

    /// "9:41 PM" from the time field of the open reminder picker.
    @MainActor
    private func reminderTimeShown(_ app: XCUIApplication) -> String? {
        let time = ".*[0-9]:[0-9]{2}.*"
        let fields = app.datePickers.matching(NSPredicate(format: "identifier BEGINSWITH 'reminder-'")).descendants(matching: .any)
            .matching(NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", time, time))
        guard let field = fields.allElementsBoundByIndex.first(where: \.exists) else { return nil }
        let shown = field.label.contains(":") ? field.label : field.value as? String
        return shown?.replacingOccurrences(of: "\u{202F}", with: " ")
    }

    /// A voice message shows what it says under its waveform; tapping the words plays it, the menu copies them, and with
    /// "Transcribe voice messages" off there are none. The simulator has no speech models, so the words are scripted.
    @MainActor
    func testVoiceMessageShowsItsTranscript() async throws {
        let name = "Voice fixture chat"
        try await Self.fixtureRoom(named: name, messages: 1)
        try await Self.sendVoiceMessage(toRoomNamed: name)
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-halo.debug.transcript", "Dinner on Friday at seven? I booked the small place near the station."]
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        let transcripts = app.staticTexts.matching(identifier: "transcript-text")
        XCTAssertTrue(transcripts.firstMatch.waitForExistence(timeout: 20), "The words show without a tap")
        let transcript = try XCTUnwrap(transcripts.allElementsBoundByIndex.last)
        XCTAssertEqual(transcript.label, "Transcript: Dinner on Friday at seven? I booked the small place near the station.")
        waitUntilStill(app)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "voice-transcript"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try audit(app, screen: "voice transcript")

        transcript.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25)).tap()
        let pause = app.buttons.matching(NSPredicate(format: "label == 'Pause voice message'")).firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 5), "Tapping a word plays the message")
        pause.tap()

        app.descendants(matching: .any).matching(identifier: "audio-waveform").allElementsBoundByIndex.last?.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Copy transcript"].waitForExistence(timeout: 5), "The menu copies the words")

        app.buttons["Copy transcript"].tap()

        try setTranscribing(false, app)
        try openRoom(app, named: name)
        XCTAssertTrue(app.buttons["audio-play-button"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts["transcript-text"].waitForExistence(timeout: 3), "Turned off, there is no transcript")
        try setTranscribing(true, app)
        try openRoom(app, named: name)
        XCTAssertTrue(transcripts.firstMatch.waitForExistence(timeout: 20), "On again, the words are made again")
        returnToChatList(app)
    }

    /// Searching a word that is only said in a voice message finds it, shows the words as a transcript, and opens its chat.
    @MainActor
    func testSearchFindsAVoiceMessageByItsWords() async throws {
        let name = "Voice search fixture"
        let app = XCUIApplication()
        // Before anything is sent: killed just after a sync, the app may not have indexed what came with it.
        app.terminate()
        try await Self.fixtureRoom(named: name, messages: 1)
        try await Self.sendVoiceMessage(toRoomNamed: name)
        app.launchArguments = ["-halo.debug.transcript", "Please bring two zucchini and some basil when you come over tonight."]
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        XCTAssertTrue(app.staticTexts["transcript-text"].firstMatch.waitForExistence(timeout: 20))
        returnToChatList(app)

        let field = chatSearchField(app)
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("zucchini")
        let hit = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search-hit-' AND label CONTAINS 'two zucchini and some basil'")).firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 20), "The words of the voice message are found")
        XCTAssertTrue(hit.label.contains("Voice message transcript"), "It says that it is a transcript: \(hit.label)")
        waitUntilStill(app)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "voice-search"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        hit.tap()
        XCTAssertTrue(app.staticTexts["transcript-text"].firstMatch.waitForExistence(timeout: 20), "The hit opens its chat at the message")
        returnToChatList(app)
    }

    /// Turns "Transcribe voice messages" on or off in Settings.
    @MainActor
    private func setTranscribing(_ isOn: Bool, _ app: XCUIApplication) throws {
        returnToChatList(app)
        chatsRoot(app).tap()
        let page = app.buttons["settings-chats"]
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        page.tap()
        let toggle = app.switches["transcribe-voice-messages"]
        for _ in 0..<6 where !(toggle.waitForExistence(timeout: 1) && toggle.isHittable) { app.swipeUp() }
        XCTAssertEqual(toggle.value as? String, isOn ? "0" : "1")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()  // the switch itself, at the row's right edge
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", isOn ? "1" : "0"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
        returnToChatList(app)
    }

    /// "Translate" in a message's menu puts the translation under the original words, for text and for what a voice message says;
    /// "Hide translation" takes it away. The simulator can't translate, so the answer is scripted.
    @MainActor
    func testTranslateAMessageAndHideIt() async throws {
        let name = "Translation fixture chat"
        try await Self.fixtureRoom(named: name, messages: 1)
        try await Self.sendVoiceMessage(toRoomNamed: name)
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-halo.debug.transcript", "Hallo zusammen", "-halo.debug.translation", "Shall we meet on Friday for dinner?"]
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        let text = message(app, "\(name) 1"), translation = app.staticTexts["translation-text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        XCTAssertFalse(translation.exists, "Nothing is translated by itself")

        func choose(_ identifier: String, on element: XCUIElement) {
            element.press(forDuration: 0.8)
            let row = app.buttons[identifier].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5), "the action sheet offers \(identifier)")
            if !row.isHittable { app.buttons["selectMessages"].swipeUp() }
            row.tap()
        }

        choose("translate-message", on: text)
        XCTAssertTrue(translation.waitForExistence(timeout: 10))
        XCTAssertEqual(translation.label, "Shall we meet on Friday for dinner?")
        XCTAssertTrue(app.staticTexts["Translated from German"].firstMatch.exists, "It says that it is a translation")
        XCTAssertTrue(text.exists, "The original words stay")
        waitUntilStill(app)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "translation"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try audit(app, screen: "translation")
        choose("hide-translation", on: text)
        XCTAssertTrue(translation.waitForNonExistence(timeout: 5))

        let waveform = app.descendants(matching: .any).matching(identifier: "audio-waveform").firstMatch
        XCTAssertTrue(app.staticTexts["transcript-text"].firstMatch.waitForExistence(timeout: 20))
        choose("translate-message", on: waveform)
        XCTAssertTrue(translation.waitForExistence(timeout: 10), "A voice message's words are translated too")
        returnToChatList(app)
    }

    /// Posts a three-second voice message into the fixture room `name` from the test account.
    private static func sendVoiceMessage(toRoomNamed name: String) async throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["HALO_UI_TEST_HOMESERVER"], let user = env["HALO_UI_TEST_USER"], let password = env["HALO_UI_TEST_PASSWORD"] else {
            throw XCTSkip("Set HALO_UI_TEST_HOMESERVER, HALO_UI_TEST_USER, HALO_UI_TEST_PASSWORD.")
        }
        let base = server.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        func call(_ method: String, _ path: String, token: String? = nil, type: String = "application/json", body: Data? = nil) async throws -> [String: Any] {
            var request = URLRequest(url: try XCTUnwrap(URL(string: base + path)))
            request.httpMethod = method
            request.setValue(type, forHTTPHeaderField: "Content-Type")
            if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            request.httpBody = body
            let (data, _) = try await URLSession.shared.data(for: request)
            return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        }
        func json(_ object: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: object) }
        func encoded(_ id: String) -> String { id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id }
        let login = try await call("POST", "/_matrix/client/v3/login", body: json([
            "type": "m.login.password", "identifier": ["type": "m.id.user", "user": user], "password": password,
            "initial_device_display_name": "Halo UI test fixtures"]))
        guard let token = login["access_token"] as? String else { throw XCTSkip("The test account can't sign in.") }
        for room in (try await call("GET", "/_matrix/client/v3/joined_rooms", token: token))["joined_rooms"] as? [String] ?? [] {
            let state = try await call("GET", "/_matrix/client/v3/rooms/\(encoded(room))/state/m.room.name", token: token)
            guard state["name"] as? String == name else { continue }
            let audio = toneWAV(seconds: 3)
            let upload = try await call("POST", "/_matrix/media/v3/upload?filename=voice.wav", token: token, type: "audio/wav", body: audio)
            let content: [String: Any] = [
                "msgtype": "m.audio", "body": "voice.wav", "url": try XCTUnwrap(upload["content_uri"] as? String),
                "info": ["mimetype": "audio/wav", "size": audio.count, "duration": 3000],
                "org.matrix.msc1767.audio": ["duration": 3000, "waveform": (0..<40).map { 200 + ($0 * 137) % 800 }],
                "org.matrix.msc3245.voice": [String: Any](),
            ]
            _ = try await call("PUT", "/_matrix/client/v3/rooms/\(encoded(room))/send/m.room.message/\(UUID().uuidString)", token: token, body: json(content))
        }
        _ = try await call("POST", "/_matrix/client/v3/logout", token: token, body: json([:]))
    }

    /// 16-bit mono PCM of a quiet 440 Hz tone.
    private static func toneWAV(seconds: Int) -> Data {
        let rate = 8_000, count = rate * seconds
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: "RIFF".utf8)
        append(UInt32(36 + count * 2))
        data.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16)); append(UInt16(1)); append(UInt16(1)); append(UInt32(rate)); append(UInt32(rate * 2)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: "data".utf8)
        append(UInt32(count * 2))
        for index in 0..<count { append(Int16(1_500 * sin(Double(index) * 2 * .pi * 440 / Double(rate)))) }
        return data
    }

    /// M20-17: a link in a message gets no card while "Link previews" is off (the default); turning the switch on in Settings shows the
    /// homeserver's preview under the message (the dev homeserver previews its own static page); the switch is turned off again afterwards.
    @MainActor
    func testLinkPreviewAppearsOnlyAfterOptIn() async throws {
        let name = "Link preview fixture chat"
        try await Self.fixtureRoom(named: name, messages: 1)
        let app = XCUIApplication()
        app.terminate()
        app.launch()
        dismissFirstRunSheets(app)
        // A phone that has been used may have the switch on from before: start from off (the default is checked by unit tests).
        if chatsRoot(app).waitForExistence(timeout: 10) {
            chatsRoot(app).tap()
            let privacyRow = app.buttons["settings-privacy"]
            if privacyRow.waitForExistence(timeout: 5) {
                privacyRow.tap()
                let existing = app.switches["link-previews"]
                for _ in 0..<6 where !(existing.exists && existing.isHittable) { app.swipeUp() }
                if existing.exists, existing.value as? String == "1" {
                    existing.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
                    _ = existing.waitForExistence(timeout: 1)
                }
            }
            returnToChatList(app)
        }
        try openRoom(app, named: name)
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        if let existing = composer.value as? String, !existing.isEmpty, existing != "Message" {
            composer.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.9)).tap()
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 3)
            composer.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count + 2))
        }
        let tag = String(UUID().uuidString.prefix(6))
        composer.tap()
        composer.typeText("http://127.0.0.1:8008/_matrix/static/ \(tag)")
        app.buttons["send-button"].tap()
        XCTAssertTrue(message(app, tag).waitForExistence(timeout: 10), "the message with the link is sent")
        let card = app.descendants(matching: .any)["link-preview-card"].firstMatch  // a link element (isLink trait)
        XCTAssertFalse(card.waitForExistence(timeout: 4), "with Link previews off (the default) there is no card")

        returnToChatList(app)
        chatsRoot(app).tap()
        let privacyRow = app.buttons["settings-privacy"]
        guard privacyRow.waitForExistence(timeout: 5) else { throw XCTSkip("Settings has no Privacy row.") }
        privacyRow.tap()
        let toggle = app.switches["link-previews"]
        for _ in 0..<6 where !(toggle.exists && toggle.isHittable) { app.swipeUp() }
        guard toggle.exists, toggle.isHittable else { throw XCTSkip("Settings has no Link previews switch.") }
        XCTAssertEqual(toggle.value as? String, "0", "the switch is off (reset at the start of the test)")
        XCTAssertFalse(app.switches["link-previews-encrypted"].isEnabled, "the encrypted-chats switch needs the first one")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()  // the switch itself, at the row's right edge
        let isOn = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: toggle)
        await fulfillment(of: [isOn], timeout: 5)
        XCTAssertEqual(toggle.value as? String, "1")
        XCTAssertTrue(app.switches["link-previews-encrypted"].isEnabled)
        returnToChatList(app)

        try openRoom(app, named: name)
        XCTAssertTrue(card.waitForExistence(timeout: 30), "the preview card shows under the message once the switch is on")
        XCTAssertTrue(card.label.contains("Synapse is running"), "the card carries the page's title: \(card.label)")

        // Put the switch back: the shared simulator keeps no opt-in.
        returnToChatList(app)
        chatsRoot(app).tap()
        if privacyRow.waitForExistence(timeout: 5) { privacyRow.tap() }
        for _ in 0..<6 where !(toggle.exists && toggle.isHittable) { app.swipeUp() }
        if toggle.exists, toggle.isHittable, toggle.value as? String == "1" { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap() }
        let isOff = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '0'"), object: toggle)
        await fulfillment(of: [isOff], timeout: 5)
        XCTAssertEqual(toggle.value as? String, "0", "the switch is back off")
    }

    /// Physical-device D95 check: open S10 (or the first non-gallery room) 10 times; each open must land at the newest
    /// message (no `jump-to-bottom` button, no lingering loading spinner). Opt-in via `HALO_RUN_DEVICE_CHECKS=1`.
    @MainActor
    func testRoomOpeningLandsAtNewestTenTimes() throws {
        guard ProcessInfo.processInfo.environment["HALO_RUN_DEVICE_CHECKS"] == "1" else {
            throw XCTSkip("Set HALO_RUN_DEVICE_CHECKS=1 to run physical-device D95 room-opening check.")
        }
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 3) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        if app.buttons["focus-show-all"].exists { app.buttons["focus-show-all"].tap() }

        let s10 = app.collectionViews.firstMatch.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'S10'")).firstMatch
        let hasS10 = s10.waitForExistence(timeout: 5)
        for attempt in 1...10 {
            if hasS10 {
                XCTAssertTrue(s10.waitForExistence(timeout: 5), "Run \(attempt): S10 row should exist")
                s10.tap()
                XCTAssertTrue(app.buttons["sticker-button"].waitForExistence(timeout: 8), "Run \(attempt): S10 should open")
            } else {
                try openFirstChat(app)
            }
            _ = app.staticTexts["settle"].waitForExistence(timeout: 0.6)
            XCTAssertFalse(app.staticTexts["Loading messages…"].exists, "Run \(attempt): no loading spinner after room open")
            XCTAssertFalse(
                app.buttons["jump-to-bottom"].exists,
                "Run \(attempt): room must land at the newest message (jump-to-bottom must not appear)"
            )
            if attempt == 1 || attempt == 10 {
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "d95-open-\(String(format: "%02d", attempt))"
                shot.lifetime = .keepAlways
                add(shot)
            }
            returnToChatList(app)
            XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 5), "Run \(attempt): back to Chats root")
        }
    }

    /// Physical-device verification of timeline scrolling over images and tapping `jump-to-bottom` mid-scroll.
    /// Opt-in via `HALO_RUN_DEVICE_CHECKS=1`.
    @MainActor
    func testTimelineImageScrollAndJumpToBottomWhileScrolling() throws {
        guard ProcessInfo.processInfo.environment["HALO_RUN_DEVICE_CHECKS"] == "1" else {
            throw XCTSkip("Set HALO_RUN_DEVICE_CHECKS=1 to run physical-device scroll verification.")
        }
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 3) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        if app.buttons["focus-show-all"].exists { app.buttons["focus-show-all"].tap() }

        let s10 = app.collectionViews.firstMatch.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'S10'")).firstMatch
        if s10.waitForExistence(timeout: 5) {
            s10.tap()
            XCTAssertTrue(app.buttons["sticker-button"].waitForExistence(timeout: 8), "Expected timeline composer in S10")
        } else {
            try openFirstChat(app)
        }

        let timeline = app.collectionViews["timeline"].exists ? app.collectionViews["timeline"] : app.collectionViews.firstMatch
        XCTAssertTrue(timeline.waitForExistence(timeout: 5), "Expected timeline collection view")

        // 1. Find a visible image in the timeline (scroll up slightly if the newest messages are text/GIF/location).
        let imageButtons = timeline.buttons.matching(NSPredicate(format: "label == 'Image' OR identifier == 'photo-slice-open'"))
        var targetImage: XCUIElement?
        for _ in 0..<5 {
            if let visible = imageButtons.allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable && $0.frame.height > 40 }) {
                targetImage = visible
                break
            }
            timeline.swipeDown(velocity: .default)
        }
        if let image = targetImage {
            let startFrame = image.frame
            let startCoord = image.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let endCoord = startCoord.withOffset(CGVector(dx: 0, dy: 260))
            startCoord.press(forDuration: 0.02, thenDragTo: endCoord)
            // Dragging on an image must scroll the list and must NOT open the full-screen photo viewer.
            XCTAssertTrue(app.buttons["sticker-button"].exists, "Dragging on an image must not open the photo viewer")
            let moved = !image.exists || abs(image.frame.midY - startFrame.midY) > 40 || app.buttons["jump-to-bottom"].exists
            XCTAssertTrue(moved, "Dragging vertically starting on an image must scroll the conversation")
        }

        // 2. Fling up fast so the list is actively decelerating, then IMMEDIATELY tap jump-to-bottom without waiting.
        timeline.swipeDown(velocity: .fast)
        timeline.swipeDown(velocity: .fast)
        let jumpDown = app.buttons["jump-to-bottom"]
        XCTAssertTrue(jumpDown.waitForExistence(timeout: 3), "Expected jump-to-bottom button after scrolling up")
        timeline.swipeDown(velocity: .fast)
        jumpDown.tap()
        XCTAssertTrue(
            jumpDown.waitForNonExistence(timeout: 4),
            "Tapping jump-to-bottom during ongoing deceleration must interrupt scrolling and return to bottom"
        )

        returnToChatList(app)
    }

    /// Physical-device verification that tapping the room avatar pushes Room info as a navigation page (not a sheet).
    /// Opt-in via `HALO_RUN_DEVICE_CHECKS=1`.
    @MainActor
    func testRoomInfoOpensAsPushedPage() throws {
        guard ProcessInfo.processInfo.environment["HALO_RUN_DEVICE_CHECKS"] == "1" else {
            throw XCTSkip("Set HALO_RUN_DEVICE_CHECKS=1 to run physical-device Room info verification.")
        }
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 3) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        if app.buttons["focus-show-all"].exists { app.buttons["focus-show-all"].tap() }

        try openFirstChat(app)
        let roomInfoButton = app.buttons["roomInfo"]
        XCTAssertTrue(roomInfoButton.waitForExistence(timeout: 5), "Expected roomInfo avatar button in timeline")
        roomInfoButton.tap()

        // Verify pushed page appears with a transparent navigation bar (no title) and a Back button (not a modal sheet).
        let navBar = app.navigationBars.firstMatch
        XCTAssertTrue(navBar.waitForExistence(timeout: 5), "Expected navigation bar on pushed Room info page")
        XCTAssertTrue(app.buttons["roomQuickMute"].waitForExistence(timeout: 5), "Expected Room info content")
        XCTAssertTrue(navBar.buttons.firstMatch.exists, "Expected native Back button on pushed Room info page")
        XCTAssertTrue(app.sheets.count == 0, "Room info must not be presented as a sheet")

        // Scroll down and capture a screenshot below the navigation bar header.
        let list = app.collectionViews.firstMatch
        if list.exists {
            list.swipeUp(velocity: .default)
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "room-info-scrolled"
        shot.lifetime = .keepAlways
        add(shot)

        navBar.buttons.firstMatch.tap()
        XCTAssertTrue(roomInfoButton.waitForExistence(timeout: 5), "Tapping Back should return to the timeline")
        XCTAssertTrue(app.buttons["sticker-button"].exists, "Timeline composer should still be visible after Back")

        returnToChatList(app)
    }

    /// Search from Room info: back in the chat, the search field takes focus and sits above the raised keyboard.
    @MainActor
    func testRoomInfoSearchRaisesTheKeyboard() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openFirstChat(app)
        let roomInfoButton = app.buttons["roomInfo"]
        XCTAssertTrue(roomInfoButton.waitForExistence(timeout: 5))
        roomInfoButton.tap()
        XCTAssertTrue(app.buttons["roomQuickMute"].waitForExistence(timeout: 5))

        app.buttons["Search in chat"].firstMatch.tap()
        let field = app.textFields["room-search-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "The keyboard rises once the chat has arrived")
        XCTAssertLessThanOrEqual(field.frame.maxY, app.keyboards.firstMatch.frame.minY, "The keyboard doesn't cover the field")

        app.buttons["room-search-close"].tap()
        returnToChatList(app)
    }
}
