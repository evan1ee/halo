import XCTest

/// Signing in, and more than one account. The name sorts first: the golden path signs in for the classes after it.
final class AccountUITests: HaloUITestCase {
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

    /// QR sign-in (docs/security/QR_SIGN_IN.md) starts without a server and says what to do on the other device.
    @MainActor
    func testSignInOffersQRCode() throws {
        let app = XCUIApplication()
        app.launch()

        guard app.textFields["server-field"].waitForExistence(timeout: 5) else {
            throw XCTSkip("App is already signed in; the sign-in screen isn't shown.")
        }
        app.buttons["qr-sign-in"].tap()
        XCTAssertTrue(app.buttons["qr-scan"].waitForExistence(timeout: 2), "No way to scan a code")
        XCTAssertFalse(app.buttons["qr-show"].exists, "A code can't be shown before a server is chosen")

        waitUntilStill(app)  // text on a sheet still sliding in is measured through its transition
        try audit(app, screen: "qr-sign-in")

        app.buttons["qr-cancel"].tap()
        XCTAssertTrue(app.textFields["server-field"].waitForExistence(timeout: 2))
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
            clearText(of: serverField)
            serverField.typeText(server)
            // The keyboard's return key is also labelled "Continue" (it submits the field), so the label alone is ambiguous.
            serverField.typeText("\n")
            let userField = app.textFields["username-field"]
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
            // iOS may offer to save the password; its prompt covers the first-run sheet, and either would hide the chat list from the audit.
            let savePassword = [XCUIApplication(bundleIdentifier: "com.apple.springboard"), app].map { $0.buttons["Not Now"] }
            if let notNow = savePassword.first(where: { $0.waitForExistence(timeout: 2) }) { notNow.tap() }
            if skip.waitForExistence(timeout: 2) { skip.tap() }
            XCTAssertTrue(skip.waitForNonExistence(timeout: 5), "The first-run sheet is gone before the audit")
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
        clearText(of: homeserver)
        homeserver.typeText(server + "\n")
        let username = app.textFields["username-field"]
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
}
