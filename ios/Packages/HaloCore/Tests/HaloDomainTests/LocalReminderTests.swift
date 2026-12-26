import Foundation
import HaloDomain
import HaloFoundation
import Testing

@Suite("Reminders")
struct LocalReminderTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let hour: TimeInterval = 3_600

    private func reminder(_ key: String, kind: LocalReminder.Kind = .message, in delay: TimeInterval, expiresIn: TimeInterval? = nil) throws -> LocalReminder {
        LocalReminder(kind: kind, key: key, room: try RoomID("!r:x.org"), event: try EventID("$e"), fireAt: now.addingTimeInterval(delay),
                      expiresAt: expiresIn.map { now.addingTimeInterval($0) }, content: .message(sender: nil, preview: nil))
    }

    private func calendar(_ zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    private func date(_ text: String) throws -> Date { try Date(text, strategy: .iso8601) }

    // MARK: Times

    @Test("the offered times: an hour from now, 19:00 today while that is ahead, 9:00 tomorrow")
    func times() throws {
        let berlin = try calendar("Europe/Berlin")
        let noon = try date("2027-01-15T11:00:00Z")
        #expect(ReminderTime.inOneHour.date(after: noon, calendar: berlin) == (try date("2027-01-15T12:00:00Z")))
        #expect(ReminderTime.tonight.date(after: noon, calendar: berlin) == (try date("2027-01-15T18:00:00Z")))
        #expect(ReminderTime.tomorrowMorning.date(after: noon, calendar: berlin) == (try date("2027-01-16T08:00:00Z")))
        #expect(ReminderTime.tonight.date(after: try date("2027-01-15T18:00:00Z"), calendar: berlin) == nil, "at 19:00 it isn't offered")
    }

    @Test("tomorrow morning is 9:00 on the clock across both clock changes, and the next day also just after midnight")
    func clockChanges() throws {
        let berlin = try calendar("Europe/Berlin")
        #expect(ReminderTime.tomorrowMorning.date(after: try date("2027-03-27T12:00:00Z"), calendar: berlin) == (try date("2027-03-28T07:00:00Z")))
        #expect(ReminderTime.tomorrowMorning.date(after: try date("2027-10-30T12:00:00Z"), calendar: berlin) == (try date("2027-10-31T08:00:00Z")))
        #expect(ReminderTime.tomorrowMorning.date(after: try date("2027-01-14T23:30:00Z"), calendar: berlin) == (try date("2027-01-16T08:00:00Z")))
    }

    @Test("a reminder's time names a near day and otherwise shows the date")
    func text() throws {
        let berlin = try calendar("Europe/Berlin")
        let far = ReminderText.time(try date("2031-01-04T08:00:00Z"), calendar: berlin, locale: Locale(identifier: "en_US"))
        #expect(far.contains("Jan 4, 2031") && far.contains("9:00"))
        #if canImport(Darwin)  // Foundation on Linux has no relative dates; Halo only ships where it does
        #expect(ReminderText.time(Date(), calendar: berlin, locale: Locale(identifier: "en_US")).hasPrefix("Today"))
        #endif
    }

    // MARK: Planning

    @Test("late, expired and still shown ones aren't added; one just due is")
    func worthScheduling() throws {
        let kept = try reminder("$a", in: hour), justDue = try reminder("$b", in: -30)
        let changes = LocalReminderPlan.replace(
            .message, with: [kept, justDue, try reminder("$late", in: -61), try reminder("$expired", in: hour, expiresIn: 0), try reminder("$shown", in: -10)],
            account: "aa", pending: [], delivered: ["message-reminder:aa:$shown"], at: now)
        #expect(changes.add == [justDue, kept])
        #expect(changes.removeDelivered.isEmpty, "its reminder isn't finished")
    }

    @Test("what isn't wanted any more goes, shown or pending; other kinds, accounts and notifications stay")
    func removes() throws {
        func scheduled(_ id: String) -> LocalReminderPlan.Scheduled { .init(identifier: id, fireAt: now.addingTimeInterval(hour)) }
        let changes = LocalReminderPlan.replace(
            .message, with: [try reminder("$keep", in: hour)], account: "aa",
            pending: ["message-reminder:aa:$keep", "message-reminder:aa:$gone", "message-reminder:bb:$x", "card-expiry:aa:$c", "something-else"].map(scheduled),
            delivered: ["message-reminder:aa:$done", "message-reminder:bb:$y", "one.mbm.halo.message:1"], at: now)
        #expect(changes.removePending == ["message-reminder:aa:$gone"])
        #expect(changes.removeDelivered == ["message-reminder:aa:$done"])
    }

    @Test("over iOS's limit the soonest of every kind and account stay scheduled")
    func limit() throws {
        let cards = (0..<40).map { LocalReminderPlan.Scheduled(identifier: "card-expiry:bb:$\($0)", fireAt: now.addingTimeInterval(Double($0) * 2 * hour + hour)) }
        let messages = try (0..<40).map { try reminder("$m\($0)", in: Double($0) * 2 * hour + 2 * hour) }
        let changes = LocalReminderPlan.replace(.message, with: messages, account: "aa", pending: cards, delivered: [], at: now)
        #expect(changes.add.count == 30 && changes.add == Array(messages.prefix(30)))
        #expect(changes.removePending == cards.dropFirst(30).map(\.identifier))
    }

    @Test("identifiers are per account; ones from before several accounts belong to whoever replaces first (ADR-0031)")
    func accounts() throws {
        let card = try reminder("$root", kind: .card, in: hour)
        #expect(LocalReminderPlan.identifier(card, account: "aaaa") == "card-expiry:aaaa:$root")
        #expect(LocalReminderPlan.identifier(card, account: nil) == "card-expiry:$root")
        #expect(LocalReminderPlan.owns("card-expiry:aaaa:$x", account: "aaaa") && LocalReminderPlan.owns("card-expiry:$legacy", account: "aaaa"))
        #expect(!LocalReminderPlan.owns("card-expiry:bbbb:$x", account: "aaaa") && !LocalReminderPlan.owns("other:$x", account: nil))
        #expect(!LocalReminderPlan.owns("card-expiry:aaaa:$x", kind: .message, account: "aaaa"))
    }

    @Test("moving a reminder makes another notification, so one still shown doesn't swallow it")
    func moved() throws {
        let first = MessageReminder(room: try RoomID("!r:x.org"), event: try EventID("$e"), senderName: "Ann", preview: String(repeating: "a", count: 500),
                                    fireAt: now, createdAt: now)
        #expect(first.preview?.count == MessageReminder.maximumPreviewLength)
        #expect(first.local.identifier != first.moved(to: now.addingTimeInterval(hour)).local.identifier)
    }
}
