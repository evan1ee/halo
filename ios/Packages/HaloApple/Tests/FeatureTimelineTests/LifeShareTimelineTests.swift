import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

/// LifeShare messages in the open room (ADR-0029, LIFESHARE §3.8): cards instead of text, "Updated" for older revisions,
/// the body for malformed ones — with grouping, reactions and replies untouched.
@MainActor @Suite("LifeShare timeline")
struct LifeShareTimelineTests {
    let room = try! RoomID("!r:x.org")  // swiftlint:disable:this force_try
    let ann = try! UserID("@ann:x.org")  // swiftlint:disable:this force_try
    let bob = try! UserID("@bob:x.org")  // swiftlint:disable:this force_try
    static let now = Date(timeIntervalSince1970: 1_796_270_000)
    static let day = LocalDay(year: 2026, month: 12, day: 3)!  // swiftlint:disable:this force_unwrapping

    static func sleep(revision: Int, minutes: Int = 420) -> LifeSnapshot {
        let end = now.addingTimeInterval(-3_600)
        return LifeSnapshot(id: .day(.sleep, day), revision: revision, createdAt: now, timeZoneID: "Asia/Singapore", day: day,
                            payload: .sleep(SleepSummary(start: end.addingTimeInterval(-Double(minutes) * 60), end: end, asleepMinutes: minutes)))
    }

    func item(_ id: String, from sender: UserID, life: LifeTimelineContent?, body: String = "😴 Slept 7h", secondsAgo: TimeInterval = 60,
              reactions: [ReactionSummary] = [], origin: EventOrigin = .proven) throws -> TimelineItem {
        TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
            eventID: try EventID("$" + id), sender: sender, senderName: sender.rawValue, timestamp: Self.now.addingTimeInterval(-secondsAgo),
            isOwn: false, kind: .text(body, isEdited: false), reactions: reactions, eventType: "m.room.message", life: life, origin: origin)))
    }

    @Test("A LifeShare message draws its card; its text stays the readable fallback")
    func cardReplacesText() throws {
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room))
        let rows = model.buildRows([
            try item("a", from: ann, life: .snapshot(Self.sleep(revision: 1)), reactions: [ReactionSummary(key: "❤️", count: 2, reactedByMe: true)]),
            try item("b", from: ann, life: nil, body: "plain"),
        ])
        #expect(rows[0].life != nil && !rows[0].showsText && rows[0].text == "😴 Slept 7h")
        #expect(rows[0].reactions.count == 1, "reactions stay on the card's row")
        #expect(rows[1].life == nil && rows[1].showsText)
        #expect(rows[1].continuesRun, "a card groups with the sender's next message like any message")
    }

    @Test("An older revision says Updated; other senders' snapshots are separate")
    func revisions() throws {
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room))
        let rows = model.buildRows([
            try item("a", from: ann, life: .snapshot(Self.sleep(revision: 1)), secondsAgo: 600),
            try item("b", from: bob, life: .snapshot(Self.sleep(revision: 1)), secondsAgo: 500),
            try item("c", from: ann, life: .snapshot(Self.sleep(revision: 2, minutes: 450)), secondsAgo: 60),
        ])
        #expect(rows.map(\.lifeSuperseded) == [true, false, false])
    }

    @Test("A snapshot nobody can tell the sender of is only text, and makes no real one look outdated")
    func unproven() throws {
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room))
        let rows = model.buildRows([
            try item("a", from: ann, life: .snapshot(Self.sleep(revision: 1)), secondsAgo: 600),
            try item("b", from: ann, life: .snapshot(Self.sleep(revision: 2, minutes: 60)), secondsAgo: 60, origin: .unproven),
        ])
        #expect(rows.map(\.lifeSuperseded) == [false, false])
        #expect(rows.map(\.isUnproven) == [false, true])
        #expect(rows[0].showsLifeCard && !rows[1].showsLifeCard && rows[1].showsText)
    }

    @Test("A newer schema shows the body with the card's update hint; a malformed one is plain text")
    func versions() throws {
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room))
        let rows = model.buildRows([try item("a", from: ann, life: .newerVersion), try item("b", from: ann, life: nil)])
        #expect(rows[0].life == .newerVersion && rows[0].showsText && !rows[0].showsLifeCard)
        #expect(rows[1].showsText)
    }

    @Test("An own LifeShare card can't be edited; snapshots are immutable")
    func notEditable() throws {
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room))
        let own = TimelineItem(id: TimelineItemID("o"), content: .event(TimelineEvent(
            eventID: try EventID("$o"), sender: ann, senderName: "Ann", timestamp: Self.now, isOwn: true,
            kind: .text("😴 Slept 7h", isEdited: false), life: .snapshot(Self.sleep(revision: 1)))))
        let plain = TimelineItem(id: TimelineItemID("p"), content: .event(TimelineEvent(
            eventID: try EventID("$p"), sender: ann, senderName: "Ann", timestamp: Self.now, isOwn: true, kind: .text("hi", isEdited: false))))
        let rows = model.buildRows([own, plain])
        #expect(!rows[0].canEdit && rows[1].canEdit)
    }
}
