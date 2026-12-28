import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// `give.card` (ADR-0030): every transition, who may make it, expiry, duplicates, order and invalid
/// input. All pure: the same events must give the same card on every device.
@Suite("CardModule (M25)")
struct CardModuleTests {
    // swiftlint:disable force_try
    static let alice = try! UserID("@alice:x.org")
    static let bob = try! UserID("@bob:x.org")
    static let eve = try! UserID("@eve:x.org")
    static let rootID = try! EventID("$card")
    // swiftlint:enable force_try
    var alice: UserID { Self.alice }
    var bob: UserID { Self.bob }
    var eve: UserID { Self.eve }

    static func root(recipient: UserID = bob, expiresAt: Int64? = nil, title: String = "Breakfast in bed") -> CardModule.Root {
        CardModule.Root(cardID: "6f1c2a9e-3b0d-4c55-9f0e-1d2b7a8c4e11", template: "breakfast_in_bed", category: .experience,
                        title: title, description: "Pancakes", art: .init(template: "sunrise", emoji: "🥞"),
                        recipient: recipient, expiresAt: expiresAt)
    }

    static func rootEvent(_ root: CardModule.Root = root(), sender: UserID = alice, at time: Int64 = 1_000) throws -> InteractiveEvent {
        let message = try CardModule.outgoingRoot(root, recipientName: "Bob")
        let envelope = try #require(decode(message, eventType: "m.room.message"))
        return InteractiveEvent(eventID: rootID, sender: sender, timestamp: time, envelope: envelope)
    }

    /// A step as it would arrive: encoded by the writer and decoded by the codec, so the wire shape is tested too.
    static func step(_ op: CardModule.Op, by sender: UserID, at time: Int64, id: String? = nil, opID: String? = nil, note: String? = nil,
                     redacted: Bool = false) throws -> InteractiveEvent {
        let counterpart = sender == alice ? bob : alice
        let message = try CardModule.outgoingOperation(op, title: "Breakfast in bed", note: note, counterpart: counterpart,
                                                       rootEvent: rootID, opID: opID ?? "op-\(op.rawValue)-\(time)")
        let envelope = try #require(decode(message, eventType: "m.room.message"))
        return InteractiveEvent(eventID: try EventID(id ?? "$\(op.rawValue)\(time)"), sender: sender, timestamp: time,
                                envelope: envelope, isRedacted: redacted)
    }

    /// The content the adapter would send for `message`, read back by `InteractiveCodec`.
    static func decode(_ message: OutgoingInteractive, eventType: String) -> InteractiveEnvelope? {
        var content: [String: Any] = ["msgtype": "m.text", "body": message.body,
                                      "m.mentions": ["user_ids": message.mentions.map(\.rawValue)]]
        content[InteractiveCodec.contentKey] = try? JSONSerialization.jsonObject(with: message.payload)
        if let root = message.relatesTo { content["m.relates_to"] = ["rel_type": "m.reference", "event_id": root.rawValue] }
        return InteractiveCodec.decode(type: eventType, content: content)
    }

    func state(_ root: InteractiveEvent, _ steps: [InteractiveEvent]) throws -> CardModule.State {
        try #require(CardModule.state(of: root, in: [root] + steps))
    }

    // MARK: Wire

    @Test("root: an m.text root that mentions the recipient, with the card object and an English fallback")
    func rootWire() throws {
        let message = try CardModule.outgoingRoot(Self.root(), recipientName: "Bob")
        #expect(message.role == .root && message.mentions == [bob] && message.relatesTo == nil)
        #expect(message.body == "🎁 A card for Bob: Breakfast in bed — Pancakes")
        let object = try #require(try JSONSerialization.jsonObject(with: message.payload) as? [String: Any])
        #expect(object["kind"] as? String == "give.card" && object["v"] as? Int == 1)
        let data = try #require(object["data"] as? [String: Any])
        #expect(data["card_id"] as? String == "6f1c2a9e-3b0d-4c55-9f0e-1d2b7a8c4e11")
        #expect(data["recipient"] as? String == "@bob:x.org" && data["category"] as? String == "experience")
        #expect((data["art"] as? [String: Any])?["template"] as? String == "sunrise")
        #expect(try Self.rootEvent().envelope.role == .root)
    }

