import UIKit
import XCTest

/// UI smoke tests and automated accessibility audits for Halo (`docs/ROADMAP.md` M14, TD-03, AC-UX-8).
final class HaloUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func audit(_ app: XCUIApplication, screen: String = "", includeTextSize: Bool = false) throws {
        var failures: [String] = []
        // iOS 26 floats the search field over the bottom of the chat list and blurs the strip around it, so the text of a
        // row resting under it is measured through system glass. That row passes once scrolled up; only contrast findings
        // for text reaching the field's top edge are skipped (founder decision, 2026-11-22).
        let searchField = app.searchFields.firstMatch
        let glassTop = searchField.exists ? searchField.frame.minY : .infinity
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
        let lookTiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'background-' OR identifier BEGINSWITH 'message-colors-'"))
            .allElementsBoundByIndex.filter(\.exists).map(\.frame)
        let windowFrame = app.windows.firstMatch.frame
        var pillFrames: [CGRect] = []
        let jump = app.descendants(matching: .any)["jump-to-unread"].firstMatch
        if jump.exists { pillFrames.append(jump.frame) }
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
    private func waitUntilStill(_ app: XCUIApplication, maxReads: Int = 60) {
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
    private func chatsRoot(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["settings"]
    }

    @MainActor
    func testLaunchRootScreenPassesAccessibilityAudit() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)

        // The app launches either into SignInView (signed out) or Chats (signed in).
        let signInVisible = app.staticTexts["Halo"].waitForExistence(timeout: 5)
        let chatsVisible = chatsRoot(app).waitForExistence(timeout: 2)
        XCTAssertTrue(signInVisible || chatsVisible, "Expected either Sign in or Chats root screen")

        try audit(app)

