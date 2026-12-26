import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import HaloApplication

@Suite("TodayWidgetPublisher")
struct TodayWidgetPublisherTests {
    private final class Clock: Sendable {
        private let time = Mutex(Date(timeIntervalSince1970: 1_798_891_200))  // 2027-01-02T12:00Z
        private let count = Mutex(0)
        var now: Date { time.withLock { $0 } }
        func advance(_ seconds: TimeInterval) { time.withLock { $0 += seconds } }
        func revision() -> String { count.withLock { $0 += 1; return "r\($0)" } }
    }

    private let port = FakeTodayWidgetPort()
    private let clock = Clock()
    private var publisher: TodayWidgetPublisher {
        TodayWidgetPublisher(port: port, now: { [clock] in clock.now }, timeZone: { .gmt }, makeRevision: { [clock] in clock.revision() })
    }

    private func todo(_ text: String, _ due: String) throws -> DueTodo {
        let ann = try UserID("@ann:x.org")
        let state = ListModule.reduce(.init(title: "Home", mode: .todo, items: [.init(id: text, text: text, due: due)]), creator: ann, operations: [])
        return DueTodo(room: try RoomID("!r:x.org"), list: try EventID("$l"), listTitle: "Home", item: try #require(state.items.first), day: try #require(DueDay(wire: due)))
    }

    private func reminder(hours: Double) throws -> MessageReminder {
        MessageReminder(room: try RoomID("!r:x.org"), event: try EventID("$secret"), senderName: "Bob", preview: "the secret", fireAt: clock.now.addingTimeInterval(hours * 3_600), createdAt: clock.now)
    }

    private func due(_ todos: [DueTodo] = [], _ reminders: [MessageReminder] = []) -> TodayWidgetPublisher.Due { .init(todos: todos, reminders: reminders) }

    @Test("with the setting off only days and times are stored: no word of a to-do or message")
    func countsOnly() async throws {
        await publisher.update(account: "a", wantsTitles: false, appLockEnabled: false, due: due([try todo("Milk", "2027-01-02")], [try reminder(hours: 2)]))
        let stored = try #require(port.record())
        #expect(stored.todoDays == ["2027-01-02"] && stored.reminders.count == 1 && stored.titlesRevision == nil && port.storedTitles == nil)
        let text = String(decoding: try JSONEncoder().encode(stored), as: UTF8.self)
        #expect(!text.contains("Milk") && !text.contains("secret") && !text.contains("Bob") && !text.contains("x.org"))
    }

    @Test("with it on the soonest titles are stored, cut to length, and never a reminder's message")
    func titles() async throws {
        let long = String(repeating: "x", count: 500)
        let todos = try [todo("Later", "2027-01-05"), todo(long, "2027-01-02"), todo("Far", "2027-02-01")] + (0..<20).map { try todo("t\($0)", "2027-01-08") }
        await publisher.update(account: "a", wantsTitles: true, appLockEnabled: false, due: due(todos, [try reminder(hours: 2)]))
        let titles = try #require(port.storedTitles)
        #expect(titles.items.count == TodayWidgetTitles.limit && titles.items[0].text.count == TodayWidgetTitles.maximumLength && titles.items[1].text == "Later")
        #expect(!titles.items.contains { $0.text == "Far" || $0.text.contains("secret") })
        #expect(port.record()?.titlesRevision == titles.revision && port.record()?.todoDays.count == 22)
    }

    @Test("turning the setting off or App Lock on deletes the titles, also while the to-dos can't be read", arguments: [true, false], [true, false])
    func removesTitles(lock: Bool, known: Bool) async throws {
        let now = due([try todo("Milk", "2027-01-02")])
        await publisher.update(account: "a", wantsTitles: true, appLockEnabled: false, due: now)
        #expect(port.storedTitles != nil)
        await publisher.update(account: "a", wantsTitles: lock, appLockEnabled: lock, due: known ? now : nil)
        #expect(port.storedTitles == nil)
        #expect(port.record()?.titlesRevision == nil && port.record()?.wantsTitles == lock && port.record()?.todoDays == ["2027-01-02"])
        #expect(port.reloads == 2)
    }

    @Test("to-dos that aren't read yet leave the last copy: it never turns into nothing due")
    func unknown() async throws {
        await publisher.update(account: "a", wantsTitles: true, appLockEnabled: false, due: nil)
        #expect(port.record() == nil && port.reloads == 0)
        await publisher.update(account: "a", wantsTitles: true, appLockEnabled: false, due: due([try todo("Milk", "2027-01-02")]))
        let before = port.record()
        await publisher.update(account: "a", wantsTitles: true, appLockEnabled: false, due: nil)
        #expect(port.record() == before && port.storedTitles != nil && port.reloads == 1)
    }

    @Test("another account's copy goes at once, before the new one's to-dos are known")
    func switchesAccount() async throws {
        await publisher.update(account: "a", wantsTitles: true, appLockEnabled: false, due: due([try todo("Milk", "2027-01-02")]))
        await publisher.update(account: "b", wantsTitles: true, appLockEnabled: false, due: nil)
        #expect(port.record() == nil && port.storedTitles == nil && port.reloads == 2)
    }

    @Test("unchanged content isn't stored again until it would look old; files deleted by a sign-out are")
    func dedupes() async throws {
        let now = due([try todo("Milk", "2027-01-02")])
        func publish() async { await publisher.update(account: "a", wantsTitles: true, appLockEnabled: false, due: now) }
        await publish()
        await publish()
        #expect(port.recordSaves == 1 && port.reloads == 1 && port.record()?.titlesRevision == "r1")
        clock.advance(TodayWidgetPublisher.refreshInterval)
        await publish()
        #expect(port.recordSaves == 2 && port.record()?.updatedAt == clock.now && port.record()?.titlesRevision == "r1")
        port.clear()
        await publish()
        #expect(port.record() != nil && port.storedTitles != nil)
    }

    @Test("a renamed to-do gets a new revision; on a locked phone the counts still go out, without titles")
    func revisions() async throws {
        await publisher.update(account: "a", wantsTitles: true, appLockEnabled: false, due: due([try todo("Milk", "2027-01-02")]))
        await publisher.update(account: "a", wantsTitles: true, appLockEnabled: false, due: due([try todo("Bread", "2027-01-02")]))
        #expect(port.record()?.titlesRevision == "r2" && port.storedTitles?.revision == "r2")
        port.setLocked(true)
        await publisher.update(account: "a", wantsTitles: true, appLockEnabled: false, due: due([try todo("Bread", "2027-01-02")], [try reminder(hours: 1)]))
        #expect(port.record()?.titlesRevision == nil && port.record()?.reminders.count == 1 && port.storedTitles == nil)
    }
}