    @Test("steps: notify-updates with m.reference that mention the other party")
    func stepWire() throws {
        let message = try CardModule.outgoingOperation(.redeem, title: "Breakfast in bed", note: "  Saturday?  ", counterpart: alice,
                                                       rootEvent: Self.rootID, opID: "abc")
        #expect(message.role == .notifyUpdate && message.mentions == [alice] && message.relatesTo == Self.rootID)
        #expect(message.body == "🎟️ would like to use the card “Breakfast in bed”: Saturday?")
        let decoded = try #require(Self.decode(message, eventType: "m.room.message"))
        #expect(decoded.role == .notifyUpdate && decoded.op == "redeem" && decoded.opID == "abc" && decoded.relatesTo == Self.rootID)
        #expect(InteractiveCodec.data(CardModule.OperationData.self, from: decoded) == .init(note: "Saturday?"))
        #expect(throws: HaloError.invalidInput("CARD_NOTE")) {
            try CardModule.outgoingOperation(.redeem, title: "T", note: String(repeating: "x", count: 201), counterpart: alice, rootEvent: Self.rootID, opID: "a")
        }
    }

    @Test("invalid roots render as fallback text: self-addressed, blank or long title, bad recipient, used twice")
    func invalidRoots() throws {
        #expect(CardModule.state(of: try Self.rootEvent(sender: bob), in: []) == nil, "a card to oneself")
        #expect(throws: HaloError.invalidInput("CARD")) { try CardModule.outgoingRoot(Self.root(title: "   "), recipientName: "Bob") }
        #expect(throws: HaloError.invalidInput("CARD")) { try CardModule.outgoingRoot(Self.root(title: String(repeating: "a", count: 81)), recipientName: "Bob") }
        let bad = #"{"card_id":"short","template":"t","category":"gift","title":"T","art":{"template":"a"},"recipient":"@bob:x.org"}"#
        let envelope = InteractiveEnvelope(role: .root, kind: .card, version: 1, data: Data(bad.utf8))
        #expect(CardModule.decodeRoot(envelope) == nil, "card_id too short")
        let notAUser = #"{"card_id":"abcdefgh","template":"t","category":"gift","title":"T","art":{"template":"a"},"recipient":"bob"}"#
        #expect(CardModule.decodeRoot(InteractiveEnvelope(role: .root, kind: .card, version: 1, data: Data(notAUser.utf8))) == nil)
        let twoUses = #"{"card_id":"abcdefgh","template":"t","category":"gift","title":"T","art":{"template":"a"},"recipient":"@bob:x.org","uses":2}"#
        #expect(CardModule.decodeRoot(InteractiveEnvelope(role: .root, kind: .card, version: 1, data: Data(twoUses.utf8))) == nil)
        let unknownCategory = #"{"card_id":"abcdefgh","template":"t","category":"pirate","title":"T","art":{"template":"a"},"recipient":"@bob:x.org","rarity":"epic"}"#
        let kept = try #require(CardModule.decodeRoot(InteractiveEnvelope(role: .root, kind: .card, version: 1, data: Data(unknownCategory.utf8))))
        #expect(kept.knownCategory == .gift, "unknown categories and fields are tolerated")
    }

    @Test("a newer major version renders as 'update Halo'; the card kind joins the timeline state")
    func timelineState() throws {
        let root = try Self.rootEvent()
        let state = InteractiveTimelineState([root, try Self.step(.accept, by: bob, at: 2_000)])
        guard case .card(let card) = state[Self.rootID] else { Issue.record("not a card"); return }
        #expect(card.phase == .accepted)
        #expect(state.hiddenEventIDs.isEmpty, "steps are messages: they keep their rows")
        let newer = InteractiveEvent(eventID: Self.rootID, sender: alice, timestamp: 1,
                                     envelope: InteractiveEnvelope(role: .root, kind: .card, version: 2, data: root.envelope.data))
        #expect(InteractiveTimelineState([newer])[Self.rootID] == .fallback(.newerVersion))
    }

    // MARK: The happy path

    @Test("issued → accepted → redeemed → fulfilled → completed, with the history in order")
    func happyPath() throws {
        let steps = [try Self.step(.accept, by: bob, at: 2_000), try Self.step(.redeem, by: bob, at: 3_000, note: "Saturday?"),
                     try Self.step(.fulfill, by: alice, at: 4_000), try Self.step(.confirm, by: bob, at: 5_000)]
        var phases: [CardModule.Phase] = [try state(Self.rootEvent(), []).phase]
        for count in 1...steps.count { phases.append(try state(Self.rootEvent(), Array(steps.prefix(count))).phase) }
        #expect(phases == [.issued, .accepted, .redeemed, .fulfilled, .completed])
        let done = try state(Self.rootEvent(), steps)
        #expect(done.history.map(\.op) == [.accept, .redeem, .fulfill, .confirm])
        #expect(done.history.map(\.sender) == [bob, bob, alice, bob])
        #expect(done.history[1].note == "Saturday?")
        #expect(done.issuer == alice && done.recipient == bob && done.issuedAt == 1_000)
        #expect(done.status(at: 99_999) == .completed && done.ignoredOperations.isEmpty)
    }

    @Test("not yet fulfilled: dispute returns to redeemed, the issuer fulfils again")
    func dispute() throws {
        let steps = [try Self.step(.accept, by: bob, at: 2), try Self.step(.redeem, by: bob, at: 3), try Self.step(.fulfill, by: alice, at: 4),
                     try Self.step(.dispute, by: bob, at: 5, note: "Not yet!")]
        #expect(try state(Self.rootEvent(at: 1), steps).phase == .redeemed)
        let again = steps + [try Self.step(.fulfill, by: alice, at: 6), try Self.step(.confirm, by: bob, at: 7)]
        #expect(try state(Self.rootEvent(at: 1), again).phase == .completed)
    }

    @Test("reject and cancel end an issued card; nothing applies after a terminal phase")
    func terminal() throws {
        let root = try Self.rootEvent(at: 1)
        let rejected = try state(root, [try Self.step(.reject, by: bob, at: 2), try Self.step(.accept, by: bob, at: 3)])
        #expect(rejected.phase == .rejected && rejected.ignoredOperations.count == 1)
        let cancelled = try state(root, [try Self.step(.cancel, by: alice, at: 2), try Self.step(.accept, by: bob, at: 3)])
        #expect(cancelled.phase == .cancelled)
        let completed = [try Self.step(.accept, by: bob, at: 2), try Self.step(.redeem, by: bob, at: 3), try Self.step(.fulfill, by: alice, at: 4),
                         try Self.step(.confirm, by: bob, at: 5), try Self.step(.redeem, by: bob, at: 6)]
        let used = try state(root, completed)
        #expect(used.phase == .completed && used.ignoredOperations.count == 1, "a used card can't be redeemed again")
    }

    // MARK: Authorisation

    /// Every (op, sender, phase): only the PROTOCOL §3 table applies.
    @Test("only the PROTOCOL §3 table applies, for every operation, sender and phase")
    func permissionMatrix() throws {
        let toPhase: [CardModule.Phase: [(CardModule.Op, UserID)]] = [
            .issued: [], .accepted: [(.accept, Self.bob)], .rejected: [(.reject, Self.bob)], .cancelled: [(.cancel, Self.alice)],
            .redeemed: [(.accept, Self.bob), (.redeem, Self.bob)],
            .fulfilled: [(.accept, Self.bob), (.redeem, Self.bob), (.fulfill, Self.alice)],
            .completed: [(.accept, Self.bob), (.redeem, Self.bob), (.fulfill, Self.alice), (.confirm, Self.bob)],
        ]
        let allowed: Set<String> = ["issued:accept:bob", "issued:reject:bob", "issued:cancel:alice", "accepted:redeem:bob",
                                    "redeemed:fulfill:alice", "fulfilled:confirm:bob", "fulfilled:dispute:bob"]
        for (phase, path) in toPhase {
            let setup = try path.enumerated().map { index, step in try Self.step(step.0, by: step.1, at: Int64(10 + index)) }
            #expect(try state(Self.rootEvent(at: 1), setup).phase == phase)
            for op in CardModule.Op.allCases {
                for sender in [alice, bob, eve] {
                    let attempt = try Self.step(op, by: sender, at: 100, id: "$try", opID: "try")
                    let after = try state(Self.rootEvent(at: 1), setup + [attempt])
                    let name = sender == alice ? "alice" : sender == bob ? "bob" : "eve"
                    let expected = allowed.contains("\(phase.rawValue):\(op.rawValue):\(name)")
                    #expect((after.history.last?.eventID == attempt.eventID) == expected, "\(phase) \(op) by \(name)")
                }
            }
        }
    }

    @Test("allowedOperations offers each party exactly what the reducer would apply")
    func allowedOperations() throws {
        let root = try Self.rootEvent(at: 1)
        let issued = try state(root, [])
        #expect(issued.allowedOperations(for: bob, at: 5) == [.accept, .reject])
        #expect(issued.allowedOperations(for: alice, at: 5) == [.cancel])
        #expect(issued.allowedOperations(for: eve, at: 5).isEmpty)
        let redeemed = try state(root, [try Self.step(.accept, by: bob, at: 2), try Self.step(.redeem, by: bob, at: 3)])
        #expect(redeemed.allowedOperations(for: bob, at: 5).isEmpty && redeemed.allowedOperations(for: alice, at: 5) == [.fulfill])
    }

    @Test("a silent update or an m.notice form of a step doesn't count: steps must notify")
    func silentStepsIgnored() throws {
        let silent = InteractiveEvent(eventID: try EventID("$silent"), sender: bob, timestamp: 2,
                                      envelope: InteractiveEnvelope(role: .update, kind: .card, version: 1, op: "accept", opID: "s1",
                                                                    data: Data("{}".utf8), relatesTo: Self.rootID))
        let card = try state(Self.rootEvent(at: 1), [silent])
        #expect(card.phase == .issued && card.ignoredOperations == [silent.eventID])
    }

    @Test("a third member can't suppress a step by copying its op_id into an earlier event")
    func opIDHijack() throws {
        let real = try Self.step(.accept, by: bob, at: 20, id: "$real", opID: "shared")
        let copy = try Self.step(.accept, by: eve, at: 10, id: "$copy", opID: "shared")
        #expect(try state(Self.rootEvent(at: 1), [copy, real]).phase == .accepted)
    }

    // MARK: Expiry

    @Test("expiry: issued and accepted cards expire at read time; late accept and redeem don't apply; a started redemption finishes")
    func expiry() throws {
        let root = try Self.rootEvent(Self.root(expiresAt: 1_000), at: 1)
        let issued = try state(root, [])
        #expect(issued.status(at: 1_000) == .issued && issued.status(at: 1_001) == .expired)
        #expect(issued.allowedOperations(for: bob, at: 1_001).isEmpty)
        #expect(try state(root, [try Self.step(.accept, by: bob, at: 1_001)]).phase == .issued, "accepted after expiry")
        let accepted = [try Self.step(.accept, by: bob, at: 500)]
        #expect(try state(root, accepted + [try Self.step(.redeem, by: bob, at: 1_500)]).phase == .accepted, "redeemed after expiry")
        let started = accepted + [try Self.step(.redeem, by: bob, at: 900), try Self.step(.fulfill, by: alice, at: 2_000),
                                  try Self.step(.confirm, by: bob, at: 3_000)]
        let finished = try state(root, started)
        #expect(finished.phase == .completed && finished.status(at: 9_999) == .completed)
        #expect(try state(root, [try Self.step(.reject, by: bob, at: 5_000)]).phase == .rejected, "declining needs no deadline")
    }

    // MARK: Order, duplicates, redaction

    @Test("the same events in every order give the same card")
    func permutations() throws {
        let root = try Self.rootEvent(at: 1)
        let steps = [try Self.step(.accept, by: bob, at: 2), try Self.step(.redeem, by: bob, at: 3),
                     try Self.step(.fulfill, by: alice, at: 4), try Self.step(.dispute, by: bob, at: 5),
                     try Self.step(.fulfill, by: alice, at: 6), try Self.step(.confirm, by: bob, at: 7)]
        let expected = try state(root, steps)
        var generator = SeededRandomNumberGenerator(seed: 42)
        for _ in 0..<200 {
            #expect(try state(root, steps.shuffled(using: &generator)) == expected)
        }
    }

    @Test("duplicates: a retried send (same op_id) applies once; a second device's repeat is ignored")
    func duplicates() throws {
        let root = try Self.rootEvent(at: 1)
        let accept = try Self.step(.accept, by: bob, at: 2, id: "$a1", opID: "same")
        let retried = try Self.step(.accept, by: bob, at: 3, id: "$a2", opID: "same")
        let otherDevice = try Self.step(.accept, by: bob, at: 4, id: "$a3", opID: "other")
        let card = try state(root, [otherDevice, retried, accept])
        #expect(card.phase == .accepted && card.history.map(\.eventID) == [accept.eventID])
        #expect(card.ignoredOperations == [otherDevice.eventID])
        // Two redemptions from two devices: one redemption.
        let twice = try state(root, [accept, try Self.step(.redeem, by: bob, at: 5, opID: "d1"), try Self.step(.redeem, by: bob, at: 6, opID: "d2")])
        #expect(twice.history.filter { $0.op == .redeem }.count == 1)
    }

    @Test("a race is decided by (origin_server_ts, event_id): cancel before accept wins, and the reverse")
    func races() throws {
        let root = try Self.rootEvent(at: 1)
        let cancelFirst = [try Self.step(.cancel, by: alice, at: 5, id: "$c"), try Self.step(.accept, by: bob, at: 5, id: "$d")]
        #expect(try state(root, cancelFirst).phase == .cancelled, "same time: event ID decides ($c < $d)")
        let acceptFirst = [try Self.step(.accept, by: bob, at: 4), try Self.step(.cancel, by: alice, at: 5)]
        #expect(try state(root, acceptFirst).phase == .accepted)
    }

    @Test("redaction: a redacted step doesn't count; a redacted root has no card; steps without their root do nothing")
    func redaction() throws {
        let root = try Self.rootEvent(at: 1)
        let card = try state(root, [try Self.step(.accept, by: bob, at: 2, redacted: true)])
        #expect(card.phase == .issued)
        let redactedRoot = InteractiveEvent(eventID: root.eventID, sender: alice, timestamp: 1, envelope: root.envelope, isRedacted: true)
        #expect(CardModule.state(of: redactedRoot, in: []) == nil)
        #expect(InteractiveTimelineState([try Self.step(.accept, by: bob, at: 2)]).objects.isEmpty)
    }

    @Test("steps of another kind or a different root are ignored")
    func otherObjects() throws {
        let root = try Self.rootEvent(at: 1)
        let list = InteractiveEvent(eventID: try EventID("$l"), sender: bob, timestamp: 2,
                                    envelope: InteractiveEnvelope(role: .notifyUpdate, kind: .list, version: 1, op: "accept", opID: "x",
                                                                  data: Data("{}".utf8), relatesTo: Self.rootID))
        let elsewhere = InteractiveEvent(eventID: try EventID("$e"), sender: bob, timestamp: 2,
                                         envelope: InteractiveEnvelope(role: .notifyUpdate, kind: .card, version: 1, op: "accept", opID: "y",
                                                                       data: Data("{}".utf8), relatesTo: try EventID("$other")))
        #expect(try state(root, [list, elsewhere]).phase == .issued)
    }

    // MARK: Collection

    @Test("collection groups and sides; how many wait for each person")
    func collectionGroups() throws {
        let room = try RoomID("!r:x.org")
        func card(_ steps: [InteractiveEvent], expires: Int64? = nil, id: String) throws -> CollectedCard {
            let root = InteractiveEvent(eventID: try EventID(id), sender: alice, timestamp: 1,
                                        envelope: try Self.rootEvent(Self.root(expiresAt: expires)).envelope)
            let rebased = steps.map { InteractiveEvent(eventID: $0.eventID, sender: $0.sender, timestamp: $0.timestamp,
                                                       envelope: InteractiveEnvelope(role: $0.envelope.role, kind: $0.envelope.kind, version: 1, op: $0.envelope.op,
                                                                                     opID: $0.envelope.opID, data: $0.envelope.data, relatesTo: root.eventID)) }
            return try #require(IndexedCardEvents(room: room, root: root, operations: rebased).card)
        }
        let issued = try card([], id: "$1")
        let available = try card([try Self.step(.accept, by: bob, at: 2)], id: "$2")
        let pending = try card([try Self.step(.accept, by: bob, at: 2), try Self.step(.redeem, by: bob, at: 3)], id: "$3")
        let used = try card([try Self.step(.accept, by: bob, at: 2), try Self.step(.redeem, by: bob, at: 3),
                             try Self.step(.fulfill, by: alice, at: 4), try Self.step(.confirm, by: bob, at: 5)], id: "$4")
        let expired = try card([try Self.step(.accept, by: bob, at: 2)], expires: 50, id: "$5")
        let all = [issued, available, pending, used, expired]
        let declined = try card([try Self.step(.reject, by: bob, at: 2)], id: "$6")
        let availableLater = try card([try Self.step(.accept, by: bob, at: 9)], id: "$7")
        let everything = all + [declined, availableLater]
        func groups(_ side: CardCollection.Side, _ filter: CardCollection.Filter, me: UserID) -> [CardCollection.Group: [String]] {
            Dictionary(uniqueKeysWithValues: CardCollection.sections(everything, side: side, filter: filter, me: me, at: 100)
                .map { ($0.group, $0.cards.map(\.id.rawValue)) })
        }
        #expect(groups(.received, .current, me: bob) == [.waitingForMe: ["$1"], .ready: ["$7", "$2"], .waitingForOther: ["$3"]],
                "newest activity first")
        #expect(groups(.received, .used, me: bob) == [.used: ["$4"]])
        #expect(groups(.received, .expired, me: bob) == [.expired: ["$5"]])
        #expect(groups(.received, .closed, me: bob) == [.closed: ["$6"]])
        #expect(groups(.received, .current, me: alice).isEmpty)
        #expect(groups(.sent, .current, me: alice) == [.waitingForMe: ["$3"], .ready: ["$7", "$2"], .waitingForOther: ["$1"]])
        #expect(CardCollection.sections(everything, side: .received, filter: .current, me: bob, at: 100).map(\.group) == [.waitingForMe, .ready, .waitingForOther])
        #expect(CardCollection.waitingCount(everything, me: bob, at: 100) == 1, "the issued card waits for Bob")
        #expect(CardCollection.waitingCount(everything, me: alice, at: 100) == 1, "the redeemed card waits for Alice")
        #expect(CardCollection.waitingLatestActivity(everything, me: bob, at: 100) == 1, "issued at 1")
        #expect(CardCollection.waitingLatestActivity(everything, me: alice, at: 100) == 3, "redeemed at 3")
        #expect(CardCollection.waitingLatestActivity(everything, me: eve, at: 100) == nil)
    }

    @Test("an edit is never an interactive event, whatever object its content carries (D177)")
    func editsAreNotCards() throws {
        let object: [String: Any] = ["kind": "give.card", "v": 1, "data": [
            "card_id": "6f1c2a9e-3b0d-4c55-9f0e-1d2b7a8c4e11", "template": "custom", "category": "gift", "title": "Forged",
            "art": ["template": "gold"], "recipient": "@bob:x.org"]]
        let edit: [String: Any] = ["msgtype": "m.text", "body": "* Forged", InteractiveCodec.contentKey: object,
                                   "m.new_content": ["msgtype": "m.text", "body": "Forged", InteractiveCodec.contentKey: object],
                                   "m.relates_to": ["rel_type": "m.replace", "event_id": "$card"]]
        #expect(InteractiveCodec.decode(type: "m.room.message", content: edit) == nil)
        var root = edit
        root["m.relates_to"] = nil
        root["m.new_content"] = nil
        #expect(InteractiveCodec.decode(type: "m.room.message", content: root)?.role == .root, "the same object outside an edit is a root")
    }
}
