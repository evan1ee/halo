import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// Builds Coin events the way writers will: content from `CoinWire`, hashes from `CoinHash`, so the wire shape is tested too.
struct CoinFixture {
    // swiftlint:disable force_try
    static let alice = try! UserID("@alice:x.org")  // issuer and first coordinator
    static let bob = try! UserID("@bob:x.org")
    static let carol = try! UserID("@carol:y.org")  // another homeserver
    static let eve = try! UserID("@eve:x.org")  // a room member with no authority
    static let aliceDevice = try! DeviceID("ALICEDEV")
    static let aliceOtherDevice = try! DeviceID("ALICEPAD")
    static let bobDevice = try! DeviceID("BOBDEV")
    static let eveDevice = try! DeviceID("EVEDEV")
    static let room = try! RoomID("!room:x.org")
    static let otherRoom = try! RoomID("!other:x.org")
    static let ledger = try! EventID("$genesis")
    // swiftlint:enable force_try

    static let currency = CoinCurrency(code: "STAR", name: "Book club stars", decimals: 0)
    static let coordinator = CoinCoordinator(user: alice, device: aliceDevice)

    static func genesis(cap: Int64? = 1_000_000, coordinator: CoinCoordinator = coordinator, sender: UserID = alice) -> CoinEvent {
        let content = CoinWire.content(of: CoinWire.Genesis(currency: currency, supplyCap: cap, coordinator: coordinator))
        return CoinEvent(eventID: ledger, room: room, sender: sender, senderDevice: aliceDevice, timestamp: 1_000,
                         type: CoinEventType.config.rawValue, relatesTo: nil, payload: .content(.object(content)))
    }

    static func genesisHash(_ genesis: CoinEvent) -> String {
        guard case .content(let value) = genesis.payload, let object = value.object else { return "" }
        return CoinHash.entryHash(type: CoinEventType.config.rawValue, content: object, sender: genesis.sender, room: genesis.room, ledger: nil)
    }

    static func id(_ raw: String) -> EventID {
        // swiftlint:disable:next force_try
        try! EventID("$" + raw)
    }

    static func intent(_ raw: String, from sender: UserID, _ action: CoinWire.Action, amount: Int64, opID: String? = nil,
                       expiresAt: Int64? = nil, at time: Int64 = 2_000, room: RoomID = room) -> CoinEvent {
        let intent = CoinWire.Intent(opID: opID ?? "op-\(raw)", action: action, amount: amount, expiresAt: expiresAt)
        return CoinEvent(eventID: id(raw), room: room, sender: sender, senderDevice: nil, timestamp: time,
                         type: CoinEventType.intent.rawValue, relatesTo: ledger,
                         payload: .content(.object(CoinWire.content(of: intent, ledger: ledger))))
    }

    static func redacted(_ event: CoinEvent) -> CoinEvent {
        CoinEvent(eventID: event.eventID, room: event.room, sender: event.sender, senderDevice: event.senderDevice,
                  timestamp: event.timestamp, type: event.type, relatesTo: event.relatesTo, payload: .redacted)
    }

    static func undecryptable(_ event: CoinEvent) -> CoinEvent {
        CoinEvent(eventID: event.eventID, room: event.room, sender: event.sender, senderDevice: nil, timestamp: event.timestamp,
                  type: nil, relatesTo: event.relatesTo, payload: .undecryptable)
    }
}

/// A chain under construction; a value type, so a copy is a branch.
struct CoinChain {
    var head: String
    var seq: Int64 = 0
    var epoch: Int64 = 0
    var events: [CoinEvent] = []
    var time: Int64 = 3_000

    init(genesis: CoinEvent = CoinFixture.genesis()) { head = CoinFixture.genesisHash(genesis) }

    /// Appends an entry written by `sender` from `device`; `seq`, `prev` and `epoch` can be forced to make invalid entries.
    @discardableResult
    mutating func append(_ operation: CoinWire.Operation, id raw: String, by sender: UserID = CoinFixture.alice,
                         device: DeviceID? = CoinFixture.aliceDevice, epoch forcedEpoch: Int64? = nil, seq forcedSeq: Int64? = nil,
                         prev forcedPrev: String? = nil, at forcedTime: Int64? = nil) -> CoinEvent {
        let entryEpoch: Int64
        switch operation {
        case .authority, .takeover: entryEpoch = forcedEpoch ?? epoch + 1
        default: entryEpoch = forcedEpoch ?? epoch
        }
        let entry = CoinWire.Entry(seq: forcedSeq ?? seq + 1, prev: forcedPrev ?? head, epoch: entryEpoch, operation: operation)
        let content = CoinWire.content(of: entry, ledger: CoinFixture.ledger)
        time += 10
        let event = CoinEvent(eventID: CoinFixture.id(raw), room: CoinFixture.room, sender: sender, senderDevice: device,
                              timestamp: forcedTime ?? time, type: operation.eventType.rawValue, relatesTo: CoinFixture.ledger,
                              payload: .content(.object(content)))
        head = CoinHash.entryHash(type: operation.eventType.rawValue, content: content, sender: sender, room: CoinFixture.room,
                                  ledger: CoinFixture.ledger)
        seq = entry.seq
        epoch = entryEpoch
        events.append(event)
        return event
    }
}

