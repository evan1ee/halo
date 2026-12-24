import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// Interactive Messages domain (ADR-0028): codec, reduction, kind modules.
@Suite("Interactive messages (M23-3)")
struct InteractiveMessageTests {
    // MARK: Fixtures

    static let ann = try! UserID("@ann:example.org")  // swiftlint:disable:this force_try
    static let bob = try! UserID("@bob:example.org")  // swiftlint:disable:this force_try
    static let rootID = try! EventID("$root")  // swiftlint:disable:this force_try

    static func json(_ object: [String: Any]) -> Data {
        try! JSONSerialization.data(withJSONObject: object)  // swiftlint:disable:this force_try
    }

    static func listRootEvent() -> Data {
        json(["type": "m.room.message", "content": [
            "msgtype": "m.text", "body": "☑️ Checklist: Groceries\n• Milk", "m.mentions": [:] as [String: Any],
            "one.mbm.halo.interactive": ["kind": "organize.list", "v": 1, "data": [
                "title": "Groceries", "mode": "checklist", "items": [["id": "k3f9q2", "text": "Milk"]],
            ] as [String: Any]] as [String: Any],
        ] as [String: Any]])
    }

    static func updateEvent(op: String, opID: String, data: [String: Any], type: String = InteractiveCodec.updateEventType,
                            msgtype: String? = nil) -> Data {
        var content: [String: Any] = [
            "m.relates_to": ["rel_type": "m.reference", "event_id": "$root"],
            "one.mbm.halo.interactive": ["kind": "organize.list", "v": 1, "op": op, "op_id": opID, "data": data] as [String: Any],
        ]
        if let msgtype { content["msgtype"] = msgtype; content["body"] = "update" }
        return json(["type": type, "content": content])
    }

    static func event(_ id: String, _ sender: UserID, _ timestamp: Int64, _ json: Data, redacted: Bool = false) -> InteractiveEvent {
        InteractiveEvent(eventID: try! EventID(id), sender: sender, timestamp: timestamp,  // swiftlint:disable:this force_try
                         envelope: InteractiveCodec.decode(event: json)!, isRedacted: redacted)  // swiftlint:disable:this force_unwrapping
    }

    static var root: InteractiveEvent { event("$root", ann, 1_000, listRootEvent()) }

    static func list(_ events: [InteractiveEvent]) -> ListModule.State? {
        guard case .list(let state) = InteractiveTimelineState([root] + events)[rootID] else { return nil }
        return state
    }

    // MARK: Codec

    @Test("roles: root, custom-type update, notice update (contingency), notify-update")
    func roles() throws {
        let root = try #require(InteractiveCodec.decode(event: Self.listRootEvent()))
        #expect(root.role == .root && root.kind == .list && root.version == 1 && root.relatesTo == nil)
        let update = try #require(InteractiveCodec.decode(event: Self.updateEvent(op: "item.check", opID: "a", data: ["item": "k3f9q2", "checked": true])))
        #expect(update.role == .update && update.relatesTo == Self.rootID && update.op == "item.check" && update.opID == "a")
        let notice = InteractiveCodec.decode(event: Self.updateEvent(op: "item.check", opID: "b", data: [:], type: "m.room.message", msgtype: "m.notice"))
        #expect(notice?.role == .update)
        let notify = InteractiveCodec.decode(event: Self.updateEvent(op: "item.assign", opID: "c", data: [:], type: "m.room.message", msgtype: "m.text"))
        #expect(notify?.role == .notifyUpdate)
    }

