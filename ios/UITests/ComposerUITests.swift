import UIKit
import XCTest

/// The composer and its panels: photos, stickers, effects and live sends.
final class ComposerUITests: HaloUITestCase {
    /// AC-UX-9 (M21-5): the panel's tabs float over its bottom, so the empty sticker panel's own button has to be reachable
    /// above them. Nothing is created.
    @MainActor
    func testEmptyStickerPanelButtonClearsTheTabs() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openFirstChat(app)
        app.buttons["sticker-button"].tap()
        if app.buttons["panel-tab-stickers"].waitForExistence(timeout: 3) { app.buttons["panel-tab-stickers"].tap() }
        if app.buttons["My stickers"].exists { app.buttons["My stickers"].tap() }
        let create = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "New sticker pack", "new-pack")).firstMatch
        guard create.waitForExistence(timeout: 8) else { throw XCTSkip("This account has sticker packs: no empty panel.") }
        let tabs = app.buttons["panel-tab-stickers"]
        if create.frame.maxY > tabs.frame.minY {
            let area = app.descendants(matching: .any)["sticker-empty-state"].firstMatch
            if area.exists { area.swipeUp() }
        }
        XCTAssertLessThanOrEqual(create.frame.maxY, tabs.frame.minY, "The panel's tabs cover \"New sticker pack\"")
        dismissComposerInput(app)
        returnToChatList(app)
    }

    /// Pasting an image into the message field (edit menu or the keyboard's paste suggestion) adds it as a pending photo
    /// and leaves no placeholder in the draft (founder: "Can not sent the paste image").
    @MainActor
    func testPastedImageJoinsPendingPhotos() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openFirstChat(app)
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64))
        UIPasteboard.general.image = renderer.image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        // On a device the test runner may not be allowed to write the general pasteboard ("not available at this time").
        guard UIPasteboard.general.hasImages else { throw XCTSkip("The test runner can't put an image on this device's pasteboard.") }
        composer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        composer.press(forDuration: 1.0)
        let paste = app.menuItems["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 3), "The edit menu offers Paste for an image")
        paste.tap()
        let remove = app.buttons["remove-photo"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "The pasted image becomes a pending photo")
        XCTAssertFalse((composer.value as? String ?? "").contains("\u{FFFC}"), "No image placeholder stays in the draft")
        remove.tap()  // nothing is sent
        XCTAssertTrue(remove.waitForNonExistence(timeout: 3))
        UIPasteboard.general.items = []
    }

    /// Scheduled Send (ADR-0042): hold Send, choose a time, find the message above the field and in the list, cancel it. Needs a homeserver
    /// with delayed events (`max_event_delay_duration`); nothing is left scheduled.
    @MainActor
    func testSchedulesAndCancelsAMessage() async throws {
        try await Self.requireDelayedEvents()
        try await Self.fixtureRoom(named: "Keyboard short chat", messages: 3)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: "Keyboard short chat")
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        composer.tap()
        let text = "Later \(UUID().uuidString.prefix(6))"
        composer.typeText(text)
        let send = app.buttons["send-button"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        waitUntilStill(app)  // the keyboard is still rising: a press aimed now lands on its delete key
        send.press(forDuration: 1)
        let inOneHour = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "In 1 hour")).firstMatch
        XCTAssertTrue(inOneHour.waitForExistence(timeout: 5), "Holding Send offers times")
        inOneHour.tap()

        let line = app.buttons["scheduled-messages"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 15), "The chat says that a message is scheduled")
        XCTAssertFalse((composer.value as? String ?? "").contains(text), "The text left the message field")
        XCTAssertFalse(message(app, text).exists, "A scheduled message isn't in the chat")
        dismissComposerInput(app)
        try audit(app, screen: "scheduled-line")
        line.tap()
        let bar = app.navigationBars["Scheduled messages"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        // Full height: the audit knows a top bar only at the top. A swipe while the sheet still slides in is lost.
        for _ in 0..<3 where bar.frame.minY > 160 {
            waitUntilStill(app)
            bar.swipeUp()
            waitUntilStill(app)
        }
        XCTAssertLessThan(bar.frame.minY, 160, "The list opens to full height")
        let row = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "The list shows it")
        try audit(app, screen: "scheduled-list")
        let options = app.buttons.matching(identifier: "scheduled-options")
        for _ in 0..<options.count {  // also what an earlier run that failed left waiting
            let waiting = options.count
            options.firstMatch.tap()
            let cancel = app.buttons["Cancel message"].firstMatch
            XCTAssertTrue(cancel.waitForExistence(timeout: 5))
            cancel.tap()
            let removed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in options.count < waiting }, object: nil)
            XCTAssertEqual(XCTWaiter().wait(for: [removed], timeout: 15), .completed, "Cancelled")
        }
        XCTAssertFalse(row.exists)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(line.waitForNonExistence(timeout: 5))
        returnToChatList(app)
    }

    /// The keyboard comes back while a sheet over the chat is still closing: the message field and the newest message must end up above it,
    /// not behind it. Nothing is scheduled.
    @MainActor
    func testComposerClearsTheKeyboardAfterTheScheduleSheet() async throws {
        try await Self.requireDelayedEvents()
        let app = try await openShortChatWithKeyboard()
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        composer.typeText("hi")
        let send = app.buttons["send-button"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        waitUntilStill(app)
        send.press(forDuration: 1)
        let pick = app.buttons["Pick a time…"].firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 5))
        pick.tap()
        let bar = app.navigationBars["Schedule message"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The sheet has no text field")
        waitUntilStill(app)
        bar.buttons["Cancel"].tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
        assertComposerClearsKeyboard(app, "after the schedule sheet")
        composer.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2))  // no draft stays
        dismissComposerInput(app)
        returnToChatList(app)
    }

    /// The same after a message's own sheet, whether it is closed or its Reply asks for the keyboard. The emoji picker's search field
    /// raises a keyboard of its own: the chat under it stays where it is.
    @MainActor
    func testComposerAndKeyboardAroundAMessagesSheets() async throws {
        let app = try await openShortChatWithKeyboard()
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        let more = app.buttons["More reactions"].firstMatch
        func openSheet() {
            message(app, "Keyboard short chat 3").press(forDuration: 1.5)
            XCTAssertTrue(more.waitForExistence(timeout: 5))
            waitUntilStill(app)
        }
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        openSheet()
        outside.tap()
        XCTAssertTrue(more.waitForNonExistence(timeout: 5))
        assertComposerClearsKeyboard(app, "after the message's sheet")

        dismissComposerInput(app)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        waitUntilStill(app)
        openSheet()
        app.buttons["Reply"].firstMatch.tap()
        XCTAssertTrue(more.waitForNonExistence(timeout: 5))
        assertComposerClearsKeyboard(app, "after Reply")
        app.buttons["Cancel reply"].firstMatch.tap()

        dismissComposerInput(app)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        waitUntilStill(app)
        openSheet()
        more.tap()
        let search = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Search emoji'")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        waitUntilStill(app)
        let resting = composer.frame
        search.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "The sheet's field has the keyboard")
        waitUntilStill(app)
        XCTAssertEqual(composer.frame.minY, resting.minY, accuracy: 0.5, "The sheet's keyboard doesn't move the chat under it")
        let grabber = app.buttons["Sheet Grabber"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        grabber.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)))
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
        returnToChatList(app)
    }

    /// "Keyboard short chat" with the keyboard up for its message field.
    @MainActor
    private func openShortChatWithKeyboard() async throws -> XCUIApplication {
        try await Self.fixtureRoom(named: "Keyboard short chat", messages: 3)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: "Keyboard short chat")
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        composer.tap()
        try requireSoftwareKeyboard(app)
        waitUntilStill(app)
        return app
    }

    /// The message field and the newest message of "Keyboard short chat" are above the keyboard.
    @MainActor
    private func assertComposerClearsKeyboard(_ app: XCUIApplication, _ moment: String) {
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "The message field has the keyboard \(moment)")
        waitUntilStill(app)
        let note = XCTAttachment(screenshot: app.screenshot())
        note.name = moment
        note.lifetime = .keepAlways
        add(note)
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertLessThanOrEqual(composer.frame.maxY, keyboard.frame.minY + 0.5, "The message field is above the keyboard \(moment)")
        XCTAssertLessThanOrEqual(message(app, "Keyboard short chat 3").frame.maxY, composer.frame.minY + 0.5, "The newest message is above the field \(moment)")
    }

    private static func requireDelayedEvents() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["HALO_UI_TEST_HOMESERVER"], let url = URL(string: server.trimmingCharacters(in: ["/"]) + "/_matrix/client/versions") else {
            throw XCTSkip("Set HALO_UI_TEST_HOMESERVER: the test needs a server with delayed events.")
        }
        let (data, _) = try await URLSession.shared.data(from: url)
        let features = (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["unstable_features"] as? [String: Any]
        guard features?["org.matrix.msc4140"] as? Bool == true else { throw XCTSkip("This homeserver has delayed events off.") }
    }

    /// Sending a photo: it shows at once, stays on screen through the upload and the server's confirmation (no grey placeholder,
    /// no reload: founder, "image disappears then comes back"), and the spinner gives way to the sent check.
    @MainActor
    func testSentPhotoStaysVisibleAndShowsDeliveryState() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openFirstChat(app)
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        // The photo is looked for below a message of its own: the images on screen can't be counted, because older ones (every
        // run sends one) scroll off as the new one comes in.
        let marker = "photo check \(UUID().uuidString.prefix(8))"
        composer.tap()
        composer.typeText(marker)
        app.buttons["send-button"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", marker)).firstMatch.waitForExistence(timeout: 10))
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 600))
        UIPasteboard.general.image = renderer.image { context in
            UIColor.systemTeal.setFill(); context.fill(CGRect(x: 0, y: 0, width: 900, height: 600))
            UIColor.systemOrange.setFill(); context.fill(CGRect(x: 100, y: 100, width: 300, height: 200))
        }
        guard UIPasteboard.general.hasImages else { throw XCTSkip("The test runner can't put an image on this device's pasteboard.") }
        composer.tap()
        composer.press(forDuration: 1.0)
        let paste = app.menuItems["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 3))
        paste.tap()
        XCTAssertTrue(app.buttons["remove-photo"].waitForExistence(timeout: 5))
        app.buttons["send-button"].tap()
        // Sample for up to 10 s: once the photo is in the list, it never leaves it.
        var appeared = false, dropped = false, sawConfirmed = false, shots = 0, samples = 0
        let start = Date()
        while Date().timeIntervalSince(start) < 10 {
            if try hasPhoto(below: marker, in: app) { appeared = true } else if appeared { dropped = true }
            if app.descendants(matching: .any)["delivery-sent"].exists || app.descendants(matching: .any)["delivery-read"].exists { sawConfirmed = true }
            samples += 1
            if shots < 16, samples % 2 == 0 {  // a picture of the send flow for the contact sheet
                let a = XCTAttachment(screenshot: app.screenshot()); a.lifetime = .keepAlways; a.name = "send-\(String(format: "%02d", shots))"; add(a); shots += 1
            }
            if sawConfirmed, shots >= 8, Date().timeIntervalSince(start) > 5 { break }
        }
        XCTAssertTrue(appeared, "The sent photo appears in the conversation")
        XCTAssertFalse(dropped, "The photo never leaves the list between the local echo and the confirmed message")
        XCTAssertTrue(sawConfirmed, "A sent message ends on the sent check (or readers' avatars)")
        UIPasteboard.general.items = []
    }

    /// Photos sent together become one stack: a tap opens a slice, a tap on the open one shows it full screen, a sideways swipe
    /// still replies, and deleting takes away only the photo that was asked about.
    @MainActor
    func testPhotosSentTogetherFoldIntoSlices() async throws {
        let name = "Photo stack check"
        try await Self.fixtureRoom(named: name, messages: 1)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        // Earlier runs left stacks here: only photos below this run's own message count.
        let marker = "stack \(UUID().uuidString.prefix(8))"
        composer.tap()
        composer.typeText(marker)
        app.buttons["send-button"].tap()
        XCTAssertTrue(message(app, marker).waitForExistence(timeout: 10))
        let size = CGSize(width: 600, height: 800), colors: [UIColor] = [.systemTeal, .systemOrange, .systemPurple]
        UIPasteboard.general.images = colors.map { color in
            UIGraphicsImageRenderer(size: size).image { context in
                color.setFill(); context.fill(CGRect(origin: .zero, size: size))
                UIColor.white.setFill(); context.cgContext.fillEllipse(in: CGRect(x: 220, y: 300, width: 160, height: 160))
            }
        }
        guard UIPasteboard.general.hasImages else { throw XCTSkip("The test runner can't put images on this device's pasteboard.") }
        composer.tap()
        composer.press(forDuration: 1.0)
        let paste = app.menuItems["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 3))
        paste.tap()
        XCTAssertTrue(app.buttons["remove-photo"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["send-button"].tap()
        UIPasteboard.general.items = []

        func photo(_ number: Int, of count: Int = 3) -> XCUIElement {
            let missing = app.buttons["no photo \(number) of \(count)"], own = message(app, marker)
            guard own.exists else { return missing }
            let top = own.frame.maxY
            return app.buttons.matching(NSPredicate(format: "label == %@", "Photo \(number) of \(count)")).allElementsBoundByIndex
                .last { $0.frame.minY >= top - 1 } ?? missing
        }
        func appears(_ number: Int, of count: Int = 3) -> Bool {
            let end = Date().addingTimeInterval(20)
            while Date() < end { if photo(number, of: count).exists { return true } }
            return false
        }
        func attach(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; shot.name = name; add(shot)
        }
        XCTAssertTrue(appears(3), "Three photos are one stack")
        XCTAssertTrue(app.descendants(matching: .any)["delivery-sent"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertGreaterThan(photo(1).frame.width, photo(2).frame.width * 2, "The first photo is open")
        attach("stack")

        let height = photo(1).frame.height
        photo(2).tap()
        waitUntilStill(app)
        XCTAssertGreaterThan(photo(2).frame.width, photo(1).frame.width * 2, "A tap opens the slice")
        XCTAssertFalse(app.buttons["photo-viewer-done"].exists, "Opening a slice isn't opening the viewer")
        XCTAssertEqual(photo(2).frame.height, height, accuracy: 1, "The stack keeps its height")
        attach("second-open")

        photo(2).tap()
        let done = app.buttons["photo-viewer-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10), "A tap on the open photo shows it full screen")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))

        // A slow drag across the slices reveals Reply; it must not flip through the photos.
        photo(2).coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
            .press(forDuration: 0.02, thenDragTo: photo(2).coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).withOffset(CGVector(dx: 230, dy: 0)))
        let cancelReply = app.buttons["Cancel reply"].firstMatch, reply = app.buttons["Reply"].firstMatch
        if !cancelReply.waitForExistence(timeout: 2), reply.exists { reply.tap() }
        XCTAssertTrue(cancelReply.waitForExistence(timeout: 3), "Swipe to reply works on a stack")
        attach("reply")
        cancelReply.tap()
        dismissComposerInput(app)  // its drag also scrolls up
        if app.buttons["jump-to-bottom"].waitForExistence(timeout: 2) { app.buttons["jump-to-bottom"].tap() }
        waitUntilStill(app)
        XCTAssertGreaterThan(photo(2).frame.width, photo(1).frame.width * 2, "The swipe left the open photo open")

        let slices = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Photo ' AND label ENDSWITH ' of 3'")).allElementsBoundByIndex
            .filter { $0.frame.minY >= message(app, marker).frame.maxY - 1 }
        XCTAssertEqual(slices.map(\.label), ["Photo 1 of 3", "Photo 2 of 3", "Photo 3 of 3"], "VoiceOver finds each photo once, in order")
        try audit(app, screen: "photo stack")

        // Selecting works photo by photo: the held one starts ticked, a tap ticks another instead of opening it.
        photo(1).press(forDuration: 0.8)
        let select = app.buttons["Select"].firstMatch
        XCTAssertTrue(select.waitForExistence(timeout: 5))
        for _ in 0..<3 where !select.isHittable { app.swipeUp() }
        select.tap()
        XCTAssertTrue(app.staticTexts["1 selected"].waitForExistence(timeout: 5))
        let closedWidth = photo(3).frame.width
        photo(3).tap()
        XCTAssertTrue(app.staticTexts["2 selected"].waitForExistence(timeout: 3), "A tap ticks one more photo of the stack")
        XCTAssertEqual(photo(3).frame.width, closedWidth, accuracy: 1, "Ticking a slice doesn't open it")
        attach("selecting")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["2 selected"].waitForNonExistence(timeout: 3))

        // The menu is about the slice that was held, not the one that was open.
        photo(3).press(forDuration: 0.8)
        let delete = app.buttons["Delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        for _ in 0..<3 where !delete.isHittable { app.swipeUp() }
        delete.tap()
        let confirm = app.alerts.buttons["Delete"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        attach("delete")
        confirm.tap()
        XCTAssertTrue(appears(2, of: 2), "The other two stay a stack")
        XCTAssertFalse(photo(3).exists)
        attach("deleted")
    }

    /// Whether an image is on screen below the message `text`, from one snapshot (rows may change between two queries).
    @MainActor
    private func hasPhoto(below text: String, in app: XCUIApplication) throws -> Bool {
        var markerBottom: CGFloat?, images: [CGRect] = []
        func visit(_ element: any XCUIElementSnapshot) {
            if element.label == "Image" { images.append(element.frame) }
            if element.label.contains(text), element.children.isEmpty || markerBottom == nil { markerBottom = element.frame.maxY }
            element.children.forEach(visit)
        }
        visit(try app.snapshot())
        guard let markerBottom else { return false }
        return images.contains { $0.minY >= markerBottom - 1 }
    }

    /// M4/M5 simulator UI check: opens a chat, verifies the sticker panel loads packs/stickers, and exercises New pack creation.
    @MainActor
    func testStickerPanelAndPackCreationFlow() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)

        try openFirstChat(app)

        // The expression panel remembers its last tab and sticker source: pick Stickers → My stickers.
        app.buttons["sticker-button"].tap()
        if app.buttons["panel-tab-stickers"].waitForExistence(timeout: 3) { app.buttons["panel-tab-stickers"].tap() }
        if app.buttons["My stickers"].exists { app.buttons["My stickers"].tap() }
        let search = app.textFields["sticker-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5), "Sticker panel should show search field")
        let loading = app.staticTexts["Loading stickers…"]
        if loading.exists {
            XCTAssertTrue(loading.waitForNonExistence(timeout: 5), "Sticker panel should finish loading")
        }

        // Open pack creation from the sticker panel (+ button or empty-state button).
        let newPackButton = app.buttons["new-pack"].exists ? app.buttons["new-pack"] : app.buttons["New sticker pack"]
        XCTAssertTrue(newPackButton.waitForExistence(timeout: 3), "Expected New pack button in sticker panel")
        if newPackButton.identifier == "new-pack" {
            let pill = app.buttons["panel-tab-stickers"]
            XCTAssertEqual(newPackButton.frame.midY, pill.frame.midY, accuracy: 6, "The + sits level with the tab pill")
            XCTAssertGreaterThan(newPackButton.frame.minX, pill.frame.maxX, "The + sits after the tab pill")
        }
        newPackButton.tap()

        XCTAssertTrue(app.navigationBars["New pack"].waitForExistence(timeout: 5), "New pack sheet should appear")
        let nameField = app.textFields["pack-name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 3))
        nameField.tap()
        nameField.typeText("Test Pack")
        XCTAssertFalse(app.buttons["Create"].isEnabled, "Create must stay disabled until at least one sticker is added")

        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["New pack"].waitForNonExistence(timeout: 3), "Cancel should dismiss New pack sheet")

        // Dismiss the sticker panel and return to Chats so @SceneStorage restores at the root for subsequent tests.
        dismissComposerInput(app)
        _ = search.waitForNonExistence(timeout: 3)
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1)
        returnToChatList(app)
        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 5), "Should return to Chats root")
    }

    /// Landscape: the composer and the newest message stay above the keyboard. An iPhone keeps rooms upright (only a
    /// picture or video turns, M21-8), so this runs on an iPad.
    @MainActor
    func testLandscapeComposerAndNewestMessageStayAboveKeyboard() async throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("An iPhone's rooms stay upright (M21-8); run on an iPad.") }
        try await Self.fixtureRoom(named: "Keyboard short chat", messages: 3)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        try openRoom(app, named: "Keyboard short chat")
        XCTAssertGreaterThan(app.windows.firstMatch.frame.width, app.windows.firstMatch.frame.height, "The iPad is in landscape")
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        for _ in 0..<3 where !app.keyboards.firstMatch.exists {
            composer.tap()
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 3)
        }
        try XCTSkipUnless(app.keyboards.firstMatch.exists, "No software keyboard: the iPad simulator treats the Mac keyboard as a hardware keyboard (shortcut bar only).")
        try requireSoftwareKeyboard(app)
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
        let keyboardTop = app.keyboards.firstMatch.frame.minY
        let last = lowestMessage(app, "Keyboard short chat ")
        let note = XCTAttachment(screenshot: app.screenshot())
        note.name = "landscape-keyboard"
        note.lifetime = .keepAlways
        add(note)
        XCTAssertLessThanOrEqual(composer.frame.maxY, keyboardTop + 0.5, "The composer is above the keyboard")
        XCTAssertTrue(last.exists, "The newest message is on screen")
        XCTAssertLessThanOrEqual(last.frame.maxY, composer.frame.minY + 0.5, "The newest message is above the composer")
        XCTAssertGreaterThanOrEqual(composer.frame.minY, app.navigationBars.firstMatch.frame.maxY, "The composer isn't pushed under the top bar")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.2)).tap()
        returnToChatList(app)
    }

    /// COMPOSER_PANELS (D97/D98) simulator check: the expression panel opens in place of the keyboard, switches tabs,
    /// inserts an emoji, swaps back to the keyboard, and the attachment panel shows its actions. Nothing is sent.
    @MainActor
    func testComposerPanelsSwapWithKeyboard() throws {
        let app = XCUIApplication()
        // Forget the remembered keyboard height: the first panel must still match the keyboard it later swaps with.
        app.launchArguments += ["-halo.composer.keyboardOverlaps", "{}", "-halo.debug.composerTrace", "YES"]
        app.launch()
        dismissFirstRunSheets(app)
        try openFirstChat(app)
        // Frame-by-frame position of the message field as drawn (presentation layer), from `ComposerMotionTrace`.
        var frameDrifts: [String: Double] = [:]
        func recordFrameDrift(_ label: String) {
            let trace = app.descendants(matching: .any)["composer-trace"].firstMatch
            guard trace.exists, let text = trace.value as? String else { return }
            let ys = text.split(separator: ",").compactMap { Double($0.split(separator: "@").last ?? "") }
            guard let settled = ys.last else { return }
            let drift = ys.map { abs($0 - settled) }.max() ?? 0
            frameDrifts[label] = drift
            let note = XCTAttachment(string: "frames \(label): drift \(String(format: "%.1f", drift)) pt over \(ys.count) frames: " + text)
            note.name = "composer-frames-\(label)"
            note.lifetime = .keepAlways
            add(note)
        }
        func shot(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        // A draft left by an earlier run: clear it all so the steps below start from an empty field.
        if let draft = composer.value as? String, !draft.isEmpty, draft != "Message" {
            // Tap the field's bottom-right corner so the cursor lands at the end (a tap may leave it at the start, and
            // deleting from there removes nothing); then delete backwards past everything.
            composer.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.9)).tap()
            // Hold the keyboard's delete key (it speeds up to whole words) until the field is empty; the value is truncated,
            // and a long typeText of deletes stops early.
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
            try requireSoftwareKeyboard(app)
            for _ in 0..<8 {
                let value = composer.value as? String ?? ""
                if value.isEmpty || value == "Message" { break }
                app.keys["delete"].press(forDuration: 3)
            }
            XCTAssertTrue(((composer.value as? String) ?? "").isEmpty || composer.value as? String == "Message", "The leftover draft is cleared")
            dismissComposerInput(app)
            _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 3)
            _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
        }
        let attach = app.buttons["attachment-button"]
        /// Samples the composer row's top edge right after `action`, while the keyboard/panel swap animates, and records them.
        func sampleComposerTop(_ label: String, during action: () -> Void) -> [Double] {
            action()
            recordFrameDrift(label)
            var samples: [Double] = []
            for _ in 0..<12 { samples.append(Double(attach.frame.minY)) }
            let note = XCTAttachment(string: "\(label): " + samples.map { String(format: "%.1f", $0) }.joined(separator: ", "))
            note.name = "composer-y-\(label)"
            note.lifetime = .keepAlways
            add(note)
            return samples
        }

        // Founder's flow: face icon first (no keyboard seen yet in this room), insert an emoji, then the keyboard icon.
        // The message field must stay where it is.
        app.buttons["sticker-button"].tap()
        XCTAssertTrue(app.buttons["panel-tab-emoji"].waitForExistence(timeout: 3))
        // Emoji · GIFs · Stickers (the panel opens on Emoji the first time, then on the last tab used).
        app.buttons["panel-tab-emoji"].tap()
        XCTAssertTrue(app.buttons["panel-tab-emoji"].isSelected)
        if app.buttons["panel-tab-gifs"].exists, app.buttons["panel-tab-stickers"].exists {
            XCTAssertLessThan(app.buttons["panel-tab-emoji"].frame.minX, app.buttons["panel-tab-gifs"].frame.minX)
            XCTAssertLessThan(app.buttons["panel-tab-gifs"].frame.minX, app.buttons["panel-tab-stickers"].frame.minX)
        }
        // The category icons in the search bar filter, as Express's shelves do: one category alone, tapped again for all.
        let food = app.buttons["emoji-category-food"]
        if food.waitForExistence(timeout: 2) {
            food.tap()
            XCTAssertTrue(food.isSelected, "The chosen category is marked")
            XCTAssertTrue(app.staticTexts["FOOD & DRINK"].waitForExistence(timeout: 2) || app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'FOOD'")).firstMatch.exists,
                          "Only the chosen category shows")
            XCTAssertFalse(app.staticTexts["SMILEYS & PEOPLE"].exists, "…not the others")
            food.tap()
            XCTAssertFalse(food.isSelected, "Tapped again, every category shows")
        }
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1)
        let firstPanelTop = Double(attach.frame.minY)
        let anyEmoji = app.buttons.matching(identifier: "grinning").firstMatch.exists
            ? app.buttons.matching(identifier: "grinning").firstMatch : app.buttons["grinning face"].firstMatch
        if anyEmoji.waitForExistence(timeout: 2) { anyEmoji.tap() }
        let firstSwap = sampleComposerTop("first-panel-to-keyboard") { app.buttons["sticker-button"].tap() }
        shot("0-first-swap")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        // With a hardware keyboard connected the simulator shows no software keyboard (only a thin shortcut bar, or an
        // off-screen keyboard frame whose keys aren't hittable), so there is no keyboard height to match: skip instead of
        // failing (I/O → Keyboard → Connect Hardware Keyboard, ⇧⌘K).
        try XCTSkipIf(app.keyboards.firstMatch.frame.height < 150, "No software keyboard: a hardware keyboard is connected to this simulator.")
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1)
        try requireSoftwareKeyboard(app)
        let firstKeyboardTop = Double(attach.frame.minY)
        let firstNote = XCTAttachment(string: String(format: "first open: panel %.1f, keyboard %.1f, samples %@", firstPanelTop, firstKeyboardTop,
            firstSwap.map { String(format: "%.0f", $0) }.joined(separator: ",")))
        firstNote.name = "composer-y-first-open"
        firstNote.lifetime = .keepAlways
        add(firstNote)
        XCTAssertEqual(firstKeyboardTop, firstPanelTop, accuracy: 2, "Face icon → emoji → keyboard must not move the message field")
        dismissComposerInput(app)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        // XCUITest aims at the final frame while the composer is still sliding down; let it settle before the next tap.
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)

        // The keyboard alone, from nothing and back: the system moves the composer with the keyboard (frames recorded).
        composer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1)
        recordFrameDrift("idle-to-keyboard")
        dismissComposerInput(app)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
        recordFrameDrift("keyboard-to-idle")

        // Expression panel: opens without the keyboard, with its tab pill.
        app.buttons["sticker-button"].tap()
        XCTAssertTrue(app.buttons["panel-tab-emoji"].waitForExistence(timeout: 3), "Expression panel should show its tabs")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "The panel replaces the keyboard")
        shot("1-expression-panel")

        app.buttons["panel-tab-emoji"].tap()
        // Start from an empty draft (an earlier run may have left one).
        for _ in 0..<20 where !(composer.value as? String ?? "").isEmpty && (composer.value as? String) != "Message" {
            app.buttons["emoji-delete"].tap()
        }
        let emojiSearch = app.textFields["emoji-search"]
        XCTAssertTrue(emojiSearch.waitForExistence(timeout: 3))
        shot("2-emoji-tab")
        emojiSearch.tap()
        emojiSearch.typeText("pizza")
        let pizza = app.buttons["pizza"]
        XCTAssertTrue(pizza.waitForExistence(timeout: 3), "Search should find the pizza emoji")
        shot("3-emoji-search")
        pizza.tap()
        XCTAssertTrue((composer.value as? String ?? "").contains("🍕"), "Tapping an emoji inserts it into the draft")

        composer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["panel-tab-emoji"].waitForNonExistence(timeout: 3), "The keyboard replaces the panel")
        // Typing keeps the keyboard up (the send button appearing in the field must not cost the field its focus).
        // Real key taps on the keyboard, like a person (XCUIElement.typeText may touch the element first).
        app.keys.matching(NSPredicate(format: "label ==[c] 'o'")).firstMatch.tap()
        app.keys.matching(NSPredicate(format: "label ==[c] 'k'")).firstMatch.tap()
        XCTAssertFalse(app.keyboards.firstMatch.waitForNonExistence(timeout: 1.5), "Typing keeps the keyboard up")
        // Autocorrect may have changed what was typed ("Ok"): delete until the letters are gone, the emoji stays.
        for _ in 0..<6 where (composer.value as? String ?? "").lowercased().contains(where: { $0 == "o" || $0 == "k" }) {
            app.keys["delete"].tap()
        }
        shot("4-keyboard")
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1)
        let keyboardTop = Double(attach.frame.minY)

        // AC-CP1: keyboard → panel → keyboard keeps the composer where it is, during and after each swap.
        let toPanel = sampleComposerTop("keyboard-to-panel") { app.buttons["sticker-button"].tap() }
        XCTAssertTrue(app.buttons["panel-tab-emoji"].waitForExistence(timeout: 3))
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1)
        let panelTop = Double(attach.frame.minY)
        let toKeyboard = sampleComposerTop("panel-to-keyboard") { app.buttons["sticker-button"].tap() }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1)
        let summary = XCTAttachment(string: String(format: "settled keyboard %.1f, panel %.1f, back %.1f; max drift during swaps %.1f pt",
            keyboardTop, panelTop, Double(attach.frame.minY),
            (toPanel + toKeyboard).map { abs($0 - keyboardTop) }.max() ?? 0))
        summary.name = "composer-y-summary"
        summary.lifetime = .keepAlways
        add(summary)
        XCTAssertEqual(panelTop, keyboardTop, accuracy: 2, "The panel puts the composer where the keyboard did")
        XCTAssertEqual(Double(attach.frame.minY), keyboardTop, accuracy: 2, "Back to the keyboard, the composer returns to the same place")

        // The toggle swaps back to the panel; its delete key removes the emoji again (the draft is left empty).
        app.buttons["sticker-button"].tap()
        XCTAssertTrue(app.buttons["panel-tab-emoji"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.buttons["emoji-delete"].waitForExistence(timeout: 3))
        app.buttons["emoji-delete"].tap()
        XCTAssertFalse((composer.value as? String ?? "").contains("🍕"), "The panel's delete key removes the last emoji")

        // ↑ pulls the panel up to a tall sheet, ↓ brings it back to the same place (smoothly, no flash).
        let expand = app.buttons["panel-expand-button"]
        XCTAssertTrue(expand.waitForExistence(timeout: 3), "With a panel open the right button expands it")
        XCTAssertEqual(expand.label, "Expand panel")
        let normalTop = Double(attach.frame.minY)
        let growing = sampleComposerTop("expand") { expand.tap() }
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1)
        let expandedTop = Double(attach.frame.minY)
        XCTAssertLessThan(expandedTop, normalTop - 150, "The expanded panel lifts the composer well up")
        XCTAssertEqual(expand.label, "Shrink panel")
        shot("4b-expanded")
        let shrinking = sampleComposerTop("collapse") { expand.tap() }
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1)
        XCTAssertEqual(Double(attach.frame.minY), normalTop, accuracy: 2, "Collapsing returns the panel to its height")
        XCTAssertTrue((growing + shrinking).allSatisfy { $0 >= expandedTop - 2 && $0 <= normalTop + 2 }, "No overshoot or flash while resizing")

        // GIFs (KLIPY) when the build has a key.
        if app.buttons["panel-tab-gifs"].exists {
            app.buttons["panel-tab-gifs"].tap()
            XCTAssertTrue(app.textFields["gif-search"].waitForExistence(timeout: 3))
            XCTAssertEqual(app.textFields["gif-search"].label, "Search KLIPY", "KLIPY's attribution (it reads \"Search\" while idle beside its filters, D166)")
            XCTAssertTrue(app.staticTexts["TRENDING"].waitForExistence(timeout: 30), "KLIPY trending should load")
            _ = app.staticTexts["media-settle"].waitForExistence(timeout: 12)  // gives the previews time to arrive
            shot("5-gifs")
        }

        // Halo's own grid asks for Photos access the first time (the simulator's alert is answered here).
        addUIInterruptionMonitor(withDescription: "Photos access") { alert in
            for label in ["Allow Full Access", "Allow Access to All Photos", "OK"] where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-gallery"].waitForExistence(timeout: 3), "Attachment panel should show its tabs")
        // The alert may be drawn by SpringBoard or inside the app, depending on the OS.
        let allowPhotos = [XCUIApplication(bundleIdentifier: "com.apple.springboard"), app].map { $0.buttons["Allow Full Access"] }
        for _ in 0..<10 {
            if let button = allowPhotos.first(where: \.exists) { button.tap(); break }
            if app.buttons["library-item-0"].exists { break }
            _ = app.staticTexts["photos-alert"].waitForExistence(timeout: 0.5)
        }
        _ = app.buttons["library-item-0"].waitForExistence(timeout: 5)
        _ = app.staticTexts["photos-settle"].waitForExistence(timeout: 1)
        shot("6-attachments")
        // The camera is the grid's first square, the same size as a photo; five to a row.
        let cameraTile = app.buttons["camera-button"]
        XCTAssertTrue(cameraTile.exists, "Gallery offers the camera")
        XCTAssertEqual(cameraTile.frame.width, cameraTile.frame.height, accuracy: 1, "The camera is a square")
        XCTAssertEqual(cameraTile.frame.width, (app.frame.width - 16) / 5, accuracy: 3, "…a fifth of the row")
        XCTAssertLessThanOrEqual(cameraTile.frame.minX, 6, "…at the grid's leading edge, clear of the panel's corner")
        if app.buttons["library-item-3"].exists {
            let photo = app.buttons["library-item-0"], fourth = app.buttons["library-item-3"]
            XCTAssertEqual(photo.frame.width, cameraTile.frame.width, accuracy: 1, "Photos are the camera's size")
            XCTAssertEqual(photo.frame.minY, cameraTile.frame.minY, accuracy: 1, "The first photos share the camera's row")
            XCTAssertEqual(fourth.frame.minY, cameraTile.frame.minY, accuracy: 1, "…four of them: five to a row")
            photo.tap()
            XCTAssertTrue(app.buttons["remove-photo"].waitForExistence(timeout: 8), "A checked photo joins the pending strip")
            XCTAssertTrue(photo.isSelected)
            photo.tap()
            XCTAssertTrue(app.buttons["remove-photo"].waitForNonExistence(timeout: 5), "Unchecked, it leaves the strip")
        }
        // Named tabs: Gallery · File · Location · Daylog · More, with Poll and Article inside More.
        for (tab, title) in [("gallery", "Gallery"), ("file", "File"), ("location", "Location"), ("daylog", "Daylog"), ("more", "More")] {
            XCTAssertTrue(app.buttons["attach-tab-\(tab)"].isHittable, "\(title) is on screen without scrolling")
            XCTAssertEqual(app.buttons["attach-tab-\(tab)"].label, title)
        }
        XCTAssertFalse(app.buttons["attach-tab-article"].exists, "Article is in More, not a tab of its own")
        // The pill stays where it is whatever the tab holds (a taller File tab once grew the panel and pushed it down).
        let pillY = app.buttons["attach-tab-file"].frame.midY
        app.buttons["attach-tab-file"].tap()
        XCTAssertTrue(app.buttons["file-button"].waitForExistence(timeout: 3), "File tab offers Files")
        XCTAssertEqual(app.buttons["attach-tab-file"].frame.midY, pillY, accuracy: 1, "The pill doesn't move on File")
        XCTAssertFalse(app.buttons["paste-image-button"].exists, "No Paste image button: images paste into the message field")
        XCTAssertLessThan(app.buttons["file-button"].frame.width, app.frame.width * 0.75, "Choose from Files is sized to its label")
        shot("6b-file")
        app.buttons["attach-tab-daylog"].tap()
        XCTAssertTrue(app.buttons["daylog-tile-sleep"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["attach-tab-file"].frame.midY, pillY, accuracy: 1, "The pill doesn't move on Daylog")
        shot("6c-daylog")
        app.buttons["attach-tab-more"].tap()
        XCTAssertTrue(app.buttons["more-poll-button"].waitForExistence(timeout: 3))
        if !app.buttons["more-poll-button"].isHittable { app.buttons["roll-dice-button"].swipeUp() }
        app.buttons["more-poll-button"].tap()
        let question = app.textViews["poll-question"].exists ? app.textViews["poll-question"] : app.textFields["poll-question"]
        XCTAssertTrue(question.waitForExistence(timeout: 3), "The poll form opens")
        XCTAssertFalse(app.buttons["poll-send"].isEnabled, "An empty poll can't be sent")
        question.tap()
        question.typeText("Lunch?")
        app.textFields["poll-answer-0"].tap()
        app.textFields["poll-answer-0"].typeText("Pizza")
        app.textFields["poll-answer-1"].tap()
        app.textFields["poll-answer-1"].typeText("Sushi")
        XCTAssertTrue(app.buttons["poll-send"].isEnabled, "A question with two answers can be sent")
        shot("6c-poll")
        app.buttons["Cancel"].tap()  // nothing is sent
        XCTAssertTrue(question.waitForNonExistence(timeout: 3))
        // Article (D101): Markdown editor with a formatting bar and a preview; closing keeps the draft.
        let writeArticle = app.buttons["more-article-button"]
        XCTAssertTrue(writeArticle.waitForExistence(timeout: 3))
        if !writeArticle.isHittable { app.buttons["roll-dice-button"].swipeUp() }
        writeArticle.tap()
        let articleEditor = app.textViews["article-editor"]
        XCTAssertTrue(articleEditor.waitForExistence(timeout: 3), "The article editor opens")
        XCTAssertFalse(app.buttons["article-send"].isEnabled, "An empty article can't be sent")
        articleEditor.tap()
        app.buttons["article-format-heading"].tap()
        articleEditor.typeText("Weekly notes\n")
        app.buttons["article-format-bulletList"].tap()
        articleEditor.typeText("first ")
        app.buttons["article-format-bold"].tap()
        articleEditor.typeText("item")
        // Prefixes and markers from the bar (a device keyboard's autocorrect may change the typed words themselves).
        let article = articleEditor.value as? String ?? ""
        XCTAssertTrue(article.hasPrefix("## ") && article.contains("\n- ") && article.contains("**"), "The formatting bar writes Markdown: \(article)")
        XCTAssertTrue(app.buttons["article-send"].isEnabled)
        shot("6d-article-write")
        app.buttons["Preview"].tap()
        XCTAssertTrue(app.staticTexts["Weekly notes"].waitForExistence(timeout: 3), "The preview draws the heading")
        shot("6e-article-preview")
        app.buttons["article-close"].tap()  // nothing is sent
        XCTAssertTrue(articleEditor.waitForNonExistence(timeout: 3))
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.buttons["attach-tab-location"].tap()
        let allow = springboard.buttons["Allow While Using App"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        let sendPin = app.buttons["send-pinned-location"]
        XCTAssertTrue(sendPin.waitForExistence(timeout: 5), "Location tab offers the pinned place")
        XCTAssertFalse(sendPin.isEnabled, "No place can be sent before the map was moved")
        _ = app.staticTexts["map-settle"].waitForExistence(timeout: 3)
        shot("6d-location")

        dismissComposerInput(app)
        XCTAssertTrue(app.buttons["file-button"].waitForNonExistence(timeout: 3))
        shot("7-closed")
        XCTAssertTrue(app.buttons["voice-button"].waitForExistence(timeout: 3), "An empty field with nothing open offers the mic")

        // A KLIPY GIF already in this room plays inline (loaded straight from KLIPY, D98).
        let klipyMessage = app.descendants(matching: .any)["klipy-message-media"].firstMatch
        if klipyMessage.waitForExistence(timeout: 3) {
            let loaded = NSPredicate(format: "value == 'loaded'")
            XCTAssertEqual(XCTWaiter().wait(for: [expectation(for: loaded, evaluatedWith: klipyMessage)], timeout: 60), .completed,
                "The KLIPY message should load and play, not fall back")
            shot("8-klipy-message")
        }
        let back = app.navigationBars.buttons.element(boundBy: 0)
        if back.waitForExistence(timeout: 3) { back.tap() }
    }

    /// M23-4 (D154): the attachment panel's More tab rolls dice and sends an effect; both show as cards, not text, and the effect
    /// card replays on a tap. D158: the effect picker sends a chosen effect at a chosen intensity with a message.
    @MainActor
    func testExpressTabSendsEffectsAndMoreTabRollsDice() async throws {
        let name = "Interactive fixture chat"
        try await Self.fixtureRoom(named: name, messages: 1)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        func shot(_ label: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = label
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        // The fixture room is reused, so its older cards stay; what changes is the kind of the newest card (the lowest one).
        func newestCard() -> String? {
            let cards = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN {'dice-card', 'effect-card'}")).allElementsBoundByIndex
            return cards.filter(\.exists).max { $0.frame.maxY < $1.frame.maxY }?.identifier
        }
        func waitForNewest(_ identifier: String, _ message: String) async {
            let newest = NSPredicate { _, _ in newestCard() == identifier }
            await fulfillment(of: [XCTNSPredicateExpectation(predicate: newest, object: nil)], timeout: 20)
            XCTAssertEqual(newestCard(), identifier, message)
        }
        func openMore() {
            app.buttons["attachment-button"].tap()
            XCTAssertTrue(app.buttons["attach-tab-more"].waitForExistence(timeout: 5), "The attachment panel has a More tab")
            app.buttons["attach-tab-more"].tap()
            XCTAssertTrue(app.buttons["roll-dice-button"].waitForExistence(timeout: 3))
        }
        // D159: effects have their own tab; a tile opens the effect's preview, where Send sends it.
        func openExpress(shelf: String) {
            // D168: Express sits in the expression panel, beside Emoji.
            app.buttons["sticker-button"].tap()
            XCTAssertTrue(app.buttons["panel-tab-express"].waitForExistence(timeout: 5), "The expression panel has an Express tab")
            app.buttons["panel-tab-express"].tap()
            tapShelf(shelf)
        }
        // D166: the shelves sit inside the search bar and scroll sideways.
        func tapShelf(_ shelf: String) {
            let chip = app.buttons["express-shelf-\(shelf)"]
            XCTAssertTrue(chip.waitForExistence(timeout: 3), "Express has a \(shelf) shelf")
            for _ in 0..<8 where !chip.isHittable { app.scrollViews.containing(.button, identifier: "express-shelf-featured").firstMatch.swipeLeft() }
            chip.tap()
        }
        func send(_ effect: String) {
            let tile = app.buttons["effect-\(effect)"]
            XCTAssertTrue(tile.waitForExistence(timeout: 3), "\(effect) is on its shelf")
            tile.tap()
            XCTAssertTrue(app.buttons["effect-send"].waitForExistence(timeout: 5), "The tile opens the effect's preview")
            app.buttons["effect-send"].tap()
        }
        if newestCard() == "dice-card" {  // an earlier run stopped after its roll: an effect first, so the roll below is visible
            openExpress(shelf: "love")
            send("heart_explosion")
            await waitForNewest("effect-card", "The setup effect arrived")
        }

        openMore()
        shot("more-tab")
        // One d6 only (founder 2026-12-05): no die count or sides to pick.
        XCTAssertFalse(app.descendants(matching: .any)["dice-count"].exists || app.descendants(matching: .any)["dice-sides"].exists,
                       "Play has only the Roll tile")
        app.buttons["roll-dice-button"].tap()
        XCTAssertTrue(app.buttons["roll-dice-button"].waitForNonExistence(timeout: 8), "The panel closes after a roll")
        await waitForNewest("dice-card", "The roll shows as a dice card")
        shot("dice-card")

        openExpress(shelf: "featured")
        shot("express-tab")
        tapShelf("celebrate")
        XCTAssertTrue(app.buttons["effect-firework_burst"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["effect-firework_burst"].isHittable, "Effects fit above the tab pill at the panel's normal height")
        send("firework_burst")
        await waitForNewest("effect-card", "The effect shows as a card")
        let card = app.buttons.matching(identifier: "effect-card").allElementsBoundByIndex.max { $0.frame.maxY < $1.frame.maxY } ?? app.buttons["effect-card"]
        XCTAssertFalse(app.staticTexts["🎆 sent a fireworks show"].exists, "the card replaces the fallback text")
        shot("effect-card")
        card.tap()  // stops it while it plays, else plays again (D158); the overlay isn't in the accessibility tree

        // M23-5: an effect with a message, typed in a sheet; the card shows the message.
        let message = "Well done \(Int.random(in: 1000...9999))"
        // D159: search finds an effect; its preview switches to a neighbour, takes an intensity and a message, and sends.
        openExpress(shelf: "featured")
        let search = app.textFields["effect-search"]
        search.tap()
        search.typeText("crown")
        XCTAssertTrue(app.buttons["effect-royal_crown"].waitForExistence(timeout: 3), "Search finds Royal Crown")
        app.buttons["effect-royal_crown"].tap()
        let field = app.descendants(matching: .any).matching(identifier: "effect-text").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "The effect preview opens")
        // The sheet's identifier covers the preview's own, so the preview is found by the name drawn on it.
        XCTAssertTrue(app.staticTexts["👑 Royal Crown"].waitForExistence(timeout: 3), "The preview shows the chosen effect")
        shot("effect-picker")
        let neighbour = app.buttons["effect-choice-celebration_burst"].firstMatch
        for _ in 0..<4 where !neighbour.isHittable { app.descendants(matching: .any)["effect-picker"].firstMatch.swipeUp() }
        neighbour.tap()
        app.segmentedControls["effect-intensity"].buttons.element(boundBy: 2).tap()
        for _ in 0..<4 where !field.isHittable { app.descendants(matching: .any)["effect-picker"].firstMatch.swipeDown() }
        field.tap()
        field.typeText(message)
        app.buttons["effect-send"].tap()
        let withMessage = app.buttons.matching(NSPredicate(format: "identifier == 'effect-card' AND label CONTAINS %@ AND label CONTAINS 'Celebration'", message)).firstMatch
        XCTAssertTrue(withMessage.waitForExistence(timeout: 20), "The chosen effect's card shows its message")
        shot("effect-with-message")

        // M23-6: More → Poll opens the poll form, and the poll it sends shows in the room.
        openMore()
        if !app.buttons["more-poll-button"].isHittable { app.buttons["roll-dice-button"].swipeUp() }
        XCTAssertTrue(app.buttons["more-poll-button"].isHittable, "Poll is reachable in More")
        app.buttons["more-poll-button"].tap()
        let question = app.descendants(matching: .any).matching(identifier: "poll-question").firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5), "Poll in More opens the poll form")
        XCTAssertFalse(app.buttons["poll-send"].isEnabled, "An empty poll can't be sent")
        let asked = "Lunch \(Int.random(in: 1000...9999))?"
        question.tap()
        question.typeText(asked)
        app.textFields["poll-answer-0"].tap()
        app.textFields["poll-answer-0"].typeText("Pizza")
        app.textFields["poll-answer-1"].tap()
        app.textFields["poll-answer-1"].typeText("Sushi")
        shot("poll-from-more")
        app.buttons["poll-send"].tap()
        let poll = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", asked)).firstMatch
        XCTAssertTrue(poll.waitForExistence(timeout: 20), "The poll sent from More shows in the room")
        returnToChatList(app)
    }

    /// Custom Halo Emoji: Express's "+" (beside the tab pill) opens the recipe editor; a saved emoji shows under Mine, sends as a
    /// card with its own emoji, and can be edited and deleted from the keyboard.
    @MainActor
    func testExpressCreatesSendsEditsAndDeletesOwnHaloEmoji() async throws {
        let name = "Interactive fixture chat"
        try await Self.fixtureRoom(named: name, messages: 1)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        func shot(_ label: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = label
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        func openExpress() {
            app.buttons["sticker-button"].tap()
            XCTAssertTrue(app.buttons["panel-tab-express"].waitForExistence(timeout: 5))
            app.buttons["panel-tab-express"].tap()
        }
        let title = "My Halo Emoji"  // the starter recipe's name

        openExpress()
        let create = app.buttons["express-create"]
        XCTAssertTrue(create.waitForExistence(timeout: 3), "Express has a + beside the tab pill")
        shot("express-create")
        create.tap()
        XCTAssertTrue(app.textViews["custom-effect-script"].waitForExistence(timeout: 5), "+ opens the recipe editor")
        let save = app.buttons["custom-effect-save"]
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: save)
        await fulfillment(of: [enabled], timeout: 5)
        XCTAssertTrue(save.isEnabled, "The starter recipe can be saved once the engine accepts it")
        // The editor's identifier covers the preview's own, so the preview is found by its label.
        let preview = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Preview'")).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 3), "The design previews before saving")
        shot("custom-effect-editor")
        save.tap()

        XCTAssertTrue(app.buttons["express-shelf-mine"].waitForExistence(timeout: 5), "A saved Halo Emoji gets the Mine shelf")
        let tile = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'custom-effect-custom.' AND label == %@", title)).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 3), "The new Halo Emoji is on the Mine shelf")
        shot("express-mine")
        let saved = app.buttons[tile.identifier]  // earlier runs may have left others of the same name
        tile.tap()
        XCTAssertTrue(app.buttons["custom-effect-send"].waitForExistence(timeout: 5), "Its tile opens a preview to send it")
        app.buttons["custom-effect-send"].tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier == 'effect-card' AND label CONTAINS %@", title)).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20), "The sent Halo Emoji shows as a card named after it")
        shot("custom-effect-card")

        // Relaunch: the Halo Emoji is still there, and the keyboard edits and deletes it.
        app.terminate()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        openExpress()
        let mine = app.buttons["express-shelf-mine"]
        XCTAssertTrue(mine.waitForExistence(timeout: 5), "Mine survives a restart")
        mine.tap()
        XCTAssertTrue(saved.waitForExistence(timeout: 3))
        saved.press(forDuration: 1)
        app.buttons["Edit"].tap()
        // Known issue: after a relaunch the first tap on Edit is often ignored and the menu stays open. Cause not yet found.
        if !app.textViews["custom-effect-script"].waitForExistence(timeout: 3), app.buttons["Edit"].exists {
            XCTContext.runActivity(named: "EDIT-TAPPED-TWICE") { _ in app.buttons["Edit"].tap() }
        }
        XCTAssertTrue(app.textViews["custom-effect-script"].waitForExistence(timeout: 5), "Edit opens the recipe")
        let delete = app.buttons["custom-effect-delete"]
        for _ in 0..<4 where !(delete.exists && delete.isHittable) { app.swipeUp() }
        delete.tap()
        app.alerts.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(saved.waitForNonExistence(timeout: 5), "A deleted Halo Emoji leaves the keyboard")
        returnToChatList(app)
    }

    /// Physical-device live-send check (HANDOFF §5): sends a pinned location, a poll, a Markdown article, and a KLIPY GIF
    /// into S10 (or the first non-gallery room) and verifies each renders in the timeline. Opt-in via `HALO_RUN_DEVICE_CHECKS=1`.
    @MainActor
    func testLiveSendsLocationPollArticleAndKlipy() throws {
        guard ProcessInfo.processInfo.environment["HALO_RUN_DEVICE_CHECKS"] == "1" else {
            throw XCTSkip("Set HALO_RUN_DEVICE_CHECKS=1 to run physical-device live-send checks.")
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

        func shot(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        let stamp = Int(Date().timeIntervalSince1970) % 100_000
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

        // 1. Live send: pinned location.
        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-location"].waitForExistence(timeout: 5))
        app.buttons["attach-tab-location"].tap()
        let allow = springboard.buttons["Allow While Using App"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        let sendPin = app.buttons["send-pinned-location"]
        XCTAssertTrue(sendPin.waitForExistence(timeout: 8), "Location tab should offer send-pinned-location")
        app.maps.firstMatch.swipeLeft()  // a place exists only once the map was moved
        let chosen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: sendPin)
        XCTAssertEqual(XCTWaiter().wait(for: [chosen], timeout: 8), .completed, "Moving the map chooses a place")
        sendPin.tap()
        XCTAssertTrue(sendPin.waitForNonExistence(timeout: 5), "Location panel should dismiss after sending")
        _ = app.staticTexts["settle"].waitForExistence(timeout: 2)
        shot("live-1-location")

        // 2. Live send: poll (from More).
        let pollQuestionText = "Device poll \(stamp)?"
        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-more"].waitForExistence(timeout: 5))
        app.buttons["attach-tab-more"].tap()
        let pollButton = app.buttons["more-poll-button"]
        XCTAssertTrue(pollButton.waitForExistence(timeout: 5))
        if !pollButton.isHittable { app.buttons["roll-dice-button"].swipeUp() }
        pollButton.tap()
        let question = app.textViews["poll-question"].exists ? app.textViews["poll-question"] : app.textFields["poll-question"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.tap()
        question.typeText(pollQuestionText)
        app.textFields["poll-answer-0"].tap()
        app.textFields["poll-answer-0"].typeText("Pizza")
        app.textFields["poll-answer-1"].tap()
        app.textFields["poll-answer-1"].typeText("Sushi")
        XCTAssertTrue(app.buttons["poll-send"].isEnabled)
        app.buttons["poll-send"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 8), "Poll sheet should dismiss after sending")
        let pollRendered = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", pollQuestionText)).firstMatch
        XCTAssertTrue(pollRendered.waitForExistence(timeout: 15), "Sent poll should render in the timeline")
        shot("live-2-poll")

        // 3. Live send: Markdown article.
        let articleHeading = "Device Article \(stamp)"
        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-more"].waitForExistence(timeout: 5))
        app.buttons["attach-tab-more"].tap()
        let writeArticle = app.buttons["more-article-button"]
        XCTAssertTrue(writeArticle.waitForExistence(timeout: 5))
        if !writeArticle.isHittable { app.buttons["roll-dice-button"].swipeUp() }
        writeArticle.tap()
        let articleEditor = app.textViews["article-editor"]
        XCTAssertTrue(articleEditor.waitForExistence(timeout: 5))
        articleEditor.tap()
        articleEditor.typeText("\n## \(articleHeading)\n\n- **Bold** item\n")
        XCTAssertTrue(app.buttons["article-send"].isEnabled)
        app.buttons["article-send"].tap()
        XCTAssertTrue(articleEditor.waitForNonExistence(timeout: 8), "Article sheet should dismiss after sending")
        let articleRendered = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", articleHeading)).firstMatch
        XCTAssertTrue(articleRendered.waitForExistence(timeout: 15), "Sent article should render in the timeline")
        shot("live-3-article")

        // 4. Live send: KLIPY GIF (when build has a KLIPY key).
        app.buttons["sticker-button"].tap()
        if app.buttons["panel-tab-gifs"].waitForExistence(timeout: 5) {
            app.buttons["panel-tab-gifs"].tap()
            XCTAssertTrue(app.staticTexts["TRENDING"].waitForExistence(timeout: 30), "KLIPY trending should load")
            let firstGif = app.buttons["klipy-gif-item"].firstMatch
            XCTAssertTrue(firstGif.waitForExistence(timeout: 10), "At least one KLIPY GIF item should appear")
            firstGif.tap()
            dismissComposerInput(app)
            let klipyMedia = app.descendants(matching: .any)["klipy-message-media"].firstMatch
            XCTAssertTrue(klipyMedia.waitForExistence(timeout: 15), "Sent KLIPY GIF should appear in the timeline")
            let loaded = NSPredicate(format: "value == 'loaded'")
            XCTAssertEqual(
                XCTWaiter().wait(for: [expectation(for: loaded, evaluatedWith: klipyMedia)], timeout: 45),
                .completed,
                "KLIPY GIF message should load and play inline"
            )
            shot("live-4-klipy")
        }

        returnToChatList(app)
    }
}
