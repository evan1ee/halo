import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// Lucky Wheel (D197): wire format, the authoritative draw, play limits and that every client derives the same results.
@Suite("Lucky Wheel (D197)")
struct WheelModuleTests {
    static let ann = try! UserID("@ann:example.org")  // swiftlint:disable:this force_try
    static let bob = try! UserID("@bob:example.org")  // swiftlint:disable:this force_try
    static let wheelID = try! EventID("$wheel")  // swiftlint:disable:this force_try

    static let items = [
        WheelModule.Item(id: "coin100", label: "100 Coins", weight: 10),
        WheelModule.Item(id: "coin50", label: "50 Coins", weight: 20),
        WheelModule.Item(id: "coin20", label: "20 Coins", weight: 30),
        WheelModule.Item(id: "miss", label: "Better Luck Next Time", weight: 40, lose: true),
    ]

    static func rootEvent(maxPlays: Int? = 1, items: [WheelModule.Item] = items) throws -> InteractiveEvent {
        let outgoing = try WheelModule.outgoingRoot(.init(title: "Prizes", description: "One spin each", items: items, maxPlays: maxPlays))
        return try event("$wheel", ann, 1_000, payload: outgoing.payload, role: .root)
    }

    static func spin(_ id: String, _ sender: UserID, _ timestamp: Int64, opID: String? = nil, redacted: Bool = false) throws -> InteractiveEvent {
        let outgoing = try WheelModule.outgoingSpin(wheel: wheelID, opID: opID ?? "op-\(id)")
        return try event(id, sender, timestamp, payload: outgoing.payload, role: .update, redacted: redacted)
    }

    /// Builds the event as a client would receive it, through the codec.
    static func event(_ id: String, _ sender: UserID, _ timestamp: Int64, payload: Data, role: InteractiveRole,
                      redacted: Bool = false) throws -> InteractiveEvent {
        let object = try #require(try JSONSerialization.jsonObject(with: payload) as? [String: Any])
        var content: [String: Any] = [InteractiveCodec.contentKey: object]
        let type: String
        if role == .root {
            type = "m.room.message"
            content["msgtype"] = "m.text"
            content["body"] = "wheel"
        } else {
            type = InteractiveCodec.updateEventType
            content["m.relates_to"] = ["rel_type": "m.reference", "event_id": wheelID.rawValue]
        }
        let envelope = try #require(InteractiveCodec.decode(type: type, content: content))
        return InteractiveEvent(eventID: try EventID(id), sender: sender, timestamp: timestamp, envelope: envelope, isRedacted: redacted)
    }

    static func wheel(_ events: [InteractiveEvent], maxPlays: Int? = 1) throws -> WheelModule.State {
        let state = InteractiveTimelineState([try rootEvent(maxPlays: maxPlays)] + events)
        guard case .wheel(let wheel) = state[wheelID] else { throw HaloError.invalidInput("not a wheel") }
        return wheel
    }

    // MARK: Hash

    @Test("SHA-256 matches the FIPS 180-4 test vectors")
    func sha256() {
        func hex(_ text: String) -> String { HaloSHA256.digest(Array(text.utf8)).map { String(format: "%02x", $0) }.joined() }
        #expect(hex("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(hex("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
            == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
        #expect(hex(String(repeating: "a", count: 1_000)) == "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3")
    }

    // MARK: Root

