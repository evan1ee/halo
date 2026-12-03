import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import HaloPersistence

/// The card collection's recovery (ADR-0030 "Resync"): the real `SearchIndexStore`, the real `SearchIndexer` as the only writer and
/// `CardCoordinator`, over a fake server. Whatever the index missed (a sync gap made only of steps, a restart, a redaction while offline,
/// a second device), the collection ends where the room's own events say: the state the chat reduces from the same events.
@Suite("Card collection resync")
struct CardResyncTests {
    private final class Stage: Sendable {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("halo-card-resync-\(UUID().uuidString)")
        let cipher: FieldCipher
        init() throws { cipher = try FieldCipher(keyData: Data(repeating: 9, count: 32)) }
        func store(_ name: String = "a") -> SearchIndexStore {
            SearchIndexStore(directory: directory.appendingPathComponent(name), cipher: cipher, isReadable: { true }, now: { Date(timeIntervalSince1970: 9_000_000) })
        }
        deinit { try? FileManager.default.removeItem(at: directory) }
    }

    private let room: RoomID
    private let alice: UserID
    private let bob: UserID

    init() throws {
        room = try RoomID("!cards:x.org")
        alice = try UserID("@alice:x.org")
        bob = try UserID("@bob:x.org")
    }

    // MARK: Events as the server has them

    private func envelope(_ message: OutgoingInteractive) throws -> InteractiveEnvelope {
        var content: [String: Any] = ["msgtype": "m.text", "body": message.body]
        content[InteractiveCodec.contentKey] = try JSONSerialization.jsonObject(with: message.payload)
        if let root = message.relatesTo { content["m.relates_to"] = ["rel_type": "m.reference", "event_id": root.rawValue] }
        return try #require(InteractiveCodec.decode(type: "m.room.message", content: content))
    }

    private func entry(_ id: String, sender: UserID, at: Double, _ message: OutgoingInteractive) throws -> SearchIndexEntry {
        SearchIndexEntry(
            room: room, event: try EventID(id), sender: sender, senderName: nil, threadRoot: nil, timestamp: Date(timeIntervalSince1970: at),
            content: SearchableContent(kind: .message, body: message.body), interactive: try envelope(message))
    }

    private func root(_ id: String = "$card") throws -> SearchIndexEntry {
        let card = CardModule.Root(
            cardID: "6f1c2a9e-3b0d-4c55-9f0e-1d2b7a8c4e11", template: "custom", category: .gift, title: "Breakfast in bed", description: nil,
            art: .init(template: "sunrise"), recipient: bob, expiresAt: nil)
        return try entry(id, sender: alice, at: 1000, try CardModule.outgoingRoot(card, recipientName: "Bob"))
    }

    private func step(_ id: String, _ op: CardModule.Op, by sender: UserID, at: Double, root: String = "$card") throws -> SearchIndexEntry {
        let message = try CardModule.outgoingOperation(
            op, title: "Breakfast in bed", note: nil, counterpart: sender == alice ? bob : alice, rootEvent: try EventID(root), opID: "op-\(id)")
        return try entry(id, sender: sender, at: at, message)
    }

    /// Root, accept, redeem, fulfil: what the room holds.
    private func lifecycle() throws -> [SearchIndexEntry] {
        [try root(), try step("$accept", .accept, by: bob, at: 1001), try step("$redeem", .redeem, by: bob, at: 1002), try step("$fulfil", .fulfill, by: alice, at: 1003)]
    }

    /// What the chat shows: `CardModule` over the room's own events.
    private func chatState(_ entries: [SearchIndexEntry]) throws -> CardModule.State {
        let events = entries.compactMap { entry in
            entry.interactive.map { InteractiveEvent(eventID: entry.event, sender: entry.sender, timestamp: Int64(entry.timestamp.timeIntervalSince1970 * 1000), envelope: $0) }
        }
        let root = try #require(events.first)
        return try #require(CardModule.state(of: root, in: events))
    }