        // A Focus filter shows a banner and hides most chats: audit the full chat list as well.
        let showAll = app.buttons["focus-show-all"]
        if showAll.exists {
            showAll.tap()
            XCTAssertTrue(showAll.waitForNonExistence(timeout: 2))
            try audit(app)
        }
    }

    @MainActor
    func testSignInInlineHelpTogglesAndPassesAudit() throws {
        let app = XCUIApplication()
        app.launch()

        let helpButton = app.buttons["I don't have an account"]
        guard helpButton.waitForExistence(timeout: 5) else {
            throw XCTSkip("App is already signed in; skipping signed-out onboarding audit.")
        }

        helpButton.tap()
        let explanation = app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] %@", "from a provider")).firstMatch
        XCTAssertTrue(explanation.waitForExistence(timeout: 2))

        try audit(app)
    }

    /// AC-UX-8 (M21-5): the audit on the signed-in root screens: Chats, a chat, its sticker panel, Settings and the sticker
    /// library. Nothing is sent; opening a chat marks it read.
    @MainActor
    func testSignedInRootScreensPassAccessibilityAudit() throws {
        try auditSignedInScreens(textSize: nil)
    }

    /// AC-UX-9, the part a test can do: the same screens at the largest accessibility text size.
    @MainActor
    func testSignedInRootScreensPassAccessibilityAuditAtLargestText() throws {
        try auditSignedInScreens(textSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    @MainActor
    private func auditSignedInScreens(textSize: String?) throws {
        guard ProcessInfo.processInfo.environment["HALO_RUN_AUDITS"] == "1" else {
            throw XCTSkip("Set TEST_RUNNER_HALO_RUN_AUDITS=1: about 3 minutes each, best on a signed-in device (M21-5).")
        }
        continueAfterFailure = true  // one run names every screen with a finding
        let app = XCUIApplication()
        if let textSize { app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize] }
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        func check(_ screen: String) throws {
            waitUntilStill(app)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "audit-\(screen)"
            shot.lifetime = .keepAlways
            add(shot)
            try audit(app, screen: screen, includeTextSize: textSize != nil)
        }
        try check("chats")

        try openFirstChat(app)
        try check("timeline")
        app.buttons["sticker-button"].tap()
        if app.buttons["panel-tab-stickers"].waitForExistence(timeout: 3) { app.buttons["panel-tab-stickers"].tap() }
        _ = app.textFields["sticker-search"].waitForExistence(timeout: 5)
        try check("sticker-panel")
        dismissComposerInput(app)
        _ = app.textFields["sticker-search"].waitForNonExistence(timeout: 3)
        returnToChatList(app)

        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 5), "Back to the chat list")
        chatsRoot(app).tap()
        XCTAssertTrue(app.buttons["settings-privacy"].waitForExistence(timeout: 5) || textSize != nil, "Settings didn't open")
        var openedLibrary = false
        for page in 1...(textSize == nil ? 3 : 8) {
            try check("settings-\(page)")
            let library = app.buttons["settings-sticker-library"]
            if !openedLibrary, library.exists, library.isHittable {
                openedLibrary = true
                library.tap()
                _ = app.buttons["new-sticker-pack"].waitForExistence(timeout: 5)
                try check("sticker-library")
                app.navigationBars.buttons.element(boundBy: 0).tap()
            }
            app.swipeUp(velocity: .slow)  // no fling: the audit must not run on a list that is still coasting
        }
        XCTAssertTrue(openedLibrary, "The sticker library wasn't reached")
    }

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

    /// M21-9 (Q-SIGNUP, D130): someone without a Matrix account isn't stuck on the sign-in screen: it says what an account
    /// is and links to a list of providers. The link isn't followed (it leaves the app for a third-party page).
    @MainActor
    func testSignInExplainsWhereToGetAnAccount() throws {
        let app = XCUIApplication()
        app.launch()

        guard app.textFields["server-field"].waitForExistence(timeout: 5) else {
            throw XCTSkip("App is already signed in; the sign-in screen isn't shown.")
        }
        let noAccount = app.buttons["I don't have an account"]
        XCTAssertTrue(noAccount.waitForExistence(timeout: 2), "The sign-in screen offers nothing to someone without an account")

        noAccount.tap()
        let providers = app.descendants(matching: .any)["provider-list"]
        XCTAssertTrue(providers.waitForExistence(timeout: 2), "No link to a list of providers")

        try audit(app)
    }

    /// AC-UX-10: with the double-length pseudo-language every string Halo looks up appears twice ("Done Done"), so a label
    /// that stays single was written in English past the catalogs, and the audit reports text the longer strings clip. Walks
    /// the screens reachable without writing anything: sign-in when signed out, else the chat list and Settings. The pictures
    /// are attached to the result for a look by eye.
    @MainActor
    func testPseudoLanguageShowsNoHardcodedOrClippedText() throws {
        let english = try catalogEnglish()
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-NSDoubleLocalizedStrings", "YES"]
        app.launch()
        // The same sheets as `dismissFirstRunSheets`, found without relying on their whole (doubled) English labels.
        for _ in 0..<3 {
            let whatsNew = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Continue")).firstMatch
            let isWhatsNew = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "What's New")).firstMatch
            let skip = app.buttons["skip-notifications"]
            if isWhatsNew.waitForExistence(timeout: 1.5), whatsNew.exists { whatsNew.tap(); continue }
            if skip.exists { skip.tap(); continue }
            break
        }
        func check(_ name: String) throws {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "pseudo-\(name)"
            shot.lifetime = .keepAlways
            add(shot)
            // Product and server-side names that are the same words on purpose.
            let allowed: Set<String> = ["Halo", "Saved Messages"]
            let shown = app.staticTexts.allElementsBoundByIndex + app.buttons.allElementsBoundByIndex
                + app.switches.allElementsBoundByIndex
            let single = Set(shown.filter(\.exists).map(\.label)).intersection(english).subtracting(allowed)
            XCTAssertTrue(single.isEmpty, "\(name): shown in English, past the catalogs: \(single.sorted())")
            var clipped: [String] = []
            try app.performAccessibilityAudit(for: .textClipped) { issue in
                // "May be clipped at larger Dynamic Type sizes" is a forecast about text size, which the English audits and
                // the AX5 snapshots cover; it comes and goes with the scroll position. No element: rows under the search
                // field (D96).
                guard let element = issue.element, !issue.detailedDescription.contains("larger Dynamic Type") else { return true }
                clipped.append("'\(element.label)' \(element.frame) \(issue.detailedDescription)")
                return true
            }
            XCTAssertTrue(clipped.isEmpty, "\(name): clipped with doubled text:\n" + clipped.joined(separator: "\n"))
        }
        if chatsRoot(app).waitForExistence(timeout: 10) {
            try check("chats")
            chatsRoot(app).tap()
            XCTAssertTrue(app.buttons["settings-privacy"].waitForExistence(timeout: 5), "Settings didn't open")
            for page in 1...3 {
                try check("settings-\(page)")
                app.swipeUp()
            }
        } else {
            // The title is looked up too, so it reads "Halo Halo" here.
            let title = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Halo")).firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 5), "Expected either Sign in or Chats root screen")
            try check("sign-in")
            let noAccount = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "I don't have an account")).firstMatch
            if noAccount.exists {
                noAccount.tap()
                XCTAssertTrue(app.descendants(matching: .any)["provider-list"].waitForExistence(timeout: 2))
                try check("sign-in-account-help")
            }
        }
    }

    /// Every English value of every String Catalog (read from the source tree, which a simulator can see).
    private func catalogEnglish() throws -> Set<String> {
        let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        guard let files = FileManager.default.enumerator(at: ios, includingPropertiesForKeys: nil) else {
            throw XCTSkip("The source tree isn't visible from this device.")
        }
        var values: Set<String> = []
        for case let url as URL in files where url.lastPathComponent == "Localizable.xcstrings" {
            let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            let strings = try XCTUnwrap(catalog["strings"] as? [String: Any])
            values.formUnion(strings.keys.filter { !$0.contains("%") && $0.count >= 3 })
        }
        if values.isEmpty { throw XCTSkip("The source tree isn't visible from this device.") }
        return values
    }

    /// Optional golden-path test against a running `infra/dev` homeserver.
    /// Set `HALO_UI_TEST_HOMESERVER`, `HALO_UI_TEST_USER`, and `HALO_UI_TEST_PASSWORD` to run.
    @MainActor
    func testGoldenPathAgainstDevHomeserver() throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["HALO_UI_TEST_HOMESERVER"],
              let user = env["HALO_UI_TEST_USER"],
              let password = env["HALO_UI_TEST_PASSWORD"] else {
            throw XCTSkip("Set HALO_UI_TEST_HOMESERVER, HALO_UI_TEST_USER, HALO_UI_TEST_PASSWORD to run golden-path UI test.")
        }

        let app = XCUIApplication()
        app.launch()

        let serverField = app.textFields["server-field"]
        if serverField.waitForExistence(timeout: 5) {
            serverField.tap()
            serverField.typeText(server)
            // The keyboard's return key is also labelled "Continue" (it submits the field), so the label alone is ambiguous.
            serverField.typeText("\n")
            let userField = app.textFields["Username"]
            XCTAssertTrue(userField.waitForExistence(timeout: 15), "The server offers password sign-in")
            userField.tap()
            userField.typeText(user)
            let passwordField = app.secureTextFields["Password"]
            passwordField.tap()
            passwordField.typeText(password)
            let tapped = Date()
            app.buttons["Sign in"].tap()
            // First run after sign-in may ask about notifications; answer later.
            let skip = app.buttons["skip-notifications"]
            let chatsBar = chatsRoot(app)
            for _ in 0..<60 where !chatsBar.exists {
                if skip.exists { skip.tap() }
                _ = chatsBar.waitForExistence(timeout: 0.5)
            }
            XCTAssertTrue(chatsBar.waitForExistence(timeout: 1))
            let chats = Date().timeIntervalSince(tapped)
            if skip.waitForExistence(timeout: 2) { skip.tap() }
            if app.buttons["focus-show-all"].waitForExistence(timeout: 1) { app.buttons["focus-show-all"].tap() }
            let rowsShown = app.collectionViews.firstMatch.buttons.element(boundBy: 1).waitForExistence(timeout: 60)
            let note = XCTAttachment(string: String(format: "sign-in: Chats after %.2f s, rows %@ after %.2f s", chats,
                rowsShown ? "shown" : "NOT shown", Date().timeIntervalSince(tapped)))
            note.name = "sign-in-timing"
            note.lifetime = .keepAlways
            add(note)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "after-sign-in"
            shot.lifetime = .keepAlways
            add(shot)
        }

        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 15))
        try audit(app)
    }

    /// Closes the keyboard or a composer panel by dragging the conversation (COMPOSER_PANELS §3). A tap could land on a
    /// message (a photo opens the full-screen viewer), so the tests drag instead.
    @MainActor
    private func dismissComposerInput(_ app: XCUIApplication) {
        // Like Messages: the keyboard follows a drag that reaches into it (interactive dismissal); a panel closes as soon
        // as the conversation is dragged.
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)))
    }

    /// Skips a test that taps keys when this simulator shows no software keyboard (a hardware keyboard is connected: its keys
    /// exist but lie off screen). `scripts/prepush.sh` turns that hiding off (`AutomaticMinimizationEnabled`). A skip is not a pass.
    @MainActor
    private func requireSoftwareKeyboard(_ app: XCUIApplication) throws {
        // On a physical device, the first key element in accessibility order may be non-hittable while the keyboard
        // is still animating or for auxiliary keys; check whether any software key is hittable after a brief wait.
        _ = app.keys.firstMatch.waitForExistence(timeout: 2)
        let hasHittableKey = app.keys.allElementsBoundByIndex.contains(where: \.isHittable)
        try XCTSkipUnless(hasHittableKey, "No software keyboard: a hardware keyboard is connected to this simulator.")
    }

    /// Back to the chat list. On the iPad the list is the always-visible sidebar, so the first navigation button is its
    /// show/hide toggle, not a back button: tapping it would hide the list.
    @MainActor
    private func returnToChatList(_ app: XCUIApplication) {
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
    private func dismissFirstRunSheets(_ app: XCUIApplication) {
        for _ in 0..<3 {
            let whatsNew = app.buttons["Continue"]
            let skip = app.buttons["skip-notifications"]
            if whatsNew.waitForExistence(timeout: 1.5), app.staticTexts["What's New in Halo"].exists { whatsNew.tap(); continue }
            if skip.exists { skip.tap(); continue }
            break
        }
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

    @MainActor
    private func openFirstChat(_ app: XCUIApplication) throws {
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
            cell.tap()
            if app.buttons["sticker-button"].waitForExistence(timeout: 8) {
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

    /// Founder report (2026-11-23): a signed-in launch waited on a loading screen instead of opening on the chats like
    /// Element X. Measures a cold launch to the first chat row (the stored session is restored without network discovery).
    @MainActor
    func testSignedInLaunchOpensOnChats() throws {
        let app = XCUIApplication()
        app.terminate()
        let started = Date()
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        let chatsShown = Date().timeIntervalSince(started)
        if app.buttons["focus-show-all"].exists { app.buttons["focus-show-all"].tap() }
        let firstRow = app.collectionViews.firstMatch.buttons.element(boundBy: 1)
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5), "The cached chats show without waiting for the network")
        let rowsShown = Date().timeIntervalSince(started)
        let labels = app.collectionViews.firstMatch.buttons.allElementsBoundByIndex.prefix(5).map(\.label)
        let note = XCTAttachment(string: String(format: "Chats bar after %.2f s, first rows after %.2f s\n", chatsShown, rowsShown)
            + labels.joined(separator: "\n"))
        note.name = "launch-to-chats"
        note.lifetime = .keepAlways
        add(note)
        // XCUITest's launch waits for the app to go idle, which adds seconds of its own (in-app: about 0.3 s on an iPhone 16).
        XCTAssertLessThan(rowsShown, 15, "A signed-in launch reaches the chat list without waiting on the network")
    }

    /// ADR-0031 (M26-6): a second account is added from the avatar, the person switches back and forth without signing in
    /// again, and removing the second account leaves the first signed in. Needs a second throwaway account
    /// (`TEST_RUNNER_HALO_UI_TEST_SECOND_HOMESERVER`, `…_USER`, `…_PASSWORD`); the switcher passes the accessibility audit.
    @MainActor
    func testAccountsAddSwitchRemove() throws {
        let env = ProcessInfo.processInfo.environment
        guard let server = env["HALO_UI_TEST_SECOND_HOMESERVER"], let user = env["HALO_UI_TEST_SECOND_USER"],
              let password = env["HALO_UI_TEST_SECOND_PASSWORD"] else {
            throw XCTSkip("Set TEST_RUNNER_HALO_UI_TEST_SECOND_HOMESERVER, _USER and _PASSWORD to add a second account.")
        }
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        let accountRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "account-@"))

        // Holding the avatar opens its menu; a press while the screen still settles can be taken as a tap, so it is retried.
        func holdAvatar(for item: String) {
            let entry = app.buttons[item]
            for _ in 0..<3 where !entry.exists {
                if app.navigationBars["Settings"].exists { app.navigationBars.buttons.firstMatch.tap() }
                XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 10))
                chatsRoot(app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
                _ = entry.waitForExistence(timeout: 3)
            }
            XCTAssertTrue(entry.exists, "Holding the avatar offers \(item)")
            entry.tap()
        }

        func openAccounts() {
            holdAvatar(for: "Accounts…")
            XCTAssertTrue(app.navigationBars["Accounts"].waitForExistence(timeout: 5))
        }

        let current = accountRows.matching(NSPredicate(format: "label CONTAINS %@", "Current account")).firstMatch

        // Clean up the second account a failed earlier run left behind (switching away from it first when it is on screen).
        let localpart = user.hasPrefix("@") ? String(user.dropFirst().prefix { $0 != ":" }) : user
        let second = accountRows.matching(NSPredicate(format: "identifier BEGINSWITH %@", "account-@\(localpart):")).firstMatch
        openAccounts()
        if second.exists, accountRows.count > 1 {
            if second.label.contains("Current account") {
                accountRows.matching(NSPredicate(format: "NOT (label CONTAINS %@)", "Current account")).firstMatch.tap()
                XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 15))
                openAccounts()
            }
            removeOtherAccount(app, rows: accountRows)
            openAccounts()
        } else if second.exists {
            throw XCTSkip("The phone is signed in to the second account itself; sign in to another one first.")
        }
        let first = current.identifier
        XCTAssertFalse(first.isEmpty, "The account on screen is marked current")
        app.buttons["Done"].tap()

        // Add: the sign-in opens over the current account, which stays as it is.
        holdAvatar(for: "Add Account")
        let homeserver = app.textFields["server-field"]
        XCTAssertTrue(homeserver.waitForExistence(timeout: 10), "Add Account shows sign-in")
        XCTAssertTrue(app.buttons["add-account-cancel"].exists, "Adding an account can be cancelled")
        homeserver.tap()
        homeserver.typeText(server + "\n")
        let username = app.textFields["Username"]
        XCTAssertTrue(username.waitForExistence(timeout: 20), "The server offers password sign-in")
        username.tap()
        username.typeText(user)
        let secret = app.secureTextFields["Password"]
        secret.tap()
        secret.typeText(password)
        app.buttons["Sign in"].tap()
        for _ in 0..<60 where !(chatsRoot(app).exists && !homeserver.exists) {
            dismissFirstRunSheets(app)
            _ = chatsRoot(app).waitForExistence(timeout: 0.5)
        }
        XCTAssertFalse(homeserver.exists, "The added account comes on screen")

        // Two accounts; the new one is current. Switching back needs no sign-in.
        openAccounts()
        XCTAssertEqual(accountRows.count, 2, "Both accounts are listed")
        XCTAssertNotEqual(current.identifier, first, "The added account is the current one")
        // The rows are combined elements, which `waitUntilStill` doesn't see: wait until the sheet has stopped sliding in.
        var lastFrame = CGRect.null
        for _ in 0..<40 {
            let frame = accountRows.firstMatch.frame
            if frame == lastFrame { break }
            lastFrame = frame
            Thread.sleep(forTimeInterval: 0.25)
        }
        try audit(app, screen: "accounts")
        let other = accountRows.matching(NSPredicate(format: "NOT (label CONTAINS %@)", "Current account")).firstMatch
        XCTAssertTrue(other.exists)
        other.tap()
        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 15), "Switching shows the other account's chats")
        XCTAssertFalse(app.textFields["server-field"].exists, "Switching never asks to sign in again")

        // Remove the second account: the first stays signed in and on screen.
        openAccounts()
        XCTAssertEqual(current.identifier, first, "Switching back made the first account current")
        removeOtherAccount(app, rows: accountRows)
        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 10), "The remaining account stays signed in")
        openAccounts()
        XCTAssertEqual(accountRows.count, 1, "Only the first account is left")
        XCTAssertEqual(accountRows.firstMatch.identifier, first, "The account left is the first one")
        app.buttons["Done"].tap()
    }

    /// Removes the account that isn't current from the open switcher and waits for it to go.
    @MainActor
    private func removeOtherAccount(_ app: XCUIApplication, rows: XCUIElementQuery) {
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

    /// Founder report (2026-11-30): a launch flashed "Offline — waiting to reconnect" until sync connected. A signed-in
    /// launch never shows the sync indicator while the connection is coming up (ConnectionStateMachine, ROOM_LIST FR-7).
    @MainActor
    func testLaunchShowsNoOfflineBanner() throws {
        let app = XCUIApplication()
        app.terminate()
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        let indicator = app.descendants(matching: .any)["sync-indicator"].firstMatch
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            XCTAssertFalse(indicator.exists, "No sync banner while the connection comes up at launch")
            if indicator.exists { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
    }

    /// ROOM_LIST §8 (founder report, 2026-11-30: the chat list flashed at launch): a signed-in launch with cached chats
    /// keeps one chat list from its first frame. Read from `LaunchTrace` (debug builds, `-halo.debug.launchTrace`): no
    /// skeleton becomes visible, the list of rows appears once and never goes away, it never falls back to loading, and no
    /// avatar that has drawn its picture is drawn as initials again.
    @MainActor
    func testSignedInLaunchKeepsOneChatList() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-halo.debug.launchTrace", "YES"]
        // The first launch fills the caches the second one shows (the SDK's store, the avatar files).
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        _ = app.staticTexts["settle"].waitForExistence(timeout: 3)
        app.terminate()
        app.launch()
        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 10))
        let traceElement = app.descendants(matching: .any)["launch-trace"].firstMatch
        XCTAssertTrue(traceElement.waitForExistence(timeout: 5))
        _ = app.staticTexts["settle"].waitForExistence(timeout: 4)
        let events = ((traceElement.value as? String) ?? "").split(separator: ";").map(String.init)
        let note = XCTAttachment(string: events.joined(separator: "\n"))
        note.name = "launch-trace"
        note.lifetime = .keepAlways
        add(note)
        let names = events.map { $0.split(separator: ":", maxSplits: 1).last.map(String.init) ?? "" }
        XCTAssertFalse(names.isEmpty, "The launch trace recorded the launch")
        XCTAssertFalse(names.contains("skeleton:visible"), "Cached chats show without a skeleton")
        XCTAssertEqual(names.filter { $0 == "rows:appear" }.count, 1, "The chat list is built once")
        XCTAssertFalse(names.contains("rows:disappear"), "The chat list is never taken down")
        XCTAssertFalse(names.contains("avatar:reset"), "A drawn avatar picture is never replaced by initials")
        XCTAssertFalse(names.contains("avatar:late"), "Cached avatars are drawn with their row, not after it")
        // A picture decoded after the cover lifted was drawn as initials first (founder, 2026-11-30: a flash at the top
        // left of the chat list): every picture on the first screen is decoded while the cover is up.
        if let uncovered = names.firstIndex(of: "cover:off") {
            let lateDecodes = names[uncovered...].filter { $0.hasPrefix("decode:late") }
            XCTAssertTrue(lateDecodes.isEmpty, "Pictures decoded after the chat list was shown: \(lateDecodes)")
        }
        // The chat screen is uncovered only once its rows are there: the first frame shows the list, not an empty screen.
        // Both notes can come from the same SwiftUI update, in either order: compare their times, not their places.
        let times = events.map { Int($0.split(separator: ":", maxSplits: 1).first ?? "") ?? -1 }
        if let uncovered = names.firstIndex(of: "cover:off"), let loaded = names.firstIndex(where: { $0.hasPrefix("list:loaded") }) {
            // Up to 8 ms (one frame at 120 Hz): the view's note of the same update can land a millisecond after the root's.
            // Later only when the cover held for its whole limit (800 ms, D134): then the list's skeleton takes over.
            let coveredFrom = names.firstIndex(of: "cover:on").map { times[$0] } ?? times[uncovered]
            let heldToLimit = times[uncovered] - coveredFrom >= 750
            XCTAssertTrue(times[loaded] - times[uncovered] <= 8 || heldToLimit,
                          "The launch cover lifts with the rows in the list, or only after its limit")
        } else {
            XCTFail("The launch cover lifted over a loaded list")
        }
        if let firstLoaded = names.firstIndex(where: { $0.hasPrefix("list:loaded") }) {
            let after = names[firstLoaded...]
            XCTAssertFalse(after.contains("list:loading") || after.contains("list:idle"), "A shown list never falls back to loading")
        } else {
            XCTFail("The chat list loaded")
        }

        // Back from the background: the same list stays (no rebuild, no loading, no avatar reset).
        XCUIDevice.shared.press(.home)
        _ = app.wait(for: .runningBackground, timeout: 5)
        app.activate()
        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 5))
        _ = app.staticTexts["settle"].waitForExistence(timeout: 3)
        let resumed = ((traceElement.value as? String) ?? "").split(separator: ";").map(String.init)
        let resumedNames = resumed.map { $0.split(separator: ":", maxSplits: 1).last.map(String.init) ?? "" }
        let afterResume = Array(resumedNames.dropFirst(names.count))
        let resumeNote = XCTAttachment(string: afterResume.joined(separator: "\n"))
        resumeNote.name = "launch-trace-after-resume"
        resumeNote.lifetime = .keepAlways
        add(resumeNote)
        XCTAssertTrue(afterResume.contains { $0.hasPrefix("phase:active") }, "The trace saw the app come back")
        for unwanted in ["rows:appear", "rows:disappear", "list:loading", "list:idle", "avatar:reset", "skeleton:visible", "cover:on"] {
            XCTAssertFalse(afterResume.contains(unwanted), "After coming back from the background: \(unwanted)")
        }
    }

    /// Diagnostic: attaches to Halo as it is on screen (no relaunch), records what it shows and whether it still answers.
    /// Run with `-only-testing:HaloUITests/HaloUITests/testInspectRunningApp` after putting the app in the state to check.
    @MainActor
    func testInspectRunningApp() throws {
        let app = XCUIApplication()
        let started = Date()
        app.activate()
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "running-app-tree"
        tree.lifetime = .keepAlways
        add(tree)
        let snapshotTime = Date().timeIntervalSince(started)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "running-app"
        shot.lifetime = .keepAlways
        add(shot)
        var notes = [String(format: "snapshot after %.2f s", snapshotTime)]
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        if composer.exists {
            let tapped = Date()
            composer.tap()
            let keyboard = app.keyboards.firstMatch.waitForExistence(timeout: 5)
            notes.append(String(format: "keyboard %@ after %.2f s", keyboard ? "shown" : "NOT shown", Date().timeIntervalSince(tapped)))
            let after = XCTAttachment(screenshot: app.screenshot())
            after.name = "running-app-keyboard"
            after.lifetime = .keepAlways
            add(after)
        }
        let note = XCTAttachment(string: notes.joined(separator: "\n"))
        note.name = "running-app-notes"
        note.lifetime = .keepAlways
        add(note)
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
            let hasMessages = app.staticTexts["Waiting for this message's key"].exists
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
        let kinds = [("Photo", "label == 'Image'", "photo-viewer-done"), ("Video", "identifier == 'video-play-button'", "video-viewer-done")]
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

    /// Message search (MESSAGE_SEARCH §5): filters and the coverage notice, a hit opens its chat at the message, back to the newest.
    @MainActor
    func testMessageSearchOpensAHit() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 15) else { throw XCTSkip("App is signed out.") }
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("e")
        // Matching chats come first: with many of them the "Messages" part starts below the screen, where rows don't exist yet.
        // Rows behind the search field and the keyboard still count as hittable, so "clear" means above the field.
        func isClear(_ element: XCUIElement) -> Bool {
            element.exists && element.frame.minY > 60 && element.frame.maxY < field.frame.minY
        }
        func drag(from: Double, to: Double) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)))
        }
        let files = app.buttons["search-filter-files"]
        _ = files.waitForExistence(timeout: 5)
        for _ in 0..<12 where !isClear(files) { drag(from: 0.45, to: 0.25) }
        XCTAssertTrue(isClear(files), "Filters show with a query")
        let hits = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search-hit-'"))
        func clearHit() -> XCUIElement? { hits.allElementsBoundByIndex.first(where: isClear) }
        _ = hits.firstMatch.waitForExistence(timeout: 20)
        for _ in 0..<4 where clearHit() == nil { drag(from: 0.45, to: 0.25) }
        guard hits.firstMatch.exists else { throw XCTSkip("No message with an e on this account yet.") }
        for _ in 0..<12 where !isClear(files) { drag(from: 0.25, to: 0.45) }
        files.tap()
        XCTAssertTrue(files.isSelected)
        app.buttons["search-filter-all"].tap()
        // The matching chats are listed again above the filters, which may put the filters far below the screen.
        for _ in 0..<12 where !isClear(files) { drag(from: 0.45, to: 0.25) }
        XCTAssertTrue(isClear(files), "The filters are still there")
        for _ in 0..<12 where clearHit() == nil { drag(from: 0.45, to: 0.25) }
        try XCTUnwrap(clearHit(), "A hit shows above the search field").tap()
        XCTAssertTrue(app.descendants(matching: .any)["timeline"].waitForExistence(timeout: 10), "The hit opens its chat")
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 3), "The message is found")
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
        let field = app.searchFields.firstMatch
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

        XCTAssertFalse(app.buttons["room-search-button"].exists, "No search button in the conversation's top bar")
        app.buttons["roomInfo"].tap()
        XCTAssertTrue(app.buttons["roomMediaGallery"].waitForExistence(timeout: 5))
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
        for button in [previous, next, close] {
            // Bottom-aligned like the composer's buttons: at large text sizes the field grows taller than them.
            XCTAssertEqual(button.frame.maxY, field.frame.maxY, accuracy: 4, "\(button.identifier) is in the search field's row")
        }
        XCTAssertLessThan(field.frame.maxX, previous.frame.minX)
        XCTAssertLessThan(previous.frame.minX, next.frame.minX)
        XCTAssertLessThan(next.frame.maxX, close.frame.minX)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^[0-9]+ of [0-9]+\\+?$")).count, 0, "No match count")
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

    // MARK: Keyboard follow in rooms of a known length (TIMELINE §6, COMPOSER_PANELS AC-CP1c-e)

    /// A room of the signed-in test account with `count` messages of its own ("<name> 1" … "<name> N"), created once on the
    /// dev homeserver and reused afterwards, so the keyboard checks don't depend on whatever the account's rooms hold.
    /// Skips when the homeserver settings (`HALO_UI_TEST_*`) aren't given.
    private static func fixtureRoom(named name: String, messages count: Int, invitingPeer: Bool = false, encrypted: Bool = false,
                                    location: Bool = false) async throws {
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
        for index in stride(from: 1, through: count, by: 1) {  // none for 0
            if count <= 5 { try await Task.sleep(for: .milliseconds(500)) }  // a burst right after the join was once missing from the app
            _ = try await call("PUT", "/_matrix/client/v3/rooms/\(encoded(room))/send/m.room.message/\(UUID().uuidString)", token: token,
                               body: ["msgtype": "m.text", "body": "\(name) \(index)"])
        }
        if location {
            _ = try await call("PUT", "/_matrix/client/v3/rooms/\(encoded(room))/send/m.room.message/\(UUID().uuidString)", token: token,
                               body: ["msgtype": "m.location", "body": "Ferry Building", "geo_uri": "geo:37.7955,-122.3937"])
        }
        _ = try await call("POST", "/_matrix/client/v3/logout", token: token, body: [:])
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

    // MARK: LifeShare (ADR-0029, LIFESHARE §5, §12)

    /// A LifeShare message draws its card in the chat (not its text), and the LifeShare preset row opens the dashboard and its settings.
    @MainActor
    func testLifeShareCardInChatAndDashboardFromMoreMenu() async throws {
        let name = "LifeShare fixture chat"
        try await Self.fixtureRoom(named: name, messages: 1)
        try await Self.sendLifeShareSleep(toRoomNamed: name)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        let card = app.descendants(matching: .any)["life-card-sleep"]
        XCTAssertTrue(card.waitForExistence(timeout: 20), "The sleep message draws its card")
        XCTAssertFalse(message(app, "😴 Slept").exists, "The card replaces the fallback text")

        // The chat's own way in: attachment panel → Daylog, a tile for each signal.
        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-daylog"].waitForExistence(timeout: 3), "The attachment panel has Daylog")
        app.buttons["attach-tab-daylog"].tap()
        let sleepTile = app.buttons["daylog-tile-sleep"]
        XCTAssertTrue(sleepTile.waitForExistence(timeout: 3), "Daylog offers Sleep")
        sleepTile.tap()
        XCTAssertTrue(app.descendants(matching: .any)["lifeshare-panel-sleep"].waitForExistence(timeout: 8), "Sleep shows inline")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "daylog-sleep"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["daylog-back"].tap()
        XCTAssertTrue(sleepTile.waitForExistence(timeout: 5), "Back shows the tiles again")
        returnToChatList(app)
        if !chatsRoot(app).waitForExistence(timeout: 3) { returnToChatList(app) }

        XCTAssertTrue(openPreset(app, "preset-lifeshare"), "Services has a LifeShare row")
        XCTAssertTrue(app.descendants(matching: .any)["lifeshare-dashboard"].waitForExistence(timeout: 8), "LifeShare opens")
        assertGlassHeader(app, "Daylog")
        XCTAssertTrue(app.buttons["lifeshare-locate"].waitForExistence(timeout: 5) || app.buttons["lifeshare-share-location"].exists,
                      "Location sharing is offered")
        app.buttons["lifeshare-settings"].tap()
        XCTAssertTrue(app.switches["lifeshare-automatic"].waitForExistence(timeout: 5), "Settings offer automatic sharing")
        XCTAssertEqual(app.switches["lifeshare-automatic"].value as? String, "0", "Automatic sharing is off by default")
        returnToChatList(app)
    }

    // MARK: Cards (ADR-0030, CARDS §11)

    /// More tab → Card opens the designer; a template and Send put the card in the chat with its Withdraw button, and the chat
    /// list's Cards preset row shows it under Sent (AC-CARD-1, FR-C1, FR-C2).
    @MainActor
    func testCardDesignerSendsCardAndCollectionShowsIt() async throws {
        // A new chat each run: cards from earlier runs would add their own Withdraw and Accept buttons to the screen.
        let name = "Cards fixture chat \(Int.random(in: 1000...9999))"
        try await Self.fixtureRoom(named: name, messages: 0, invitingPeer: true)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        // The app's account is the one the fixture invites: it joins first (a run that already did finds no invitation).
        if chatsRoot(app).waitForExistence(timeout: 10) {
            acceptPendingInviteIfPresent(app, roomNamed: name)
        }
        try openRoom(app, named: name)
        func shot(_ label: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = label
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-more"].waitForExistence(timeout: 5), "The attachment panel has a More tab")
        app.buttons["attach-tab-more"].tap()
        let give = app.buttons["more-card-button"]
        XCTAssertTrue(give.waitForExistence(timeout: 5), "More has a Card tile under Give")
        give.tap()
        XCTAssertTrue(app.descendants(matching: .any)["card-designer"].waitForExistence(timeout: 8), "The designer opens")
        let template = app.buttons["card-template-breakfast_in_bed"]
        XCTAssertTrue(template.waitForExistence(timeout: 5), "The gallery has Breakfast in bed")
        template.tap()
        let send = app.buttons["card-send-button"]
        let ready = NSPredicate(format: "exists == true AND isEnabled == true")
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: ready, object: send)], timeout: 20)
        XCTAssertTrue(send.isEnabled, "With a template and the room's other person, Send is on")
        shot("card-designer")
        try audit(app, screen: "card designer")
        send.tap()

        let withdraw = app.buttons["card-action-cancel"]
        XCTAssertTrue(withdraw.waitForExistence(timeout: 30), "The card is in the chat with the issuer's Withdraw button")
        XCTAssertTrue(app.descendants(matching: .any)["card-face"].exists, "It draws as a card, not as text")
        XCTAssertFalse(app.buttons["card-action-accept"].exists, "The issuer can't accept their own card")
        shot("card-in-chat")
        // A new card's edge light runs three sweeps (about 10 s) and then rests; an audit can't finish on a moving screen.
        try await Task.sleep(for: .seconds(11))
        try audit(app, screen: "card in chat")

        returnToChatList(app)
        if !chatsRoot(app).waitForExistence(timeout: 3) { returnToChatList(app) }
        XCTAssertTrue(openPreset(app, "preset-badges"), "Services has a Badges row")
        XCTAssertTrue(app.descendants(matching: .any)["badge-collection"].waitForExistence(timeout: 8), "The badge collection opens")
        assertGlassHeader(app, "Badges")
        shot("badge-collection")
        try audit(app, screen: "badge collection")
        returnToChatList(app)
        if !chatsRoot(app).waitForExistence(timeout: 3) { returnToChatList(app) }
        XCTAssertTrue(openPreset(app, "preset-cards"), "Services has a Cards row")
        XCTAssertTrue(app.descendants(matching: .any)["card-collection"].waitForExistence(timeout: 8), "The collection opens")
        assertGlassHeader(app, "Cards")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Sent")).firstMatch.tap()
        // The collection reads the search index, which the indexer fills a moment after the card arrives.
        let card = app.buttons["collection-card"].firstMatch
        let listed = NSPredicate(format: "exists == true")
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: listed, object: card)], timeout: 60)
        XCTAssertTrue(card.exists, "The card is under Sent")
        shot("card-collection")
        try audit(app, screen: "card collection")
        returnToChatList(app)
    }

    // MARK: Halo Coin wallet (M27-6, coin/CLIENT.md §7)

    /// M27-6: the wallet's screens pass the accessibility audit: the list, New points, a ledger's detail and its Add points sheet.
    /// An account without a ledger makes "UIT" once in an encrypted fixture chat, with this app as its coordinator.
    @MainActor
    func testCoinWalletPassesAccessibilityAudit() async throws {
        try await auditCoinWallet(textSize: nil)
    }

    /// The same screens at the largest accessibility text size, with the Dynamic Type and clipping checks (AC-UX-9).
    @MainActor
    func testCoinWalletPassesAccessibilityAuditAtLargestText() async throws {
        try await auditCoinWallet(textSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    /// M27 end to end on the dev homeserver: the app's account (the dev peer, invited to an encrypted fixture chat by the test
    /// account) starts a ledger, adds 100 points to itself, sends 30 to the test account and gives 10 back. This app is the
    /// coordinator, so every request is settled by its own loop; each balance is read from the wallet as the ledger shows it.
    /// A new chat and code each run: a chat has only one kind of points (D194).
    @MainActor
    func testCoinEndToEndCreateMintSendGiveBack() async throws {
        let code = "E" + String(Int.random(in: 1000...9999))
        let chat = "Coin e2e \(code)"
        try await Self.fixtureRoom(named: chat, messages: 1, invitingPeer: true, encrypted: true)
        let env = ProcessInfo.processInfo.environment
        guard let user = env["HALO_UI_TEST_USER"], let peer = env["HALO_UI_TEST_PEER_USER"], let server = env["HALO_UI_TEST_HOMESERVER"],
              let host = URL(string: server)?.host else { throw XCTSkip("Set HALO_UI_TEST_USER, _PEER_USER and _HOMESERVER.") }
        // Matrix IDs on the dev server (`halo.localhost`); a full ID in the settings is used as it is.
        let domain = env["HALO_UI_TEST_SERVER_NAME"] ?? (host == "localhost" || host == "127.0.0.1" ? "halo.localhost" : host)
        func id(_ name: String) -> String { name.hasPrefix("@") ? name : "@\(name):\(domain)" }
        let me = id(peer), other = id(user)

        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        // The app's account joins the fixture chat first (a run that already did finds no invitation).
        acceptPendingInviteIfPresent(app, roomNamed: chat)
        func shot(_ label: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "coin-e2e-\(label)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        // The wallet combines a row's texts into one element, so the amount is looked for inside any label.
        func balance(_ amount: Int, timeout: TimeInterval = 60) -> Bool {
            let text = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "\(amount) \(code)")).firstMatch
            if text.waitForExistence(timeout: timeout) { return true }
            shot("missing-\(amount)")
            return false
        }

        // Points (the wallet) is behind "Services" in debug builds only (D190).
        shot("chat-list-collections")
        guard openPreset(app, "preset-points") else { throw XCTSkip("No Points row: the wallet is in debug builds only (D190).") }
        XCTAssertTrue(app.descendants(matching: .any)["coin-wallet"].waitForExistence(timeout: 10), "The wallet opens")

        // 1. Start the ledger in the fixture chat.
        app.buttons["coin-create"].tap()
        app.buttons["coin-create-room"].tap()
        let room = app.buttons[chat].firstMatch
        XCTAssertTrue(room.waitForExistence(timeout: 30), "The encrypted fixture chat is offered")
        room.tap()
        app.textFields["coin-create-name"].tap()
        app.typeText("E2E stars")
        app.textFields["coin-create-code"].tap()
        app.typeText(code)
        app.buttons["coin-create-confirm"].tap()
        let ledger = app.buttons["coin-ledger-\(code)"]
        XCTAssertTrue(ledger.waitForExistence(timeout: 60), "The new ledger is listed")
        XCTAssertTrue(balance(0, timeout: 10), "It starts with nothing")
        shot("created")
        ledger.tap()
        XCTAssertTrue(app.buttons["coin-action-mint"].waitForExistence(timeout: 10), "The coordinator can add points")

        // 2. Add 100 to this account.
        // A balances row reads "<name>, <amount>" (one element) or shows the amount as its own text.
        func row(_ amount: Int) -> Bool {
            let match = NSPredicate(format: "label == %@ OR label ENDSWITH %@", "\(amount)", ", \(amount)")
            return app.descendants(matching: .any).matching(match).firstMatch.waitForExistence(timeout: 10)
        }
        func act(_ action: String, amount: Int, to recipient: String?) {
            let button = app.buttons["coin-action-\(action)"]
            let enabled = NSPredicate(format: "isEnabled == true")
            _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: enabled, object: button)], timeout: 30)
            button.tap()
            if let recipient {
                XCTAssertTrue(app.textFields["coin-recipient"].waitForExistence(timeout: 5), "\(action): a recipient field")
                app.textFields["coin-recipient"].tap()
                app.typeText(recipient)
            }
            app.textFields["coin-amount"].tap()
            app.typeText(String(amount))
            app.buttons["coin-action-confirm"].tap()
            let error = app.staticTexts["coin-action-error"]
            if error.waitForExistence(timeout: 2) { XCTFail("\(action) refused: \(error.label)") }
            XCTAssertTrue(app.buttons["coin-action-confirm"].waitForNonExistence(timeout: 10), "\(action): the sheet closes")
        }
        act("mint", amount: 100, to: me)
        XCTAssertTrue(balance(100), "100 added to this account")
        shot("minted")

        // 3. Send 30 to the test account: a request the coordinator (this app) settles.
        act("send", amount: 30, to: other)
        XCTAssertTrue(balance(70), "70 left after sending 30")
        XCTAssertTrue(row(30), "The other account holds 30 in the balances")
        shot("sent")

        // 4. Give 10 back: burnt, so the supply goes down too.
        act("burn", amount: 10, to: nil)
        XCTAssertTrue(balance(60), "60 left after giving 10 back")
        XCTAssertTrue(row(90), "90 in circulation")
        XCTAssertFalse(app.staticTexts["Some entries can't be read yet"].exists, "The ledger stays complete")
        app.swipeUp()
        shot("given-back")

        // 5. The chat shows the transfer as a card (D190, amended), settled once this device's ledger has it; tapping it
        // opens the ledger with that entry marked.
        returnToChatList(app)
        if !chatsRoot(app).waitForExistence(timeout: 3) { returnToChatList(app) }
        try openRoom(app, named: chat)
        let card = app.descendants(matching: .any).matching(identifier: "coin-notice")
            .containing(NSPredicate(format: "label CONTAINS %@", "30 \(code)")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 30), "The transfer shows as a card in the chat")
        let settled = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@ AND label CONTAINS %@",
                                                                          "coin-notice-summary", "30 \(code)", "Settled")).firstMatch
        XCTAssertTrue(settled.waitForExistence(timeout: 30), "The card is settled once the ledger has the entry")
        shot("notice")
        try audit(app, screen: "coin notice")
        let wallet = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "coin-notice-summary", "30 \(code)")).firstMatch
        XCTAssertTrue(wallet.waitForExistence(timeout: 5), "A settled card is a button that opens the wallet")
        wallet.tap()
        // An explorer-style page for the entry: amount, verified, hashes; it links on to the whole ledger with the entry marked.
        let entryPage = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                                                            "coin-entry-summary", "30 \(code)")).firstMatch
        XCTAssertTrue(entryPage.waitForExistence(timeout: 15), "View in Wallet opens the transfer's own page")
        let hash = app.staticTexts["coin-entry-hash"]
        XCTAssertTrue(hash.waitForExistence(timeout: 5), "The page shows the entry's hash")
        XCTAssertNotNil(hash.label.range(of: "^[0-9a-f]{64}$", options: .regularExpression), "The hash is 64 lower-case hex")
        XCTAssertTrue(app.staticTexts["coin-entry-previous"].exists, "A transfer after the first entry shows the previous hash")
        shot("entry-from-notice")
        try audit(app, screen: "coin entry page")
        let whole = app.buttons["coin-entry-open-ledger"]
        for _ in 0..<4 where !whole.isHittable { app.swipeUp() }
        whole.tap()
        XCTAssertTrue(app.descendants(matching: .any)["coin-history-focus"].waitForExistence(timeout: 15),
                      "The ledger opens with the transfer's entry marked")
        shot("wallet-from-notice")

        // 6. Sending from the chat: More → Give → Points, this ledger, a name from the chat, 5: a settled card for 5 follows.
        returnToChatList(app)
        if !chatsRoot(app).waitForExistence(timeout: 3) { returnToChatList(app) }
        try openRoom(app, named: chat)
        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-more"].waitForExistence(timeout: 5), "The attachment panel has a More tab")
        app.buttons["attach-tab-more"].tap()
        let points = app.buttons["more-points-button"]
        XCTAssertTrue(points.waitForExistence(timeout: 5), "More offers Points under Give")
        shot("more-give")
        try audit(app, screen: "more tab give")
        points.tap()
        XCTAssertTrue(app.descendants(matching: .any)["coin-send-balance"].waitForExistence(timeout: 15), "The send sheet shows a ledger")
        waitUntilStill(app)
        try audit(app, screen: "coin send sheet")  // before a person is picked: that focuses the amount, and the keyboard covers the rest
        let ledgerMenu = app.buttons["coin-send-ledger"]
        if ledgerMenu.exists {  // earlier runs left other ledgers in this chat
            ledgerMenu.tap()
            let choice = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "(\(code))")).firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 5), "The menu lists this run's ledger")
            choice.tap()
        }
        let person = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "coin-send-to-")).firstMatch
        XCTAssertTrue(person.waitForExistence(timeout: 15), "The chat's other person is listed")
        person.tap()
        XCTAssertTrue(app.textFields["coin-amount"].waitForExistence(timeout: 5), "An amount field")
        app.textFields["coin-amount"].tap()
        app.typeText("5")
        shot("send-sheet")
        app.buttons["coin-send-confirm"].tap()
        let refused = app.staticTexts["coin-action-error"]
        if refused.waitForExistence(timeout: 2) { XCTFail("Send from the chat refused: \(refused.label)") }
        XCTAssertTrue(app.buttons["coin-send-confirm"].waitForNonExistence(timeout: 10), "The sheet closes")
        let five = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@ AND label CONTAINS %@",
                                                                       "coin-notice-summary", "5 \(code)", "Settled")).firstMatch
        XCTAssertTrue(five.waitForExistence(timeout: 45), "The chat shows the 5 as a settled card")
        shot("sent-from-chat")
        returnToChatList(app)
    }

    @MainActor
    private func auditCoinWallet(textSize: String?) async throws {
        let chat = "Coin fixture chat"
        try await Self.fixtureRoom(named: chat, messages: 1, encrypted: true)
        continueAfterFailure = true  // one run names every screen with a finding
        let app = XCUIApplication()
        if let textSize { app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize] }
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        func check(_ screen: String) throws {
            waitUntilStill(app)
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "coin-\(screen)"
            shot.lifetime = .keepAlways
            add(shot)
            try audit(app, screen: "coin \(screen)", includeTextSize: textSize != nil)
        }
        guard openPreset(app, "preset-points") else {
            throw XCTSkip("No Points row: the wallet is in debug builds only (D190).")
        }
        XCTAssertTrue(app.descendants(matching: .any)["coin-wallet"].waitForExistence(timeout: 10), "The wallet opens")
        assertGlassHeader(app, "Points")
        // Any ledger the account has will do; only an account with none makes "UIT" in the fixture chat.
        var ledger = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "coin-ledger-")).firstMatch
        _ = ledger.waitForExistence(timeout: 5)
        try check("wallet")

        app.buttons["coin-create"].tap()
        XCTAssertTrue(app.buttons["coin-create-confirm"].waitForExistence(timeout: 5), "New points opens")
        try check("new-points")
        if ledger.exists {
            app.buttons["Cancel"].tap()
        } else {
            app.buttons["coin-create-room"].tap()
            let room = app.buttons[chat].firstMatch
            guard room.waitForExistence(timeout: 30) else { throw XCTSkip("The fixture chat isn't joined or encrypted in the app.") }
            room.tap()
            app.textFields["coin-create-name"].tap()
            app.typeText("UI test stars")
            app.textFields["coin-create-code"].tap()
            app.typeText("UIT")
            app.buttons["coin-create-confirm"].tap()
            // The ledger is listed once its start event is sent and indexed.
            ledger = app.buttons["coin-ledger-UIT"]
            XCTAssertTrue(ledger.waitForExistence(timeout: 60), "The new ledger is listed")
            try check("wallet-with-ledger")
        }

        ledger.tap()
        XCTAssertTrue(app.descendants(matching: .any)["coin-ledger-detail"].waitForExistence(timeout: 10), "The ledger opens")
        try check("ledger")
        let mint = app.buttons["coin-action-mint"]
        if mint.waitForExistence(timeout: 5), mint.isEnabled {
            mint.tap()
            XCTAssertTrue(app.textFields["coin-amount"].waitForExistence(timeout: 15), "Add points opens")  // the page may be repairing from the server
            try check("add-points")
            app.buttons["Cancel"].tap()
        }
        returnToChatList(app)
    }

    /// Posts one LifeShare sleep message (PROTOCOL §3) into the fixture room `name` from the test account.
    private static func sendLifeShareSleep(toRoomNamed name: String) async throws {
        let env = ProcessInfo.processInfo.environment
        if env["HALO_UI_TEST_FIXTURES"] == "prepared" { return }
        guard let server = env["HALO_UI_TEST_HOMESERVER"],
              let user = env["HALO_UI_TEST_USER"], let password = env["HALO_UI_TEST_PASSWORD"] else {
            throw XCTSkip("Set HALO_UI_TEST_HOMESERVER, HALO_UI_TEST_USER, HALO_UI_TEST_PASSWORD.")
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
        guard let token = login["access_token"] as? String else { throw XCTSkip("The test account can't sign in.") }
        func encoded(_ id: String) -> String { id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id }
        var target: String?
        for room in (try await call("GET", "/_matrix/client/v3/joined_rooms", token: token))["joined_rooms"] as? [String] ?? [] {
            let state = try await call("GET", "/_matrix/client/v3/rooms/\(encoded(room))/state/m.room.name", token: token)
            if state["name"] as? String == name { target = room }
        }
        guard let room = target else {
            _ = try await call("POST", "/_matrix/client/v3/logout", token: token, body: [:])
            throw XCTSkip("The fixture room wasn't made.")
        }
        let sleep: [String: Any] = ["start": "2026-12-02T15:15:00Z", "end": "2026-12-02T23:05:00Z", "asleep_min": 450,
                                    "deep_min": 95, "rem_min": 108, "core_min": 247]
        let content: [String: Any] = [
            "msgtype": "one.mbm.halo.life.sleep", "body": "😴 Slept 7h 30m · 23:15–07:05", "m.mentions": [String: Any](),
            "one.mbm.halo.life": ["v": 1, "snapshot_id": "sleep:2026-12-03", "revision": 1, "created_at": "2026-12-03T00:00:00Z",
                                  "timezone": "Asia/Singapore", "day": "2026-12-03", "sleep": sleep],
        ]
        _ = try await call("PUT", "/_matrix/client/v3/rooms/\(encoded(room))/send/m.room.message/\(UUID().uuidString)", token: token, body: content)
        _ = try await call("POST", "/_matrix/client/v3/logout", token: token, body: [:])
    }

    /// Opens the chat called `name` from the chat list (waits for a freshly made room to sync in).
    @MainActor
    private func openRoom(_ app: XCUIApplication, named name: String) throws {
        if !chatsRoot(app).waitForExistence(timeout: 3) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        if app.buttons["focus-show-all"].exists { app.buttons["focus-show-all"].tap() }
        let row = app.collectionViews.firstMatch.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch
        // A chat made just now arrives at the top; one an earlier run made may be far down the lazy list.
        if !row.waitForExistence(timeout: 10) {
            for _ in 0..<15 where !row.exists { app.collectionViews.firstMatch.swipeUp() }
        }
        guard row.waitForExistence(timeout: 30) else { throw XCTSkip("The signed-in account doesn't have the room \(name).") }
        // A row behind the search field at the bottom still counts as hittable, and a tap there lands in the field.
        for _ in 0..<4 where !row.isHittable || row.frame.maxY > app.frame.height * 0.85 { app.collectionViews.firstMatch.swipeUp(velocity: .slow) }
        row.tap()
        XCTAssertTrue(app.buttons["sticker-button"].waitForExistence(timeout: 8), "\(name): the room opens with its composer")
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
    }

    /// A preset page titles itself like Media Gallery: the glass capsule in the bar's principal slot (`haloGlassHeader`).
    @MainActor
    private func assertGlassHeader(_ app: XCUIApplication, _ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let capsule = app.descendants(matching: .any).matching(identifier: "toolbar-title").firstMatch
        XCTAssertTrue(capsule.waitForExistence(timeout: 5), "\(title) has the glass title", file: file, line: line)
        XCTAssertEqual(capsule.label, title, file: file, line: line)
    }

    /// Accepts a pending room invitation surfaced in the chat list's header pill when `roomNamed` is not yet joined.
    @MainActor
    private func acceptPendingInviteIfPresent(_ app: XCUIApplication, roomNamed name: String, timeout: TimeInterval = 30) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let accept = app.buttons["Accept invitation to \(name)"]
            if accept.exists { accept.tap(); return }
            if app.staticTexts[name].exists { return }
            let headerBanner = app.buttons["room-list-header-banner"].firstMatch
            let syncIndicator = app.buttons["sync-indicator"].firstMatch
            let pill = headerBanner.exists ? headerBanner : syncIndicator
            if pill.exists {
                pill.tap()
                if accept.waitForExistence(timeout: 5) {
                    accept.tap()
                    return
                }
                // Dismiss the card if this invite hasn't arrived yet.
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
    }

    /// Opens one of "Services" (Media Gallery, LifeShare, Cards, Badges, Points; ROOM_LIST FR-9) from the row at the top of the
    /// chat list; false when it isn't there.
    @MainActor
    private func openPreset(_ app: XCUIApplication, _ id: String) -> Bool {
        let collections = app.buttons["preset-collections"]
        for _ in 0..<15 where !(collections.exists && collections.isHittable) { app.collectionViews.firstMatch.swipeDown() }
        guard collections.waitForExistence(timeout: 5) else { return false }
        collections.tap()
        let row = app.buttons[id]
        guard row.waitForExistence(timeout: 5) else { return false }
        row.tap()
        return true
    }

    /// The drawn message whose text contains `text`.
    @MainActor
    private func message(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// The drawn message whose text contains `text` and sits lowest on screen (the newest of them).
    @MainActor
    private func lowestMessage(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        let found = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text))
        _ = found.firstMatch.waitForExistence(timeout: 10)
        return found.allElementsBoundByIndex.max { $0.frame.maxY < $1.frame.maxY } ?? found.firstMatch
    }

    /// The last drawn y of a `ComposerMotionTrace` element (window points), as the debug build exposes it.
    @MainActor
    private func traceY(_ app: XCUIApplication, _ id: String) -> Double? {
        let element = app.descendants(matching: .any)[id].firstMatch
        guard element.exists, let text = element.value as? String, let last = text.split(separator: ",").last else { return nil }
        return last.split(separator: "@").last.flatMap { Double($0) }
    }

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

    /// Room info → Background: a built-in scene and a photo apply to this room, show as chosen, survive a relaunch and can be
    /// taken away again.
    @MainActor
    func testRoomBackgroundSceneAndPhotoSurviveRelaunch() async throws {
        let name = "Keyboard long room"
        try await Self.fixtureRoom(named: name, messages: 60)
        let app = XCUIApplication()
        func shot(_ label: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = label
            shot.lifetime = .keepAlways
            add(shot)
        }
        func openPicker() {
            app.buttons["roomInfo"].tap()
            let row = app.buttons["roomBackground"]
            XCTAssertTrue(row.waitForExistence(timeout: 10), "Chat info offers a background")
            for _ in 0..<4 where !row.isHittable { app.collectionViews.firstMatch.swipeUp(velocity: .slow) }
            row.tap()
            XCTAssertTrue(app.buttons["background-none"].waitForExistence(timeout: 5))
        }
        func backToChat() {
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["roomBackground"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.descendants(matching: .any)["composer"].firstMatch.waitForExistence(timeout: 5))
            _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
        }
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)

        openPicker()
        app.buttons["background-lagoon"].tap()
        XCTAssertTrue(app.buttons["background-lagoon"].isSelected)
        shot("background-picker")
        try audit(app, screen: "background picker")
        backToChat()
        shot("background-scene")
        // No audit here: it measures a message across its full-width row, picture included. `RoomBackdropTests` pins the contrast.

        openPicker()
        app.buttons["background-photo"].tap()
        let photo = app.images.matching(NSPredicate(format: "identifier BEGINSWITH 'PXGGridLayout'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 15), "The photo library opens")
        photo.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: app.buttons["background-photo"])
        await fulfillment(of: [selected], timeout: 15)
        backToChat()
        shot("background-photo")

        app.terminate()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        shot("background-photo-relaunched")
        openPicker()
        XCTAssertTrue(app.buttons["background-photo"].isSelected, "The photo is still this room's background")
        app.buttons["background-none"].tap()
        XCTAssertTrue(app.buttons["background-none"].isSelected)
        backToChat()
        shot("background-none")
        returnToChatList(app)
    }

    /// Settings → Appearance & Effects → Message colors: a built-in pair applies to the chats and survives a relaunch.
    @MainActor
    func testMessageColorsApplyAndSurviveRelaunch() async throws {
        let name = "Keyboard long room"
        try await Self.fixtureRoom(named: name, messages: 60)
        let app = XCUIApplication()
        func shot(_ label: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = label
            shot.lifetime = .keepAlways
            add(shot)
        }
        func openColors() throws {
            guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
            chatsRoot(app).tap()
            XCTAssertTrue(app.buttons["settings-appearance"].waitForExistence(timeout: 5))
            app.buttons["settings-appearance"].tap()
            XCTAssertTrue(app.buttons["message-colors"].waitForExistence(timeout: 5))
            app.buttons["message-colors"].tap()
            XCTAssertTrue(app.buttons["message-colors-halo"].waitForExistence(timeout: 5))
        }
        app.launch()
        dismissFirstRunSheets(app)
        try openColors()
        app.buttons["message-colors-ocean"].tap()
        XCTAssertTrue(app.buttons["message-colors-ocean"].isSelected)
        shot("colors-page")
        try audit(app, screen: "message colors")
        returnToChatList(app)
        try openRoom(app, named: name)
        shot("colors-chat")

        app.terminate()
        app.launch()
        try openColors()
        XCTAssertTrue(app.buttons["message-colors-ocean"].isSelected, "The pair is kept")
        app.buttons["message-colors-halo"].tap()  // the shared simulator keeps Halo's own colours
        XCTAssertTrue(app.buttons["message-colors-halo"].isSelected)
        returnToChatList(app)
    }

    /// Signs a fresh simulator in to the `infra/dev` homeserver when `HALO_UI_TEST_*` name an account.
    @MainActor
    private func signInIfAsked(_ app: XCUIApplication) {
        let env = ProcessInfo.processInfo.environment
        let serverField = app.textFields["server-field"]
        guard let server = env["HALO_UI_TEST_HOMESERVER"], let user = env["HALO_UI_TEST_USER"],
              let password = env["HALO_UI_TEST_PASSWORD"], serverField.waitForExistence(timeout: 10) else { return }
        serverField.tap()
        serverField.typeText(server + "\n")
        let userField = app.textFields["Username"]
        XCTAssertTrue(userField.waitForExistence(timeout: 15))
        userField.tap()
        userField.typeText(user)
        app.secureTextFields["Password"].tap()
        app.secureTextFields["Password"].typeText(password)
        app.buttons["Sign in"].tap()
        let skip = app.buttons["skip-notifications"]
        for _ in 0..<60 where !chatsRoot(app).exists {
            if skip.exists { skip.tap() }
            _ = chatsRoot(app).waitForExistence(timeout: 0.5)
        }
    }

    /// Settings → Appearance & Effects → App icon: preview, use, kept across a relaunch, and back to Halo's own.
    @MainActor
    func testAppIconChangesAndSurvivesRelaunch() throws {
        let app = XCUIApplication()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func shot(_ label: String, _ screenshot: XCUIScreenshot) {
            let attachment = XCTAttachment(screenshot: screenshot)
            attachment.name = label
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        func openIcons() throws {
            guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
            chatsRoot(app).tap()
            XCTAssertTrue(app.buttons["settings-appearance"].waitForExistence(timeout: 5))
            app.buttons["settings-appearance"].tap()
            XCTAssertTrue(app.buttons["app-icon"].waitForExistence(timeout: 5))
            app.buttons["app-icon"].tap()
            XCTAssertTrue(app.buttons["app-icon-halo"].waitForExistence(timeout: 5))
        }
        func use(_ id: String) {
            app.buttons["app-icon-\(id)"].tap()
            let apply = app.buttons["app-icon-apply"]
            if !apply.isEnabled { return }
            apply.tap()
            // iOS's own notice; Halo adds no dialog of its own.
            let notice = springboard.buttons["OK"]
            if notice.waitForExistence(timeout: 10) { notice.tap() } else if app.alerts.buttons["OK"].exists { app.alerts.buttons["OK"].tap() }
            XCTAssertTrue(app.staticTexts["app-icon-status"].waitForExistence(timeout: 30))
            XCTAssertEqual(app.staticTexts["app-icon-status"].label, "App icon changed.")
        }
        func homeScreen(_ label: String) {
            XCUIDevice.shared.press(.home)
            _ = springboard.icons["Halo"].waitForExistence(timeout: 5)
            shot(label, springboard.screenshot())
            app.activate()
        }
        app.launch()
        signInIfAsked(app)
        dismissFirstRunSheets(app)
        try openIcons()
        // Audited before any change: after one, the audit reports the status line's contrast although it is `textPrimary`
        // on `bgSecondary`, a pair `ColorContrastTests` checks.
        try audit(app, screen: "app icon")
        use("halo")
        use("ripple")
        XCTAssertEqual(app.buttons["app-icon-ripple"].value as? String, "Current icon")
        shot("app-icon-page", app.screenshot())
        homeScreen("home-ripple")

        app.terminate()
        app.launch()
        try openIcons()
        XCTAssertEqual(app.buttons["app-icon-ripple"].value as? String, "Current icon", "iOS keeps the icon")
        use("halo")  // the shared simulator keeps Halo's own icon
        XCTAssertEqual(app.buttons["app-icon-halo"].value as? String, "Current icon")
        homeScreen("home-default")
        returnToChatList(app)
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

    /// The app's performance signposts (LOGGING_AND_DIAGNOSTICS §5) reach XCTest from a real launch, sync and room open. Values aren't
    /// judged here: a simulator shows trends only (TEST_STRATEGY §7).
    @MainActor
    func testPerformanceSignpostsAreRecorded() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        app.terminate()

        let intervals = ["cold-start", "sync-catch-up", "room-open"]
        let options = XCTMeasureOptions()
        options.iterationCount = 1
        SignpostReader.durations = [:]
        var opened: (any Error)?
        measure(metrics: intervals.map { SignpostReader(subsystem: "one.mbm.halo", category: "performance", name: $0) }, options: options) {
            app.launch()
            do { try openFirstChat(app) } catch { opened = error }
            returnToChatList(app)
            app.terminate()
        }
        if let opened { throw opened }
        for interval in intervals {
            let values = SignpostReader.durations[interval] ?? []
            XCTAssertFalse(values.isEmpty, "no \(interval) interval was recorded")
            for value in values { XCTAssertTrue((0.001..<30).contains(value), "\(interval) took \(value) s") }
        }
    }

    /// A launch shows the chat list, not the room (or page) that was open when the app was closed (founder, 2026-11-26).
    @MainActor
    func testLaunchShowsChatsNotTheLastRoom() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openFirstChat(app)
        XCTAssertTrue(app.buttons["sticker-button"].waitForExistence(timeout: 8), "a room is open")
        app.terminate()
        app.launch()
        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 15), "the launch lands on the chat list")
        XCTAssertFalse(app.buttons["sticker-button"].exists, "no room is open after the launch")
    }

    /// One transition of the zero flash and jump audit (ROADMAP M19-9, AC-MOT-1), filmed from outside by `scripts/motion_audit.py`, which
    /// sets `HALO_MOTION_SCENARIO`. Every scenario holds still for a moment before and after, so the film shows the rest state too.
    @MainActor
    func testMotionAudit() throws {
        guard let scenario = ProcessInfo.processInfo.environment["HALO_MOTION_SCENARIO"] else {
            throw XCTSkip("Run through scripts/motion_audit.py.")
        }
        func hold(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }
        // The film also holds the test runner starting and the app launching: these two times say which part is the scenario.
        let marks = ProcessInfo.processInfo.environment["HALO_MOTION_MARKS"]
        func mark(_ name: String) {
            guard let marks else { return }
            let line = "\(name) \(Date().timeIntervalSince1970)\n"
            if let handle = FileHandle(forWritingAtPath: marks) { handle.seekToEndOfFile(); handle.write(Data(line.utf8)); handle.closeFile() }
        }
        let app = XCUIApplication()
        // HALO_MOTION_ATTACH=1: drive the app already running (Instruments launched it, so its SwiftUI tracing is on).
        if ProcessInfo.processInfo.environment["HALO_MOTION_ATTACH"] == "1" { app.activate() } else { app.launch() }
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 4) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 15) else { throw XCTSkip("App is signed out.") }
        if app.buttons["focus-show-all"].exists { app.buttons["focus-show-all"].tap() }
        hold(1.5)
        func enterText(_ text: String, into field: XCUIElement) {
            field.tap()
            hold(0.4)
            // Use clipboard paste when software keyboard is hidden/truncated on the simulator so full text always lands.
            UIPasteboard.general.string = text
            field.press(forDuration: 0.8)
            let paste = app.menuItems["Paste"].firstMatch
            if paste.waitForExistence(timeout: 2) {
                paste.tap()
            } else {
                field.typeText(text)
            }
            hold(0.4)
        }
        defer {
            mark("end")
            mark("calibrate")
            if let marks {
                let deadline = Date().addingTimeInterval(4)
                while Date() < deadline {
                    if let contents = try? String(contentsOfFile: marks, encoding: .utf8), contents.contains("calibrated ") {
                        break
                    }
                    hold(0.05)
                }
            }
            hold(0.3)
        }
        switch scenario {
        case "launch":
            app.terminate()
            hold(1)
            mark("begin")
            app.launch()
            _ = chatsRoot(app).waitForExistence(timeout: 15)
            hold(2.5)
        case "room-open-close":
            mark("begin")
            try openFirstChat(app)
            hold(1.5)
            returnToChatList(app)
            hold(1.5)
            try openFirstChat(app)
            hold(1.5)
            returnToChatList(app)
            hold(1.5)
        case "room-open-other":
            // A room below the top three of the chat list (M19-9, D-MOT-2): the fifth chat row, opened twice.
            let row = app.collectionViews.firstMatch.cells.element(boundBy: 5)
            guard row.waitForExistence(timeout: 5) else { throw XCTSkip("Fewer than five chats.") }
            mark("begin")
            for _ in 0..<2 {
                row.tap()
                XCTAssertTrue(app.buttons["sticker-button"].waitForExistence(timeout: 8), "the room opened")
                hold(1.5)
                returnToChatList(app)
                hold(1.5)
            }
        case "keyboard":
            try openFirstChat(app)
            hold(1.5)
            mark("begin")
            app.descendants(matching: .any)["composer"].firstMatch.tap()
            hold(2)
            app.descendants(matching: .any)["timeline"].firstMatch.swipeDown(velocity: .slow)
            hold(2)
        case "send":
            try openFirstChat(app)
            hold(1.5)
            let composer = app.descendants(matching: .any)["composer"].firstMatch
            enterText("motion audit \(Int(Date().timeIntervalSince1970) % 1000)", into: composer)
            hold(0.8)
            mark("begin")
            app.buttons["send-button"].tap()
            hold(3.5)
        case "reaction":
            try openFirstChat(app)
            hold(1.5)
            let timeline = app.descendants(matching: .any)["timeline"].firstMatch
            let visible = timeline.staticTexts.allElementsBoundByIndex.last { element in
                element.isHittable && element.frame.midY > 220 && element.frame.midY < 720 && element.label.count >= 2
            }
            let message = try XCTUnwrap(visible, "a visible message bubble should be on screen")
            mark("begin")
            message.doubleTap()
            hold(3)
        case "edit":
            try openFirstChat(app)
            hold(1.5)
            let token = "motion-edit-\(Int(Date().timeIntervalSince1970) % 10000)"
            let composer = app.descendants(matching: .any)["composer"].firstMatch
            enterText(token, into: composer)
            app.buttons["send-button"].tap()
            let sent = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", token)).firstMatch
            XCTAssertTrue(sent.waitForExistence(timeout: 10), "sent message to edit should appear")
            hold(1.5)
            mark("begin")
            sent.press(forDuration: 0.8)
            let editButton = app.buttons["Edit"].firstMatch
            XCTAssertTrue(editButton.waitForExistence(timeout: 5), "Edit action should appear")
            editButton.tap()
            hold(0.6)
            enterText("\(token) revised", into: composer)
            app.buttons["send-button"].tap()
            hold(3)
        case "appearance":
            try openFirstChat(app)
            hold(1.5)
            mark("begin")
            // The script switches the simulator (`xcrun simctl ui … appearance`) when it sees these marks.
            mark("dark")
            hold(2.5)
            mark("light")
            hold(2.5)
        case "background":
            try openFirstChat(app)
            hold(1.5)
            mark("begin")
            XCUIDevice.shared.press(.home)
            hold(2.5)
            app.activate()
            hold(2.5)
        case "scroll-up":
            try openFirstChat(app)
            hold(1.5)
            let timeline = app.descendants(matching: .any)["timeline"].firstMatch
            mark("begin")
            timeline.swipeDown(velocity: .fast)
            hold(1)
            timeline.swipeDown(velocity: .fast)
            hold(2)
        case "history-prepend":
            try openFirstChat(app)
            hold(1.5)
            let timeline = app.descendants(matching: .any)["timeline"].firstMatch
            mark("begin")
            timeline.swipeDown(velocity: .fast)
            hold(2.5)
            timeline.swipeDown(velocity: .fast)
            hold(2.5)
        case "reconnect":
            // Stay on the chat list where the sync status banner appears on offline/retry and clears on reconnect.
            mark("begin")
            mark("offline")
            _ = app.descendants(matching: .any)["sync-indicator"].firstMatch.waitForExistence(timeout: 22)
            hold(1.5)
            mark("online")
            _ = app.descendants(matching: .any)["sync-indicator"].firstMatch.waitForNonExistence(timeout: 12)
            hold(2)
        default:
            XCTFail("unknown scenario \(scenario)")
        }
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
        let tag = String(UUID().uuidString.prefix(6))
        let first = "select one \(tag)", second = "select two \(tag)"
        for text in [first, second] {
            composer.tap()
            composer.typeText(text)
            app.buttons["send-button"].tap()
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: 10))
        }
        func message(_ text: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }

        // The row's frame spans the screen; a short own message's bubble, which takes the press, sits at its trailing end.
        message(first).coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).press(forDuration: 0.8)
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

    /// Device check (V-NSE, V-SDKPATCH-3): sends `HALO_NSE_SOAK_COUNT` messages, 6 s apart, into the encrypted "NSE soak" room from
    /// this simulator's account, so a phone signed in to the other member gets that many pushes and its NSE writes
    /// `Documents/nse-metrics.jsonl`. Skips unless the count is set.
    @MainActor
    func testSendsNSESoakMessages() throws {
        guard let count = Int(ProcessInfo.processInfo.environment["HALO_NSE_SOAK_COUNT"] ?? "") else {
            throw XCTSkip("Set HALO_NSE_SOAK_COUNT to send NSE soak messages.")
        }
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: "NSE soak")
        let composer = app.descendants(matching: .any)["composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 10))
        let stamp = Int(Date().timeIntervalSince1970) % 100_000
        for index in 1...count {
            composer.tap()
            composer.typeText("NSE soak \(stamp)-\(index)")
            app.buttons["send-button"].tap()
            _ = app.staticTexts["settle"].waitForExistence(timeout: 6)
        }
        returnToChatList(app)
    }

    /// D197: More → Play → Lucky Wheel creates a wheel with weighted items; its card expands inline, where a spin lands on
    /// a result drawn from the spin's event ID and the one allowed play is then used up.
    @MainActor
    func testLuckyWheelCreateSpinAndLimit() async throws {
        // Its own chat: the audit below covers the whole screen, and the shared interactive chat holds other kinds of cards.
        let name = "Wheel fixture chat"
        try await Self.fixtureRoom(named: name, messages: 1, invitingPeer: true)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if chatsRoot(app).waitForExistence(timeout: 10) {
            acceptPendingInviteIfPresent(app, roomNamed: name)
        }
        try openRoom(app, named: name)
        func shot(_ label: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = label
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        func lowest(_ identifier: String) -> XCUIElement? {
            app.descendants(matching: .any).matching(identifier: identifier).allElementsBoundByIndex
                .filter(\.exists).max { $0.frame.maxY < $1.frame.maxY }
        }

        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-more"].waitForExistence(timeout: 5))
        app.buttons["attach-tab-more"].tap()
        XCTAssertTrue(app.buttons["more-wheel-button"].waitForExistence(timeout: 3), "Play offers the Lucky Wheel")
        app.buttons["more-wheel-button"].tap()

        let title = "Wheel \(Int.random(in: 1000...9999))"
        let titleField = app.textFields["wheel-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5), "The composer opens")
        XCTAssertFalse(app.buttons["wheel-send"].isEnabled, "Nothing to send without a name and two items")
        titleField.tap()
        titleField.typeText(title)
        for (index, label) in ["Gold", "Silver"].enumerated() {
            let field = app.textFields["wheel-item-\(index)"]
            field.tap()
            field.typeText(label)
        }
        XCTAssertEqual(app.staticTexts["wheel-item-percent-0"].label, "50%", "Equal chances by default")
        XCTAssertTrue(app.textFields["wheel-item-weight-0"].exists, "Each item has a weight to change its chance")
        shot("wheel-composer")
        app.buttons["wheel-send"].tap()

        let card = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'wheel-card'"))
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 20), "The wheel shows as a card")
        XCTAssertTrue(card.firstMatch.exists)
        shot("wheel-card")
        // The card expands on a tap anywhere, but only its chevron is a control: none of its text may count as a tap target.
        try app.performAccessibilityAudit(for: .hitRegion)
        let open = try XCTUnwrap(lowest("wheel-open"))
        XCTAssertTrue(open.waitForExistence(timeout: 5) && open.isEnabled, "The new wheel can expand once it is sent")
        open.tap()
        try app.performAccessibilityAudit(for: .hitRegion)

        let spin = try XCTUnwrap(lowest("wheel-spin"))
        XCTAssertTrue(spin.waitForExistence(timeout: 5), "Expanding the card reveals the inline spin button")
        let remainingBefore = try XCTUnwrap(lowest("wheel-remaining"))
        XCTAssertEqual(remainingBefore.label, "Spins left: 1 of 1")
        spin.tap()
        let result = app.descendants(matching: .any)["wheel-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 25), "The wheel lands on a result inline")
        XCTAssertTrue(result.label.contains("Gold") || result.label.contains("Silver"), "The result is one of the items: \(result.label)")
        XCTAssertFalse(app.buttons["wheel-spin"].exists, "One play per person: spin button hides once none are left")
        XCTAssertTrue(app.descendants(matching: .any)["wheel-history"].exists, "The result is listed inline")
        let leftExpanded = try XCTUnwrap(lowest("wheel-remaining"))
        XCTAssertEqual(leftExpanded.label, "No spins left", "The expanded card shows the play is used")
        shot("wheel-result")
        open.tap()
        let leftCollapsed = try XCTUnwrap(lowest("wheel-remaining"))
        XCTAssertEqual(leftCollapsed.label, "No spins left", "The collapsed card shows the play is used")
    }

    /// The open poll card's controls and texts pass the hit-region audit, and End poll still ends the poll.
    @MainActor
    func testPollCardHitRegionsAndEndPoll() async throws {
        // Its own chat: the audit covers the whole screen.
        let name = "Poll fixture chat"
        try await Self.fixtureRoom(named: name, messages: 1, invitingPeer: true)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if chatsRoot(app).waitForExistence(timeout: 10) {
            acceptPendingInviteIfPresent(app, roomNamed: name)
        }
        try openRoom(app, named: name)

        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-more"].waitForExistence(timeout: 5), "The attachment panel has a More tab")
        app.buttons["attach-tab-more"].tap()
        XCTAssertTrue(app.buttons["more-poll-button"].waitForExistence(timeout: 3))
        if !app.buttons["more-poll-button"].isHittable { app.buttons["roll-dice-button"].swipeUp() }
        app.buttons["more-poll-button"].tap()
        let question = app.descendants(matching: .any).matching(identifier: "poll-question").firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5), "The poll form opens")
        question.tap()
        let asked = "Lunch \(Int.random(in: 1000...9999))?"
        question.typeText(asked)
        for (index, answer) in ["Pizza", "Sushi"].enumerated() {
            app.textFields["poll-answer-\(index)"].tap()
            app.textFields["poll-answer-\(index)"].typeText(answer)
        }
        app.buttons["poll-send"].tap()

        // This run's card: a run that failed may have left an earlier poll open.
        let card = app.descendants(matching: .any).matching(identifier: "poll-card")
            .containing(NSPredicate(format: "label == %@", asked)).firstMatch
        let end = card.buttons["poll-end-button"]
        XCTAssertTrue(end.waitForExistence(timeout: 20), "An own open poll offers End poll")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "poll-card"
        attachment.lifetime = .keepAlways
        add(attachment)
        try app.performAccessibilityAudit(for: .hitRegion)
        end.tap()
        app.alerts.buttons["End poll"].tap()
        XCTAssertTrue(end.waitForNonExistence(timeout: 20), "The poll is ended")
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

    /// M23-7: More → Organize makes a to-do list; a tick on its card shows at once and stays; the sheet adds an item.
    @MainActor
    func testMoreTabMakesAListAndTicksIt() async throws {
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
        let title = "Trip \(Int.random(in: 1000...9999))"
        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-more"].waitForExistence(timeout: 5))
        app.buttons["attach-tab-more"].tap()
        let newList = app.buttons["more-list-button"]
        XCTAssertTrue(newList.waitForExistence(timeout: 3))
        if !newList.isHittable { app.buttons["roll-dice-button"].swipeUp() }
        newList.tap()
        let titleField = app.textFields["list-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5), "The list form opens")
        XCTAssertFalse(app.buttons["list-send"].isEnabled, "An empty list can't be sent")
        titleField.tap()
        titleField.typeText(title)
        app.segmentedControls["list-mode"].buttons.element(boundBy: 1).tap()
        app.textFields["list-item-field-0"].tap()
        app.textFields["list-item-field-0"].typeText("Tickets")
        app.textFields["list-item-field-1"].tap()
        app.textFields["list-item-field-1"].typeText("Hotel")
        shot("list-form")
        app.buttons["list-send"].tap()

        let header = app.staticTexts[title]
        XCTAssertTrue(header.waitForExistence(timeout: 20), "The list shows as a card")
        let progress = app.staticTexts.matching(identifier: "list-progress").allElementsBoundByIndex.max { $0.frame.maxY < $1.frame.maxY }
        XCTAssertEqual(progress?.label, "0 of 2 done")
        let tick = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'list-item-' AND label == 'Tickets'"))
            .allElementsBoundByIndex.max { $0.frame.maxY < $1.frame.maxY }
        XCTAssertNotNil(tick)
        tick?.tap()
        let done = NSPredicate { _, _ in
            app.staticTexts.matching(identifier: "list-progress").allElementsBoundByIndex.max { $0.frame.maxY < $1.frame.maxY }?.label == "1 of 2 done"
        }
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: done, object: nil)], timeout: 20)
        XCTAssertEqual(tick?.value as? String, "Done")
        shot("list-ticked")

        app.buttons.matching(identifier: "list-open").allElementsBoundByIndex.max { $0.frame.maxY < $1.frame.maxY }?.tap()
        let newItem = app.textFields["list-new-item"]
        XCTAssertTrue(newItem.waitForExistence(timeout: 5), "Open list shows the whole list")
        newItem.tap()
        newItem.typeText("Passports")
        _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)  // the keyboard pulls the sheet up: a tap meanwhile misses Add
        app.buttons["list-add"].tap()
        XCTAssertTrue(app.staticTexts["1 of 3 done"].waitForExistence(timeout: 20) || app.staticTexts["1 OF 3 DONE"].exists,
                      "The added item arrives")
        shot("list-sheet")
        app.buttons["Done"].firstMatch.tap()
        returnToChatList(app)
    }

    /// M23-8: More → Manage starts a ledger (an unencrypted chat warns first, once); an expense added in the sheet shows in the total.
    @MainActor
    func testMoreTabStartsALedgerAndAddsAnExpense() async throws {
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
        let title = "Flat \(Int.random(in: 1000...9999))"
        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-more"].waitForExistence(timeout: 5))
        app.buttons["attach-tab-more"].tap()
        let manage = app.buttons["more-ledger-button"]
        XCTAssertTrue(manage.waitForExistence(timeout: 3))
        if !manage.isHittable { app.buttons["roll-dice-button"].swipeUp() }
        manage.tap()
        let titleField = app.textFields["ledger-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5), "The ledger form opens")
        XCTAssertFalse(app.buttons["ledger-create"].isEnabled)
        titleField.tap()
        titleField.typeText(title)
        XCTAssertTrue(app.descendants(matching: .any)["ledger-unencrypted-note"].waitForExistence(timeout: 5), "The chat isn't encrypted: it says so")
        shot("ledger-form")
        app.buttons["ledger-create"].tap()
        let anyway = app.alerts.buttons["Create anyway"]
        if anyway.waitForExistence(timeout: 3) { shot("ledger-warning"); anyway.tap() }  // once per chat (D156)

        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 20), "The ledger shows as a card")
        let openLedger = app.buttons.matching(identifier: "ledger-open").allElementsBoundByIndex.max { $0.frame.maxY < $1.frame.maxY }
        openLedger?.tap()
        let addExpense = app.buttons["ledger-add-expense"]
        XCTAssertTrue(addExpense.waitForExistence(timeout: 5), "Open ledger shows the sheet")
        addExpense.tap()
        let amount = app.textFields["expense-amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("30")
        app.textFields["expense-description"].tap()
        app.textFields["expense-description"].typeText("Groceries")
        shot("expense-form")
        XCTAssertTrue(app.buttons["expense-add"].isEnabled, "An amount, a description, a payer and a split")
        app.buttons["expense-add"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "ledger-entry")
            .matching(NSPredicate(format: "label CONTAINS 'Groceries'")).firstMatch.waitForExistence(timeout: 20), "The expense arrives")
        shot("ledger-sheet")
        app.buttons["Done"].firstMatch.tap()
        let total = NSPredicate { _, _ in
            app.staticTexts.matching(identifier: "ledger-total").allElementsBoundByIndex.max { $0.frame.maxY < $1.frame.maxY }?.label.contains("30") == true
        }
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: total, object: nil)], timeout: 20)
        shot("ledger-card")
        returnToChatList(app)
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

    /// M20-14: Settings → Notifications → Keywords adds a keyword (it shows in the list, the field clears) and removes it again.
    @MainActor
    func testNotificationKeywordsAddAndRemove() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 4) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        chatsRoot(app).tap()
        let notificationsRow = app.buttons["settings-notifications"]
        guard notificationsRow.waitForExistence(timeout: 5) else { throw XCTSkip("Settings has no Notifications row.") }
        notificationsRow.tap()
        let link = app.buttons["notification-keywords"]
        for _ in 0..<6 where !(link.exists && link.isHittable) { app.swipeUp() }
        guard link.exists, link.isHittable else { throw XCTSkip("Settings has no Keywords row.") }
        link.tap()
        let field = app.textFields["keyword-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "the Keywords screen opens")

        let word = "uikw" + String(UUID().uuidString.filter(\.isLetter).prefix(8)).lowercased()
        field.tap()
        field.typeText(word)
        app.buttons["keyword-add"].tap()
        let row = app.staticTexts[word]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the keyword is listed once the server has it")
        XCTAssertEqual(field.value as? String, "New keyword", "the field is empty (shows its placeholder) after adding")

        row.swipeLeft()
        let remove = app.buttons["Remove"]
        XCTAssertTrue(remove.waitForExistence(timeout: 3))
        remove.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 10), "the keyword is gone after Remove")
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

        setShown(true)
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the row is above the chats")
        setShown(false)
        // Restored even when an assertion below fails: the other tests open their features from this row.
        defer {
            let close = app.buttons["close"]
            if close.exists { close.tap() }
            setShown(true)
            XCTAssertTrue(row.waitForExistence(timeout: 5), "the row is back")
        }
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "the row is hidden")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Daylog")
        XCTAssertTrue(app.buttons["preset-lifeshare"].waitForExistence(timeout: 5), "a search still finds a hidden collection")
        XCTAssertFalse(row.exists)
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

    // MARK: App Lock (M20-15, D147)

    /// Forgets App Lock's switch, delay and stamp on the simulator (a debug launch argument), so a test never leaves the
    /// next one behind a lock screen.
    @MainActor
    private func resetAppLock() {
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-halo.debug.appLockReset", "YES"]
        app.launch()
        app.terminate()
    }

    @MainActor
    private func appLockScreen(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["app-lock-screen"].firstMatch
    }

    /// With App Lock on and the delay "Immediately": a launch opens behind the lock screen and the device checks by itself (no tap,
    /// founder 2026-12-03); a failed check keeps it locked and says so, the Unlock button tries again and a success opens Halo;
    /// leaving and coming back locks again and checks by itself again. The device's check is scripted (Debug-only launch
    /// arguments; the simulator can't answer Face ID or a passcode from a test).
    @MainActor
    func testAppLockCoversTheAppUntilUnlocked() throws {
        addTeardownBlock { @MainActor in self.resetAppLock() }
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = [
            "-halo.appLock.enabled", "YES", "-halo.appLock.delay", "immediately", "-halo.debug.authResult", "fail,success,fail,success",
        ]
        app.launch()
        let screen = appLockScreen(app)
        XCTAssertTrue(screen.waitForExistence(timeout: 10), "a launch with App Lock on shows the lock screen")
        XCTAssertTrue(app.staticTexts["app-lock-message"].waitForExistence(timeout: 5), "it checked by itself, and a failed check says so")
        XCTAssertTrue(screen.exists, "and stays locked")
        XCTAssertFalse(chatsRoot(app).isHittable, "nothing behind the lock screen can be tapped")

        app.buttons["app-lock-unlock"].tap()
        XCTAssertTrue(screen.waitForNonExistence(timeout: 5), "a successful check opens Halo")

        XCUIDevice.shared.press(.home)
        _ = app.wait(for: .runningBackground, timeout: 5)
        app.activate()
        XCTAssertTrue(app.staticTexts["app-lock-message"].waitForExistence(timeout: 5),
                      "with the delay \"Immediately\" it locks again after leaving, and checks by itself again")
        app.buttons["app-lock-unlock"].tap()
        XCTAssertTrue(screen.waitForNonExistence(timeout: 5))
    }

    /// With a delay of one hour, leaving Halo for a moment doesn't lock it. A cold start asks, and a successful check opens
    /// Halo by itself.
    @MainActor
    func testAppLockStaysOpenInsideTheDelay() throws {
        addTeardownBlock { @MainActor in self.resetAppLock() }
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-halo.appLock.enabled", "YES", "-halo.appLock.delay", "oneHour", "-halo.debug.authResult", "success"]
        app.launch()
        let screen = appLockScreen(app)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(screen.waitForNonExistence(timeout: 10), "a cold start asks by itself and the success opens Halo with no tap")

        XCUIDevice.shared.press(.home)
        _ = app.wait(for: .runningBackground, timeout: 5)
        app.activate()
        XCTAssertFalse(screen.waitForExistence(timeout: 3), "back inside the hour: still open")
    }

    /// Settings → Security → App Lock: turning it on and off needs the device's check; a dismissed check leaves the switch
    /// where it was. Needs a signed-in app (skips otherwise).
    @MainActor
    func testAppLockSwitchNeedsTheDeviceCheck() throws {
        addTeardownBlock { @MainActor in self.resetAppLock() }
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["-halo.debug.appLockReset", "YES", "-halo.debug.authResult", "cancel,success"]
        app.launch()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        chatsRoot(app).tap()
        let securityRow = app.buttons["settings-security"]
        guard securityRow.waitForExistence(timeout: 5) else { throw XCTSkip("Settings has no Security row.") }
        securityRow.tap()
        let toggle = app.switches["app-lock-toggle"]
        for _ in 0..<6 where !(toggle.exists && toggle.isHittable) { app.swipeUp() }
        guard toggle.exists, toggle.isHittable else { throw XCTSkip("Settings has no App Lock row.") }
        // The switch itself sits at the row's trailing edge; a tap in the middle of the row doesn't flip it.
        let flip = { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap() }
        XCTAssertEqual(toggle.value as? String, "0", "App Lock is off by default")
        XCTAssertFalse(app.descendants(matching: .any)["app-lock-delay"].firstMatch.exists)

        flip()  // the check is dismissed
        XCTAssertTrue(app.staticTexts["app-lock-settings-message"].waitForNonExistence(timeout: 1), "a dismissed check isn't an error")
        XCTAssertEqual(toggle.value as? String, "0", "a dismissed check leaves App Lock off")
        XCTAssertFalse(appLockScreen(app).exists)

        flip()  // the check succeeds
        let delayRow = app.descendants(matching: .any)["app-lock-delay"].firstMatch
        if !delayRow.waitForExistence(timeout: 5) { XCTContext.runActivity(named: "hierarchy") { $0.add(XCTAttachment(string: app.debugDescription)) } }
        XCTAssertEqual(toggle.value as? String, "1", "turned on")
        XCTAssertTrue(delayRow.exists || app.staticTexts["Lock after"].exists, "turned on: the delay choice appears")
        XCTAssertFalse(appLockScreen(app).exists, "turning it on doesn't lock the person out at once")

        flip()  // the check succeeds again
        XCTAssertTrue(app.descendants(matching: .any)["app-lock-delay"].firstMatch.waitForNonExistence(timeout: 5), "turned off: the delay choice goes")
        XCTAssertEqual(toggle.value as? String, "0")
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
        // A row behind the search bar still counts as hittable, so compare the frames.
        let search = app.searchFields.firstMatch
        let onScreen = NSPredicate { _, _ in row.exists && row.frame.maxY <= search.frame.minY }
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
        let imageButtons = timeline.buttons.matching(NSPredicate(format: "label == 'Image'"))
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
        XCTAssertTrue(app.buttons["roomMediaGallery"].waitForExistence(timeout: 5), "Expected Room info content")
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
        XCTAssertTrue(app.buttons["roomMediaGallery"].waitForExistence(timeout: 5))

        app.buttons["Search in chat"].firstMatch.tap()
        let field = app.textFields["room-search-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "The keyboard rises once the chat has arrived")
        XCTAssertLessThanOrEqual(field.frame.maxY, app.keyboards.firstMatch.frame.minY, "The keyboard doesn't cover the field")

        app.buttons["room-search-close"].tap()
        returnToChatList(app)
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

    /// AC-UX-8 (M21-5): the row's double tap (like) and long press (actions) must not turn its names, times and delivery marks
    /// into tiny tap targets. Audits only hit areas, so it runs without the opt-in; it skips when signed out or when the first
    /// chat has no message.
    @MainActor
    func testTimelineTextAndMarksAreNotTinyTapTargets() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openFirstChat(app)
        waitUntilStill(app)
        var failures: [String] = []
        try app.performAccessibilityAudit(for: .hitRegion) { issue in
            let element = issue.element
            failures.append("\(element?.elementType.rawValue ?? 0) '\(element?.label ?? "?")' id='\(element?.identifier ?? "")' \(element.map { "\($0.frame)" } ?? "")")
            return true
        }
        XCTAssertTrue(failures.isEmpty, "Tiny tap targets in the timeline:\n" + failures.joined(separator: "\n"))
        returnToChatList(app)
    }
}