    @Test("non-interactive and malformed events are not interactive")
    func rejects() {
        let plain = Self.json(["type": "m.room.message", "content": ["msgtype": "m.text", "body": "hi"]])
        #expect(InteractiveCodec.decode(event: plain) == nil)
        func object(_ object: [String: Any]) -> Data {
            Self.json(["type": "m.room.message", "content": ["msgtype": "m.text", "body": "x", "one.mbm.halo.interactive": object]])
        }
        #expect(InteractiveCodec.decode(event: object(["kind": "Organize.List", "v": 1, "data": [:] as [String: Any]])) == nil, "kind syntax")
        #expect(InteractiveCodec.decode(event: object(["kind": "organize.list", "v": true, "data": [:] as [String: Any]])) == nil, "v is a bool")
        #expect(InteractiveCodec.decode(event: object(["kind": "organize.list", "v": "1", "data": [:] as [String: Any]])) == nil, "v is a string")
        #expect(InteractiveCodec.decode(event: object(["kind": "organize.list", "v": 0, "data": [:] as [String: Any]])) == nil, "v below 1")
        #expect(InteractiveCodec.decode(event: object(["kind": "organize.list", "v": 1, "data": [1, 2]])) == nil, "data not an object")
        #expect(InteractiveCodec.decode(event: object(["kind": "organize.list", "v": 1, "op": "x", "data": [:] as [String: Any]])) == nil, "root with an op")
        // An update without its relation or op_id.
        let noRelation = Self.json(["type": InteractiveCodec.updateEventType, "content": [
            "one.mbm.halo.interactive": ["kind": "organize.list", "v": 1, "op": "item.check", "op_id": "a", "data": [:] as [String: Any]],
        ]])
        #expect(InteractiveCodec.decode(event: noRelation) == nil)
        #expect(InteractiveCodec.decode(event: Self.updateEvent(op: "item.check", opID: "", data: [:])) == nil)
        let big = object(["kind": "organize.list", "v": 1, "data": ["title": String(repeating: "x", count: InteractiveCodec.maximumContentBytes)]])
        #expect(InteractiveCodec.decode(event: big) == nil)
    }

    @Test("random bytes and random JSON never crash the decoder")
    func fuzz() {
        var generator = SeededRandomNumberGenerator(seed: 7)
        for _ in 0..<2_000 {
            let bytes = Data((0..<Int.random(in: 0..<200, using: &generator)).map { _ in UInt8.random(in: 0...255, using: &generator) })
            _ = InteractiveCodec.decode(event: bytes)
        }
        let values: [Any] = [1, "s", true, NSNull(), [1], ["k": "v"], -5, 1.5]
        for _ in 0..<2_000 {
            var object: [String: Any] = [:]
            for key in ["kind", "v", "op", "op_id", "data"] where Bool.random(using: &generator) {
                object[key] = values[Int.random(in: 0..<values.count, using: &generator)]
            }
            if Bool.random(using: &generator) { object["kind"] = "organize.list" }
            let event = Self.json(["type": Bool.random(using: &generator) ? "m.room.message" : InteractiveCodec.updateEventType,
                                   "content": ["msgtype": "m.text", "one.mbm.halo.interactive": object,
                                               "m.relates_to": ["rel_type": "m.reference", "event_id": "$root"]] as [String: Any]])
            if let envelope = InteractiveCodec.decode(event: event) {
                _ = InteractiveTimelineState([InteractiveEvent(eventID: Self.rootID, sender: Self.ann, timestamp: 0, envelope: envelope)])
            }
        }
    }

    @Test("encode then decode gives the same object")
    func roundTrip() throws {
        let roll = DiceModule.Roll(sides: 6, values: [3, 5])
        let outgoing = try DiceModule.outgoing(roll)
        let event = Self.json(["type": "m.room.message", "content": [
            "msgtype": "m.text", "body": outgoing.body,
            InteractiveCodec.contentKey: try JSONSerialization.jsonObject(with: outgoing.payload),
        ]])
        let envelope = try #require(InteractiveCodec.decode(event: event))
        #expect(DiceModule.decode(envelope) == roll)
        #expect(outgoing.body == "🎲 rolled 3 + 5 = 8 (2 dice)")
    }

    // MARK: Kinds

