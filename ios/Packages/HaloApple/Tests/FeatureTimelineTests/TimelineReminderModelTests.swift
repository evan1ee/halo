import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@Suite("Remind me about a message")
@MainActor
struct TimelineReminderModelTests {
    /// 2027-01-15 12:00 in Berlin.
    private let noon = Date(timeIntervalSince1970: 1_800_010_800)
    private let coordinator = ReminderCoordinator(), store = FakeMessageReminders(), scheduler = FakeLocalReminders()

    private func model(alerts: Bool = true, thread: EventID? = nil, at time: Date? = nil) async throws -> TimelineReminderModel {
        await coordinator.attach(store: store, scheduler: scheduler)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        let now = time ?? noon
        let model = TimelineReminderModel(room: try RoomID("!r:x.org"), threadRoot: thread, calendar: calendar, now: { now })
        model.use(.init(coordinator: coordinator, requestAlerts: { alerts }, openSettings: {}))
        return model
    }

    private func row(_ event: String? = "$m", text: String = "Call the plumber", own: Bool = false) throws -> TimelineRow {
        TimelineRow(id: "1", style: own ? .ownMessage : .message, sender: own ? nil : "Ann", text: text, eventID: try event.map { try EventID($0) }, isOwn: own)
    }

    @Test("a reminder keeps who said what and the thread, is scheduled, and says when it is")
    func set() async throws {
        let thread = try EventID("$root"), model = try await model(thread: thread), row = try row(), date = noon.addingTimeInterval(3_600)
        #expect(model.reminder(for: row) == nil)
        await model.set(row, at: date)
        let kept = try #require(model.reminder(for: row))
        #expect(kept.senderName == "Ann" && kept.preview == "Call the plumber" && kept.threadRoot == thread && kept.fireAt == date)
        #expect(scheduler.latest(.message) == [kept.local] && kept.local.threadRoot == thread)
        if case .set = model.notice {} else { Issue.record("expected set, got \(String(describing: model.notice))") }
        await model.remove(row)
        #expect(model.reminder(for: row) == nil && model.notice == .removed)
    }

    @Test("with notifications off it is kept and says it can't alert")
    func alertsOff() async throws {
        let model = try await model(alerts: false), row = try row()
        await model.set(row, at: noon.addingTimeInterval(60))
        #expect(model.reminder(for: row) != nil)
        if case .setWithoutAlert = model.notice {} else { Issue.record("expected setWithoutAlert, got \(String(describing: model.notice))") }
    }

    @Test("a reminder that can't be saved says so and claims nothing")
    func failure() async throws {
        let model = try await model(), row = try row()
        store.fail(with: .storage(.unavailable))
        await model.set(row, at: noon.addingTimeInterval(60))
        if case .failed = model.notice {} else { Issue.record("expected failed, got \(String(describing: model.notice))") }
        #expect(model.reminder(for: row) == nil)
    }

    @Test("only sent messages can have one, and only while there is somewhere to keep it")
    func availability() async throws {
        let model = try await model()
        #expect(model.canRemind(try row()))
        #expect(model.canRemind(try row(own: true)))
        #expect(!model.canRemind(try row(nil)), "not sent yet")
        #expect(!model.canRemind(TimelineRow(id: "2", style: .placeholder, sender: "Ann", text: "Message deleted", eventID: try EventID("$d"), isOwn: false)))
        coordinator.detach()
        #expect(!model.canRemind(try row()))
    }

    @Test("Tonight isn't offered in the evening; the picker starts at the next full hour, or at the reminder's own time")
    func times() async throws {
        let day = try await model()
        #expect(day.times.map(\.time) == [.inOneHour, .tonight, .tomorrowMorning])
        #expect(day.suggestedDate(for: try row()) == noon.addingTimeInterval(3_600))
        await day.set(try row(), at: noon.addingTimeInterval(9_000))
        #expect(day.suggestedDate(for: try row()) == noon.addingTimeInterval(9_000))
        let evening = try await model(at: noon.addingTimeInterval(8 * 3_600))
        #expect(evening.times.map(\.time) == [.inOneHour, .tomorrowMorning])
    }

    @Test("a picked time that has passed becomes the earliest one allowed; a later one stays")
    func pickable() async throws {
        let model = try await model()
        #expect(model.pickable(noon.addingTimeInterval(-10_800)) == noon.addingTimeInterval(60))
        #expect(model.pickable(noon) == model.earliestDate)
        #expect(model.pickable(noon.addingTimeInterval(3_600)) == noon.addingTimeInterval(3_600))
    }

    @Test("a message deleted while its chat is open loses its text in the reminder")
    func deleted() async throws {
        let model = try await model(), row = try row()
        await model.set(row, at: noon.addingTimeInterval(60))
        model.noteDeleted(in: [TimelineItem(id: TimelineItemID("1"), content: .event(TimelineEvent(
            eventID: row.eventID, sender: try UserID("@ann:x.org"), senderName: "Ann", timestamp: noon, isOwn: false, kind: .redacted)))])
        while model.reminder(for: row)?.preview != nil { await Task.yield() }
        #expect(model.reminder(for: row)?.senderName == nil && model.reminder(for: row) != nil)
    }
}