/// `XCTOSSignpostMetric` that keeps what it measured; `measure` itself doesn't hand the values back. (XCTest copies metrics, hence the static.)
final class SignpostReader: XCTOSSignpostMetric {
    /// Seconds by interval name.
    nonisolated(unsafe) static var durations: [String: [Double]] = [:]

    override func reportMeasurements(
        from startTime: XCTPerformanceMeasurementTimestamp, to endTime: XCTPerformanceMeasurementTimestamp
    ) throws -> [XCTPerformanceMeasurement] {
        let found = try super.reportMeasurements(from: startTime, to: endTime)
        for measurement in found {
            let name = measurement.identifier.replacingOccurrences(of: "com.apple.dt.XCTMetric_OSSignpost-", with: "").replacingOccurrences(of: ".duration", with: "")
            Self.durations[name, default: []].append(measurement.value.value)
        }
        return found
    }
}

/// V-MA-1 (ADR-0031): the app's memory at idle with one, two and three signed-in accounts kept warm. Run the four tests
/// in order on a device with a Release build; set `TEST_RUNNER_HALO_MEMORY_CHECK=1` and the second and third accounts
/// (`TEST_RUNNER_HALO_UI_TEST_SECOND_*`, `TEST_RUNNER_HALO_UI_TEST_THIRD_*`). The last test removes both added accounts.
extension HaloUITests {
    @MainActor
    private func memoryCheckApp() throws -> (XCUIApplication, [String: String]) {
        let env = ProcessInfo.processInfo.environment
        guard env["HALO_MEMORY_CHECK"] == "1" else { throw XCTSkip("Set TEST_RUNNER_HALO_MEMORY_CHECK=1 (V-MA-1, a device).") }
        let app = XCUIApplication()
        app.activate()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 15) else { throw XCTSkip("App is signed out.") }
        return (app, env)
    }

    @MainActor
    private func memoryHoldAvatar(_ app: XCUIApplication, for item: String) {
        let entry = app.buttons[item]
        for _ in 0..<3 where !entry.exists {
            if app.navigationBars["Settings"].exists { app.navigationBars.buttons.firstMatch.tap() }
            XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 10))
            chatsRoot(app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
            _ = entry.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(entry.exists, "Holding the avatar offers \(item)")
        entry.tap()
    }

    @MainActor
    private func memoryAddAccount(_ app: XCUIApplication, server: String, user: String, password: String) {
        memoryHoldAvatar(app, for: "Add Account")
        let homeserver = app.textFields["server-field"]
        XCTAssertTrue(homeserver.waitForExistence(timeout: 10))
        homeserver.tap()
        homeserver.typeText(server + "\n")
        let username = app.textFields["Username"]
        XCTAssertTrue(username.waitForExistence(timeout: 20))
        username.tap()
        username.typeText(user)
        let secret = app.secureTextFields["Password"]
        secret.tap()
        secret.typeText(password)
        app.buttons["Sign in"].tap()
        for _ in 0..<60 where !(chatsRoot(app).exists && !homeserver.exists) {
            dismissFirstRunSheets(app)
            _ = chatsRoot(app).waitForExistence(timeout: 0.5)
        }
        XCTAssertFalse(homeserver.exists, "The added account comes on screen")
    }

    /// Opens every listed account once, so each is warm, and ends on the first row (the account the phone started with).
    @MainActor
    private func memoryWarmAll(_ app: XCUIApplication, firstID: String) {
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "account-@"))
        memoryHoldAvatar(app, for: "Accounts…")
        XCTAssertTrue(app.navigationBars["Accounts"].waitForExistence(timeout: 5))
        let ids = (0..<rows.count).map { rows.element(boundBy: $0).identifier }
        app.buttons["Done"].tap()
        for id in ids.filter({ $0 != firstID }) + [firstID] {
            memoryHoldAvatar(app, for: "Accounts…")
            XCTAssertTrue(app.navigationBars["Accounts"].waitForExistence(timeout: 5))
            let row = app.buttons[id]
            if row.label.contains("Current account") { app.buttons["Done"].tap() } else { row.tap() }
            XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 20))
            Thread.sleep(forTimeInterval: 5)
        }
    }

    @MainActor
    private func memoryCurrentID(_ app: XCUIApplication) -> String {
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "account-@"))
        memoryHoldAvatar(app, for: "Accounts…")
        XCTAssertTrue(app.navigationBars["Accounts"].waitForExistence(timeout: 5))
        let id = rows.matching(NSPredicate(format: "label CONTAINS %@", "Current account")).firstMatch.identifier
        app.buttons["Done"].tap()
        return id
    }

    /// Reads the app's resident memory while it sits idle on the chat list (three 20-second samples).
    @MainActor
    private func memoryMeasureIdle(_ app: XCUIApplication, label: String) {
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        print("MEMCHECK \(label)")
        measure(metrics: [XCTMemoryMetric(application: app)], options: options) {
            Thread.sleep(forTimeInterval: 20)
        }
    }

    @MainActor
    func testMemoryCheck1OneAccount() throws {
        let (app, _) = try memoryCheckApp()
        Thread.sleep(forTimeInterval: 10)
        memoryMeasureIdle(app, label: "one account")
    }

    @MainActor
    func testMemoryCheck2TwoAccounts() throws {
        let (app, env) = try memoryCheckApp()
        guard let server = env["HALO_UI_TEST_SECOND_HOMESERVER"], let user = env["HALO_UI_TEST_SECOND_USER"],
              let password = env["HALO_UI_TEST_SECOND_PASSWORD"] else { throw XCTSkip("Set the second account.") }
        let first = memoryCurrentID(app)
        memoryAddAccount(app, server: server, user: user, password: password)
        memoryWarmAll(app, firstID: first)
        memoryMeasureIdle(app, label: "two accounts warm")
    }

    @MainActor
    func testMemoryCheck3ThreeAccounts() throws {
        let (app, env) = try memoryCheckApp()
        guard let server = env["HALO_UI_TEST_THIRD_HOMESERVER"], let user = env["HALO_UI_TEST_THIRD_USER"],
              let password = env["HALO_UI_TEST_THIRD_PASSWORD"] else { throw XCTSkip("Set the third account.") }
        let first = memoryCurrentID(app)
        memoryAddAccount(app, server: server, user: user, password: password)
        memoryWarmAll(app, firstID: first)
        memoryMeasureIdle(app, label: "three accounts warm")
    }

    /// Keeps the app on screen, untouched, for `TEST_RUNNER_HALO_MEMORY_CHECK_HOLD_MINUTES` while Instruments (Power
    /// Profiler) records it: the V-MA-1 energy reading. Logs once a minute whether the app is still in front.
    @MainActor
    func testMemoryCheck5HoldIdle() throws {
        let (app, env) = try memoryCheckApp()
        guard let minutes = env["HALO_MEMORY_CHECK_HOLD_MINUTES"].flatMap(Int.init), minutes > 0 else {
            throw XCTSkip("Set TEST_RUNNER_HALO_MEMORY_CHECK_HOLD_MINUTES.")
        }
        memoryWarmAll(app, firstID: memoryCurrentID(app))
        Thread.sleep(forTimeInterval: 30)
        print("MEMCHECK hold started \(minutes) min")
        var background = 0
        for minute in 1...minutes {
            Thread.sleep(forTimeInterval: 60)
            if app.state != .runningForeground { background += 1 }
            print("MEMCHECK hold minute \(minute) state \(app.state.rawValue)")
        }
        print("MEMCHECK hold done, minutes not in front: \(background)")
        XCTAssertEqual(background, 0, "The app stayed on screen for the whole reading")
    }

    /// Removes every account but the one on screen (the phone's own, after `memoryWarmAll`).
    @MainActor
    func testMemoryCheck4RemoveAdded() throws {
        let (app, _) = try memoryCheckApp()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "account-@"))
        memoryHoldAvatar(app, for: "Accounts…")
        XCTAssertTrue(app.navigationBars["Accounts"].waitForExistence(timeout: 5))
        while rows.count > 1 {
            let before = rows.count
            let other = rows.matching(NSPredicate(format: "NOT (label CONTAINS %@)", "Current account")).firstMatch
            other.swipeLeft()
            app.buttons["Remove"].firstMatch.tap()
            let confirm = app.alerts.buttons["Remove"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 5))
            confirm.tap()
            let fewer = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count < %d", before), object: rows)
            XCTAssertEqual(XCTWaiter.wait(for: [fewer], timeout: 60), .completed, "The removed account leaves the list")
        }
        app.buttons["Done"].tap()
        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 10))
    }
}