    @Test("dice: seeded rolls stay in range; limits enforced; fallback text")
    func dice() throws {
        var generator = SeededRandomNumberGenerator(seed: 42)
        for _ in 0..<200 {
            let roll = try DiceModule.roll(count: 5, sides: 20, using: &generator)
            #expect(DiceModule.isValid(roll))
        }
        #expect(throws: HaloError.invalidInput("DICE")) { try DiceModule.roll(count: 6, sides: 6, using: &generator) }
        #expect(throws: HaloError.invalidInput("DICE")) { try DiceModule.roll(count: 1, sides: 3, using: &generator) }
        #expect(!DiceModule.isValid(.init(sides: 6, values: [7])))
        #expect(DiceModule.fallback(.init(sides: 6, values: [5])) == "🎲 rolled 5 (1 die)")
        #expect(DiceModule.fallback(.init(sides: 20, values: [12])) == "🎲 rolled 12 (1 die, d20)")
    }

    @Test("effect: known names decode, fallback text, text limit")
    func effect() throws {
        let outgoing = try EffectModule.outgoing(.fireworkBurst, text: "  Happy new year!  ")
        #expect(outgoing.body == "🎆 Happy new year!")
        #expect(try EffectModule.outgoing(.heartExplosion, text: nil).body == "❤️ sent an explosion of love")
        #expect(throws: HaloError.invalidInput("EFFECT_TEXT")) { try EffectModule.outgoing(.heartExplosion, text: String(repeating: "a", count: 201)) }
    }

