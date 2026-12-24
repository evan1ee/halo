import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// The Coin ledgers every Halo client must judge alike. This suite owns docs/coin/conformance/coin_reducer_v1.json; the web client
/// checks the same file (web/src/domain/__tests__/coinConformance.test.ts). After a deliberate rule change, write it again with
/// `HALO_WRITE_VECTORS=1 swift test --package-path ios/Packages/HaloCore --filter CoinConformanceTests`.
@Suite("Coin conformance vectors (shared with Halo Web)")
struct CoinConformanceTests {
    typealias F = CoinFixture

    struct Vector: Encodable {
        struct Position: Encodable {
            let seq: Int64, hash: String, eventID: String
            init(_ position: CoinChainPosition) { seq = position.seq; hash = position.hash; eventID = position.eventID.rawValue }
        }

        struct Expected: Encodable {
            let status: String, currencyName: String, supplyCap: Int64?, coordinatorUser: String, coordinatorDevice: String
            let epoch: Int64, supply: Int64, balances: [String: Int64], head: Position, history: [String], pendingIntents: [String]
            let issues: [String], forkPoint: Position?
        }

        let name: String
        let genesis: CoinEvent
        let events: [CoinEvent]
        /// Nil when the genesis makes no ledger.
        let expected: Expected?

        init(_ name: String, genesis: CoinEvent = F.genesis(), _ events: [CoinEvent]) {
            self.name = name
            self.genesis = genesis
            self.events = events
            expected = CoinReducer.reduce(genesis: genesis, events: events).map { state in
                Expected(status: state.status.rawValue, currencyName: state.currency.name, supplyCap: state.supplyCap,
                         coordinatorUser: state.coordinator.user.rawValue, coordinatorDevice: state.coordinator.device.rawValue,
                         epoch: state.epoch, supply: state.supply,
                         balances: Dictionary(uniqueKeysWithValues: state.balances.map { ($0.key.rawValue, $0.value) }),
                         head: Position(state.head), history: state.history.map(\.op), pendingIntents: state.pendingIntents.map(\.rawValue),
                         issues: state.issues.map { "\($0.eventID.rawValue) \($0.reason.rawValue)" }, forkPoint: state.forkPoint.map(Position.init))
            }
        }
    }

