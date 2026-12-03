import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import FeatureTimeline

/// Halo Cards in the open room (ADR-0030, CARDS FR-C4): the root is a card, each step a compact chip, and a step sent from the
/// card is "sending" until the room delivers it.
@MainActor @Suite("Cards in the timeline (M25)", .serialized)
struct CardTimelineTests {
    let room = CardFixtures.room, alice = CardFixtures.alice, bob = CardFixtures.bob

    func item(_ event: InteractiveEvent, body: String, own: Bool = false) -> TimelineItem {
        TimelineItem(id: TimelineItemID(event.eventID.rawValue), content: .event(TimelineEvent(
            eventID: event.eventID, sender: event.sender, senderName: event.sender == alice ? "Alex" : "Sam",
            timestamp: Date(timeIntervalSince1970: Double(event.timestamp) / 1000), isOwn: own,
            kind: .text(body, isEdited: false), interactive: event.envelope)))
    }

    func open(_ port: FakeTimelinePort, until last: String) async -> TimelineViewModel {
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), now: { Date(timeIntervalSince1970: 1_000) })
        await model.start()
        for _ in 0..<200_000 where model.lastRowID != last { await Task.yield() }
        return model
    }

    func rows(_ model: TimelineViewModel) -> [TimelineRow] {
        if case .live(let rows, _, _, _) = model.content { rows } else { [] }
    }

    @Test("the root draws as a card with the steps applied; a step is a chip that keeps its row but shows no bubble text")
    func rootAndSteps() async throws {
        let root = try CardFixtures.root(id: "$card", at: 500_000)
        let accept = try CardFixtures.step(.accept, on: root, by: bob, at: 600_000, opID: "op-accept-1")
        let redeem = try CardFixtures.step(.redeem, on: root, by: bob, at: 700_000, opID: "op-redeem-1", note: "Saturday morning?")
        let port = FakeTimelinePort()
        port.addRoom(room, items: [item(root, body: "🎁 A card for Sam: Breakfast in bed"), item(accept, body: "✅ accepted"), item(redeem, body: "🎟️ would like to use")])
        let model = await open(port, until: redeem.eventID.rawValue)
        let all = rows(model)
        let card = try #require(all.first { $0.eventID == root.eventID })
        guard case .card(let state)? = card.interactive else { Issue.record("expected a card"); return }
        #expect(state.phase == .redeemed && card.showsInteractiveCard && !card.showsText && card.cardStep == nil)

        let steps = all.compactMap(\.cardStep)
        #expect(steps.map(\.op) == [.accept, .redeem])
        #expect(steps.allSatisfy { $0.root == root.eventID && $0.cardTitle == "Breakfast in bed" && $0.actor == bob })
        #expect(steps.last?.note == "Saturday morning?")
        #expect(steps.filter(\.isApplied).count == steps.count)
        let stepRow = try #require(all.first { $0.eventID == accept.eventID })
        #expect(!stepRow.showsText && !stepRow.showsInteractiveCard, "the chip replaces the bubble")
        await model.stop()
    }

    @Test("a step the rules didn't apply (the issuer redeeming her own card, a third member accepting) is marked not applied")
    func forgedStepsAreMarked() async throws {
        let root = try CardFixtures.root(id: "$card", at: 500_000)
        let forged = try CardFixtures.step(.accept, on: root, by: alice, at: 550_000, opID: "op-forged")
        let stranger = try CardFixtures.step(.accept, on: root, by: try UserID("@carol:x.org"), at: 560_000, opID: "op-stranger")
        let accept = try CardFixtures.step(.accept, on: root, by: bob, at: 600_000, opID: "op-accept-1")
        let port = FakeTimelinePort()
        port.addRoom(room, items: [item(root, body: "🎁"), item(forged, body: "✅"), item(stranger, body: "✅"), item(accept, body: "✅")])
        let model = await open(port, until: accept.eventID.rawValue)
        let all = rows(model)
        let applied = Dictionary(uniqueKeysWithValues: all.compactMap { row in row.cardStep.map { (row.eventID, $0.isApplied) } })
        #expect(applied == [forged.eventID: false, stranger.eventID: false, accept.eventID: true])
        await model.stop()
    }

    @Test("a step from another kind of notify-update, or a plain message, is no card step")
    func otherMessagesStayText() async throws {
        let plain = TimelineItem(id: TimelineItemID("plain"), content: .event(TimelineEvent(
            eventID: try EventID("$plain"), sender: alice, senderName: "Alex", timestamp: Date(timeIntervalSince1970: 400), isOwn: false,
            kind: .text("hello", isEdited: false))))
        let port = FakeTimelinePort()
        port.addRoom(room, items: [plain])
        let model = await open(port, until: "plain")
        let row = try #require(rows(model).first)
        #expect(row.cardStep == nil && row.showsText && !row.showsInteractiveCard)
        await model.stop()
    }

    @Test("a step sent from the card is sending until the room delivers it, then the card is the room's")
    func stepProgress() async throws {
        let sender = FakeInteractiveSendPort(), index = FakeCardIndex()
        let coordinator = CardCoordinator(sender: sender, index: index, makeOpID: { "op-000001" }, now: { Date(timeIntervalSince1970: 1_000) })
        let model = TimelineCardModel()
        model.coordinator = coordinator
        model.me = bob
        model.attach(room: room)
        #expect(model.canSend)

        let root = try CardFixtures.root(id: "$card", at: 500_000)
        let state = try CardFixtures.state(root: root)
        await model.perform(.accept, note: nil, on: state)
        let sent = try #require(sender.sent(in: room).first)
        #expect(sent.relatesTo == root.eventID && sent.mentions == [alice])
        #expect(model.progress[root.eventID] == .sending(.accept) && model.hasPendingSteps)

        // The timeline's next snapshot contains the step (its local echo), with the same op_id.
        let echo = InteractiveEvent(eventID: try EventID("$echo"), sender: bob, timestamp: 600_000, envelope: try CardFixtures.envelope(of: sent))
        model.reconcile([echo])
        for _ in 0..<200_000 where model.hasPendingSteps { await Task.yield() }
        #expect(model.progress.isEmpty)
    }

    @Test("a failed step shows its error; Retry sends it again; a step the card doesn't allow isn't sent")
    func stepFailure() async throws {
        let sender = FakeInteractiveSendPort()
        let coordinator = CardCoordinator(sender: sender, index: FakeCardIndex(), now: { Date(timeIntervalSince1970: 1_000) })
        let model = TimelineCardModel()
        model.coordinator = coordinator
        model.me = bob
        model.attach(room: room)
        let state = try CardFixtures.state()
        sender.failNextSend(with: .network(retryable: true))
        await model.perform(.accept, note: nil, on: state)
        if case .failed(.accept, let message)? = model.progress[state.rootEventID] { #expect(!message.isEmpty) } else { Issue.record("expected failed") }
        await model.retry(state.rootEventID)
        #expect(sender.sent(in: room).count == 1 && model.progress[state.rootEventID] == .sending(.accept))

        let other = try CardFixtures.state(root: try CardFixtures.root(id: "$other"))
        await model.perform(.redeem, note: nil, on: other)
        if case .failed(.redeem, _)? = model.progress[other.rootEventID] {} else { Issue.record("expected the refusal to show") }
        #expect(sender.sent(in: room).count == 1)
    }

    @Test("without a coordinator (signed out) the card shows no buttons that could send")
    func noCoordinator() {
        let model = TimelineCardModel()
        #expect(!model.canSend)
    }
}