    private func device(_ store: SearchIndexStore, _ server: FakeMessageIndexSource) -> (SearchIndexer, CardCoordinator) {
        let indexer = SearchIndexer(
            index: store, source: server, rooms: { [room] in [room] }, conditions: { SearchIndexPolicy.Conditions() }, sleep: { _ in })
        return (indexer, CardCoordinator(sender: FakeInteractiveSendPort(), index: store, repairer: indexer))
    }

    private func live(_ entries: [SearchIndexEntry]) -> [SearchIndexOperation] { [.live(entries.map { .message($0) })] }

    private func only(_ coordinator: CardCoordinator, as user: UserID) async throws -> CollectedCard {
        let cards = try await coordinator.collection(for: user)
        try #require(cards.count == 1)
        return cards[0]
    }

    // MARK: Tests

    @Test("a sync gap made only of steps: the collection is stale, a resync reads the missing steps and matches the chat")
    func gapOfSteps() async throws {
        let stage = try Stage(), store = stage.store(), server = FakeMessageIndexSource()
        let events = try lifecycle()
        server.add(events, to: room)
        try await store.apply(live(Array(events.prefix(2))))  // sync delivered the root and the accept; the rest came in a gap
        let (_, coordinator) = device(store, server)
        #expect(try await only(coordinator, as: bob).state.phase == .accepted)

        let cards = try await coordinator.collection(for: bob)
        #expect(await coordinator.resync(cards))
        let repaired = try await only(coordinator, as: bob)
        let chat = try chatState(events)
        #expect(repaired.state == chat)
        #expect(repaired.state.phase == .fulfilled && repaired.state.history.map(\.op) == [.accept, .redeem, .fulfill])
        #expect(server.reads.map(\.from.rawValue).sorted() == ["$fulfil", "$redeem"], "only the missing steps are read")

        // In line now: no second request within the interval, a forced one changes nothing.
        let calls = server.referenceCalls.count
        #expect(await coordinator.resync([repaired]) == false)
        #expect(server.referenceCalls.count == calls)
        #expect(await coordinator.resync([repaired], force: true) == false)
        #expect(server.referenceCalls.count == calls + 1)
    }

    @Test("after a restart the collection reads the same rows; a new resync finds nothing to repair; repeated repairs never duplicate rows")
    func restartAndDuplicates() async throws {
        let stage = try Stage(), server = FakeMessageIndexSource()
        let events = try lifecycle()
        server.add(events, to: room)
        do {
            let store = stage.store()
            try await store.apply(live([events[0]]))
            let (indexer, coordinator) = device(store, server)
            _ = try await coordinator.collection(for: bob)
            #expect(await coordinator.resync(try await coordinator.collection(for: bob)))
            // The live lane delivers the same steps late, and a repair runs again with an old picture: still one row each.
            try await store.apply(live(Array(events.dropFirst())))
            _ = try await indexer.repair([CardResyncRequest(room: room, root: events[0].event, indexedSteps: [])])
            #expect(try await store.card(room: room, root: events[0].event)?.operations.count == 3)
        }
        let reopened = stage.store()
        let (_, coordinator) = device(reopened, server)
        let card = try await only(coordinator, as: alice)
        let chat = try chatState(events)
        #expect(card.state == chat)
        let reads = server.reads.count
        #expect(await coordinator.resync([card]) == false)
        #expect(server.reads.count == reads, "nothing missing: nothing read")
    }

    @Test("a redaction missed while offline: the server no longer relates the step; once a recheck says it is gone the row goes")
    func missedRedaction() async throws {
        let stage = try Stage(), store = stage.store(), server = FakeMessageIndexSource()
        let events = try lifecycle()
        server.add(events, to: room)
        try await store.apply(live(events))
        server.remove(events[3].event, from: room)
        server.set(.gone, for: events[3].event)
        let (_, coordinator) = device(store, server)
        let stale = try await only(coordinator, as: bob)
        #expect(stale.state.phase == .fulfilled)
        #expect(await coordinator.resync([stale]))
        let repaired = try await only(coordinator, as: bob)
        let chat = try chatState(Array(events.prefix(3)))
        #expect(repaired.state.phase == .redeemed && repaired.state == chat)
    }

