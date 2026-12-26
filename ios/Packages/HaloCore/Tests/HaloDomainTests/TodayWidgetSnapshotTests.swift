import Foundation
import HaloFoundation
import Testing
@testable import HaloDomain

@Suite("TodayWidgetSnapshot")
struct TodayWidgetSnapshotTests {
    private let now = Date(timeIntervalSince1970: 1_798_891_200)  // 2027-01-02T12:00Z
    private func hours(_ hours: Double) -> Date { now.addingTimeInterval(hours * 3_600) }

    private func record(days: [String] = [], reminders: [Date] = [], wantsTitles: Bool = true, revision: String? = "r1") -> TodayWidgetRecord {
        TodayWidgetRecord(account: "a", todoDays: days, reminders: reminders, wantsTitles: wantsTitles, titlesRevision: revision, updatedAt: now)
    }

    private func titles(_ items: [(String, String)], revision: String = "r1") -> TodayWidgetTitles {
        TodayWidgetTitles(revision: revision, items: items.map { .init(day: $0.0, text: $0.1) })
    }

    private func snapshot(_ record: TodayWidgetRecord?, _ titles: TodayWidgetTitles? = nil, lock: Bool = false, at date: Date? = nil) -> TodayWidgetSnapshot {
        TodayWidgetSnapshot(record: record, titles: titles, appLockEnabled: lock, now: date ?? now, timeZone: .gmt)
    }

    @Test("it counts like the Today page")
    func agreesWithAgenda() throws {
        let days = ["2026-12-30", "2027-01-02", "2027-01-03", "2027-01-09"], fires = [hours(-13), hours(-3), hours(7), hours(21)]
        let room = try RoomID("!r:x.org"), ann = try UserID("@ann:x.org")
        let todos = try days.map { day in
            let state = ListModule.reduce(.init(title: "Home", mode: .todo, items: [.init(id: day, text: day, due: day)]), creator: ann, operations: [])
            return DueTodo(room: room, list: try EventID("$l"), listTitle: "Home", item: try #require(state.items.first), day: try #require(DueDay(wire: day)))
        }
        let reminders = try fires.enumerated().map { MessageReminder(room: room, event: try EventID("$\($0.offset)"), senderName: nil, preview: nil, fireAt: $0.element, createdAt: now) }
        for moment in [now, hours(12), hours(36)] {
            let agenda = TodayAgenda(todos: todos, reminders: reminders, now: moment, timeZone: .gmt)
            let shown = snapshot(record(days: days, reminders: fires), at: moment)
            #expect(shown.dueCount == agenda.dueCount && shown.overdueCount == agenda.overdue.count)
        }
    }

    @Test("at midnight today's to-dos become overdue and tomorrow's appear, without new data")
    func midnight() {
        let stored = record(days: ["2027-01-02", "2027-01-03"]), words = titles([("2027-01-02", "Milk"), ("2027-01-03", "Bread")])
        #expect(snapshot(stored, words).rows == [.init(id: 0, text: "Milk", isOverdue: false)])
        #expect(snapshot(stored, words, at: hours(12)).rows == [.init(id: 0, text: "Milk", isOverdue: true), .init(id: 1, text: "Bread", isOverdue: false)])
    }

    @Test("no title shows with App Lock on, the setting off, a locked phone or titles of another record; the count stays")
    func hidden() {
        let days = ["2027-01-02"], words = titles([("2027-01-02", "Milk")])
        let cases: [(TodayWidgetSnapshot, TodayWidgetSnapshot.TitlesHidden)] = [
            (snapshot(record(days: days), words, lock: true), .byAppLock),
            (snapshot(record(days: days, wantsTitles: false), words), .bySetting),
            (snapshot(record(days: days), nil), .unavailable),
            (snapshot(record(days: days), titles([("2027-01-02", "Milk")], revision: "old")), .unavailable),
            (snapshot(record(days: days, revision: nil), words), .unavailable),
        ]
        for (shown, reason) in cases {
            #expect(shown.rows.isEmpty && shown.titlesHidden == reason && shown.dueCount == 1)
        }
        #expect(snapshot(record(days: days), words).titlesHidden == nil)
    }

    @Test("what it says: never opened isn't nothing due")
    func words() {
        #expect(snapshot(nil).summary == "Open Halo to see what's due." && snapshot(nil).countText == "—")
        #expect(snapshot(record()).summary == "Nothing due today." && snapshot(record()).countText == "0")
        #expect(snapshot(record(days: ["2027-01-02"])).summary == "1 due today.")
        #expect(snapshot(record(days: ["2027-01-01", "2027-01-02"])).summary == "2 due, 1 overdue.")
    }

    @Test("the next reminder is the first that hasn't fired, and its day is relative to the picture's moment")
    func nextReminder() {
        let english = Locale(identifier: "en_GB"), stored = record(reminders: [hours(-1), hours(21)])
        let today = snapshot(stored), tomorrow = snapshot(stored, at: hours(13))
        #expect(today.nextReminder == hours(21) && snapshot(stored, at: hours(22)).nextReminder == nil)
        #expect(today.time(hours(21), locale: english) == "Tomorrow · 09:00")
        #expect(tomorrow.time(hours(21), locale: english) == "09:00")
    }

    @Test("a picture is prepared for each midnight, each reminder and the moment the data gets old")
    func moments() {
        let moments = TodayWidgetSnapshot.moments(for: record(reminders: [hours(-1), hours(3)]), from: now, timeZone: .gmt)
        #expect(Array(moments.prefix(4)) == [now, hours(3), hours(6).addingTimeInterval(1), hours(12)])
        #expect(moments.count == 3 + TodayWidgetRecord.window)
        #expect(snapshot(record(), at: moments[2]).isStale && !snapshot(record(), at: moments[1]).isStale)
        #expect(TodayWidgetSnapshot.moments(for: nil, from: now) == [now])
        let many = record(reminders: (1...100).map { hours(Double($0) / 10) })
        #expect(TodayWidgetSnapshot.moments(for: many, from: now, timeZone: .gmt).count == TodayWidgetSnapshot.maximumMoments)
    }
}