    @Test("effect seed: the sender's seed travels in the root; a root without one falls back to the event ID (D157)")
    func effectSeed() throws {
        let outgoing = try EffectModule.outgoing(.fireworkBurst, text: nil, seed: 4_000_000_000)
        let json = try #require(String(data: outgoing.payload, encoding: .utf8))
        #expect(json.contains("\"seed\":4000000000"))
        let event = try EventID("$abc")
        #expect(EffectModule.seed(of: .init(effect: .heartExplosion, seed: 7), eventID: event) == 7)
        let derived = EffectModule.seed(of: .init(effect: .heartExplosion), eventID: event)
        #expect(derived == EffectModule.seed(of: .init(effect: .fireworkBurst), eventID: event))
        #expect(derived != EffectModule.seed(of: .init(effect: .heartExplosion), eventID: try EventID("$abd")))
        let old = try JSONDecoder().decode(EffectModule.Root.self, from: Data(#"{"effect":"heart_explosion"}"#.utf8))
        #expect(old.seed == nil)
    }

    @Test("per-send variation: a new send names the current version; an old root plays as version 1 (halo-emoji ADR-0031)")
    func effectVariation() throws {
        let event = try EventID("$abc")
        let outgoing = try EffectModule.outgoing(.heartExplosion, text: nil, seed: 42)
        let object = try #require(try JSONSerialization.jsonObject(with: outgoing.payload) as? [String: Any])
        let data = try #require(object["data"] as? [String: Any])
        #expect(data["variation"] as? Int == EffectModule.currentVariation && data["seed"] as? Int == 42)
        #expect(object["v"] as? Int == 1, "older clients still read it: they ignore the new key")
        let custom = try EffectModule.outgoingCustomRecipe(EffectID("custom.x"), recipeJSON: "{}", text: nil, seed: 5)
        #expect(try #require(String(data: custom.payload, encoding: .utf8)).contains("\"variation\":\(EffectModule.currentVariation)"))

        func root(_ json: String) throws -> EffectModule.Root { try JSONDecoder().decode(EffectModule.Root.self, from: Data(json.utf8)) }
        let old = try root(#"{"effect":"heart_explosion","seed":3}"#)
        #expect(old.variation == nil && EffectResolver.resolve(old, eventID: event)?.variation == 1)
        let new = try root(#"{"effect":"heart_explosion","seed":3,"variation":2}"#)
        #expect(EffectResolver.resolve(new, eventID: event) == EffectRequest(id: event, effect: .heartExplosion, seed: 3, variation: 2,
                                                                           intensity: .normal, presentation: .fullScreen))
        #expect(EffectResolver.resolve(try root(#"{"effect":"heart_explosion","seed":3,"variation":7}"#), eventID: event)?.variation == 7,
                "a newer version is kept; the engine plays it with its newest")
    }

    @Test("a malformed seed, intensity or variation reads as absent, as every Halo client reads it, never dropping the message")
    func effectLenientFields() throws {
        let event = try EventID("$Qx7b2KfT9mLwZ0aR:example.org")
        let derived = EffectModule.seed(of: .init(effect: .heartExplosion), eventID: event)
        for json in [#"{"effect":"heart_explosion","seed":true}"#, #"{"effect":"heart_explosion","seed":4294967296}"#, #"{"effect":"heart_explosion","seed":-1}"#,
                     #"{"effect":"heart_explosion","seed":"2a"}"#, #"{"effect":"heart_explosion","seed":2.5}"#] {
            let root = try JSONDecoder().decode(EffectModule.Root.self, from: Data(json.utf8))
            #expect(EffectModule.seed(of: root, eventID: event) == derived, "\(json)")
        }
        for json in [#"{"effect":"heart_explosion","seed":1,"variation":"2"}"#, #"{"effect":"heart_explosion","seed":1,"variation":2.5}"#,
                     #"{"effect":"heart_explosion","seed":1,"variation":0}"#, #"{"effect":"heart_explosion","seed":1,"intensity":"epic","variation":null}"#] {
            let root = try JSONDecoder().decode(EffectModule.Root.self, from: Data(json.utf8))
            #expect(root.seed == 1 && EffectModule.variation(of: root) == 1, "\(json)")
            #expect(EffectResolver.resolve(root, eventID: event)?.intensity == .normal)
        }
        #expect(throws: (any Error).self) { try JSONDecoder().decode(EffectModule.Root.self, from: Data(#"{"seed":1}"#.utf8)) }
        #expect(derived == 0xF37B_B03B_D207_B27C, "the fallback seed matches halo-emoji spec/conformance/send_seed_v1.json")
    }

    @Test("effects engine: every catalog effect sends and resolves; intensity travels only when not normal (D158)")
    func effectCatalog() throws {
        #expect(Set(EffectCatalog.all.map(\.id)).count == EffectCatalog.all.count, "IDs are unique")
        #expect(EffectCatalog.classics.allSatisfy { EffectCatalog.descriptor($0) != nil })
        let event = try EventID("$abc")
        for descriptor in EffectCatalog.all {
            let outgoing = try EffectModule.outgoing(descriptor.id, text: nil, intensity: .epic, seed: 9)
            #expect(outgoing.body == "\(descriptor.emoji) \(descriptor.defaultSentence)")
            let object = try #require(try JSONSerialization.jsonObject(with: outgoing.payload) as? [String: Any])
            let data = try JSONSerialization.data(withJSONObject: try #require(object["data"]))
            let root = try JSONDecoder().decode(EffectModule.Root.self, from: data)
            let request = try #require(EffectResolver.resolve(root, eventID: event))
            #expect(request == EffectRequest(id: event, effect: descriptor.id, seed: 9, variation: EffectModule.currentVariation,
                                             intensity: .epic, presentation: descriptor.presentation))
        }
        let normal = try #require(String(data: try EffectModule.outgoing(.fireworkBurst, text: nil, seed: 1).payload, encoding: .utf8))
        #expect(!normal.contains("intensity"), "a normal effect's payload is the same as before D158")
        #expect(throws: HaloError.invalidInput("EFFECT")) { try EffectModule.outgoing(EffectID("laser_show"), text: nil) }
    }

