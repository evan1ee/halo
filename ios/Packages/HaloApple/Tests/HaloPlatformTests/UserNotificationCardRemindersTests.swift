import Foundation
import HaloDomain
import HaloFoundation
import Testing
import UserNotifications
@testable import HaloPlatform

@Suite("UserNotificationCardReminders")
struct UserNotificationCardRemindersTests {
    // A real clock: a calendar trigger has no next date in the past.
    private let now = Date()
    private let day: TimeInterval = 86_400

    private func reminder(_ root: String, fireIn: TimeInterval, expiresIn: TimeInterval, title: String = "Breakfast in bed") throws -> CardReminderRequest {
        CardReminderRequest(
            identifier: "card-expiry:" + root, room: try RoomID("!r:x.org"), title: title, fireAt: now.addingTimeInterval(fireIn), expiresAt: now.addingTimeInterval(expiresIn))
    }

    @Test("reminders in the past by more than a minute, expired cards, other identifiers and repeats aren't scheduled")
    func schedulable() throws {
        let kept = try reminder("$a", fireIn: day, expiresIn: 2 * day)
        let justDue = try reminder("$b", fireIn: -30, expiresIn: day)
        let late = try reminder("$c", fireIn: -61, expiresIn: day)
        let expired = try reminder("$d", fireIn: -day, expiresIn: -1)
        let foreign = CardReminderRequest(identifier: "other:$e", room: try RoomID("!r:x.org"), title: "t", fireAt: now.addingTimeInterval(60), expiresAt: now.addingTimeInterval(day))
        let result = UserNotificationCardReminders.schedulable([kept, justDue, late, expired, foreign, kept], at: now)
        #expect(result == [kept, justDue])
    }

    @Test("only this port's pending reminders that aren't wanted any more are removed")
    func stale() throws {
        let wanted = [try reminder("$keep", fireIn: day, expiresIn: 2 * day)]
        let stale = UserNotificationCardReminders.staleIdentifiers(
            pending: ["card-expiry:$keep", "card-expiry:$gone", "one.mbm.halo.message:1"], wanted: wanted)
        #expect(stale == ["card-expiry:$gone"])
    }

    @Test("the notification names the card, routes to its room and root, and fires at the time given")
    func content() throws {
        let tomorrow = try reminder("$root", fireIn: day, expiresIn: 2 * day)
        let request = UserNotificationCardReminders.request(for: tomorrow, at: now)
        #expect(request.identifier == "card-expiry:$root")
        #expect(request.content.title == "Card expiring" && request.content.body == "“Breakfast in bed” expires tomorrow")
        #expect(request.content.userInfo as? [String: String] == ["room_id": "!r:x.org", "event_id": "$root"])
        #expect(request.content.threadIdentifier.isEmpty, "the badge pass removes delivered notifications of threads")
        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(!trigger.repeats && trigger.nextTriggerDate().map { abs($0.timeIntervalSince(now.addingTimeInterval(day))) < 1.5 } == true)
        let soon = UserNotificationCardReminders.request(for: try reminder("$s", fireIn: 0, expiresIn: day / 2), at: now)
        #expect(soon.content.body == "“Breakfast in bed” expires soon")
        let due = UserNotificationCardReminders.request(for: try reminder("$d", fireIn: -30, expiresIn: day / 2), at: now)
        let dueTrigger = try #require(due.trigger as? UNCalendarNotificationTrigger)
        #expect(dueTrigger.nextTriggerDate().map { $0 > now && $0 <= now.addingTimeInterval(3) } == true, "a reminder just due fires in a moment")
    }
}

@Suite("UserNotificationCardReminders with several accounts (ADR-0031)")
struct CardRemindersPerAccountTests {
    @Test("each account schedules under its own identifiers and replaces only its own and those from before several accounts")
    func scoped() throws {
        #expect(UserNotificationCardReminders.scheduledIdentifier("card-expiry:$root", account: "aaaa") == "card-expiry:aaaa:$root")
        #expect(UserNotificationCardReminders.scheduledIdentifier("card-expiry:$root", account: nil) == "card-expiry:$root")
        #expect(UserNotificationCardReminders.owns("card-expiry:aaaa:$x", account: "aaaa"))
        #expect(UserNotificationCardReminders.owns("card-expiry:$legacy", account: "aaaa"))
        #expect(!UserNotificationCardReminders.owns("card-expiry:bbbb:$x", account: "aaaa"))
        #expect(!UserNotificationCardReminders.owns("other:$x", account: "aaaa"))
        let reminder = CardReminderRequest(
            identifier: "card-expiry:$root", room: try RoomID("!r:x.org"), title: "T", fireAt: Date().addingTimeInterval(3600),
            expiresAt: Date().addingTimeInterval(7200))
        let request = UserNotificationCardReminders.request(for: reminder, at: Date(), account: "aaaa")
        #expect(request.identifier == "card-expiry:aaaa:$root")
        #expect(request.content.userInfo["event_id"] as? String == "$root")
        #expect(request.content.userInfo["halo_account"] as? String == "aaaa")
    }
}