    @Test("root round-trips; fallback lists every chance; invalid wheels are refused")
    func root() throws {
        let event = try Self.rootEvent()
        #expect(event.envelope.kind == .wheel && event.envelope.role == .root)
        let root = try #require(WheelModule.decodeRoot(event.envelope))
        #expect(root.items == Self.items && root.maxPlays == 1 && root.description == "One spin each")
        let body = WheelModule.fallback(root)
        #expect(body.hasPrefix("🎡 Lucky Wheel: Prizes (1 spin each)"))
        #expect(body.contains("• 100 Coins (10%)") && body.contains("• Better Luck Next Time (40%)"))
        #expect(WheelModule.percentText(1, of: 3) == "33.3" && WheelModule.percentText(1, of: 8) == "12.5" && WheelModule.percentText(2, of: 2) == "100")

        let one = [WheelModule.Item(id: "a", label: "A")]
        #expect(throws: HaloError.self) { try WheelModule.outgoingRoot(.init(title: "x", items: one)) }
        let zero = [WheelModule.Item(id: "a", label: "A", weight: 0), WheelModule.Item(id: "b", label: "B")]
        #expect(throws: HaloError.self) { try WheelModule.outgoingRoot(.init(title: "x", items: zero)) }
        let duplicate = [WheelModule.Item(id: "a", label: "A"), WheelModule.Item(id: "a", label: "B")]
        #expect(throws: HaloError.self) { try WheelModule.outgoingRoot(.init(title: "x", items: duplicate)) }
        #expect(throws: HaloError.self) { try WheelModule.outgoingRoot(.init(title: " ", items: Self.items)) }
        #expect(throws: HaloError.self) { try WheelModule.outgoingRoot(.init(title: "x", items: Self.items, maxPlays: 0)) }
        #expect(throws: HaloError.self) { try WheelModule.outgoingRoot(.init(title: "x", items: Self.items, maxPlays: 101)) }
        // Unlimited: max_plays is left out.
        let unlimited = try WheelModule.outgoingRoot(.init(title: "x", items: Self.items, maxPlays: nil))
        #expect(!String(decoding: unlimited.payload, as: UTF8.self).contains("max_plays"))
        #expect(WheelModule.fallback(.init(title: "x", items: Self.items, maxPlays: nil)).contains("unlimited spins"))
    }

    @Test("a wheel from a newer Halo or with broken data renders as its text")
    func fallbackRendering() throws {
        let object: [String: Any] = ["kind": "play.wheel", "v": 1, "data": ["title": "x", "items": [["id": "a", "label": "A", "weight": 1]]]]
        let envelope = try #require(InteractiveCodec.decode(type: "m.room.message", content: ["msgtype": "m.text", "body": "x", InteractiveCodec.contentKey: object]))
        let root = InteractiveEvent(eventID: Self.wheelID, sender: Self.ann, timestamp: 1, envelope: envelope)
        #expect(InteractiveTimelineState([root])[Self.wheelID] == .fallback(.invalid))  // one item is not a wheel
        let newer = InteractiveEnvelope(role: .root, kind: .wheel, version: 2, data: Data("{}".utf8))
        #expect(InteractiveTimelineState([InteractiveEvent(eventID: Self.wheelID, sender: Self.ann, timestamp: 1, envelope: newer)])[Self.wheelID] == .fallback(.newerVersion))
    }

    // MARK: Draw

