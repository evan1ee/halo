import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import HaloApplication

/// `CoinService`: reading, sending, and the coordinator loop with one entry in flight per ledger.
@Suite("CoinService (M27-4)")
struct CoinServiceTests {
    // swiftlint:disable force_try
    static let room = try! RoomID("!coin:x.org")
    static let alice = try! UserID("@alice:x.org")
    static let bob = try! UserID("@bob:x.org")
    static let carol = try! UserID("@carol:y.org")
    static let aliceDevice = try! DeviceID("ALICEDEV")
    static let bobDevice = try! DeviceID("BOBDEV")
    static let ledger = try! EventID("$g")
    // swiftlint:enable force_try
    static let coordinator = CoinCoordinator(user: alice, device: aliceDevice)

    final class Repair: CoinIndexRepairPort {
        let calls = Mutex<[EventID]>([])
        let error = Mutex<HaloError?>(nil)
        func repairCoin(ledger: EventID, in room: RoomID) async throws(HaloError) {
            calls.withLock { $0.append(ledger) }
            if let error = error.withLock({ $0 }) { throw error }
        }
    }

    final class Stage: Sendable {
        let index = FakeSearchIndex()
        let transport = FakeCoinLedgerSource()
        let outbox = FakeCoinOutbox()
        let repair = Repair()
        let clock = Mutex<Int64>(100_000)
        let me = Mutex<CoinCoordinator?>(CoinServiceTests.coordinator)
        let left = Mutex<Set<UserID>>([])
        /// People whose membership can't be read now (the member list is unavailable).
        let unknown = Mutex<Set<UserID>>([])
        let identities = FakeIdentityChanges()
        let count = Mutex(0)

        func service() -> CoinService {
            CoinService(index: ProvenCoinIndex(index, identities: identities), repair: repair, transport: transport, outbox: outbox, identity: { self.me.withLock { $0 } },
                        isMember: { user, _ in
                            if self.unknown.withLock({ $0.contains(user) }) { return nil }
                            return !self.left.withLock { $0.contains(user) }
                        },
                        isVerified: { await self.identities.isThisDeviceVerified() }, now: { self.clock.withLock { $0 } })
        }