    @Test("The committed vectors are what this reducer gives")
    func vectors() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let vectors = Self.basics() + Self.unreadable() + Self.forks() + Self.unproven() + Self.intents() + Self.limits()
        #expect(Set(vectors.map(\.name)).count == vectors.count)
        let data = try encoder.encode(vectors) + Data("\n".utf8)
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<7 { root.deleteLastPathComponent() }
        let file = root.appendingPathComponent("docs/coin/conformance/coin_reducer_v1.json")
        if ProcessInfo.processInfo.environment["HALO_WRITE_VECTORS"] == "1" { try data.write(to: file) }
        // Compared as values: Foundation lays out JSON slightly differently on Linux.
        let committed = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? NSArray
        let current = try JSONSerialization.jsonObject(with: data) as? NSArray
        #expect(committed == current, "docs/coin/conformance/coin_reducer_v1.json no longer matches the reducer")
    }

    // MARK: Ledgers

    static func minted(_ amount: Int64 = 100) -> CoinChain {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: amount), id: "m1")
        return chain
    }

    /// Bob has 100, sends Carol 30, and Alice settles it.
    static func transfer(expiresAt: Int64? = nil) -> (chain: CoinChain, intent: CoinEvent) {
        var chain = minted()
        let intent = F.intent("i1", from: F.bob, .transfer(to: F.carol), amount: 30, expiresAt: expiresAt)
        chain.append(.transfer(intent: intent.eventID, from: F.bob, to: F.carol, amount: 30), id: "t1")
        return (chain, intent)
    }

    static func malformed(_ event: CoinEvent, _ change: (inout CoinWire.Object) -> Void) -> CoinEvent {
        guard case .content(let value) = event.payload, var object = value.object else { return event }
        change(&object)
        return CoinEvent(eventID: event.eventID, room: event.room, sender: event.sender, senderDevice: event.senderDevice,
                         timestamp: event.timestamp, type: event.type, relatesTo: event.relatesTo, payload: .content(.object(object)))
    }

    static func basics() -> [Vector] {
        let (chain, intent) = transfer()
        var others = CoinChain()
        others.append(.mint(to: .treasury, amount: 500), id: "m")
        others.append(.systemTransfer(to: F.bob, amount: 200, reason: "Welcome"), id: "s")
        others.append(.reward(to: F.carol, amount: 50, reason: "Best review"), id: "r")
        let burn = F.intent("b", from: F.bob, .burn, amount: 200)
        others.append(.burn(intent: burn.eventID, from: F.bob, amount: 200), id: "burn")
        others.append(.checkpoint(supply: 350, balances: [.treasury: 300, CoinAccount(F.carol): 50]), id: "cp")
        others.append(.update(name: "Stars ⭐️", supplyCap: 2_000), id: "u")

        var handed = minted()
        handed.append(.authority(CoinCoordinator(user: F.bob, device: F.bobDevice)), id: "hand")
        var stale = handed
        stale.append(.mint(to: CoinAccount(F.alice), amount: 99), id: "stale", epoch: 0)
        handed.append(.mint(to: CoinAccount(F.carol), amount: 7), id: "bobmint", by: F.bob, device: F.bobDevice)

        let bad = malformed(F.genesis()) { $0["seq"] = .integer(1) }
        return [
            Vector("genesis only", []),
            Vector("mint and settled transfer", chain.events + [intent]),
            Vector("arrival order does not matter", [intent] + chain.events.reversed()),
            Vector("treasury, reward, burn, checkpoint and update", others.events + [burn]),
            Vector("authority moves to another device", handed.events + stale.events.suffix(1)),
            Vector("redacted genesis is no ledger", genesis: F.redacted(F.genesis()), []),
            Vector("undecryptable genesis is no ledger", genesis: F.undecryptable(F.genesis()), []),
            Vector("malformed genesis is no ledger", genesis: bad, []),
        ]
    }

    static func unreadable() -> [Vector] {
        var chain = minted(10)
        chain.append(.mint(to: CoinAccount(F.bob), amount: 20), id: "m2")
        chain.append(.mint(to: CoinAccount(F.bob), amount: 30), id: "m3")
        let entries = chain.events
        let (settled, intent) = transfer()
        var noDevice = minted()
        noDevice.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "nodev", device: nil)
        noDevice.append(.mint(to: CoinAccount(F.bob), amount: 2), id: "after")
        var orphan = CoinChain()
        orphan.append(.mint(to: CoinAccount(F.eve), amount: 1), id: "orphan", by: F.eve, device: F.eveDevice, prev: String(repeating: "0", count: 64))
        var onInvalid = minted(10)
        onInvalid.append(.transfer(intent: intent.eventID, from: F.bob, to: F.carol, amount: 50), id: "bad")
        onInvalid.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "after")
        onInvalid.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "after2")
        let noise = F.intent("x", from: F.eve, .burn, amount: 1)
        let edit = malformed(entries[1]) { $0["m.relates_to"] = .object(["rel_type": .string("m.replace"), "event_id": .string("$m2")]) }
        return [
            Vector("missing entry in the middle", [entries[0], entries[2]]),
            Vector("undecryptable entry in the middle", [entries[0], F.undecryptable(entries[1]), entries[2]]),
            Vector("undecryptable entry at the end", [entries[0], entries[1], F.undecryptable(entries[2])]),
            Vector("redacted entry in the middle", [entries[0], F.redacted(entries[1]), entries[2]]),
            Vector("redacted entry at the end", [entries[0], entries[1], F.redacted(entries[2])]),
            Vector("malformed entry at the end", [entries[0], entries[1], malformed(entries[2]) { $0["amount"] = .integer(0) }]),
            Vector("newer protocol version", [entries[0], malformed(entries[1]) { $0["v"] = .integer(2) }]),
            Vector("an edit never counts", [entries[0], edit]),
            Vector("a redacted copy beats a readable one", [entries[0], entries[1], F.redacted(entries[1])]),
            Vector("a readable copy beats an undecryptable one", [F.undecryptable(entries[0]), entries[0]]),
            Vector("unknown coordinator device", noDevice.events),
            Vector("strangers cannot make a ledger incomplete", entries + orphan.events + [F.undecryptable(noise), F.redacted(noise)]),
            Vector("entry built on an invalid one", onInvalid.events + [intent]),
            Vector("settlement whose request is missing", settled.events),
            Vector("settlement whose request is undecryptable", settled.events + [F.undecryptable(intent)]),
            Vector("settlement whose request was redacted", settled.events + [F.redacted(intent)]),
        ]
    }

    static func forks() -> [Vector] {
        let base = minted(10)
        var left = base, right = base
        left.append(.mint(to: CoinAccount(F.bob), amount: 5), id: "left")
        right.append(.mint(to: CoinAccount(F.carol), amount: 5), id: "right")
        var resolved = left
        resolved.append(.resolve(abandon: [right.head]), id: "resolve", device: F.aliceOtherDevice)
        resolved.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "after")
        var counter = right
        counter.append(.resolve(abandon: [left.head]), id: "counter")
        var taken = base
        taken.append(.takeover(CoinCoordinator(user: F.bob, device: F.bobDevice), abandon: [left.head]), id: "take", device: F.aliceOtherDevice)
        taken.append(.mint(to: CoinAccount(F.carol), amount: 3), id: "bm", by: F.bob, device: F.bobDevice)
        var stranger = base
        stranger.append(.takeover(CoinCoordinator(user: F.eve, device: F.eveDevice), abandon: []), id: "evetake", by: F.eve, device: F.eveDevice)
        var otherDevice = base
        otherDevice.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "pad", device: F.aliceOtherDevice)
        let first = base.events[0]
        let copy = CoinEvent(eventID: F.id("m1-copy"), room: first.room, sender: first.sender, senderDevice: first.senderDevice,
                             timestamp: first.timestamp + 5, type: first.type, relatesTo: first.relatesTo, payload: first.payload)
        return [
            Vector("fork freezes the ledger", base.events + left.events.suffix(1) + right.events.suffix(1)),
            Vector("fork the issuer resolved", resolved.events + right.events.suffix(1)),
            Vector("branches that abandon each other", resolved.events + counter.events.suffix(2)),
            Vector("takeover abandons the old coordinator's entry", taken.events + left.events.suffix(1)),
            Vector("only the issuer takes over", stranger.events),
            Vector("only the pinned device writes", otherDevice.events),
            Vector("the same entry twice is a duplicate", left.events + [copy]),
        ]
    }

    /// Events marked `unproven`: the sending device isn't known to be the sender's. Without the mark an event is proven.
    static func unproven() -> [Vector] {
        let base = minted(10)
        let eve = CoinCoordinator(user: F.eve, device: F.eveDevice)
        var takeover = base, resolve = base, mint = base, deviceless = base, real = base, stranger = base, otherDevice = base
        takeover.append(.takeover(eve, abandon: []), id: "take", device: F.eveDevice)
        takeover.append(.mint(to: CoinAccount(F.eve), amount: 99), id: "loot", by: F.eve, device: F.eveDevice)
        resolve.append(.resolve(abandon: [String(repeating: "a", count: 64)]), id: "resolve", device: F.eveDevice)
        mint.append(.mint(to: CoinAccount(F.eve), amount: 99), id: "mint")
        deviceless.append(.mint(to: CoinAccount(F.eve), amount: 99), id: "nodev", device: nil)
        real.append(.mint(to: CoinAccount(F.bob), amount: 5), id: "real")
        stranger.append(.takeover(eve, abandon: []), id: "stranger", by: F.eve, device: F.eveDevice)
        otherDevice.append(.mint(to: CoinAccount(F.eve), amount: 9), id: "pad", device: F.aliceOtherDevice)
        var forked = base, right = base
        forked.append(.mint(to: CoinAccount(F.bob), amount: 5), id: "left")
        right.append(.mint(to: CoinAccount(F.carol), amount: 5), id: "right")
        let forkEvents = base.events + forked.events.suffix(1) + right.events.suffix(1)
        forked.append(.resolve(abandon: [right.head]), id: "fix", device: F.eveDevice)
        var orphan = CoinChain()
        orphan.append(.resolve(abandon: [String(repeating: "a", count: 64)]), id: "orphan", device: F.eveDevice, seq: 2, prev: String(repeating: "0", count: 64))
        let (settled, intent) = transfer()
        let take = takeover.events[1]
        return [
            Vector("unproven takeover", base.events + [take.unproven()] + takeover.events.suffix(1)),
            Vector("the same takeover proven later", base.events + [take.unproven(), take]),
            Vector("unproven resolve", base.events + [resolve.events[1].unproven()]),
            Vector("unproven resolve leaves a fork frozen", forkEvents + [forked.events[2].unproven()]),
            Vector("unproven mint naming the pinned device", base.events + [mint.events[1].unproven()]),
            Vector("unproven mint from an unknown device", base.events + [deviceless.events[1].unproven()]),
            Vector("a proven entry beats an unproven takeover", real.events + [take.unproven()]),
            Vector("an unproven entry of a stranger or another device", base.events + [stranger.events[1].unproven(), otherDevice.events[1].unproven()]),
            Vector("unproven entry behind a gap", base.events + [orphan.events[0].unproven()]),
            Vector("unproven entry behind a gap the chain has passed", real.events + [orphan.events[0].unproven()]),
            Vector("unproven request", minted().events + [intent.unproven()]),
            Vector("settlement of an unproven request", settled.events + [intent.unproven()]),
            Vector("unproven genesis is no ledger", genesis: F.genesis().unproven(), base.events),
        ]
    }

    static func intents() -> [Vector] {
        let (settled, intent) = transfer()
        let retry = F.intent("i2", from: F.bob, .transfer(to: F.carol), amount: 30, opID: "op-i1", at: 2_001)
        var twice = settled
        twice.append(.transfer(intent: retry.eventID, from: F.bob, to: F.carol, amount: 30), id: "copy")
        let (expired, old) = transfer(expiresAt: 2_500)
        var refused = minted(10)
        let big = F.intent("big", from: F.bob, .transfer(to: F.carol), amount: 11)
        refused.append(.reject(intent: big.eventID, reason: .insufficientBalance), id: "rej")
        var overdraw = minted(10)
        overdraw.append(.transfer(intent: big.eventID, from: F.bob, to: F.carol, amount: 11), id: "over")
        let later = F.intent("later", from: F.carol, .burn, amount: 1, at: 9_000)
        let sooner = F.intent("sooner", from: F.carol, .burn, amount: 1, at: 8_000)
        let long = String(repeating: "👩‍👩‍👧", count: 200)
        return [
            Vector("a request is settled once per op_id", twice.events + [intent, retry]),
            Vector("the same request twice is pending once", minted().events + [intent, retry]),
            Vector("expired request", expired.events + [old]),
            Vector("rejected request", refused.events + [big]),
            Vector("rejection of a request not held here", refused.events),
            Vector("insufficient balance", overdraw.events + [big]),
            Vector("pending requests are in time order", minted().events + [later, sooner]),
            Vector("a memo is counted in characters", [malformed(later) { $0["memo"] = .string(long) },
                                                       malformed(sooner) { $0["memo"] = .string(long + "a") }]),
        ]
    }

    static func limits() -> [Vector] {
        let max = CoinProtocol.maximumAmount
        var capped = CoinChain()
        capped.append(.mint(to: CoinAccount(F.bob), amount: 1_000_000), id: "full")
        var over = capped, lower = capped
        over.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "over")
        lower.append(.update(name: nil, supplyCap: 999_999), id: "lower")
        let uncapped = F.genesis(cap: nil)
        var huge = CoinChain(genesis: uncapped)
        huge.append(.mint(to: CoinAccount(F.bob), amount: max), id: "max")
        huge.append(.mint(to: CoinAccount(F.carol), amount: 1), id: "overflow")
        var wrongPlace = minted(), wrongEpoch = minted(), checkpoint = minted()
        wrongPlace.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "seq", seq: 5)
        wrongEpoch.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "epoch", epoch: 3)
        checkpoint.append(.checkpoint(supply: 100, balances: [CoinAccount(F.bob): 99, .treasury: 1]), id: "wrong")
        return [
            Vector("supply cap", over.events + lower.events.suffix(1)),
            Vector("largest supply", genesis: uncapped, huge.events),
            Vector("wrong sequence number or epoch", wrongPlace.events + wrongEpoch.events.suffix(1)),
            Vector("checkpoint that disagrees", checkpoint.events),
        ]
    }
}
