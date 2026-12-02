import XCTest

/// The measurements behind the release budgets (TEST_STRATEGY §7, ROADMAP M17-5). `scripts/perf.py` runs them, reads the values from the
/// result bundle and compares them with the budgets; on their own they only record. Opt-in: `HALO_RUN_PERF_TESTS=1`.
final class HaloPerformanceTests: XCTestCase {
    private let env = ProcessInfo.processInfo.environment

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard env["HALO_RUN_PERF_TESTS"] == "1" else { throw XCTSkip("Run by scripts/perf.py (HALO_RUN_PERF_TESTS=1).") }
        Self.logThermalState("start", of: name)
    }

    override func tearDown() {
        if env["HALO_RUN_PERF_TESTS"] == "1" { Self.logThermalState("end", of: name) }
        super.tearDown()
    }

    /// The device's thermal state, as one line `scripts/perf.py` reads from the test log: a hot phone slows itself down, and a number
    /// measured hot says more about the phone than about Halo. The runner shares the device, so its state is the app's.
    private static func logThermalState(_ moment: String, of test: String) {
        let state = switch ProcessInfo.processInfo.thermalState {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
        let short = test.split(separator: " ").last.map { String($0.dropLast()) } ?? test
        print("halo-perf-thermal \(short) \(moment) \(state)")
    }

    /// Signs in on a fresh simulator (`HALO_PERF_SERVER/USER/PASSWORD`) and waits until the account has synced; first in order.
    @MainActor
    func test0SignIn() throws {
        let app = launch()
        let server = app.textFields["Homeserver"]
        if server.waitForExistence(timeout: 8) {
            guard let address = env["HALO_PERF_SERVER"], let user = env["HALO_PERF_USER"], let password = env["HALO_PERF_PASSWORD"] else {
                throw XCTSkip("Signed out, and no account to sign in with.")
            }
            replaceText(of: server, with: address + "\n")  // the keyboard's own "Continue" shares the button's name
            let name = app.textFields["Username"]
            XCTAssertTrue(name.waitForExistence(timeout: 20), "The server offers password sign-in")
            name.tap()
            name.typeText(user)
            app.secureTextFields["Password"].tap()
            app.secureTextFields["Password"].typeText(password)
            app.buttons["Sign in"].tap()
        }
        dismissSheets(app, for: 30)
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 60), "Signed in")
        XCTAssertTrue(rooms(app).firstMatch.waitForExistence(timeout: 300), "The chats arrive")
        // The first sync goes on after the first rows; the other tests measure the settled app.
        Thread.sleep(forTimeInterval: Double(env["HALO_PERF_SETTLE"] ?? "") ?? 10)
        dismissSheets(app, for: 4)
    }

    /// NFR-1: launch → first frame, as iOS measures it.
    @MainActor
    func test1Launch() throws {
        try requireSignedIn()
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTApplicationLaunchMetric()], options: options) { application().launch() }
    }

    /// NFR-1: launch → the room list has its rows (`cold-start`). Apart from `test1Launch`: the launch metric ends the recording too early for it.
    @MainActor
    func test1ColdStart() throws {
        try requireSignedIn()
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [signpost("cold-start"), signpost("main-thread-hang")], options: options) {
            let app = launch()
            _ = app.buttons["settings"].waitForExistence(timeout: 20)
            app.terminate()
        }
    }

    /// NFR-11: tap → newest message drawn, 30 times over the first rooms.
    @MainActor
    func test2RoomOpen() throws {
        let app = try requireSignedIn()
        let options = XCTMeasureOptions()
        options.iterationCount = 30
        var index = 0
        measure(metrics: [signpost("room-open")], options: options) {
            openRoom(app, index)
            index += 1
            goBack(app)
        }
    }

    /// IMV-4 control: the same 300 events as plain messages, measured first (the colder of the two).
    @MainActor
    func test6aPlainRoomOpen() throws { try measureRoomOpen(named: env["HALO_PERF_PLAIN_ROOM"]) }

    /// IMV-4 (ADR-0028): tap → newest message drawn, 30 times, in a room with 100 interactive objects and their updates; memory too.
    @MainActor
    func test6bInteractiveRoomOpen() throws { try measureRoomOpen(named: env["HALO_PERF_INTERACTIVE_ROOM"]) }

    /// M23-5, D157: hitches while an effect plays over the timeline (≤ 2 per effect on the iPhone 16). It sends fireworks, the
    /// heaviest show, then a tap on its card replays it.
    @MainActor
    func test7EffectHitches() throws {
        let app = try requireSignedIn()
        openRoom(app, 0, named: env["HALO_PERF_INTERACTIVE_ROOM"])
        // Its own effect first, so a card is on screen at the bottom (the room's older effects may be pages up).
        app.buttons["attachment-button"].tap()
        guard app.buttons["attach-tab-more"].waitForExistence(timeout: 5) else { throw XCTSkip("No More tab.") }
        app.buttons["attach-tab-more"].tap()
        guard app.buttons["effect-fireworks"].waitForExistence(timeout: 5) else { throw XCTSkip("No effects in More.") }
        app.buttons["effect-fireworks"].tap()
        let cards = app.buttons.matching(identifier: "effect-card")
        _ = app.staticTexts["never-appears"].waitForExistence(timeout: 6)  // it arrives and plays once
        let card = cards.allElementsBoundByIndex.filter(\.isHittable).max { $0.frame.maxY < $1.frame.maxY }
        guard let card else { throw XCTSkip("The effect's card isn't on screen.") }
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTHitchMetric(application: app), signpost("main-thread-hang")], options: options) {
            card.tap()
            _ = app.staticTexts["never-appears"].waitForExistence(timeout: 5.4)  // a show lasts at most 5 s
        }
        goBack(app)
    }

    /// D158: hitches during the heaviest show the engine can make, epic fireworks (≈ 1.3× the particles, one more shell, a
    /// four-shell finale), sent from the effect picker; a tap on its card replays it, 5 times.
    @MainActor
    func test7bEpicEffectHitches() throws {
        let app = try requireSignedIn()
        openRoom(app, 0, named: env["HALO_PERF_INTERACTIVE_ROOM"])
        app.buttons["attachment-button"].tap()
        guard app.buttons["attach-tab-more"].waitForExistence(timeout: 5) else { throw XCTSkip("No More tab.") }
        app.buttons["attach-tab-more"].tap()
        guard app.buttons["effect-with-message"].waitForExistence(timeout: 5) else { throw XCTSkip("No effect picker.") }
        app.buttons["effect-with-message"].tap()
        let fireworks = app.buttons["effect-choice-fireworks"].firstMatch
        guard fireworks.waitForExistence(timeout: 5) else { throw XCTSkip("No fireworks in the picker.") }
        fireworks.tap()
        app.segmentedControls["effect-intensity"].buttons.element(boundBy: 2).tap()
        app.buttons["effect-send"].tap()
        let cards = app.buttons.matching(identifier: "effect-card")
        _ = app.staticTexts["never-appears"].waitForExistence(timeout: 6)  // it arrives and plays once
        let card = cards.allElementsBoundByIndex.filter(\.isHittable).max { $0.frame.maxY < $1.frame.maxY }
        guard let card else { throw XCTSkip("The effect's card isn't on screen.") }
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTHitchMetric(application: app), signpost("main-thread-hang")], options: options) {
            card.tap()
            _ = app.staticTexts["never-appears"].waitForExistence(timeout: 5.4)
        }
        goBack(app)
    }

    @MainActor
    private func measureRoomOpen(named name: String?) throws {
        let app = try requireSignedIn()
        openRoom(app, 0, named: name)  // the first visit loads from the server; the budget is for rooms the store holds
        goBack(app)
        let options = XCTMeasureOptions()
        options.iterationCount = 30
        measure(metrics: [signpost("room-open"), XCTMemoryMetric(application: app)], options: options) {
            openRoom(app, 0, named: name)
            goBack(app)
        }
    }

    /// NFR-2: scrolling mixed media.
    @MainActor
    func test3Scroll() throws {
        let app = try requireSignedIn()
        openRoom(app, 0, named: env["HALO_PERF_MEDIA_ROOM"])
        let list = app.collectionViews.firstMatch.exists ? app.collectionViews.firstMatch : app.scrollViews.firstMatch
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTHitchMetric(application: app), XCTMemoryMetric(application: app), signpost("main-thread-hang")], options: options) {
            for _ in 0..<4 { list.swipeDown(velocity: .fast) }
            for _ in 0..<4 { list.swipeUp(velocity: .fast) }
        }
        goBack(app)
    }

    /// NFR-12 and NFR-13: 50 room open/close cycles; what memory grows by, its peak, and main-thread hangs on the way.
    @MainActor
    func test4Cycles() throws {
        let app = try requireSignedIn()
        for index in 0..<6 {  // warm the caches first: the growth of the first visits isn't a leak
            openRoom(app, index)
            goBack(app)
        }
        let options = XCTMeasureOptions()
        options.iterationCount = 1
        measure(metrics: [XCTMemoryMetric(application: app), signpost("main-thread-hang")], options: options) {
            for index in 0..<25 {  // `measure` runs the block twice
                openRoom(app, index)
                goBack(app)
            }
        }
    }

    /// NFR-15: what a minute of doing nothing in the foreground costs (CPU; battery needs a device and an hour).
    @MainActor
    func test5Idle() throws {
        let app = try requireSignedIn()
        Thread.sleep(forTimeInterval: 15)
        let options = XCTMeasureOptions()
        options.iterationCount = 1
        measure(metrics: [XCTCPUMetric(application: app), signpost("main-thread-hang")], options: options) {
            Thread.sleep(forTimeInterval: 60)
        }
    }

    /// M19-9: how a room open differs by what came before it. Each round launches the app afresh and, once it has settled, opens
    /// the fifth chat (the first room screen of the launch), the same chat again, the sixth chat (a room not opened before, but
    /// not the first screen) and the first chat. (Lower rows sit under the floating search field.) `scripts/room_open_bench.py` reads the `room-first-rows` and `room-open`
    /// intervals of the simulator's log in this order; the test itself only plays the opens.
    @MainActor
    func test6RoomOpenSequence() throws {
        let rounds = Int(env["HALO_BENCH_ROUNDS"] ?? "") ?? 5
        let settle = Double(env["HALO_BENCH_SETTLE"] ?? "") ?? 4
        for _ in 0..<rounds {
            let app = try requireSignedIn()
            Thread.sleep(forTimeInterval: settle)  // the top rooms start ahead and the chat list settles after the first rows
            for chat in [4, 4, 5, 0] {
                let cell = app.collectionViews["room-list"].cells.element(boundBy: 1 + chat)  // after the Media Gallery entry
                XCTAssertTrue(cell.waitForExistence(timeout: 5), "chat \(chat)")
                cell.tap()
                XCTAssertTrue(app.buttons["sticker-button"].waitForExistence(timeout: 15), "The room opened")
                Thread.sleep(forTimeInterval: 1)  // the landing and its signposts finish before the room closes
                goBack(app)
                Thread.sleep(forTimeInterval: 1.5)  // the closed room's timeline is let go of and the list is still again
            }
            app.terminate()
        }
    }

    // MARK: Helpers

    private func signpost(_ name: String) -> XCTOSSignpostMetric {
        XCTOSSignpostMetric(subsystem: "one.mbm.halo", category: "performance", name: name)
    }

    @MainActor
    private func application() -> XCUIApplication {
        let app = XCUIApplication()
        // No first-run sheets over what is measured (the arguments override the app's own preferences for this launch).
        app.launchArguments += ["-HaloMeasureHangs", "YES", "-halo.onboarding.notificationPrimingShown", "YES",
                                "-halo.lastSeenWhatsNewVersion", env["HALO_PERF_VERSION"] ?? ""]
        return app
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = application()
        app.launch()
        return app
    }

    @MainActor @discardableResult
    private func requireSignedIn() throws -> XCUIApplication {
        let app = launch()
        dismissSheets(app, for: 2)
        guard app.buttons["settings"].waitForExistence(timeout: 10) else { throw XCTSkip("The app is signed out.") }
        XCTAssertTrue(rooms(app).firstMatch.waitForExistence(timeout: 30))
        return app
    }

    @MainActor
    private func rooms(_ app: XCUIApplication) -> XCUIElementQuery {
        app.collectionViews["room-list"].cells.containing(NSPredicate(format: "label != 'Media Gallery'"))
    }

    /// Opens the `index`-th chat (after the Media Gallery entry), or the one called `name` when the list shows it.
    @MainActor
    private func openRoom(_ app: XCUIApplication, _ index: Int, named name: String? = nil) {
        let cells = app.collectionViews.firstMatch.cells
        // An account with fewer chats (scalebig has two) takes turns through those it has.
        var cell = cells.element(boundBy: 1 + index % max(1, min(6, cells.count - 1)))
        if let name {
            let found = cells.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            if found.waitForExistence(timeout: 3) { cell = found }
        }
        XCTAssertTrue(cell.waitForExistence(timeout: 5), "chat \(index)")
        cell.tap()
        XCTAssertTrue(app.buttons["sticker-button"].waitForExistence(timeout: 15), "The room opened")
    }

    @MainActor
    private func goBack(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func replaceText(of field: XCUIElement, with text: String) {
        field.tap()
        if let old = field.value as? String, !old.isEmpty, old != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 2))
        }
        field.typeText(text)
    }

    @MainActor
    private func dismissSheets(_ app: XCUIApplication, for seconds: TimeInterval) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if app.buttons["skip-notifications"].exists { app.buttons["skip-notifications"].tap() }
            else if app.staticTexts["What's New in Halo"].exists { app.buttons["Continue"].tap() }
            else if app.buttons["settings"].exists, app.buttons["settings"].isHittable { return }
            else { Thread.sleep(forTimeInterval: 0.3) }
        }
    }
}