        /// The event as the server sends it back, from `sender`'s device.
        @discardableResult
        func echo(_ outgoing: CoinOutgoing, from sender: UserID = CoinServiceTests.alice, device: DeviceID? = CoinServiceTests.aliceDevice,
                  id: String? = nil) async throws -> CoinEvent {
            let n = count.withLock { $0 += 1; return $0 }
            let event = try #require(CoinEvent.decoded(
                eventID: try EventID(id ?? "$e\(n)"), room: CoinServiceTests.room, sender: sender, senderDevice: device,
                timestamp: clock.withLock { $0 } + Int64(n), type: outgoing.type.rawValue, contentJSON: outgoing.contentJSON, isProven: true))
            try await index.apply([.live([.coin(event)])])
            return event
        }

        /// A ledger coordinated by Alice's phone, Bob holding 100.
        func funded(_ service: CoinService) async throws {
            try await service.createLedger(in: CoinServiceTests.room, currency: CoinCurrency(code: "STAR", name: "Stars", decimals: 0), supplyCap: nil)
            try await echo(try #require(transport.sent.last).event, id: CoinServiceTests.ledger.rawValue)
            try await service.append(.mint(to: CoinAccount(CoinServiceTests.bob), amount: 100), ledger: CoinServiceTests.ledger, in: CoinServiceTests.room)
            try await echo(try #require(transport.sent.last).event)
        }

        func state(_ service: CoinService) async throws -> CoinLedgerState {
            try #require(try await service.ledgers(in: CoinServiceTests.room).first)
        }
    }

    func transferIntent(_ amount: Int64) -> CoinOutgoing {
        .intent(CoinWire.Intent(opID: "op-\(amount)", action: .transfer(to: Self.carol), amount: amount), ledger: Self.ledger)
    }

    @Test("The coordinator settles the oldest intent, keeps one entry in flight, and goes on once it is on the chain")
    func settle() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        try await stage.echo(transferIntent(30), from: Self.bob, device: Self.bobDevice)
        try await stage.echo(transferIntent(40), from: Self.bob, device: Self.bobDevice, id: "$later")
        let before = stage.transport.sent.count
        await service.settle(rooms: [Self.room])
        #expect(stage.transport.sent.count == before + 1)
        let settlement = try #require(stage.transport.sent.last).event
        #expect(stage.outbox.entries.map(\.seq) == [2])
        await service.settle(rooms: nil)
        #expect(stage.transport.sent.count == before + 1)  // in flight: nothing new is decided
        try await stage.echo(settlement)
        await service.settle(rooms: [Self.room])
        #expect(stage.transport.sent.count == before + 2)  // the second intent
        try await stage.echo(try #require(stage.transport.sent.last).event)
        await service.settle(rooms: [Self.room])
        #expect(stage.transport.sent.count == before + 2)
        #expect(stage.outbox.entries.isEmpty)
        let state = try await stage.state(service)
        #expect(state.status == .complete && state.issues.isEmpty && state.pendingIntents.isEmpty)
        #expect(state.balance(of: CoinAccount(Self.bob)) == 30 && state.balance(of: CoinAccount(Self.carol)) == 70)
        #expect(state.history.contains { $0.op == "transfer" })
        // One notice per transfer on the chain, mentioning the recipient (D190).
        #expect(stage.transport.notices.map(\.notice.mention) == [Self.carol, Self.carol])
        #expect(stage.transport.notices.first?.notice.body == "🪙 @bob:x.org sent @carol:y.org 30 STAR")
        #expect(stage.transport.notices.map(\.notice.card.amount) == [30, 40])
    }

    @Test("The notice goes only once the settlement is on the verified chain, built from it; once, whatever later passes do (D190)")
    func noticeAfterSettlement() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        try await stage.echo(transferIntent(30), from: Self.bob, device: Self.bobDevice)
        #expect(stage.transport.notices.isEmpty)  // an intent alone never brings a notice
        await service.settle(rooms: nil)
        let settlement = try #require(stage.transport.sent.last).event
        #expect(stage.transport.notices.isEmpty)  // sent, not yet on the chain
        await service.settle(rooms: nil)
        #expect(stage.transport.notices.isEmpty)
        try await stage.echo(settlement)
        await service.settle(rooms: nil)
        let state = try await stage.state(service)
        let entry = try #require(state.history.last)
        #expect(stage.transport.notices.count == 1)
        let notice = try #require(stage.transport.notices.first).notice
        #expect(notice.card == CoinTransferModule.Notice(ledger: Self.ledger, seq: entry.position.seq, hash: entry.position.hash,
                                                          from: Self.bob, to: Self.carol, amount: 30, code: "STAR", decimals: 0))
        #expect(CoinTransferModule.verify(notice.card, sender: entry.sender, ledger: state) == .settled)
        await service.settle(rooms: nil)
        await service.settle(rooms: nil)
        #expect(stage.transport.notices.count == 1)
    }

    @Test("A notice that can't be sent is dropped: the settlement stands, nothing is sent again, and the next transfer still goes")
    func noticeFailure() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        stage.transport.failNotices(with: .network(retryable: true))
        try await stage.echo(transferIntent(30), from: Self.bob, device: Self.bobDevice)
        await service.settle(rooms: nil)
        try await stage.echo(try #require(stage.transport.sent.last).event)
        let sentBefore = stage.transport.sent.count
        await service.settle(rooms: nil)
        #expect(stage.transport.notices.isEmpty && stage.outbox.entries.isEmpty)
        #expect(stage.transport.sent.count == sentBefore)  // no entry is sent again for a lost notice
        var state = try await stage.state(service)
        #expect(state.balance(of: CoinAccount(Self.carol)) == 30 && state.status == .complete)
        stage.transport.failNotices(with: nil)
        try await stage.echo(transferIntent(40), from: Self.bob, device: Self.bobDevice, id: "$later")
        await service.settle(rooms: nil)
        try await stage.echo(try #require(stage.transport.sent.last).event)
        await service.settle(rooms: nil)
        state = try await stage.state(service)
        #expect(state.balance(of: CoinAccount(Self.carol)) == 70)
        #expect(stage.transport.notices.map(\.notice.card.amount) == [40])  // the lost one isn't made up later
    }

    @Test("A queued entry not seen for a while is sent again with the same content; a copy that arrives twice is a duplicate")
    func resend() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        try await stage.echo(transferIntent(30), from: Self.bob, device: Self.bobDevice)
        await service.settle(rooms: nil)
        let first = try #require(stage.transport.sent.last).event
        stage.clock.withLock { $0 += CoinService.resendAfter - 1 }
        await service.settle(rooms: nil)
        #expect(stage.transport.sent.last?.event == first && stage.transport.sent.filter { $0.event == first }.count == 1)
        stage.clock.withLock { $0 += 1 }
        await service.settle(rooms: nil)
        #expect(stage.transport.sent.filter { $0.event == first }.count == 2)
        try await stage.echo(first)
        try await stage.echo(first)
        let state = try await stage.state(service)
        #expect(state.balance(of: CoinAccount(Self.carol)) == 30)
        #expect(state.issues.map(\.reason) == [.duplicate])
    }

    @Test("A transfer to someone who left is rejected as not_member and moves nothing")
    func notMember() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        stage.left.withLock { $0 = [Self.carol] }
        try await stage.echo(transferIntent(30), from: Self.bob, device: Self.bobDevice)
        await service.settle(rooms: nil)
        let reject = try #require(stage.transport.sent.last).event
        #expect(reject.type == .settlement && reject.content["reason"] == .string("not_member"))
        try await stage.echo(reject)
        let state = try await stage.state(service)
        #expect(state.balance(of: CoinAccount(Self.bob)) == 100 && state.pendingIntents.isEmpty && state.issues.isEmpty)
    }

    @Test("Another user or device never settles; a locked outbox sends nothing")
    func whoSettles() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        try await stage.echo(transferIntent(30), from: Self.bob, device: Self.bobDevice)
        let before = stage.transport.sent.count
        stage.me.withLock { $0 = CoinCoordinator(user: Self.alice, device: Self.bobDevice) }
        await service.settle(rooms: nil)
        stage.me.withLock { $0 = nil }
        await service.settle(rooms: nil)
        stage.me.withLock { $0 = Self.coordinator }
        stage.outbox.fail(with: .storage(.unavailable))
        await service.settle(rooms: nil)
        #expect(stage.transport.sent.count == before)
        stage.outbox.fail(with: nil)
        await service.settle(rooms: nil)
        #expect(stage.transport.sent.count == before + 1)
    }

    @Test("Person-written entries share the outbox: a second one waits until the first is on the chain")
    func append() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        try await service.append(.mint(to: CoinAccount(Self.bob), amount: 5), ledger: Self.ledger, in: Self.room)
        await #expect(throws: HaloError.invalidInput("COIN_ENTRY_IN_FLIGHT")) {
            try await service.append(.mint(to: CoinAccount(Self.bob), amount: 6), ledger: Self.ledger, in: Self.room)
        }
        try await stage.echo(try #require(stage.transport.sent.last).event)
        try await service.append(.mint(to: CoinAccount(Self.bob), amount: 6), ledger: Self.ledger, in: Self.room)
        try await stage.echo(try #require(stage.transport.sent.last).event)
        #expect(try await stage.state(service).balance(of: CoinAccount(Self.bob)) == 111)
        await #expect(throws: HaloError.invalidInput("COIN_LEDGER_NOT_READY")) {
            try await service.append(.mint(to: .treasury, amount: 1), ledger: try EventID("$none"), in: Self.room)
        }
    }

    @Test("Opening a ledger repairs it first; offline, the stored rows are used. Intents carry a fresh op_id")
    func openAndRequest() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        stage.repair.error.withLock { $0 = .network(retryable: true) }
        let opened = try await service.open(Self.ledger, in: Self.room)
        #expect(opened?.balance(of: CoinAccount(Self.bob)) == 100)
        #expect(stage.repair.calls.withLock { $0 } == [Self.ledger])
        let first = try await service.request(.burn, amount: 1, ledger: Self.ledger, in: Self.room)
        let second = try await service.request(.burn, amount: 1, ledger: Self.ledger, in: Self.room)
        #expect(first != second)
        #expect(stage.transport.sent.suffix(2).allSatisfy { $0.event.type == .intent })
        let genesis = try #require(stage.transport.sent.first).event
        #expect(genesis.type == .config)
    }

    @Test("The issuer's device declares the ledger once; a refusal isn't asked again (D193)")
    func declares() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        await service.settle(rooms: nil)
        await service.settle(rooms: nil)
        #expect(stage.transport.declared.map(\.ledger) == [Self.ledger])
        let refused = Stage(), other = refused.service()
        refused.transport.failDeclare(with: .forbidden)
        try await refused.funded(other)
        await other.settle(rooms: nil)
        refused.transport.failDeclare(with: nil)
        await other.settle(rooms: nil)
        #expect(refused.transport.declared.isEmpty)
        // Already declared by the issuer: nothing is sent.
        let present = Stage(), third = present.service()
        present.transport.setMarkers([CoinMarkerRead(room: Self.room, stateKey: Self.ledger.rawValue, sender: Self.alice,
                                                     contentJSON: CoinDiscoveryMarker.contentJSON(ledger: Self.ledger), genesis: nil)])
        try await present.funded(third)
        await third.settle(rooms: nil)
        #expect(present.transport.declared.isEmpty)
    }

    @Test("A declared ledger whose genesis can't be read is listed incomplete, with no balance; nothing can be requested on it")
    func declaredLedger() async throws {
        let stage = Stage(), service = stage.service()
        let hidden = try EventID("$hidden")
        stage.transport.setMarkers([
            CoinMarkerRead(room: Self.room, stateKey: hidden.rawValue, sender: Self.alice, contentJSON: CoinDiscoveryMarker.contentJSON(ledger: hidden),
                           genesis: CoinGenesisEnvelope(sender: Self.alice, isEncrypted: true, isDecrypted: false)),
        ])
        let declared = try await service.declaredLedgers()
        #expect(declared.map(\.id) == [hidden] && declared.first?.status == .declaredUnreadable)
        #expect(try await service.ledgers(in: Self.room).isEmpty)
        await #expect(throws: HaloError.invalidInput("COIN_LEDGER_NOT_READY")) {
            try await service.request(.transfer(to: Self.carol), amount: 1, ledger: hidden, in: Self.room)
        }
    }

    @Test("Nothing is requested or appended on an incomplete ledger")
    func incomplete() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        // An entry whose predecessor this device never saw: a gap, so the ledger is incomplete.
        let gap = CoinOutgoing.entry(CoinWire.Entry(seq: 3, prev: "unknown", epoch: 0, operation: .mint(to: CoinAccount(Self.bob), amount: 1)),
                                     ledger: Self.ledger)
        try await stage.echo(gap)
        #expect(try await stage.state(service).status == .incomplete)
        await #expect(throws: HaloError.invalidInput("COIN_LEDGER_INCOMPLETE")) {
            try await service.request(.burn, amount: 1, ledger: Self.ledger, in: Self.room)
        }
        await #expect(throws: HaloError.invalidInput("COIN_LEDGER_INCOMPLETE")) {
            try await service.append(.mint(to: CoinAccount(Self.bob), amount: 1), ledger: Self.ledger, in: Self.room)
        }
    }

    @Test("An unverified device sends nothing: no ledger, entry or request, and it settles nothing")
    func unverifiedDevice() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        let intent = CoinWire.Intent(opID: "op-1", action: .transfer(to: Self.carol), amount: 5)
        try await stage.echo(.intent(intent, ledger: Self.ledger), from: Self.bob, device: nil)
        stage.identities.set(isVerified: false)
        let sent = stage.transport.sent.count
        let refused = HaloError.invalidInput("COIN_DEVICE_NOT_VERIFIED")
        await #expect(throws: refused) { try await service.createLedger(in: Self.room, currency: CoinCurrency(code: "A", name: "A", decimals: 0), supplyCap: nil) }
        await #expect(throws: refused) { try await service.append(.mint(to: .treasury, amount: 1), ledger: Self.ledger, in: Self.room) }
        await #expect(throws: refused) { try await service.request(.burn, amount: 1, ledger: Self.ledger, in: Self.room) }
        await service.settle(rooms: nil)
        #expect(stage.transport.sent.count == sent)
        stage.identities.set()
        await service.settle(rooms: nil)
        #expect(stage.transport.sent.count == sent + 1)
    }

    @Test("While someone's changed identity isn't accepted, nothing of theirs counts; accepting it brings everything back")
    func changedIdentity() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        let intent = CoinWire.Intent(opID: "op-1", action: .transfer(to: Self.carol), amount: 5)
        try await stage.echo(.intent(intent, ledger: Self.ledger), from: Self.bob, device: nil)
        stage.identities.set(changed: [Self.bob])
        #expect(try await stage.state(service).pendingIntents.isEmpty)
        let sent = stage.transport.sent.count
        await service.settle(rooms: nil)
        #expect(stage.transport.sent.count == sent)
        // The issuer's: the ledger has no start that can be relied on.
        stage.identities.set(changed: [Self.alice])
        #expect(try await service.ledgers(in: Self.room).isEmpty)
        // Not known who changed: no answer rather than a wrong one.
        stage.identities.set(isUnavailable: true)
        await #expect(throws: HaloError.storage(.unavailable)) { try await service.ledgers(in: Self.room) }
        stage.identities.set()
        #expect(try await stage.state(service).pendingIntents.count == 1)
    }

    @Test("The coordinator can write past an unproven entry, by hand only; its entry then takes the place")
    func pastUnproven() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        let intent = CoinWire.Intent(opID: "op-1", action: .transfer(to: Self.carol), amount: 5)
        try await stage.echo(.intent(intent, ledger: Self.ledger), from: Self.bob, device: nil)
        let forged = CoinOutgoing.entry(CoinSettler.entry(try await stage.state(service), .takeover(CoinCoordinator(user: Self.carol, device: Self.aliceDevice), abandon: [])),
                                        ledger: Self.ledger)
        let event = try #require(CoinEvent.decoded(eventID: try EventID("$forged"), room: Self.room, sender: Self.alice, senderDevice: try DeviceID("EVIL"),
                                                   timestamp: 9, type: forged.type.rawValue, contentJSON: forged.contentJSON, isProven: false))
        try await stage.index.apply([.live([.coin(event)])])
        #expect(try await stage.state(service).status == .incomplete)
        let sent = stage.transport.sent.count
        await service.settle(rooms: nil)
        await service.settle(rooms: nil)
        #expect(stage.transport.sent.count == sent)
        await #expect(throws: HaloError.invalidInput("COIN_LEDGER_INCOMPLETE")) { try await service.request(.burn, amount: 1, ledger: Self.ledger, in: Self.room) }

        try await service.append(.mint(to: .treasury, amount: 1), ledger: Self.ledger, in: Self.room)
        try await stage.echo(try #require(stage.transport.sent.last).event)
        let state = try await stage.state(service)
        #expect(state.status == .complete && state.coordinator.user == Self.alice && state.supply == 101)
    }

    @Test("A request whose sender isn't proven yet is asked about again, once a minute, and settled when it is; it holds up no other")
    func provenLater() async throws {
        let stage = Stage(), service = stage.service()
        try await stage.funded(service)
        let request = try #require(CoinEvent.decoded(
            eventID: try EventID("$early"), room: Self.room, sender: Self.bob, senderDevice: Self.bobDevice, timestamp: 100_050,
            type: CoinEventType.intent.rawValue, contentJSON: transferIntent(30).contentJSON, isProven: false))
        try await stage.index.apply([.live([.coin(request)])])
        let sent = stage.transport.sent.count
        for _ in 0..<3 { await service.settle(rooms: nil) }
        #expect(stage.transport.sent.count == sent)
        #expect(stage.repair.calls.withLock { $0 } == [Self.ledger])
        // Somebody else's request doesn't wait, also while the server can't be asked.
        stage.repair.error.withLock { $0 = .network(retryable: true) }
        stage.clock.withLock { $0 += 60_000 }
        try await stage.echo(transferIntent(40), from: Self.bob, device: Self.bobDevice)
        await service.settle(rooms: nil)
        #expect(stage.repair.calls.withLock { $0.count } == 2)
        #expect(stage.transport.sent.count == sent + 1)
        try await stage.echo(try #require(stage.transport.sent.last).event)
        // The device is known now: reading again gives the same event, proven.
        let proven = CoinEvent(eventID: request.eventID, room: request.room, sender: request.sender, senderDevice: request.senderDevice,
                               timestamp: request.timestamp, type: request.type, relatesTo: request.relatesTo, payload: request.payload)
        try await stage.index.apply([.live([.coin(proven)])])
        await service.settle(rooms: nil)
        #expect(stage.transport.sent.count == sent + 2)
    }
}
