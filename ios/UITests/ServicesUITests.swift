import UIKit
import XCTest

/// Daylog, cards, points, lists, expenses and the lucky wheel.
final class ServicesUITests: HaloUITestCase {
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
        // The panel opens on Gallery, so a new simulator asks for Photos; no audit can run behind a system prompt.
        let denyPhotos = [XCUIApplication(bundleIdentifier: "com.apple.springboard"), app].map { $0.buttons["Don’t Allow"] }
        denyPhotos.first { $0.waitForExistence(timeout: 2) }?.tap()
        app.buttons["attach-tab-daylog"].tap()
        let sleepTile = app.buttons["daylog-tile-sleep"]
        XCTAssertTrue(sleepTile.waitForExistence(timeout: 3), "Daylog offers Sleep")
        waitUntilStill(app)
        try audit(app, screen: "daylog tab")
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
        // Answered already: the notifications sheet comes up at any moment after the launch and takes the next tap.
        app.launchArguments = ["-halo.onboarding.notificationPrimingShown", "YES"]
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
                // The sheet lists the chat's members once they load; a typed ID is behind the last row then.
                let manual = app.buttons["Enter Matrix ID manually…"]
                if manual.waitForExistence(timeout: 5) { manual.tap() }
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
            // Its bar button, not the amount field: with members listed, that is below the fold at the largest text size.
            XCTAssertTrue(app.buttons["coin-action-confirm"].waitForExistence(timeout: 15), "Add points opens")  // the page may be repairing from the server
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

    /// Opens one of "Services" (Media Gallery, LifeShare, Cards, Badges, Points; ROOM_LIST FR-9) from its row in the
    /// chat list; false when it isn't there.
    @MainActor
    private func openPreset(_ app: XCUIApplication, _ id: String) -> Bool {
        let collections = app.buttons["preset-collections"]
        let list = app.collectionViews["room-list"].firstMatch.exists ? app.collectionViews["room-list"].firstMatch : app.collectionViews.firstMatch
        for _ in 0..<5 where !(collections.exists && collections.isHittable) { list.swipeDown() }
        for _ in 0..<15 where !(collections.exists && collections.isHittable) { list.swipeUp() }
        guard collections.waitForExistence(timeout: 5) else { return false }
        collections.tap()
        let row = app.buttons[id]
        // At the largest text sizes the row starts below the screen, and a list only has the rows near what it shows.
        if !row.waitForExistence(timeout: 5) {
            for _ in 0..<5 where !row.exists { app.collectionViews.firstMatch.swipeUp() }
        }
        guard row.exists else { return false }
        row.tap()
        return true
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

    /// Services → Today lists a to-do that is due and a message's reminder; both can be finished there.
    @MainActor
    func testTodayListsAndFinishesWhatIsDue() async throws {
        let run = Int.random(in: 1000...9999), name = "Today fixture chat"
        try await Self.fixtureRoom(named: name, messages: 1)
        let app = XCUIApplication()
        app.launch()
        dismissFirstRunSheets(app)
        try openRoom(app, named: name)
        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-more"].waitForExistence(timeout: 5))
        app.buttons["attach-tab-more"].tap()
        let newList = app.buttons["more-list-button"]
        XCTAssertTrue(newList.waitForExistence(timeout: 3))
        if !newList.isHittable { app.buttons["roll-dice-button"].swipeUp() }
        newList.tap()
        let titleField = app.textFields["list-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.tap()
        titleField.typeText("Today \(run)")
        app.segmentedControls["list-mode"].buttons.element(boundBy: 1).tap()
        app.textFields["list-item-field-0"].tap()
        app.textFields["list-item-field-0"].typeText("Rent \(run)")
        app.buttons["list-item-due-0"].tap()
        app.buttons["Today"].firstMatch.tap()
        app.buttons["list-send"].tap()
        let card = app.staticTexts["Today \(run)"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))

        returnToChatList(app)
        if !chatsRoot(app).waitForExistence(timeout: 3) { returnToChatList(app) }
        XCTAssertTrue(openPreset(app, "preset-today"), "Services has a Today row")
        assertGlassHeader(app, "Today")
        // The page reads the search index, which the indexer fills a moment after the list arrives.
        let todo = app.buttons.matching(NSPredicate(format: "identifier == 'today-todo' AND label CONTAINS %@", "Rent \(run)")).firstMatch
        XCTAssertTrue(todo.waitForExistence(timeout: 60), "The to-do is under Today")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "today"
        attachment.lifetime = .keepAlways
        add(attachment)
        try audit(app, screen: "today")
        app.buttons["Mark “Rent \(run)” done"].tap()
        XCTAssertTrue(todo.waitForNonExistence(timeout: 60), "Ticked for everyone, it leaves the page")
        returnToChatList(app)
    }

    /// A to-do gets a due date in the new-list form, and another one in the open list, where it can also be taken away.
    @MainActor
    func testToDosHaveDueDates() async throws {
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
        /// The newest list's item that starts with `text`: earlier runs left their lists in the chat.
        func item(_ text: String) -> XCUIElement? {
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'list-item-' AND label BEGINSWITH %@", text))
                .allElementsBoundByIndex.max { $0.frame.maxY < $1.frame.maxY }
        }
        let run = Int.random(in: 1000...9999)
        app.buttons["attachment-button"].tap()
        XCTAssertTrue(app.buttons["attach-tab-more"].waitForExistence(timeout: 5))
        app.buttons["attach-tab-more"].tap()
        let newList = app.buttons["more-list-button"]
        XCTAssertTrue(newList.waitForExistence(timeout: 3))
        if !newList.isHittable { app.buttons["roll-dice-button"].swipeUp() }
        newList.tap()
        let titleField = app.textFields["list-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.tap()
        titleField.typeText("Due \(run)")
        XCTAssertFalse(app.buttons["list-item-due-0"].exists, "A checklist has no due dates")
        app.segmentedControls["list-mode"].buttons.element(boundBy: 1).tap()
        app.textFields["list-item-field-0"].tap()
        app.textFields["list-item-field-0"].typeText("Tickets \(run)")
        app.textFields["list-item-field-1"].tap()
        app.textFields["list-item-field-1"].typeText("Hotel \(run)")
        app.buttons["list-item-due-0"].tap()
        app.buttons["Tomorrow"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["list-due"].firstMatch.waitForExistence(timeout: 3), "The form shows the date")
        shot("due-form")
        app.buttons["list-send"].tap()

        XCTAssertTrue(app.staticTexts["Due \(run)"].waitForExistence(timeout: 20))
        XCTAssertEqual(item("Tickets \(run)")?.label, "Tickets \(run), Due Tomorrow")
        shot("due-card")
        app.buttons.matching(identifier: "list-open").allElementsBoundByIndex.max { $0.frame.maxY < $1.frame.maxY }?.tap()
        XCTAssertTrue(app.textFields["list-new-item"].waitForExistence(timeout: 5))
        let dates = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'list-due-'"))
        XCTAssertEqual(dates.count, 2, "Each item of an own list has a date button")
        dates.element(boundBy: 1).tap()
        app.buttons["Today"].firstMatch.tap()
        let sheet = app.collectionViews.firstMatch
        let dueToday = sheet.buttons.matching(NSPredicate(format: "label == %@", "Hotel \(run), Due Today")).firstMatch
        XCTAssertTrue(dueToday.waitForExistence(timeout: 20))
        shot("due-sheet")
        dates.element(boundBy: 1).tap()
        app.buttons["Remove due date"].tap()
        XCTAssertTrue(dueToday.waitForNonExistence(timeout: 20))
        app.buttons["Done"].firstMatch.tap()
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

    /// The pill over a chat counts what is still open, and opens the Dashboard tab, whose rows lead back to their message; a list
    /// that is finished leaves both.
    @MainActor
    func testDashboardPillAndTab() async throws {
        let name = "Dashboard fixture chat", trip = "Trip \(Int.random(in: 1000...9999))", asked = "Lunch \(Int.random(in: 1000...9999))?"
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
        func openMore(_ id: String) {
            app.buttons["attachment-button"].tap()
            XCTAssertTrue(app.buttons["attach-tab-more"].waitForExistence(timeout: 5))
            app.buttons["attach-tab-more"].tap()
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 3))
            if !app.buttons[id].isHittable { app.buttons["roll-dice-button"].swipeUp() }
            app.buttons[id].tap()
        }
        let pill = app.buttons["room-dashboard-pill"]

        openMore("more-list-button")
        let titleField = app.textFields["list-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.tap()
        titleField.typeText(trip)
        app.textFields["list-item-field-0"].tap()
        app.textFields["list-item-field-0"].typeText("Tickets")
        app.buttons["list-send"].tap()
        XCTAssertTrue(pill.waitForExistence(timeout: 30), "The list shows in the pill")

        openMore("more-poll-button")
        let question = app.descendants(matching: .any).matching(identifier: "poll-question").firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.tap()
        question.typeText(asked)
        for (index, answer) in ["Pizza", "Sushi"].enumerated() {
            app.textFields["poll-answer-\(index)"].tap()
            app.textFields["poll-answer-\(index)"].typeText(answer)
        }
        app.buttons["poll-send"].tap()
        let both = NSPredicate(format: "value CONTAINS 'open to-do' AND value CONTAINS 'open poll'")
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: both, object: pill)], timeout: 30)
        shot("dashboard-pill")