    @Test("effects engine: optional message trims cleanly; blank stays nil")
    func effectOptionalMessage() throws {
        let event = try EventID("$msg")
        let blank = EffectModule.Root(effect: .fireworkBurst, text: "   ", seed: 4)
        let resolvedBlank = try #require(EffectResolver.resolve(blank, eventID: event))
        #expect(resolvedBlank.message == nil && resolvedBlank.presentation == .fullScreen)

        let withText = EffectModule.Root(effect: .fireworkBurst, text: "  新年快乐  ", seed: 4)
        let resolvedText = try #require(EffectResolver.resolve(withText, eventID: event))
        #expect(resolvedText.message == "新年快乐" && resolvedText.presentation == .fullScreen)
    }

    @Test("Express: every category has effects; featured and collections name only known effects, once each (D159)")
    func expressCatalog() {
        for category in EffectCategory.allCases { #expect(!EffectCatalog.effects(in: category).isEmpty, "\(category) has effects") }
        #expect(!EffectCatalog.featured.isEmpty && EffectCatalog.featured.allSatisfy { EffectCatalog.descriptor($0) != nil })
        #expect(Set(EffectCatalog.featured).count == EffectCatalog.featured.count)
        #expect(Set(EffectCatalog.collections.map(\.id)).count == EffectCatalog.collections.count, "collection IDs are unique")
        for collection in EffectCatalog.collections {
            #expect(collection.effects.count >= 3, "\(collection.id) offers a choice")
            #expect(collection.effects.allSatisfy { EffectCatalog.descriptor($0) != nil }, "\(collection.id) reuses registered effects")
            #expect(Set(collection.effects).count == collection.effects.count)
        }
        #expect(EffectCatalog.all.count >= 30)
        for collection in EffectCatalog.offeredCollections {
            #expect(collection.effects.count >= 3 && collection.effects.allSatisfy(EffectCatalog.isOffered), "\(collection.id) offers offered effects")
        }
    }

    @Test("Express offers exactly the 34 Halo Emoji v1.0 Schema 5 effects; retired legacy IDs degrade to fallback")
    func offeredCatalogue() throws {
        #expect(EffectCatalog.all.count == 34)
        #expect(EffectCatalog.offered.count == 34)
        #expect(Set(EffectCatalog.offered).count == 34)
        let offered = EffectCatalog.offered.compactMap(EffectCatalog.descriptor)
        #expect(offered.count == 34, "every offered effect is in the catalog")
        #expect(Set(offered.map(\.emoji)).count == 34, "each offered effect has its own emoji")
        #expect(EffectCatalog.featured.allSatisfy(EffectCatalog.isOffered))
        #expect(EffectCatalog.effects(in: .love).allSatisfy { EffectCatalog.isOffered($0.id) })
        let retired = EffectID("champagne")
        #expect(!EffectCatalog.isOffered(retired))
        #expect(EffectResolver.resolve(EffectModule.Root(effect: retired, text: nil, seed: 1), eventID: try EventID("$old")) == nil,
                "legacy archive IDs are dropped in pre-release dev (ADR-0034)")
    }

    @Test("effects engine: an unknown effect or intensity from a newer client degrades, never breaks (D158)")
    func effectForwardCompatible() throws {
        func envelope(_ data: String) -> InteractiveEnvelope {
            InteractiveEnvelope(role: .root, kind: .effect, version: 1, op: nil, opID: nil, data: Data(data.utf8), relatesTo: nil)
        }
        #expect(EffectModule.decode(envelope(#"{"effect":"laser_show"}"#)) == nil, "unknown effect: the fallback text shows")
        let loud = try #require(EffectModule.decode(envelope(#"{"effect":"frost_explosion","intensity":9}"#)))
        #expect(EffectResolver.resolve(loud, eventID: try EventID("$x"))?.intensity == .epic)
        let old = try #require(EffectModule.decode(envelope(#"{"effect":"heart_explosion","seed":3}"#)))
        #expect(EffectResolver.resolve(old, eventID: try EventID("$x"))?.intensity == .normal)
        #expect(EffectIntensity(wire: 0) == .subtle && EffectIntensity(wire: nil) == .normal)
    }

