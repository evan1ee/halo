import Foundation
import HaloDomain
import HaloFoundation
import Testing

@Suite("TodayAgenda")
struct TodayAgendaTests {
    private let now = Date(timeIntervalSince1970: 1_798_891_200)  // 2027-01-02T12:00Z

    private func todo(_ id: String, _ due: String) throws -> DueTodo {
        let ann = try UserID("@ann:x.org")
        let state = ListModule.reduce(.init(title: "Home", mode: .todo, items: [.init(id: id, text: id, due: due)]), creator: ann, operations: [])
        return DueTodo(room: try RoomID("!r:x.org"), list: try EventID("$l"), listTitle: "Home", item: try #require(state.items.first), day: try #require(DueDay(wire: due)))
    }

    private func reminder(_ id: String, hours: Double) throws -> MessageReminder {
        MessageReminder(room: try RoomID("!r:x.org"), event: try EventID("$" + id), senderName: nil, preview: nil, fireAt: now.addingTimeInterval(hours * 3_600), createdAt: now)
    }

    private func ids(_ entries: [TodayAgenda.Entry]) -> [String] {
        entries.map { entry in
            switch entry {
            case .todo(let todo): todo.item.id
            case .reminder(let reminder): String(reminder.event.rawValue.dropFirst())
            }
        }
    }

    @Test("everything is under its day; a reminder that already rang today stays under Today")
    func days() throws {
        let agenda = TodayAgenda(
            todos: [try todo("far", "2027-01-10"), try todo("week", "2027-01-09"), try todo("late", "2026-12-30"), try todo("now", "2027-01-02")],
            reminders: [try reminder("tonight", hours: 7), try reminder("rang", hours: -3), try reminder("missed", hours: -13), try reminder("tomorrow", hours: 21), try reminder("month", hours: 700)],
            now: now, timeZone: .gmt)
        #expect(ids(agenda.overdue) == ["late", "missed"])
        #expect(ids(agenda.today) == ["now", "rang", "tonight"])
        #expect(ids(agenda.week) == ["tomorrow", "week"])
        #expect(ids(agenda.later) == ["month"], "a later to-do is on the To-dos page")
        #expect(agenda.dueCount == 5 && !agenda.isEmpty)
    }

    @Test("today is the person's own day")
    func zones() throws {
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))  // already 21:00; four hours on is tomorrow
        #expect(ids(TodayAgenda(todos: [], reminders: [try reminder("soon", hours: 4)], now: now, timeZone: tokyo).week) == ["soon"])
        #expect(ids(TodayAgenda(todos: [], reminders: [try reminder("soon", hours: 4)], now: now, timeZone: .gmt).today) == ["soon"])
        #expect(TodayAgenda(todos: [], reminders: [], now: now).isEmpty)
    }

    @Test("latestDueActivity ignores future fire times and returns nil when nothing is due")
    func latestDueActivity() throws {
        let room = try RoomID("!r:x.org")
        let futureFireCreatedEarlier = MessageReminder(
            room: room, event: try EventID("$future"), senderName: nil, preview: nil,
            fireAt: now.addingTimeInterval(3 * 3_600), createdAt: now.addingTimeInterval(-2 * 3_600),
        )
        let rangOneHourAgo = MessageReminder(
            room: room, event: try EventID("$past"), senderName: nil, preview: nil,
            fireAt: now.addingTimeInterval(-3_600), createdAt: now.addingTimeInterval(-5 * 3_600),
        )
        let nextWeek = MessageReminder(
            room: room, event: try EventID("$next"), senderName: nil, preview: nil,
            fireAt: now.addingTimeInterval(48 * 3_600), createdAt: now.addingTimeInterval(-60),
        )
        #expect(TodayAgenda(todos: [], reminders: [], now: now, timeZone: .gmt).latestDueActivity == nil)
        #expect(TodayAgenda(todos: [], reminders: [nextWeek], now: now, timeZone: .gmt).latestDueActivity == nil)
        #expect(
            TodayAgenda(todos: [], reminders: [futureFireCreatedEarlier], now: now, timeZone: .gmt).latestDueActivity
                == futureFireCreatedEarlier.createdAt,
        )
        #expect(
            TodayAgenda(todos: [], reminders: [futureFireCreatedEarlier, rangOneHourAgo], now: now, timeZone: .gmt).latestDueActivity
                == rangOneHourAgo.fireAt,
        )
        let todayTodo = try todo("dueToday", "2027-01-02")
        let expectedNineAM = try #require(DueDay(wire: "2027-01-02")?.time(DueTodo.reminderHour, in: .gmt))
        #expect(TodayAgenda(todos: [todayTodo], reminders: [], now: now, timeZone: .gmt).latestDueActivity == expectedNineAM)
    }
}
