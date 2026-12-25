import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

/// The shared rules are pinned by the "origin" cases of docs/conformance; here is what only this client has.
@Suite("Event origin")
struct EventOriginTests {
    typealias C = CardFixtures

    @Test("The origin now", arguments: [
        (EventOrigin.proven, false, true, EventOrigin.proven), (.proven, true, true, .unproven),
        (.clear, false, false, .clear), (.clear, true, false, .clear),
        (.clear, false, true, .unproven),  // the room was encrypted later: the homeserver could have dated it back
        (.unproven, false, true, .unproven), (.unproven, false, false, .unproven),
    ])
    func judged(origin: EventOrigin, changed: Bool, encrypted: Bool, expected: EventOrigin) {
        #expect(origin.judged(senderChanged: changed, roomIsEncrypted: encrypted) == expected)
    }

    @Test("A card of someone whose identity changed leaves the collection until the change is accepted")
    func collectionFollowsIdentities() async throws {
        let index = FakeCardIndex(), identities = FakeIdentityChanges()
        let root = try C.root()
        index.add(root, in: C.room)
        index.add(try C.step(.accept, on: root, by: C.bob, at: 600_000, opID: "op-accept-1"), in: C.room)
        let proven = ProvenCardIndex(index, identities: identities) { _ in true }
        #expect(try await proven.card(room: C.room, root: root.eventID)?.card?.state.phase == .accepted)

        identities.set(changed: [C.bob])
        #expect(try await proven.card(room: C.room, root: root.eventID)?.card?.state.phase == .issued)
        identities.set(changed: [C.alice])
        #expect(try await proven.cards(involving: C.bob, after: nil, limit: 10).compactMap(\.card).isEmpty)
        identities.set()
        #expect(try await proven.cards(involving: C.bob, after: nil, limit: 10).compactMap(\.card).count == 1)

        identities.set(isUnavailable: true)
        await #expect(throws: HaloError.storage(.unavailable)) { try await proven.cards(involving: C.bob, after: nil, limit: 10) }
    }

    @Test("A room that isn't encrypted asks about nobody's identity, until it is encrypted")
    func clearRoom() async throws {
        let index = FakeCardIndex(), identities = FakeIdentityChanges()
        identities.set(changed: [C.alice], isUnavailable: true)
        index.add(try C.root().with(origin: .clear), in: C.room)
        let clear = ProvenCardIndex(index, identities: identities) { _ in false }
        #expect(try await clear.cards(involving: C.bob, after: nil, limit: 10).compactMap(\.card).count == 1)
        identities.set()
        let encrypted = ProvenCardIndex(index, identities: identities) { _ in true }
        #expect(try await encrypted.cards(involving: C.bob, after: nil, limit: 10).compactMap(\.card).isEmpty)
    }

    @Test("Doubtful steps are asked for again by a resync, and don't make a list look recently changed")
    func resync() async throws {
        let list = try ListModule.outgoingRoot(.init(title: "Groceries", mode: .todo, items: [.init(id: "milk", text: "Milk")]))
        let root = InteractiveEvent(eventID: try EventID("$list"), sender: C.alice, timestamp: 1_000, envelope: try C.envelope(of: list))
        guard case .list(let state)? = InteractiveTimelineState([root])[root.eventID], let milk = state.items.first else { Issue.record("no list"); return }
        func tick(_ id: String, _ time: Int64, _ origin: EventOrigin) throws -> InteractiveEvent {
            let message = try ListModule.outgoingAssignment(item: milk, to: C.bob, assigneeName: "Bob",
                                                            root: root.eventID, opID: id)
            return InteractiveEvent(eventID: try EventID("$" + id), sender: C.bob, timestamp: time, envelope: try C.envelope(of: message), origin: origin)
        }
        let events = IndexedCardEvents(room: C.room, root: root, operations: [try tick("real-0001", 2_000, .proven), try tick("other-001", 9_000, .unproven)])
        let entry = try #require(ListCollection.entries([events]).first)
        #expect(entry.lastActivity == 2_000)
        #expect(entry.steps == [try EventID("$real-0001")])
        #expect(ListCollection.entries([IndexedCardEvents(room: C.room, root: root.with(origin: .unproven), operations: [])]).isEmpty)
    }

    @Test("Only what others act on needs a verified device, and only in an encrypted room")
    func sending() async throws {
        let card = try CardModule.outgoingRoot(try #require(CardModule.decodeRoot(try C.root().envelope)), recipientName: "Bob")
        #expect(card.needsProof)
        #expect(!(try DiceModule.outgoing(DiceModule.Roll(sides: 6, values: [3]))).needsProof)
        let identities = FakeIdentityChanges()
        try await identities.requireProof(roomIsEncrypted: true)
        identities.set(isVerified: false)
        try await identities.requireProof(roomIsEncrypted: false)
        await #expect(throws: HaloError.invalidInput("DEVICE_NOT_VERIFIED")) { try await identities.requireProof(roomIsEncrypted: true) }
    }
}