/// M26-7 on a device (ADR-0031): with two accounts, a push for the account not on screen names it, a tap switches to it,
/// Reply sends from it, the icon badge counts it, and the share extension asks which account to send from. Needs a phone,
/// `TEST_RUNNER_HALO_DEVICE_CHECK=1` and the second account (`…_SECOND_*`). The phone's test runner can't reach a LAN server,
/// so the test prints `M267 SEND <text>` and a helper on the Mac sends that text to the second account; the Mac also checks
/// the pusher and that the `M267 REPLIED <text>` reply arrived from the second account. The second account is removed at the end.
extension HaloUITests {
    /// The home screen can hold more than one "Halo" element (the app icon and its widget): read the largest badge.
    @MainActor
    private func iconBadge(_ springboard: XCUIApplication) -> Int {
        let icons = springboard.icons.matching(NSPredicate(format: "label == %@", "Halo")).allElementsBoundByIndex
        let values = icons.map { $0.value as? String ?? "" }
        print("M267 icon values: \(values)")
        return values.map { Int($0.filter(\.isNumber)) ?? 0 }.max() ?? 0
    }

    /// On the phone the Release app never reports idle, so each step would wait 60 s; this device check doesn't wait for it.
    private func skipQuiescenceWait() {
        guard let process = NSClassFromString("XCUIApplicationProcess") else { return }
        for name in ["waitForQuiescenceIncludingAnimationsIdle:", "waitForQuiescenceIncludingAnimationsIdle:isPreEvent:"] {
            guard let method = class_getInstanceMethod(process, NSSelectorFromString(name)) else { continue }
            let noWait: @convention(block) (AnyObject) -> Void = { _ in }
            method_setImplementation(method, imp_implementationWithBlock(noWait))
        }
    }