    @Test("the draw depends only on the two event IDs: same on every call, different spins differ")
    func drawIsDeterministic() throws {
        let spin = try EventID("$abc")
        let first = WheelModule.draw(wheel: Self.wheelID, spin: spin, items: Self.items)
        for _ in 0..<5 { #expect(WheelModule.draw(wheel: Self.wheelID, spin: spin, items: Self.items) == first) }
        #expect(first.offset >= 0.15 && first.offset <= 0.85)
        let results = try Set((0..<64).map { WheelModule.draw(wheel: Self.wheelID, spin: try EventID("$s\($0)"), items: Self.items).index })
        #expect(results.count > 1)
        // Another wheel draws differently from the same spin ID.
        let other = try (0..<64).filter {
            WheelModule.draw(wheel: Self.wheelID, spin: try EventID("$s\($0)"), items: Self.items).index
                != WheelModule.draw(wheel: try EventID("$other"), spin: try EventID("$s\($0)"), items: Self.items).index
        }
        #expect(!other.isEmpty)
    }

    @Test("over many spins each item wins in proportion to its weight")
    func drawFollowsWeights() throws {
        var counts = [Int](repeating: 0, count: Self.items.count)
        let spins = 40_000
        for index in 0..<spins {
            counts[WheelModule.draw(wheel: Self.wheelID, spin: try EventID("$spin\(index):example.org"), items: Self.items).index] += 1
        }
        for (index, item) in Self.items.enumerated() {
            let expected = Double(spins) * Double(item.weight) / 100
            // Five standard deviations of a binomial: fails by chance about once in two million runs.
            let tolerance = 5 * (expected * (1 - Double(item.weight) / 100)).squareRoot()
            #expect(abs(Double(counts[index]) - expected) < tolerance, "item \(item.id): \(counts[index]) vs \(expected)")
        }
        // Equal weights by default.
        let equal = (0..<6).map { WheelModule.Item(id: "i\($0)", label: "\($0)") }
        #expect(equal.allSatisfy { $0.weight == 1 })
        #expect(abs(WheelModule.probability(of: equal[0], in: equal) - 1.0 / 6) < 1e-12)
    }

    // MARK: Limits and agreement

    @Test("play limit: a person's spins past the limit win nothing, whichever device sent them")
    func playLimit() throws {
        // Ann spins from two devices at almost the same time; Bob spins once.
        let state = try Self.wheel([
            try Self.spin("$a1", Self.ann, 2_000, opID: "phone"),
            try Self.spin("$a2", Self.ann, 2_001, opID: "ipad"),
            try Self.spin("$b1", Self.bob, 2_002),
        ], maxPlays: 1)
        #expect(state.spins.map(\.id.rawValue) == ["$a1", "$b1"])
        #expect(state.rejectedOpIDs == ["ipad"])
        #expect(state.remaining(for: Self.ann) == 0 && state.remaining(for: Self.bob) == 0)
        #expect(state.plays(by: Self.ann) == 1)

        let three = try Self.wheel((0..<5).map { try Self.spin("$x\($0)", Self.ann, 3_000 + Int64($0)) }, maxPlays: 3)
        #expect(three.spins.count == 3 && three.rejectedOpIDs.count == 2 && three.remaining(for: Self.ann) == 0)

        let unlimited = try Self.wheel((0..<20).map { try Self.spin("$u\($0)", Self.ann, 3_000 + Int64($0)) }, maxPlays: nil)
        #expect(unlimited.spins.count == 20 && unlimited.remaining(for: Self.ann) == nil)
    }

    @Test("a resent spin (same op_id) counts once; a redacted spin doesn't count")
    func duplicatesAndRedactions() throws {
        let state = try Self.wheel([
            try Self.spin("$r1", Self.ann, 2_000, opID: "same"),
            try Self.spin("$r2", Self.ann, 2_005, opID: "same"),
            try Self.spin("$r3", Self.bob, 2_010, redacted: true),
        ], maxPlays: 2)
        #expect(state.spins.map(\.id.rawValue) == ["$r1"])
        #expect(state.remaining(for: Self.ann) == 1 && state.remaining(for: Self.bob) == 2)
    }

    @Test("every client gets the same results whatever order the events arrive in")
    func permutations() throws {
        let events = [
            try Self.spin("$p1", Self.ann, 2_000), try Self.spin("$p2", Self.bob, 2_000),
            try Self.spin("$p3", Self.ann, 1_999), try Self.spin("$p4", Self.bob, 2_500),
        ]
        let reference = try Self.wheel(events, maxPlays: 1)
        #expect(reference.spins.map(\.id.rawValue) == ["$p3", "$p2"])  // timestamp first, then event ID
        for permutation in [[3, 2, 1, 0], [1, 3, 0, 2], [2, 0, 3, 1]] {
            #expect(try Self.wheel(permutation.map { events[$0] }, maxPlays: 1) == reference)
        }
        for spin in reference.spins {
            let drawn = WheelModule.draw(wheel: Self.wheelID, spin: spin.id, items: Self.items)
            #expect(Self.items[drawn.index].id == spin.itemID && drawn.offset == spin.offset)
        }
    }

    @Test("a spin is a silent update that says nothing about its result")
    func outgoingSpin() throws {
        let spin = try WheelModule.outgoingSpin(wheel: Self.wheelID, opID: "0b6f6c1e")
        #expect(spin.role == .update && spin.relatesTo == Self.wheelID && spin.body.isEmpty)
        let object = try #require(try JSONSerialization.jsonObject(with: spin.payload) as? [String: Any])
        #expect(object["op"] as? String == "wheel.spin" && object["op_id"] as? String == "0b6f6c1e")
        #expect((object["data"] as? [String: Any])?.isEmpty == true)
    }
}
