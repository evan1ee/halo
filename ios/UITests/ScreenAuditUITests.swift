import UIKit
import XCTest

/// Accessibility audits that walk several screens (`docs/ROADMAP.md` M14, TD-03, AC-UX-8).
final class ScreenAuditUITests: HaloUITestCase {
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

    /// A short message must be measured on its own bubble, not on the empty row beside it: its accessibility element is as large as
    /// what is drawn. The account's own rooms may hold anything, so the test makes its own.
    @MainActor
    func testShortMessagesPassAccessibilityAudit() async throws {
        let name = "Short messages chat"
        try await Self.fixtureRoom(named: name, messages: 3)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        let last = app.staticTexts["\(name) 3"].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 20), "The room shows its messages")
        waitUntilStill(app)
        for index in 1...3 {
            XCTAssertLessThan(app.staticTexts["\(name) \(index)"].firstMatch.frame.width, app.frame.width * 0.75, "Message \(index) is as wide as its bubble")
        }
        try audit(app, screen: "short messages")
        returnToChatList(app)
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
