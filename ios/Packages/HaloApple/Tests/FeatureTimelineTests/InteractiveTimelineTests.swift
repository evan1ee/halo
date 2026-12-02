import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

/// Dice and effects in the open room (M23-4, ADR-0028, ARCHITECTURE §7): cards instead of text, sending from the More tab, and
/// effects that play once and only for live arrivals.
@MainActor @Suite("Interactive timeline (M23-4)", .serialized)
struct InteractiveTimelineTests {
    let room = try! RoomID("!r:x.org")  // swiftlint:disable:this force_try
    let ann = try! UserID("@ann:x.org")  // swiftlint:disable:this force_try
    nonisolated static let now = Date(timeIntervalSince1970: 1_000_000)

    init() { TimelineInteractiveModel.resetHandledForTesting() }

    func effect(_ id: String, _ effect: EffectModule.Effect = .fireworks, secondsAgo: TimeInterval = 5) throws -> TimelineItem {
        let data = try JSONEncoder().encode(EffectModule.Root(effect: effect))
        return TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
            eventID: try EventID("$" + id), sender: ann, senderName: "Ann", timestamp: Self.now.addingTimeInterval(-secondsAgo), isOwn: false,
            kind: .text("🎆 sent fireworks", isEdited: false),
            interactive: InteractiveEnvelope(role: .root, kind: .effect, version: 1, op: nil, opID: nil, data: data, relatesTo: nil))))
    }

    func text(_ id: String, secondsAgo: TimeInterval = 5) throws -> TimelineItem {
        TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
            eventID: try EventID("$" + id), sender: ann, senderName: "Ann", timestamp: Self.now.addingTimeInterval(-secondsAgo), isOwn: false,
            kind: .text(id, isEdited: false))))
    }

    func open(_ port: FakeTimelinePort, until last: String) async -> TimelineViewModel {
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), now: { Self.now })
        await model.start()
        for _ in 0..<200_000 where model.lastRowID != last { await Task.yield() }
        return model
    }

    @Test("an effect plays once when it arrives live; not from the first load, older pages, or when it is over two minutes old")
    func effectsPlayOnlyLive() async throws {
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try effect("history"), try text("t1")], older: [[try effect("older", secondsAgo: 3)]])
        let model = await open(port, until: "t1")
        #expect(model.interactive.playing == nil, "an effect in the first load is history")

        await model.loadEarlier()
        for _ in 0..<200_000 { if case .live(let rows, false, _, _) = model.content, rows.contains(where: { $0.id == "older" }) { break }; await Task.yield() }
        #expect(model.interactive.playing == nil, "an older page is history too, however recent")

        try port.emit(.append([try effect("live", .celebration), try effect("stale", secondsAgo: 180)]), in: room)
        for _ in 0..<200_000 where model.lastRowID != "stale" { await Task.yield() }
        let playing = try #require(model.interactive.playing)
        #expect(playing.id.rawValue == "$live" && playing.effect == .celebration)
        model.interactive.finished(playing)
        #expect(model.interactive.playing == nil, "the stale one never queued")

        model.interactive.replay(id: playing.id, effect: playing.effect)
        #expect(model.interactive.playing == playing, "a tap on the card plays it again")
        await model.stop()

        let again = await open(port, until: "stale")
        #expect(again.interactive.playing == nil, "reopening the room doesn't replay")
        await again.stop()
    }

    @Test("dice and effect roots draw a card instead of their text")
    func cardsReplaceText() throws {
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room))
        let rows = model.buildRows([try effect("e"), try text("t")])
        #expect(rows[0].showsInteractiveCard && !rows[0].showsText)
        #expect(!rows[1].showsInteractiveCard && rows[1].showsText)
    }

    @Test("Roll and an effect send roots; a failure keeps its reason for the panel")
    func sending() async throws {
        let port = FakeTimelinePort()
        port.addRoom(room, items: [try text("t1")])
        let model = await open(port, until: "t1")
        #expect(await model.interactive.rollDice(count: 2, sides: 20))
        #expect(await model.interactive.sendEffect(.heart))
        #expect(await model.interactive.sendEffect(.celebration, text: "  Well done  "))
        let sent = port.sentInteractive(in: room)
        #expect(sent.map(\.role) == [.root, .root, .root])
        #expect(sent[2].body == "🎉 Well done", "a message replaces the default sentence, trimmed (M23-5)")
        #expect(sent[0].body.hasPrefix("🎲 rolled ") && sent[0].body.hasSuffix("(2 dice, d20)"))
        #expect(sent[1].body == "❤️ sent love")

        port.failNextInteractive(in: room, with: .network(retryable: true))
        #expect(await model.interactive.sendEffect(.fireworks) == false)
        #expect(model.interactive.sendError == "Can't reach the server. It wasn't sent.")
        #expect(await model.interactive.rollDice(count: 9, sides: 6) == false)
        #expect(model.interactive.sendError == "Roll 1 to 5 dice with 4 to 100 sides.")
        #expect(await model.interactive.sendEffect(.heart, text: String(repeating: "a", count: 201)) == false)
        #expect(model.interactive.sendError == "The text is too long (200 characters at most).")
        await model.stop()
    }
}
