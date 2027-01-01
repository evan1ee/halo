import XCTest

/// Checks started by hand, mostly on a phone; without their settings they skip.
final class DeviceCheckUITests: HaloUITestCase {
    /// Diagnostic: attaches to Halo as it is on screen (no relaunch), records what it shows and whether it still answers.
    /// Run with `-only-testing:HaloUITests/DeviceCheckUITests/testInspectRunningApp` after putting the app in the state to check.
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

    // MARK: Memory with several accounts

    // V-MA-1 (ADR-0031): the app's memory at idle with one, two and three signed-in accounts kept warm. Run the four tests
    // in order on a device with a Release build; set `TEST_RUNNER_HALO_MEMORY_CHECK=1` and the second and third accounts
    // (`TEST_RUNNER_HALO_UI_TEST_SECOND_*`, `TEST_RUNNER_HALO_UI_TEST_THIRD_*`). The last test removes both added accounts.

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
        clearText(of: homeserver)
        homeserver.typeText(server + "\n")
        let username = app.textFields["username-field"]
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

    // MARK: Pushes for another account

    // M26-7 on a device (ADR-0031): with two accounts, a push for the account not on screen names it, a tap switches to it,
    // Reply sends from it, the icon badge counts it, and the share extension asks which account to send from. Needs a phone,
    // `TEST_RUNNER_HALO_DEVICE_CHECK=1` and the second account (`…_SECOND_*`). The phone's test runner can't reach a LAN server,
    // so the test prints `M267 SEND <text>` and a helper on the Mac sends that text to the second account; the Mac also checks
    // the pusher and that the `M267 REPLIED <text>` reply arrived from the second account. The second account is removed at the end.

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
        clearText(of: homeserver)
        homeserver.typeText(server + "\n")
        let username = app.textFields["username-field"]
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