@Suite("CoinReducer (M27-1)")
struct CoinReducerTests {
    typealias F = CoinFixture
    var alice: CoinAccount { CoinAccount(F.alice) }
    var bob: CoinAccount { CoinAccount(F.bob) }
    var carol: CoinAccount { CoinAccount(F.carol) }

    func reduce(_ events: [CoinEvent], genesis: CoinEvent = F.genesis()) throws -> CoinLedgerState {
        try #require(CoinReducer.reduce(genesis: genesis, events: events))
    }

    func reasons(_ state: CoinLedgerState, _ raw: String) -> Set<CoinIssueReason> {
        Set(state.issues.filter { $0.eventID == F.id(raw) }.map(\.reason))
    }

    /// Alice mints 100 to Bob; Bob asks to send 30 to Carol (on another homeserver); Alice settles it.
    func basicChain() -> (chain: CoinChain, intents: [CoinEvent]) {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 100), id: "mint")
        let intent = F.intent("i1", from: F.bob, .transfer(to: F.carol), amount: 30)
        chain.append(.transfer(intent: intent.eventID, from: F.bob, to: F.carol, amount: 30), id: "t1")
        return (chain, [intent])
    }

    // MARK: Basics

    @Test("A genesis alone is a complete, empty ledger")
    func genesisOnly() throws {
        let state = try reduce([])
        #expect(state.status == .complete)
        #expect(state.head.seq == 0 && state.head.eventID == F.ledger)
        #expect(state.balances.isEmpty && state.supply == 0)
        #expect(state.issuer == F.alice && state.coordinator == F.coordinator && state.currency == F.currency)
        #expect(state.supplyCap == 1_000_000)
    }

    @Test("Mint and an intent-backed transfer")
    func mintAndTransfer() throws {
        let (chain, intents) = basicChain()
        let state = try reduce(chain.events + intents)
        #expect(state.status == .complete)
        #expect(state.balance(of: bob) == 70 && state.balance(of: carol) == 30 && state.supply == 100)
        #expect(state.head.seq == 2 && state.history.map(\.op) == ["mint", "transfer"])
        #expect(state.pendingIntents.isEmpty)
        #expect(state.issues.isEmpty)
    }

    @Test("Burn, reward, treasury and system transfer")
    func otherSettlements() throws {
        var chain = CoinChain()
        chain.append(.mint(to: .treasury, amount: 500), id: "m")
        chain.append(.systemTransfer(to: F.bob, amount: 200, reason: "Welcome"), id: "s")
        chain.append(.reward(to: F.carol, amount: 50, reason: "Best review"), id: "r")
        let burn = F.intent("b", from: F.bob, .burn, amount: 20)
        chain.append(.burn(intent: burn.eventID, from: F.bob, amount: 20), id: "burn")
        let state = try reduce(chain.events + [burn])
        #expect(state.status == .complete)
        #expect(state.balance(of: .treasury) == 300 && state.balance(of: bob) == 180 && state.balance(of: carol) == 50)
        #expect(state.supply == 530)
    }

    @Test("A redacted, undecryptable or malformed genesis is no ledger")
    func invalidGenesis() {
        #expect(CoinReducer.reduce(genesis: F.redacted(F.genesis()), events: []) == nil)
        #expect(CoinReducer.reduce(genesis: F.undecryptable(F.genesis()), events: []) == nil)
        let bad = CoinEvent(eventID: F.ledger, room: F.room, sender: F.alice, senderDevice: F.aliceDevice, timestamp: 1,
                            type: CoinEventType.config.rawValue, relatesTo: nil,
                            payload: .content(.object(["v": .integer(1), "op": .string("genesis")])))
        #expect(CoinReducer.reduce(genesis: bad, events: []) == nil)
        var v2 = CoinWire.content(of: CoinWire.Genesis(currency: F.currency, supplyCap: nil, coordinator: F.coordinator))
        v2["v"] = .integer(2)
        let newer = CoinEvent(eventID: F.ledger, room: F.room, sender: F.alice, senderDevice: F.aliceDevice, timestamp: 1,
                              type: CoinEventType.config.rawValue, relatesTo: nil, payload: .content(.object(v2)))
        #expect(CoinReducer.reduce(genesis: newer, events: []) == nil)
    }

    // MARK: Determinism

    @Test("Any arrival order and duplicate copies give the same ledger (200 seeded shuffles)")
    func orderIndependence() throws {
        var (chain, intents) = basicChain()
        chain.append(.mint(to: CoinAccount(F.carol), amount: 5), id: "m2")
        let pending = F.intent("i2", from: F.carol, .transfer(to: F.bob), amount: 1, at: 9_000)
        let noise = F.intent("junk", from: F.eve, .burn, amount: 1)
        var forged = chain
        forged.append(.mint(to: CoinAccount(F.eve), amount: 1_000), id: "forged", by: F.eve, device: F.eveDevice)
        let all = chain.events + intents + [pending, noise, forged.events.last].compactMap { $0 }
        let expected = try reduce(all)
        var random = SeededRandomNumberGenerator(seed: 2_026_12_04)
        for _ in 0..<200 {
            var shuffled = all.shuffled(using: &random)
            if Bool.random(using: &random), let copy = shuffled.randomElement(using: &random) { shuffled.append(copy) }
            #expect(try reduce(shuffled) == expected)
        }
        #expect(expected.balance(of: carol) == 35 && expected.pendingIntents == [F.id("junk"), F.id("i2")])
    }

    // MARK: Authority

    @Test("Only the epoch's coordinator user on its pinned device may write; strangers can't fork or stall the ledger")
    func coordinatorAuthorization() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "ok")
        var wrongDevice = chain
        wrongDevice.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "pad", device: F.aliceOtherDevice)
        var stranger = chain
        stranger.append(.mint(to: CoinAccount(F.eve), amount: 1), id: "eve", by: F.eve, device: F.eveDevice)
        stranger.append(.mint(to: CoinAccount(F.eve), amount: 1), id: "eve2", by: F.eve, device: F.eveDevice)
        let events = chain.events + [wrongDevice.events.last].compactMap { $0 } + stranger.events.suffix(2)
        let state = try reduce(events)
        #expect(state.balance(of: bob) == 10 && state.head.eventID == F.id("ok"))
        #expect(reasons(state, "pad") == [.unauthorized])
        #expect(reasons(state, "eve") == [.unauthorized] && reasons(state, "eve2").isEmpty)
        // The coordinator's other device and the stranger are not counted as a fork or a gap.
        #expect(state.status == .complete)
    }

    @Test("A coordinator entry whose device is unknown stops the walk: incomplete, never complete without it (D192)")
    func unknownDevice() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "ok")
        chain.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "nodev", device: nil)
        chain.append(.mint(to: CoinAccount(F.bob), amount: 2), id: "after")
        let state = try reduce(chain.events)
        #expect(state.status == .incomplete && state.head.eventID == F.id("ok") && state.balance(of: bob) == 10)
        #expect(reasons(state, "nodev") == [.unknownDevice] && reasons(state, "after").isEmpty)
        // Alone at the end, it still isn't skipped: the ledger isn't complete without it.
        var tail = CoinChain()
        tail.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "ok")
        tail.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "nodev", device: nil)
        #expect(try reduce(tail.events).status == .incomplete)
    }

    @Test("An unproven entry decides nothing: the walk stops before it, whatever it says")
    func unprovenEntry() throws {
        var base = CoinChain()
        base.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "ok")
        let operations: [CoinWire.Operation] = [
            .takeover(CoinCoordinator(user: F.eve, device: F.eveDevice), abandon: []), .resolve(abandon: [String(repeating: "a", count: 64)]),
            .mint(to: CoinAccount(F.eve), amount: 1_000), .authority(CoinCoordinator(user: F.eve, device: F.eveDevice)),
        ]
        for operation in operations {
            var forged = base
            let event = forged.append(operation, id: "forged")
            forged.append(.mint(to: CoinAccount(F.eve), amount: 5), id: "after")
            let state = try reduce(base.events + [event.unproven()] + forged.events.suffix(1).map { $0.unproven() })
            #expect(state.status == .incomplete && state.isHeldByUnprovenOnly && state.head.eventID == F.id("ok"), "\(operation)")
            #expect(state.coordinator == F.coordinator && state.supply == 10 && reasons(state, "forged") == [.unprovenSender])
            // Proven later, for example because the device was signed: it counts, and the better copy wins in any order.
            #expect(try reduce(base.events + [event, event.unproven()]).head.eventID == F.id("forged"))
            #expect(try reduce(base.events + [event.unproven(), event]).head.eventID == F.id("forged"))
        }
    }

    @Test("A proven entry beats an unproven one in the same place, so a forged one can't stop a ledger for good")
    func provenBeatsUnproven() throws {
        var base = CoinChain()
        base.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "ok")
        var forged = base, real = base
        forged.append(.takeover(CoinCoordinator(user: F.eve, device: F.eveDevice), abandon: []), id: "forged", device: F.eveDevice)
        forged.append(.resolve(abandon: [String(repeating: "a", count: 64)]), id: "child", device: F.eveDevice)
        forged.append(.resolve(abandon: [String(repeating: "a", count: 64)]), id: "orphan", device: F.eveDevice, seq: 3, prev: String(repeating: "0", count: 64))
        real.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "r2")
        real.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "r3")
        let state = try reduce(real.events + forged.events.suffix(3).map { $0.unproven() })
        #expect(state.status == .complete && state.head.eventID == F.id("r3") && state.coordinator == F.coordinator)
        #expect(reasons(state, "forged") == [.unprovenSender] && reasons(state, "child") == [.unprovenSender])
        // Ahead of the chain, it still says that something may be missing.
        #expect(try reduce(base.events + forged.events.suffix(1).map { $0.unproven() }).status == .incomplete)
    }

    @Test("An unproven entry that couldn't be next anyway holds nothing up")
    func unprovenAndWrong() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "ok")
        var stranger = chain, otherDevice = chain, oldEpoch = chain
        stranger.append(.takeover(CoinCoordinator(user: F.eve, device: F.eveDevice), abandon: []), id: "eve", by: F.eve, device: F.eveDevice)
        otherDevice.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "pad", device: F.aliceOtherDevice)
        oldEpoch.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "epoch", epoch: 4)
        let state = try reduce(chain.events + [stranger, otherDevice, oldEpoch].flatMap { $0.events.suffix(1) }.map { $0.unproven() })
        #expect(state.status == .complete)
        #expect(reasons(state, "eve") == [.unauthorized] && reasons(state, "pad") == [.unauthorized] && reasons(state, "epoch") == [.wrongEpoch])
    }

    @Test("An unproven request is never pending and backs no settlement; an unproven genesis is no ledger")
    func unprovenRequestAndGenesis() throws {
        let (chain, intents) = basicChain()
        let forged = intents.map { $0.unproven() }
        let waiting = try reduce(Array(chain.events.prefix(1)) + forged)
        #expect(waiting.pendingIntents.isEmpty && waiting.status == .complete && reasons(waiting, "i1") == [.unprovenSender])
        let settled = try reduce(chain.events + forged)
        #expect(settled.status == .incomplete && !settled.isHeldByUnprovenOnly && settled.balance(of: bob) == 100)
        #expect(CoinReducer.reduce(genesis: F.genesis().unproven(), events: []) == nil)
    }

    @Test("An entry in the wrong epoch or with the wrong sequence number doesn't apply")
    func epochAndSequence() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "ok")
        var wrongEpoch = chain
        wrongEpoch.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "epoch", epoch: 3)
        var wrongSeq = chain
        wrongSeq.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "seq", seq: 5)
        let state = try reduce(chain.events + [wrongEpoch.events.last, wrongSeq.events.last].compactMap { $0 })
        #expect(reasons(state, "epoch") == [.wrongEpoch] && reasons(state, "seq") == [.wrongSequence])
        #expect(state.balance(of: bob) == 10 && state.status == .complete)
    }

    @Test("An authority transfer hands the chain to the new coordinator; the old one loses it")
    func authorityTransfer() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m")
        chain.append(.authority(CoinCoordinator(user: F.bob, device: F.bobDevice)), id: "hand")
        var stale = chain
        stale.append(.mint(to: CoinAccount(F.alice), amount: 99), id: "stale", by: F.alice, device: F.aliceDevice, epoch: 0)
        chain.append(.mint(to: CoinAccount(F.carol), amount: 7), id: "bobmint", by: F.bob, device: F.bobDevice)
        let state = try reduce(chain.events + [stale.events.last].compactMap { $0 })
        #expect(state.coordinator == CoinCoordinator(user: F.bob, device: F.bobDevice) && state.epoch == 1)
        #expect(state.balance(of: carol) == 7 && state.balance(of: alice) == 0)
        #expect(reasons(state, "stale") == [.unauthorized])
        #expect(state.status == .complete)
    }

    // MARK: Forks

    @Test("Two valid entries on one predecessor freeze the ledger at the fork point")
    func forkFreezes() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m")
        var left = chain, right = chain
        left.append(.mint(to: CoinAccount(F.bob), amount: 5), id: "left")
        left.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "left2")
        right.append(.mint(to: CoinAccount(F.carol), amount: 5), id: "right")
        let state = try reduce(chain.events + left.events.suffix(2) + right.events.suffix(1))
        #expect(state.status == .frozen)
        #expect(state.forkPoint?.eventID == F.id("m") && state.head.eventID == F.id("m"))
        #expect(state.balance(of: bob) == 10 && state.balance(of: carol) == 0)
        #expect(reasons(state, "left") == [.fork] && reasons(state, "right") == [.fork])
    }

    @Test("The same entry delivered twice is a duplicate, not a fork; the chain goes on from it")
    func duplicateEntry() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m")
        let original = try #require(chain.events.last)
        let copy = CoinEvent(eventID: F.id("m-copy"), room: original.room, sender: original.sender, senderDevice: original.senderDevice,
                             timestamp: original.timestamp + 5, type: original.type, relatesTo: original.relatesTo, payload: original.payload)
        chain.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "next")
        for events in [chain.events + [copy], [copy] + chain.events] {
            let state = try reduce(events)
            #expect(state.status == .complete && state.forkPoint == nil)
            #expect(state.balance(of: bob) == 11 && state.head.eventID == F.id("next"))
            #expect(reasons(state, "m-copy") == [.duplicate])
            #expect(reasons(state, "m").isEmpty)
        }
    }

    @Test("The issuer resolves a fork on the branch to keep")
    func forkResolved() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m")
        var keep = chain, drop = chain
        drop.append(.mint(to: CoinAccount(F.carol), amount: 5), id: "drop")
        keep.append(.mint(to: CoinAccount(F.bob), amount: 5), id: "keep")
        keep.append(.resolve(abandon: [drop.head]), id: "resolve", by: F.alice, device: F.aliceOtherDevice)
        keep.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "after")
        let state = try reduce(chain.events + keep.events.suffix(3) + drop.events.suffix(1))
        #expect(state.status == .complete && state.forkPoint == nil)
        #expect(state.balance(of: bob) == 16 && state.balance(of: carol) == 0)
        #expect(reasons(state, "drop") == [.abandoned])
    }

    @Test("Branches that abandon each other, or a resolve by someone else, leave the ledger frozen")
    func forkUnresolvable() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m")
        var left = chain, right = chain
        left.append(.mint(to: CoinAccount(F.bob), amount: 5), id: "left")
        right.append(.mint(to: CoinAccount(F.carol), amount: 5), id: "right")
        var leftResolve = left, rightResolve = right
        leftResolve.append(.resolve(abandon: [right.head]), id: "lr")
        rightResolve.append(.resolve(abandon: [left.head]), id: "rr")
        let both = try reduce(chain.events + leftResolve.events.suffix(2) + rightResolve.events.suffix(2))
        #expect(both.status == .frozen)
        var byStranger = left
        byStranger.append(.resolve(abandon: [right.head]), id: "evers", by: F.eve, device: F.eveDevice)
        let stranger = try reduce(chain.events + byStranger.events.suffix(2) + right.events.suffix(1))
        #expect(stranger.status == .frozen && reasons(stranger, "evers") == [.unauthorized])
    }

    @Test("A takeover racing the old coordinator forks; abandoning the stale entry resolves it")
    func takeover() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m")
        var stale = chain, taken = chain
        stale.append(.mint(to: CoinAccount(F.alice), amount: 50), id: "stale")
        let newCoordinator = CoinCoordinator(user: F.bob, device: F.bobDevice)
        taken.append(.takeover(newCoordinator, abandon: []), id: "take", by: F.alice, device: F.aliceOtherDevice)
        taken.append(.mint(to: CoinAccount(F.carol), amount: 3), id: "bm", by: F.bob, device: F.bobDevice)
        let raced = try reduce(chain.events + stale.events.suffix(1) + taken.events.suffix(2))
        #expect(raced.status == .frozen)

        var resolved = chain
        resolved.append(.takeover(newCoordinator, abandon: [stale.head]), id: "take2", by: F.alice, device: F.aliceOtherDevice)
        resolved.append(.mint(to: CoinAccount(F.carol), amount: 3), id: "bm2", by: F.bob, device: F.bobDevice)
        let state = try reduce(chain.events + stale.events.suffix(1) + resolved.events.suffix(2))
        #expect(state.status == .complete && state.coordinator == newCoordinator && state.epoch == 1)
        #expect(state.balance(of: carol) == 3 && state.balance(of: alice) == 0)

        var notIssuer = chain
        notIssuer.append(.takeover(CoinCoordinator(user: F.eve, device: F.eveDevice), abandon: []), id: "evetake", by: F.eve,
                         device: F.eveDevice)
        #expect(reasons(try reduce(chain.events + notIssuer.events.suffix(1)), "evetake") == [.unauthorized])
    }

    // MARK: Gaps, redactions, unreadable events

    @Test("A missing entry from a known author makes the ledger incomplete, not wrong")
    func gap() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m1")
        chain.append(.mint(to: CoinAccount(F.bob), amount: 20), id: "m2")
        chain.append(.mint(to: CoinAccount(F.bob), amount: 30), id: "m3")
        let state = try reduce([chain.events[0], chain.events[2]])
        #expect(state.status == .incomplete && state.balance(of: bob) == 10 && state.head.eventID == F.id("m1"))
        #expect(reasons(state, "m3") == [.unknownPredecessor])

        var forged = CoinChain()
        forged.append(.mint(to: CoinAccount(F.eve), amount: 1), id: "orphan", by: F.eve, device: F.eveDevice,
                      prev: String(repeating: "0", count: 64))
        #expect(try reduce(chain.events + forged.events).status == .complete)
    }

    @Test("A redacted chain entry degrades the ledger; an undecryptable one leaves it incomplete")
    func redactionAndUndecryptable() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m1")
        chain.append(.mint(to: CoinAccount(F.bob), amount: 20), id: "m2")
        chain.append(.mint(to: CoinAccount(F.bob), amount: 30), id: "m3")
        let redacted = try reduce([chain.events[0], F.redacted(chain.events[1]), chain.events[2]])
        #expect(redacted.status == .degraded && redacted.balance(of: bob) == 10)
        #expect(reasons(redacted, "m2") == [.redacted])

        let locked = try reduce([chain.events[0], F.undecryptable(chain.events[1]), chain.events[2]])
        #expect(locked.status == .incomplete && locked.balance(of: bob) == 10)
        #expect(reasons(locked, "m2") == [.undecryptable])

        // Strangers' unreadable or redacted events don't change the status.
        let noise = F.undecryptable(F.intent("x", from: F.eve, .burn, amount: 1))
        let redactedNoise = F.redacted(F.intent("y", from: F.eve, .burn, amount: 1))
        #expect(try reduce(chain.events + [noise, redactedNoise]).status == .complete)
    }

    @Test("A transfer whose intent isn't available stops the walk as incomplete; a redacted intent applies, degraded")
    func intentAvailability() throws {
        let (chain, intents) = basicChain()
        let missing = try reduce(chain.events)
        #expect(missing.status == .incomplete && missing.balance(of: bob) == 100 && reasons(missing, "t1") == [.intentMissing])

        let redacted = try reduce(chain.events + intents.map(F.redacted))
        #expect(redacted.status == .degraded && redacted.balance(of: carol) == 30)
        #expect(reasons(redacted, "i1") == [.intentRedacted])

        let locked = try reduce(chain.events + intents.map(F.undecryptable))
        #expect(locked.status == .incomplete && locked.balance(of: carol) == 0)
    }

    @Test("An entry the coordinator built on an invalid one degrades the ledger")
    func builtOnInvalid() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m")
        let intent = F.intent("i", from: F.bob, .transfer(to: F.carol), amount: 5)
        chain.append(.transfer(intent: intent.eventID, from: F.bob, to: F.carol, amount: 50), id: "bad")
        chain.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "after")
        let state = try reduce(chain.events + [intent])
        #expect(state.status == .degraded && state.balance(of: bob) == 10)
        #expect(reasons(state, "bad") == [.intentMismatch] && reasons(state, "after") == [.invalidPredecessor])
        #expect(state.pendingIntents == [F.id("i")])
    }

    // MARK: Intents and double spending

    @Test("Settlements must match their intent: sender, recipient, amount and action")
    func intentMatching() throws {
        let intent = F.intent("i", from: F.bob, .transfer(to: F.carol), amount: 5)
        let cases: [(String, CoinWire.Operation)] = [
            ("from", .transfer(intent: intent.eventID, from: F.eve, to: F.carol, amount: 5)),
            ("to", .transfer(intent: intent.eventID, from: F.bob, to: F.eve, amount: 5)),
            ("amount", .transfer(intent: intent.eventID, from: F.bob, to: F.carol, amount: 6)),
            ("action", .burn(intent: intent.eventID, from: F.bob, amount: 5)),
        ]
        for (name, operation) in cases {
            var chain = CoinChain()
            chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m")
            chain.append(operation, id: name)
            let state = try reduce(chain.events + [intent])
            #expect(reasons(state, name) == [.intentMismatch], "\(name)")
            #expect(state.balance(of: bob) == 10)
        }
    }

    @Test("An intent is consumed once: by event ID, and by op_id across the sender's devices")
    func duplicateIntents() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 100), id: "m")
        let first = F.intent("i1", from: F.bob, .transfer(to: F.carol), amount: 10, opID: "same", at: 2_000)
        let retry = F.intent("i2", from: F.bob, .transfer(to: F.carol), amount: 10, opID: "same", at: 2_001)
        chain.append(.transfer(intent: first.eventID, from: F.bob, to: F.carol, amount: 10), id: "t1")
        var twice = chain
        twice.append(.transfer(intent: first.eventID, from: F.bob, to: F.carol, amount: 10), id: "again")
        var copy = chain
        copy.append(.transfer(intent: retry.eventID, from: F.bob, to: F.carol, amount: 10), id: "copy")
        let state = try reduce(chain.events + [twice.events.last, copy.events.last].compactMap { $0 } + [first, retry])
        #expect(state.balance(of: carol) == 10 && state.balance(of: bob) == 90)
        #expect(reasons(state, "again") == [.intentConsumed] && reasons(state, "copy") == [.intentConsumed])
        // The retry with the same op_id isn't pending either: it is the same request.
        #expect(state.pendingIntents.isEmpty)
        // Invalid entries that nothing builds on are recorded but leave the ledger complete.
        #expect(state.status == .complete)
    }

    @Test("Insufficient balance, expiry and rejection")
    func balanceExpiryReject() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m")
        let big = F.intent("big", from: F.bob, .transfer(to: F.carol), amount: 11)
        let old = F.intent("old", from: F.bob, .transfer(to: F.carol), amount: 1, expiresAt: 3_000)
        let fine = F.intent("fine", from: F.bob, .transfer(to: F.carol), amount: 2)
        var overdraw = chain
        overdraw.append(.transfer(intent: big.eventID, from: F.bob, to: F.carol, amount: 11), id: "over")
        var late = chain
        late.append(.transfer(intent: old.eventID, from: F.bob, to: F.carol, amount: 1), id: "late", at: 3_001)
        chain.append(.reject(intent: big.eventID, reason: .insufficientBalance), id: "rej")
        chain.append(.reject(intent: old.eventID, reason: .expired), id: "rej2")
        var rejectTwice = chain
        rejectTwice.append(.reject(intent: big.eventID, reason: .declined), id: "rej3")
        let state = try reduce(chain.events + [overdraw.events.last, late.events.last, rejectTwice.events.last].compactMap { $0 }
                               + [big, old, fine])
        #expect(reasons(state, "over") == [.insufficientBalance] && reasons(state, "late") == [.intentExpired])
        #expect(reasons(state, "rej3") == [.intentConsumed])
        #expect(state.head.eventID == F.id("rej2") && state.balance(of: bob) == 10)
        #expect(state.pendingIntents == [F.id("fine")])
    }

    // MARK: Arithmetic

    @Test("Supply cap, cap updates and 2^53 − 1 overflow")
    func capAndOverflow() throws {
        let max = CoinProtocol.maximumAmount
        var capped = CoinChain()
        capped.append(.mint(to: CoinAccount(F.bob), amount: 1_000_000), id: "full")
        var over = capped
        over.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "over")
        var lower = capped
        lower.append(.update(name: nil, supplyCap: 999_999), id: "lower")
        capped.append(.update(name: "Stars", supplyCap: 2_000_000), id: "raise")
        capped.append(.mint(to: CoinAccount(F.bob), amount: 1), id: "more")
        let state = try reduce(capped.events + [over.events.last, lower.events.last].compactMap { $0 })
        #expect(reasons(state, "over") == [.capExceeded] && reasons(state, "lower") == [.capExceeded])
        #expect(state.supplyCap == 2_000_000 && state.currency.name == "Stars" && state.currency.code == "STAR")
        #expect(state.supply == 1_000_001)

        let uncapped = F.genesis(cap: nil)
        var huge = CoinChain(genesis: uncapped)
        huge.append(.mint(to: CoinAccount(F.bob), amount: max), id: "max")
        var overflow = huge
        overflow.append(.mint(to: CoinAccount(F.carol), amount: 1), id: "overflow")
        let big = try reduce(huge.events + overflow.events.suffix(1), genesis: uncapped)
        #expect(big.supply == max && reasons(big, "overflow") == [.overflow])
    }

    @Test("Amounts outside 1 … 2^53 − 1 and non-integers are malformed")
    func malformedAmounts() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m")
        func raw(_ id: String, amount: CanonicalJSON.Value) -> CoinEvent {
            let content: CoinWire.Object = [
                "v": .integer(1), "seq": .integer(2), "prev": .string(chain.head), "epoch": .integer(0), "op": .string("mint"),
                "to": .string(F.bob.rawValue), "amount": amount,
                "m.relates_to": .object(["rel_type": .string("m.reference"), "event_id": .string(F.ledger.rawValue)]),
            ]
            return CoinEvent(eventID: F.id(id), room: F.room, sender: F.alice, senderDevice: F.aliceDevice, timestamp: 5_000,
                             type: CoinEventType.settlement.rawValue, relatesTo: F.ledger, payload: .content(.object(content)))
        }
        let state = try reduce(chain.events + [raw("zero", amount: .integer(0)), raw("neg", amount: .integer(-5)),
                                               raw("text", amount: .string("5"))])
        for id in ["zero", "neg", "text"] { #expect(reasons(state, id).contains(.malformed), "\(id)") }
        #expect(state.balance(of: bob) == 10)
        #expect(CoinWire.intent(.object(["v": .integer(1)]), sender: F.bob, ledger: F.ledger) == nil)
        // A fraction never reaches the reducer: the canonical parser refuses it.
        #expect((try? CanonicalJSON.parse(Data(#"{"amount":1.5}"#.utf8))) == nil)
    }

    // MARK: Checkpoints

    @Test("A checkpoint must state the ledger exactly")
    func checkpoints() throws {
        var chain = CoinChain()
        chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m")
        chain.append(.mint(to: .treasury, amount: 5), id: "t")
        var wrong = chain
        wrong.append(.checkpoint(supply: 15, balances: [CoinAccount(F.bob): 11, .treasury: 4]), id: "wrong")
        chain.append(.checkpoint(supply: 15, balances: [CoinAccount(F.bob): 10, .treasury: 5]), id: "right", by: F.alice)
        let state = try reduce(chain.events + wrong.events.suffix(1))
        #expect(state.head.eventID == F.id("right") && state.history.last?.type == .checkpoint)
        #expect(reasons(state, "wrong") == [.checkpointMismatch])
    }

    // MARK: Invalid events

    @Test("Edits, other rooms, other ledgers and newer versions don't count")
    func ignoredEvents() throws {
        var chain = CoinChain()
        let mint = chain.append(.mint(to: CoinAccount(F.bob), amount: 10), id: "m")
        guard case .content(let value) = mint.payload, var edited = value.object else { Issue.record("no content"); return }
        edited["m.relates_to"] = .object(["rel_type": .string("m.replace"), "event_id": .string("$m")])
        let edit = CoinEvent(eventID: F.id("edit"), room: F.room, sender: F.alice, senderDevice: F.aliceDevice, timestamp: 9,
                             type: CoinEventType.settlement.rawValue, relatesTo: F.ledger, payload: .content(.object(edited)))
        let otherRoom = F.intent("elsewhere", from: F.bob, .burn, amount: 1, room: F.otherRoom)
        let otherLedger = CoinEvent(eventID: F.id("otherledger"), room: F.room, sender: F.bob, senderDevice: nil, timestamp: 9,
                                    type: CoinEventType.intent.rawValue, relatesTo: F.id("another"), payload: .content(.object([:])))
        var newer = CoinWire.content(of: CoinWire.Intent(opID: "n", action: .burn, amount: 1), ledger: F.ledger)
        newer["v"] = .integer(2)
        let v2 = CoinEvent(eventID: F.id("v2"), room: F.room, sender: F.bob, senderDevice: nil, timestamp: 9,
                           type: CoinEventType.intent.rawValue, relatesTo: F.ledger, payload: .content(.object(newer)))
        let state = try reduce(chain.events + [edit, otherRoom, otherLedger, v2])
        #expect(reasons(state, "edit") == [.edited] && reasons(state, "elsewhere") == [.wrongRoom] && reasons(state, "v2") == [.malformed])
        #expect(reasons(state, "otherledger").isEmpty)
        #expect(state.status == .complete && state.balance(of: bob) == 10 && state.pendingIntents.isEmpty)
    }

    // MARK: Personal ledger

    @Test("The personal ledger lists one line per ledger and never mixes currencies")
    func personalLedger() throws {
        let (chain, intents) = basicChain()
        let first = try reduce(chain.events + intents)
        let pending = F.intent("p", from: F.carol, .burn, amount: 1)
        let withPending = try reduce(chain.events + intents + [pending])
        let carolLines = CoinPersonalLedger.lines(for: F.carol, in: [first, withPending], pendingSenders: [pending.eventID: F.carol])
        #expect(carolLines.count == 2 && carolLines.allSatisfy { $0.balance == 30 })
        #expect(carolLines.map(\.pendingIntents).sorted() == [0, 1])
        let aliceLines = CoinPersonalLedger.lines(for: F.alice, in: [first])
        #expect(aliceLines.count == 1 && aliceLines[0].isIssuer && aliceLines[0].balance == 0)
        #expect(CoinPersonalLedger.lines(for: F.eve, in: [first]).isEmpty)
    }

    // MARK: Wire

    @Test("Every operation survives encoding and decoding")
    func wireRoundTrip() throws {
        let operations: [CoinWire.Operation] = [
            .mint(to: .treasury, amount: 1), .reward(to: F.bob, amount: 2, reason: "r"), .systemTransfer(to: F.bob, amount: 3, reason: nil),
            .transfer(intent: F.id("i"), from: F.bob, to: F.carol, amount: 4), .burn(intent: F.id("i"), from: F.bob, amount: 5),
            .reject(intent: F.id("i"), reason: .capExceeded), .update(name: "New", supplyCap: 9), .update(name: nil, supplyCap: 1),
            .authority(CoinCoordinator(user: F.bob, device: F.bobDevice)),
            .takeover(CoinCoordinator(user: F.bob, device: F.bobDevice), abandon: [String(repeating: "a", count: 64)]),
            .resolve(abandon: [String(repeating: "b", count: 64)]), .checkpoint(supply: 7, balances: [CoinAccount(F.bob): 7]),
        ]
        for operation in operations {
            let entry = CoinWire.Entry(seq: 3, prev: String(repeating: "c", count: 64), epoch: 1, operation: operation)
            let content = CoinWire.content(of: entry, ledger: F.ledger)
            let bytes = CanonicalJSON.encode(.object(content))
            let decoded = CoinWire.entry(type: operation.eventType, try CanonicalJSON.parse(bytes), ledger: F.ledger)
            #expect(decoded == entry, "\(operation.name)")
            #expect(CoinWire.entry(type: operation.eventType == .settlement ? .checkpoint : .settlement, .object(content),
                                   ledger: F.ledger) == nil)
        }
        let intent = CoinWire.Intent(opID: "o", action: .transfer(to: F.carol), amount: 9, memo: "m", expiresAt: 10)
        #expect(CoinWire.intent(.object(CoinWire.content(of: intent, ledger: F.ledger)), sender: F.bob, ledger: F.ledger) == intent)
        #expect(CoinWire.intent(.object(CoinWire.content(of: intent, ledger: F.ledger)), sender: F.carol, ledger: F.ledger) == nil)
    }
}