    @Test("unknown kind and newer version render as fallback")
    func fallbackKinds() throws {
        func root(_ kind: String, _ version: Int) -> InteractiveEvent {
            Self.event("$r", Self.ann, 0, Self.json(["type": "m.room.message", "content": [
                "msgtype": "m.text", "body": "x",
                "one.mbm.halo.interactive": ["kind": kind, "v": version, "data": [:] as [String: Any]] as [String: Any],
            ] as [String: Any]]))
        }
        let id = try EventID("$r")
        #expect(InteractiveTimelineState([root("play.chess", 1)])[id] == .fallback(.unknownKind))
        #expect(InteractiveTimelineState([root("play.dice", 2)])[id] == .fallback(.newerVersion))
        #expect(InteractiveTimelineState([root("play.dice", 1)])[id] == .fallback(.invalid))
    }

    // MARK: List reduction

    @Test("ticks, last writer wins in server order, duplicates by op_id apply once")
    func listOrder() throws {
        let tick = Self.event("$a", Self.bob, 2_000, Self.updateEvent(op: "item.check", opID: "op1", data: ["item": "k3f9q2", "checked": true]))
        let untick = Self.event("$b", Self.ann, 3_000, Self.updateEvent(op: "item.check", opID: "op2", data: ["item": "k3f9q2", "checked": false]))
        let replay = Self.event("$c", Self.bob, 4_000, Self.updateEvent(op: "item.check", opID: "op1", data: ["item": "k3f9q2", "checked": true]))
        let state = try #require(Self.list([replay, untick, tick]))
        #expect(state.items[0].isChecked == false, "op2 is last; the replayed op1 is a duplicate")
        #expect(state.lastChange?.sender == Self.ann)
        let state2 = try #require(Self.list([tick]))
        #expect(state2.items[0].isChecked && state2.items[0].checkedBy == Self.bob)
        #expect(InteractiveTimelineState([Self.root, tick]).hiddenEventIDs == [try EventID("$a")])
    }

    @Test("permissions: only the creator closes, edits others' items or assigns others")
    func listPermissions() throws {
        let add = Self.event("$1", Self.bob, 2_000, Self.updateEvent(op: "item.add", opID: "1", data: ["item": ["id": "bobitm", "text": "Eggs"]]))
        let bobEditsAnns = Self.event("$2", Self.bob, 3_000, Self.updateEvent(op: "item.edit", opID: "2", data: ["item": "k3f9q2", "text": "Oat milk"]))
        let bobEditsOwn = Self.event("$3", Self.bob, 3_100, Self.updateEvent(op: "item.edit", opID: "3", data: ["item": "bobitm", "text": "Brown eggs"]))
        let bobCloses = Self.event("$4", Self.bob, 3_200, Self.updateEvent(op: "list.close", opID: "4", data: [:]))
        let bobAssignsAnn = Self.event("$5", Self.bob, 3_300, Self.updateEvent(op: "item.assign", opID: "5", data: ["item": "k3f9q2", "assignee": "@ann:example.org"]))
        let bobTakes = Self.event("$6", Self.bob, 3_400, Self.updateEvent(op: "item.assign", opID: "6", data: ["item": "bobitm", "assignee": "@bob:example.org"]))
        let state = try #require(Self.list([add, bobEditsAnns, bobEditsOwn, bobCloses, bobAssignsAnn, bobTakes]))
        #expect(state.items.map(\.text) == ["Milk", "Brown eggs"])
        #expect(!state.isClosed)
        #expect(state.items[0].assignee == nil && state.items[1].assignee == Self.bob)

        let annCloses = Self.event("$7", Self.ann, 5_000, Self.updateEvent(op: "list.close", opID: "7", data: [:]))
        let lateTick = Self.event("$8", Self.bob, 6_000, Self.updateEvent(op: "item.check", opID: "8", data: ["item": "k3f9q2", "checked": true]))
        let closed = try #require(Self.list([add, annCloses, lateTick]))
        #expect(closed.isClosed && !closed.items[0].isChecked, "a closed list takes no item changes")
    }