        pill.tap()
        func row(_ id: String, _ title: String) -> XCUIElement {
            app.buttons.matching(identifier: id).matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        }
        let todo = row("dashboard-todo", trip), poll = row("dashboard-poll", asked)
        XCTAssertTrue(todo.waitForExistence(timeout: 10), "The pill opens the Dashboard tab")
        XCTAssertTrue(poll.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["dashboard-media"].exists)
        shot("dashboard-tab")
        try app.performAccessibilityAudit(for: [.hitRegion, .sufficientElementDescription])
        app.segmentedControls["roomDetailsTab"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["roomQuickMute"].waitForExistence(timeout: 5), "Info is the other tab")
        XCTAssertFalse(app.buttons["roomMediaGallery"].exists, "Photos show on the Dashboard only")
        app.segmentedControls["roomDetailsTab"].buttons.element(boundBy: 1).tap()

        XCTAssertTrue(todo.waitForExistence(timeout: 5))
        todo.tap()
        XCTAssertTrue(app.staticTexts[trip].waitForExistence(timeout: 10), "A row leads to its message in the chat")
        // The newest list of the chat: earlier runs left theirs ticked.
        let tick = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'list-item-' AND label == 'Tickets'"))
            .allElementsBoundByIndex.max { $0.frame.maxY < $1.frame.maxY }
        tick?.tap()
        app.descendants(matching: .any).matching(identifier: "poll-card").containing(NSPredicate(format: "label == %@", asked)).firstMatch
            .buttons["poll-end-button"].tap()
        app.alerts.buttons["End poll"].tap()

        app.buttons["roomInfo"].tap()
        XCTAssertTrue(app.segmentedControls["roomDetailsTab"].waitForExistence(timeout: 5))
        app.segmentedControls["roomDetailsTab"].buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.buttons["dashboard-media"].waitForExistence(timeout: 5))
        XCTAssertTrue(todo.waitForNonExistence(timeout: 20), "A finished list leaves")
        XCTAssertTrue(poll.waitForNonExistence(timeout: 20), "An ended poll leaves")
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
}
