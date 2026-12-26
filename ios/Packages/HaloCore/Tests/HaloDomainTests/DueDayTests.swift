import Foundation
import HaloFoundation
import Testing
@testable import HaloDomain

@Suite("DueDay")
struct DueDayTests {
    private let english = Locale(identifier: "en_US")

    @Test("reads and writes the protocol's date; days that don't exist are nothing")
    func wire() throws {
        #expect(try #require(DueDay(wire: "2027-01-02")).wire == "2027-01-02")
        #expect(DueDay(wire: "2028-02-29") != nil)
        for text in ["2027-02-29", "2027-02-31", "2027-04-31", "0000-01-01", "2027-13-01", "2027--1-01", "tomorrow", ""] {
            #expect(DueDay(wire: text) == nil, "\(text)")
        }
    }

    @Test("a day is the one the person's clock shows, whatever the zone, and moves over month and year ends")
    func days() throws {
        let instant = Date(timeIntervalSince1970: 1_798_750_800)  // 2026-12-31T21:00Z
        #expect(DueDay(instant, timeZone: try #require(TimeZone(identifier: "America/New_York"))).wire == "2026-12-31")
        let tokyo = DueDay(instant, timeZone: try #require(TimeZone(identifier: "Asia/Tokyo")))
        #expect(tokyo.wire == "2027-01-01" && tokyo.adding(days: -1).wire == "2026-12-31" && tokyo.adding(days: 59).wire == "2027-03-01")
        #expect(tokyo.adding(days: -1) < tokyo)
    }

    @Test("9:00 is 9:00 on that day, also when the clocks change")
    func times() throws {
        let zone = try #require(TimeZone(identifier: "Europe/Berlin"))
        #expect(try #require(DueDay(wire: "2027-03-28")).time(9, in: zone) == Date(timeIntervalSince1970: 1_806_217_200))  // 07:00Z, summer time
        #expect(try #require(DueDay(wire: "2027-03-27")).time(9, in: zone) == Date(timeIntervalSince1970: 1_806_134_400))  // 08:00Z
    }

    @Test("titles say today, tomorrow, yesterday or the date, and overdue only while it is open")
    func titles() throws {
        let today = try #require(DueDay(wire: "2027-01-06"))
        #expect(today.title(today: today, isDone: false, locale: english) == "Today")
        #expect(today.adding(days: 1).title(today: today, isDone: false, locale: english) == "Tomorrow")
        #expect(today.adding(days: -1).title(today: today, isDone: false, locale: english) == "Overdue: Yesterday")
        #expect(today.adding(days: -1).title(today: today, isDone: true, locale: english) == "Yesterday")
        #expect(today.adding(days: 9).title(today: today, isDone: false, locale: english) == "Fri, Jan 15")
        #expect(try #require(DueDay(wire: "2026-12-20")).title(today: today, isDone: false, locale: english) == "Overdue: Dec 20, 2026")
    }
}

@Suite("Due to-dos")
struct DueTodoTests {
    private let ann = try! UserID("@ann:x.org")  // swiftlint:disable:this force_try
    private let bob = try! UserID("@bob:x.org")  // swiftlint:disable:this force_try

    private func entry(_ id: String, items: [ListModule.RootItem], closed: Bool = false) throws -> ListCollection.Entry {
        var state = ListModule.reduce(.init(title: id, mode: .todo, items: items), creator: ann, operations: [])
        state.isClosed = closed
        return ListCollection.Entry(room: try RoomID("!r:x.org"), id: try EventID("$" + id), object: .list(state), lastActivity: 1, steps: [], operations: [])
    }

    @Test("mine are the ones assigned to me and the unassigned ones I wrote, soonest first")
    func mine() throws {
        let entries = [
            try entry("trip", items: [
                .init(id: "later", text: "Pack", due: "2027-01-09"), .init(id: "bob", text: "Tickets", assignee: "@bob:x.org", due: "2027-01-01"),
                .init(id: "never", text: "Someday"), .init(id: "ghost", text: "Impossible", due: "2027-02-31"),
            ]),
            try entry("home", items: [.init(id: "soon", text: "Rent", assignee: "@ann:x.org", due: "2027-01-02")]),
            try entry("old", items: [.init(id: "closed", text: "Closed", due: "2027-01-01")], closed: true),
        ]
        #expect(ListCollection.dueTodos(entries, me: ann).map(\.item.id) == ["soon", "later"])
        #expect(ListCollection.dueTodos(entries, me: bob).map(\.item.id) == ["bob"], "Bob wrote none of the others")
    }

    @Test("the reminder is at 9:00 wherever the phone is, and another one when the day changes")
    func reminder() throws {
        let todo = try #require(ListCollection.dueTodos([try entry("home", items: [.init(id: "rent", text: "Rent", due: "2027-01-02")])], me: ann).first)
        let reminder = try #require(todo.reminder(timeZone: .gmt))
        #expect(reminder.identifier == "todo-due:$home/rent@2027-01-02" && reminder.event.rawValue == "$home")
        #expect(reminder.fireAt == Date(timeIntervalSince1970: 1_798_880_400) && reminder.followsTimeZone)
        #expect(reminder.expiresAt == Date(timeIntervalSince1970: 1_798_934_400))
        #expect(reminder.content == .todo(text: "Rent", list: "home"))
    }

    @Test("only the list's or the item's creator may set a due date, and nobody once the list is closed")
    func permission() throws {
        guard case .list(var state) = try entry("trip", items: [.init(id: "pack", text: "Pack")]).object else { Issue.record("no list"); return }
        let item = try #require(state.items.first)
        #expect(state.canSetDue(item, as: ann))
        #expect(!state.canSetDue(item, as: bob))
        #expect(!state.canSetDue(item, as: nil))
        let bobs = ListModule.Item(id: "bobs", text: "Tickets", creator: bob)
        #expect(state.canSetDue(bobs, as: bob))
        state.isClosed = true
        #expect(!state.canSetDue(item, as: ann))
    }
}