    @Test("removal is a tombstone; a reused item ID is ignored; redacted ops don't apply")
    func listTombstones() throws {
        let remove = Self.event("$1", Self.ann, 2_000, Self.updateEvent(op: "item.remove", opID: "1", data: ["item": "k3f9q2"]))
        let readd = Self.event("$2", Self.bob, 3_000, Self.updateEvent(op: "item.add", opID: "2", data: ["item": ["id": "k3f9q2", "text": "Again"]]))
        let redacted = Self.event("$3", Self.bob, 4_000, Self.updateEvent(op: "item.add", opID: "3", data: ["item": ["id": "zzzzzz", "text": "Gone"]]), redacted: true)
        let state = try #require(Self.list([remove, readd, redacted]))
        #expect(state.items.isEmpty)
    }

    @Test("any permutation of the same events gives the same state")
    func permutations() throws {
        var generator = SeededRandomNumberGenerator(seed: 99)
        let users = [Self.ann, Self.bob]
        let ops = ["item.check", "item.add", "item.edit", "item.remove", "item.assign", "list.close", "list.reopen"]
        var events: [InteractiveEvent] = []
        for index in 0..<40 {
            let op = ops[Int.random(in: 0..<ops.count, using: &generator)]
            let item = ["k3f9q2", "aaaaaa", "bbbbbb"][Int.random(in: 0..<3, using: &generator)]
            let data: [String: Any] = switch op {
            case "item.add": ["item": ["id": item, "text": "T\(index)"]]
            case "item.check": ["item": item, "checked": Bool.random(using: &generator)]
            case "item.edit": ["item": item, "text": "E\(index)"]
            case "item.assign": ["item": item, "assignee": users[Int.random(in: 0...1, using: &generator)].rawValue]
            default: ["item": item]
            }
            // Equal timestamps on purpose: the event ID breaks the tie.
            events.append(Self.event("$e\(index)", users[Int.random(in: 0...1, using: &generator)], Int64(Int.random(in: 0..<10, using: &generator)),
                                     Self.updateEvent(op: op, opID: "o\(Int.random(in: 0..<30, using: &generator))", data: data)))
        }
        let expected = Self.list(events)
        for _ in 0..<50 {
            #expect(Self.list(events.shuffled(using: &generator)) == expected)
        }
    }

    @Test("ADR-0013 custom shared recipe transport round-trips with deterministic seed and enforces 32 KB limit")
    func customSharedRecipeTransport() throws {
        let sampleJSON = #"{"format":"halo-emoji.recipe","schema":5,"id":"custom.spark"}"#
        let outgoing = try EffectModule.outgoingCustomRecipe(
            EffectID("custom.spark"),
            recipeJSON: sampleJSON,
            text: "Custom spark!",
            intensity: .epic,
            seed: 123_456
        )
        let object = try #require(try JSONSerialization.jsonObject(with: outgoing.payload) as? [String: Any])
        let data = try JSONSerialization.data(withJSONObject: try #require(object["data"]))
        let decoded = try JSONDecoder().decode(EffectModule.Root.self, from: data)
        #expect(decoded.effect == EffectID("custom.spark"))
        #expect(decoded.recipe == sampleJSON)
        #expect(decoded.seed == 123_456)
        #expect(decoded.intensity == EffectIntensity.epic.rawValue)

        let eventID = try EventID("$custom_recipe_1")
        let req = try #require(EffectResolver.resolve(decoded, eventID: eventID))
        #expect(req.seed == 123_456)
        #expect(req.recipe == sampleJSON)
        #expect(req.presentation == EffectPresentation.fullScreen)

        // Over 32 KB wire limit (ADR-0013 W1) must be rejected.
        let oversized = String(repeating: "a", count: EffectModule.maximumRecipeBytes + 1)
        #expect(throws: HaloError.self) {
            _ = try EffectModule.outgoingCustomRecipe(EffectID("custom.big"), recipeJSON: oversized, text: nil)
        }
    }

