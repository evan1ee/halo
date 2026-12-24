import UIKit
import XCTest

/// What a launch shows, and how smoothly Halo starts and moves.
final class LaunchUITests: HaloUITestCase {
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
