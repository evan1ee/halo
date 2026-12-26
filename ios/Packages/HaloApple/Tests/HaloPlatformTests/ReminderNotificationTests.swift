import Foundation
import HaloDomain
import HaloFoundation
import Testing
import UserNotifications
@testable import HaloPlatform

@Suite("ReminderNotification")
struct ReminderNotificationTests {
    // A real clock: a calendar trigger has no next date in the past.
    private let now = Date()
    private let day: TimeInterval = 86_400

    private func reminder(_ content: LocalReminder.Content, kind: LocalReminder.Kind, in delay: TimeInterval, expiresIn: TimeInterval? = nil, floating: Bool = false) throws -> LocalReminder {
        LocalReminder(kind: kind, key: "$root", room: try RoomID("!r:x.org"), event: try EventID("$root"), fireAt: now.addingTimeInterval(delay),
                      expiresAt: expiresIn.map { now.addingTimeInterval($0) }, followsTimeZone: floating, content: content)
    }

    private func request(_ reminder: LocalReminder, hidden: Bool = false) -> UNNotificationRequest {
        ReminderNotification.request(for: reminder, account: "aaaa", hidesContent: hidden, at: now)
    }

    @Test("a card's notification names it, routes to its room, root and account, and fires at the time given")
    func card() throws {
        let tomorrow = request(try reminder(.card(title: "Breakfast in bed"), kind: .card, in: day, expiresIn: 2 * day))
        #expect(tomorrow.identifier == "card-expiry:aaaa:$root")
        #expect(tomorrow.content.title == "Card expiring" && tomorrow.content.body == "“Breakfast in bed” expires tomorrow")
        #expect(tomorrow.content.userInfo as? [String: String] == ["room_id": "!r:x.org", "event_id": "$root", "halo_account": "aaaa"])
        #expect(tomorrow.content.threadIdentifier.isEmpty, "the badge pass removes delivered notifications of threads")
        #expect(tomorrow.content.categoryIdentifier.isEmpty)
        let trigger = try #require(tomorrow.trigger as? UNCalendarNotificationTrigger)
        #expect(!trigger.repeats && trigger.nextTriggerDate().map { abs($0.timeIntervalSince(now.addingTimeInterval(day))) < 1.5 } == true)
        let soon = request(try reminder(.card(title: "Breakfast in bed"), kind: .card, in: 0, expiresIn: day / 2))
        #expect(soon.content.body == "“Breakfast in bed” expires soon")
    }

    @Test("a message's notification shows who said what and offers Done and one more hour; without its text it says so")
    func message() throws {
        let full = request(try reminder(.message(sender: "Ann", preview: "Call the plumber"), kind: .message, in: day))
        #expect(full.content.title == "Reminder" && full.content.body == "Ann: Call the plumber")
        #expect(full.content.categoryIdentifier == NotificationActions.reminderCategory)
        let empty = request(try reminder(.message(sender: nil, preview: nil), kind: .message, in: day))
        #expect(empty.content.body == "You asked to be reminded of a message.")
    }

    @Test("a to-do names its list unless that says the same")
    func todo() throws {
        #expect(request(try reminder(.todo(text: "Milk", list: "Groceries"), kind: .todo, in: day)).content.body == "Milk · Groceries")
        #expect(request(try reminder(.todo(text: "Milk", list: "Milk"), kind: .todo, in: day)).content.body == "Milk")
    }

    @Test("with App Lock on no reminder says what it is for, also one scheduled before")
    func appLock() throws {
        let all = [
            try reminder(.card(title: "Secret"), kind: .card, in: day, expiresIn: 2 * day), try reminder(.message(sender: "Secret", preview: "Secret"), kind: .message, in: day),
            try reminder(.todo(text: "Secret", list: "Secret"), kind: .todo, in: day),
        ]
        for reminder in all {
            for hidden in [request(reminder, hidden: true), ReminderNotification.withoutContent(request(reminder))] {
                #expect(hidden.content.title == "Halo" && hidden.content.body == "Reminder")
                #expect(hidden.identifier == request(reminder).identifier && hidden.trigger != nil)
                #expect(hidden.content.userInfo["event_id"] as? String == "$root", "a tap still opens it")
            }
        }
    }

    @Test("a reminder just due fires in a moment")
    func due() throws {
        let trigger = try #require(request(try reminder(.message(sender: nil, preview: nil), kind: .message, in: -30)).trigger as? UNCalendarNotificationTrigger)
        #expect(trigger.nextTriggerDate().map { $0 > now && $0 <= now.addingTimeInterval(3) } == true)
    }

    @Test("a chosen moment stays that moment in another time zone; a to-do's 9:00 moves with the phone")
    func timeZones() throws {
        let fixed = try #require(request(try reminder(.message(sender: nil, preview: nil), kind: .message, in: day)).trigger as? UNCalendarNotificationTrigger)
        #expect(fixed.dateComponents.timeZone != nil)
        let floating = try #require(request(try reminder(.todo(text: "a", list: "b"), kind: .todo, in: day, floating: true)).trigger as? UNCalendarNotificationTrigger)
        #expect(floating.dateComponents.timeZone == nil)
    }
}