    @Test("outgoing list root, silent op and assignment")
    func listOutgoing() throws {
        var generator = SeededRandomNumberGenerator(seed: 1)
        let id = ListModule.newItemID(using: &generator)
        #expect(id.count == 6)
        let root = ListModule.Root(title: "Groceries", mode: .checklist, items: [.init(id: id, text: "Milk")])
        let outgoing = try ListModule.outgoingRoot(root)
        #expect(outgoing.role == .root && outgoing.body == "☑️ Checklist: Groceries\n• Milk")
        struct Check: Encodable { let item: String; let checked: Bool }
        let tick = try ListModule.outgoingOperation(.check, data: Check(item: id, checked: true), root: Self.rootID, opID: "x")
        #expect(tick.role == .update && tick.relatesTo == Self.rootID)
        let item = try #require(Self.list([])?.items.first)
        let assign = try ListModule.outgoingAssignment(item: item, to: Self.bob, assigneeName: "Bob", root: Self.rootID, opID: "y")
        #expect(assign.role == .notifyUpdate && assign.mentions == [Self.bob] && assign.body == "📌 assigned “Milk” to Bob")
        #expect(throws: HaloError.invalidInput("LIST")) { try ListModule.outgoingRoot(.init(title: " ", mode: .todo, items: [])) }
    }

    @Test("pendingObject decodes unconfirmed effect and dice roots and skips stateful or non-root envelopes")
    func pendingInteractiveObjects() throws {
        let effectData = try JSONEncoder().encode(EffectModule.Root(effect: .fireworkBurst, text: "Boom!", seed: 7))
        let effectEnvelope = InteractiveEnvelope(role: .root, kind: .effect, version: 1, data: effectData)
        #expect(InteractiveTimelineState.pendingObject(for: effectEnvelope)
                == .effect(EffectModule.Root(effect: .fireworkBurst, text: "Boom!", seed: 7)))

        let customRecipe = #"{"format":"halo-emoji.recipe","schema":5,"id":"custom.spark"}"#
        let customData = try JSONEncoder().encode(EffectModule.Root(effect: EffectID("custom.spark"), seed: 9, recipe: customRecipe))
        let customEnvelope = InteractiveEnvelope(role: .root, kind: .effect, version: 1, data: customData)
        #expect(InteractiveTimelineState.pendingObject(for: customEnvelope)
                == .effect(EffectModule.Root(effect: EffectID("custom.spark"), seed: 9, recipe: customRecipe)))

        let diceData = try JSONEncoder().encode(DiceModule.Roll(sides: 6, values: [3, 5]))
        let diceEnvelope = InteractiveEnvelope(role: .root, kind: .dice, version: 1, data: diceData)
        #expect(InteractiveTimelineState.pendingObject(for: diceEnvelope)
                == .dice(DiceModule.Roll(sides: 6, values: [3, 5])))

        let listData = try JSONEncoder().encode(ListModule.Root(title: "Tasks", mode: .todo, items: []))
        let listEnvelope = InteractiveEnvelope(role: .root, kind: .list, version: 1, data: listData)
        #expect(InteractiveTimelineState.pendingObject(for: listEnvelope) == nil)

        let updateEnvelope = InteractiveEnvelope(role: .update, kind: .effect, version: 1, op: "x", opID: "op1", data: effectData, relatesTo: Self.rootID)
        #expect(InteractiveTimelineState.pendingObject(for: updateEnvelope) == nil)

        let unknownEnvelope = InteractiveEnvelope(role: .root, kind: InteractiveKind(rawValue: "other.widget"), version: 1, data: Data("{}".utf8))
        #expect(InteractiveTimelineState.pendingObject(for: unknownEnvelope) == .fallback(.unknownKind))

        let newerEnvelope = InteractiveEnvelope(role: .root, kind: .effect, version: 99, data: effectData)
        #expect(InteractiveTimelineState.pendingObject(for: newerEnvelope) == .fallback(.newerVersion))
    }
}
