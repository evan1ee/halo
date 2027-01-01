import XCTest

/// Settings, and what they change elsewhere: looks, the app icon, keywords and App Lock.
final class SettingsUITests: HaloUITestCase {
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
        app.buttons["bg-filter-atmosphere"].tap()  // the scenes sit below the graphic wallpapers, off screen under "All"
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

    /// Room info → Message colors: a pair applies to this room, survives a relaunch and can be handed back to Settings.
    @MainActor
    func testRoomMessageColorsSurviveRelaunch() async throws {
        let name = "Keyboard long room"
        try await Self.fixtureRoom(named: name, messages: 60)
        let app = XCUIApplication()
        func shot(_ label: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = label
            shot.lifetime = .keepAlways
            add(shot)
        }
        func openColors() {
            app.buttons["roomInfo"].tap()
            let row = app.buttons["roomMessageColors"]
            XCTAssertTrue(row.waitForExistence(timeout: 10), "Chat info offers message colors")
            for _ in 0..<4 where !row.isHittable { app.collectionViews.firstMatch.swipeUp(velocity: .slow) }
            row.tap()
            XCTAssertTrue(app.buttons["room-message-colors-default"].waitForExistence(timeout: 5))
        }
        func backToChat() {
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.buttons["roomMessageColors"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.descendants(matching: .any)["composer"].firstMatch.waitForExistence(timeout: 5))
            _ = app.staticTexts["settle"].waitForExistence(timeout: 1.5)
        }
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)

        openColors()
        app.buttons["room-message-colors-rose"].tap()
        XCTAssertTrue(app.buttons["room-message-colors-rose"].isSelected)
        shot("room-colors-picker")
        try audit(app, screen: "room message colors")
        backToChat()
        shot("room-colors-chat")

        app.terminate()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        openColors()
        XCTAssertTrue(app.buttons["room-message-colors-rose"].isSelected, "The pair is kept")
        app.buttons["room-message-colors-default"].tap()  // the shared simulator keeps the room on the default
        XCTAssertTrue(app.buttons["room-message-colors-default"].isSelected)
        backToChat()
        returnToChatList(app)
    }

    /// Signs a fresh simulator in to the `infra/dev` homeserver when `HALO_UI_TEST_*` name an account.
    @MainActor
    private func signInIfAsked(_ app: XCUIApplication) {
        let env = ProcessInfo.processInfo.environment
        let serverField = app.textFields["server-field"]
        guard let server = env["HALO_UI_TEST_HOMESERVER"], let user = env["HALO_UI_TEST_USER"],
              let password = env["HALO_UI_TEST_PASSWORD"], serverField.waitForExistence(timeout: 10) else { return }
        clearText(of: serverField)
        serverField.typeText(server + "\n")
        let userField = app.textFields["username-field"]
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

    /// Settings → Privacy → Invitations: the switch turns on and off as the server confirms it, and says so when the page is
    /// opened again. Leaves it off: while it is on, nobody can invite the account.
    @MainActor
    func testBlockInvitationsIsKeptByTheServer() throws {
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        if !chatsRoot(app).waitForExistence(timeout: 4) { returnToChatList(app) }
        guard chatsRoot(app).waitForExistence(timeout: 10) else { throw XCTSkip("App is signed out.") }
        chatsRoot(app).tap()
        let privacy = app.buttons["settings-privacy"]
        XCTAssertTrue(privacy.waitForExistence(timeout: 5), "Settings didn't open")
        let toggle = app.switches["block-invitations"]
        func open() throws {
            privacy.tap()
            guard toggle.waitForExistence(timeout: 20) else { throw XCTSkip("The server doesn't offer blocking invitations.") }
            for _ in 0..<4 where !toggle.isHittable { app.swipeUp(velocity: .slow) }
        }
        func set(_ on: Bool) {
            guard toggle.value as? String != (on ? "1" : "0") else { return }
            toggle.switches.firstMatch.tap()
            let confirmed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@ AND isEnabled == true", on ? "1" : "0"), object: toggle)
            XCTAssertEqual(XCTWaiter().wait(for: [confirmed], timeout: 20), .completed, "The server confirmed the change")
        }
        try open()
        defer { set(false) }
        set(false)
        set(true)
        try audit(app, screen: "privacy")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(privacy.waitForExistence(timeout: 5))
        try open()
        XCTAssertEqual(toggle.value as? String, "1", "Read again from the server")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "invitations-blocked"
        shot.lifetime = .keepAlways
        add(shot)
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
}