    @Test("offline: nothing changes and the card isn't marked as checked, so the next load tries again; undecryptable steps wait for a key")
    func offlineAndKeys() async throws {
        let stage = try Stage(), store = stage.store(), server = FakeMessageIndexSource()
        let events = try lifecycle()
        server.add([events[0], events[1]], to: room)
        server.add([events[2], events[3]], to: room, readable: false)
        try await store.apply(live([events[0]]))
        let (_, coordinator) = device(store, server)

        server.fail(room, with: .network(retryable: true))
        #expect(await coordinator.resync(try await coordinator.collection(for: bob)) == false)
        #expect(try await only(coordinator, as: bob).state.phase == .issued)

        server.fail(room, with: nil)
        #expect(await coordinator.resync(try await coordinator.collection(for: bob)), "not throttled after a failure")
        #expect(try await only(coordinator, as: bob).state.phase == .accepted, "the steps without a key wait")

        server.makeReadable(room)
        #expect(await coordinator.resync(try await coordinator.collection(for: bob), force: true))
        let chat = try chatState(events)
        #expect(try await only(coordinator, as: bob).state == chat)
    }

    @Test("two devices of one account that missed different steps converge on the chat's state")
    func twoDevices() async throws {
        let stage = try Stage(), server = FakeMessageIndexSource()
        var events = try lifecycle()
        events.append(try step("$confirm", .confirm, by: bob, at: 1004))
        server.add(events, to: room)
        let phone = stage.store("phone"), tablet = stage.store("tablet")
        try await phone.apply(live([events[0], events[1], events[4]]))  // missed redeem and fulfil: the confirm alone doesn't apply
        try await tablet.apply(live([events[0], events[2], events[3]]))  // missed accept: redeem and fulfil don't apply
        let (_, onPhone) = device(phone, server), (_, onTablet) = device(tablet, server)
        let before = (try await only(onPhone, as: bob).state.phase, try await only(onTablet, as: bob).state.phase)
        #expect(before == (.accepted, .issued))

        #expect(await onPhone.resync(try await onPhone.collection(for: bob)))
        _ = await onTablet.resync(try await onTablet.collection(for: bob))
        let chat = try chatState(events)
        #expect(chat.phase == .completed)
        #expect(try await only(onPhone, as: bob).state == chat)
        #expect(try await only(onTablet, as: bob).state == chat)
    }

    @Test("load time: 1,000 cards with four steps each come back reduced, page by page, well under a second")
    func loadTime() async throws {
        let stage = try Stage(), store = stage.store(), server = FakeMessageIndexSource()
        var entries: [SearchIndexEntry] = []
        for number in 0..<1_000 {
            let id = "$c\(number)", at = Double(1_000 + number * 10)
            entries.append(try entry(id, sender: alice, at: at, try CardModule.outgoingRoot(
                CardModule.Root(cardID: "6f1c2a9e-3b0d-4c55-9f0e-1d2b7a8c4e11", template: "custom", category: .gift, title: "Card \(number)",
                                description: nil, art: .init(template: "sunrise"), recipient: bob, expiresAt: nil), recipientName: "Bob")))
            entries += [try step("$a\(number)", .accept, by: bob, at: at + 1, root: id), try step("$r\(number)", .redeem, by: bob, at: at + 2, root: id),
                        try step("$f\(number)", .fulfill, by: alice, at: at + 3, root: id), try step("$k\(number)", .confirm, by: bob, at: at + 4, root: id)]
        }
        try await store.apply(live(entries))
        let (_, coordinator) = device(store, server)
        let clock = ContinuousClock(), began = clock.now
        let cards = try await coordinator.collection(for: bob)
        let took = clock.now - began
        #expect(cards.count == 1_000 && cards.allSatisfy { $0.state.phase == .completed })
        #expect(took < .seconds(1), "took \(took)")
        print("card collection: 1000 cards in \(took)")
    }
}