    /// Asks the Mac to send `text` to the second account and waits for its notification banner.
    @MainActor
    private func m267Banner(_ springboard: XCUIApplication, _ text: String, timeout: TimeInterval = 90) -> XCUIElement {
        print("M267 SEND \(text)")
        let banner = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: timeout), "The push for the second account arrives: \(text)")
        return banner
    }

    @MainActor
    func testDeviceCheckM267PushBadgeShare() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["HALO_DEVICE_CHECK"] == "1", let server = env["HALO_UI_TEST_SECOND_HOMESERVER"],
              let user = env["HALO_UI_TEST_SECOND_USER"], let password = env["HALO_UI_TEST_SECOND_PASSWORD"] else {
            throw XCTSkip("Set TEST_RUNNER_HALO_DEVICE_CHECK=1 and the second account (a phone).")
        }
        continueAfterFailure = true
        skipQuiescenceWait()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let app = XCUIApplication()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "account-@"))
        app.activate()
        dismissFirstRunSheets(app)
        guard chatsRoot(app).waitForExistence(timeout: 15) else { throw XCTSkip("App is signed out.") }
        let localpart = String(user.drop { $0 == "@" }.prefix { $0 != ":" })

        // A second account left by an earlier run goes first (switching away from it when it is on screen).
        memoryHoldAvatar(app, for: "Accounts…")
        XCTAssertTrue(app.navigationBars["Accounts"].waitForExistence(timeout: 5))
        if rows.count > 1 {
            let current = rows.matching(NSPredicate(format: "label CONTAINS %@", "Current account")).firstMatch
            if current.identifier.contains(localpart) {
                rows.matching(NSPredicate(format: "NOT (label CONTAINS %@)", "Current account")).firstMatch.tap()
                XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 15))
                memoryHoldAvatar(app, for: "Accounts…")
            }
            removeOtherAccount(app, rows: rows)
        } else {
            app.buttons["Done"].tap()
        }
        let first = memoryCurrentID(app)

        // Add the second account, allowing notifications if asked, then go back to the first one.
        memoryHoldAvatar(app, for: "Add Account")
        let homeserver = app.textFields["server-field"]
        XCTAssertTrue(homeserver.waitForExistence(timeout: 10))
        homeserver.tap()
        homeserver.typeText(server + "\n")
        let username = app.textFields["Username"]
        XCTAssertTrue(username.waitForExistence(timeout: 20))
        username.tap()
        username.typeText(user)
        app.secureTextFields["Password"].tap()
        app.secureTextFields["Password"].typeText(password)
        app.buttons["Sign in"].tap()
        for _ in 0..<60 where !(chatsRoot(app).exists && !homeserver.exists) {
            if app.buttons["turn-on-notifications"].exists { app.buttons["turn-on-notifications"].tap() }
            if app.buttons["Continue"].exists, app.staticTexts["What's New in Halo"].exists { app.buttons["Continue"].tap() }
            _ = chatsRoot(app).waitForExistence(timeout: 0.5)
        }
        XCTAssertFalse(homeserver.exists, "The second account is added")
        memoryWarmAll(app, firstID: first)
        XCTAssertEqual(memoryCurrentID(app), first, "The first account is on screen")
        print("M267 READY")
        Thread.sleep(forTimeInterval: 20)

        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        let badgeBefore = iconBadge(springboard)

        // 1. A push for the account not on screen names that account; the badge counts it.
        let banner1 = m267Banner(springboard, "M26-7 push \(UUID().uuidString.prefix(6))", timeout: 300)
        print("M267 banner: '\(banner1.label)'")
        XCTAssertTrue(banner1.label.contains(localpart), "The notification names the account it is for")
        Thread.sleep(forTimeInterval: 8)
        let badgeAfter = iconBadge(springboard)
        print("M267 badge before \(badgeBefore) after \(badgeAfter)")
        XCTAssertEqual(badgeAfter, badgeBefore + 1, "The icon badge adds the second account's chat")

        // 2. Reply from the notification (the Mac checks that it arrived from the second account).
        let banner2 = m267Banner(springboard, "M26-7 reply \(UUID().uuidString.prefix(6))")
        banner2.press(forDuration: 1.2)
        let replyButton = springboard.buttons["Reply"]
        if replyButton.waitForExistence(timeout: 5) {
            replyButton.tap()
            let answer = "answer \(UUID().uuidString.prefix(6))"
            springboard.typeText(answer)
            if springboard.buttons["Send"].waitForExistence(timeout: 3) { springboard.buttons["Send"].tap() } else { springboard.typeText("\n") }
            print("M267 REPLIED \(answer)")
        } else {
            XCTFail("The notification offers Reply")
        }
        Thread.sleep(forTimeInterval: 5)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)

        // 3. Tapping a notification for the other account opens the app on that account.
        let banner3 = m267Banner(springboard, "M26-7 tap \(UUID().uuidString.prefix(6))")
        banner3.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        Thread.sleep(forTimeInterval: 3)
        if !chatsRoot(app).exists, app.navigationBars.buttons.firstMatch.exists { app.navigationBars.buttons.firstMatch.tap() }
        let current = memoryCurrentID(app)
        print("M267 after the tap the current account is the second: \(current.contains(localpart))")
        XCTAssertTrue(current.contains(localpart), "The tap switched to the account the notification is for")
        memoryWarmAll(app, firstID: first)

        // 4. The share extension asks which account to send from.
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.open(URL(string: "https://example.com")!)
        _ = safari.wait(for: .runningForeground, timeout: 10)
        Thread.sleep(forTimeInterval: 4)
        // Safari's compact toolbar keeps Share under the page menu (…).
        let sharePredicate = NSPredicate(format: "identifier == 'ShareButton' OR label == 'Share'")
        var share = safari.buttons.matching(sharePredicate).firstMatch
        if !share.waitForExistence(timeout: 5) {
            let more = safari.buttons.matching(NSPredicate(format: "identifier IN {'MoreMenuButton', 'MoreButton'} OR label IN {'Page Menu', 'More'}")).firstMatch
            if more.exists { more.tap() }
            share = safari.descendants(matching: .any).matching(sharePredicate).firstMatch
        }
        if share.waitForExistence(timeout: 5) {
            share.tap()
            let halo = safari.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Halo")).firstMatch
            if halo.waitForExistence(timeout: 8) {
                halo.tap()
                let picker = safari.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Send from")).firstMatch
                let shown = picker.waitForExistence(timeout: 15)
                let listed = safari.buttons.matching(NSPredicate(format: "label CONTAINS %@", localpart)).count
                print("M267 share picker shown: \(shown), second account listed: \(listed > 0)")
                XCTAssertTrue(shown, "The share extension asks which account to send from")
                XCTAssertGreaterThan(listed, 0, "The picker lists the second account")
                if safari.buttons["Cancel"].exists { safari.buttons["Cancel"].tap() }
            } else {
                XCTFail("Halo is in Safari's share sheet")
            }
            if safari.buttons["Close"].exists { safari.buttons["Close"].tap() }
        } else {
            print("M267 Safari buttons: \(safari.buttons.allElementsBoundByIndex.prefix(30).map { "\($0.identifier)|\($0.label)" })")
            XCTFail("Safari shows a Share button")
        }

        // Clean up: the second account goes, the first stays.
        app.activate()
        XCTAssertTrue(chatsRoot(app).waitForExistence(timeout: 10))
        memoryHoldAvatar(app, for: "Accounts…")
        XCTAssertTrue(app.navigationBars["Accounts"].waitForExistence(timeout: 5))
        removeOtherAccount(app, rows: rows)
        XCTAssertEqual(memoryCurrentID(app), first, "Only the first account is left")
        print("M267 DONE")
    }
}
