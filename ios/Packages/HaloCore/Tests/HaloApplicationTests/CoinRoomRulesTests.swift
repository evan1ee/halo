import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import HaloApplication

/// D194: one ledger per room, and points only to the room's members (PROTOCOL §4.8).
@Suite("Coin room rules (D194)")
struct CoinRoomRulesTests {
    typealias Fixture = CoinServiceTests
    let stars = CoinCurrency(code: "STAR", name: "Stars", decimals: 0)

    @Test("A room that has a ledger gets no second one: creating is refused, nothing is sent")
    func secondLedgerRefused() async throws {
        let stage = Fixture.Stage(), service = stage.service()
        try await stage.funded(service)
        let before = stage.transport.sent.count
        await #expect(throws: HaloError.invalidInput("COIN_ROOM_HAS_LEDGER")) {
            try await service.createLedger(in: Fixture.room, currency: CoinCurrency(code: "MOON", name: "Moons", decimals: 0), supplyCap: nil)
        }
        #expect(stage.transport.sent.count == before)
    }

    @Test("Two geneses in one room (sent at once by two people): the earliest is the room's ledger on every device; the other is never listed, used or settled")
    func earliestGenesisWins() async throws {
        let stage = Fixture.Stage(), service = stage.service()
        try await stage.funded(service)  // `$g`, Alice's
        // Bob's genesis, written later; the index has it as well.
        let bobCoordinator = CoinCoordinator(user: Fixture.bob, device: Fixture.bobDevice)
        try await stage.echo(.genesis(CoinWire.Genesis(currency: CoinCurrency(code: "MOON", name: "Moons", decimals: 0), supplyCap: nil,
                                                       coordinator: bobCoordinator)), from: Fixture.bob, device: Fixture.bobDevice, id: "$later-genesis")
        let later = try EventID("$later-genesis")
        #expect(try await service.ledgers(in: Fixture.room).map(\.ledgerID) == [Fixture.ledger])
        #expect(try await service.allLedgers().map(\.ledgerID) == [Fixture.ledger])
        await #expect(throws: HaloError.invalidInput("COIN_LEDGER_NOT_READY")) {
            try await service.request(.burn, amount: 1, ledger: later, in: Fixture.room)
        }
        // Even as its coordinator, Bob's device settles nothing on it.
        stage.me.withLock { $0 = bobCoordinator }
        try await stage.echo(.intent(CoinWire.Intent(opID: "op-moon", action: .burn, amount: 1), ledger: later), from: Fixture.bob,
                             device: Fixture.bobDevice)
        let before = stage.transport.sent.count
        await service.settle(rooms: nil)
        #expect(stage.transport.sent.count == before)

        let events = try await stage.index.coinLedgers(in: nil)
        let picked = CoinIndexedLedger.roomLedgers(events).map(\.ledgerID)
        #expect(picked == CoinIndexedLedger.roomLedgers(events.reversed()).map(\.ledgerID))  // order of reading doesn't matter
        #expect(picked == [Fixture.ledger])
    }

    @Test("Points go only to members: sending to someone who left or whose membership can't be read is refused before anything is sent")
    func sendOnlyToMembers() async throws {
        let stage = Fixture.Stage(), service = stage.service()
        try await stage.funded(service)
        stage.me.withLock { $0 = CoinCoordinator(user: Fixture.bob, device: Fixture.bobDevice) }
        let before = stage.transport.sent.count
        stage.left.withLock { _ = $0.insert(Fixture.carol) }
        await #expect(throws: HaloError.invalidInput("COIN_NOT_MEMBER")) {
            try await service.request(.transfer(to: Fixture.carol), amount: 5, ledger: Fixture.ledger, in: Fixture.room)
        }
        stage.left.withLock { $0.removeAll() }
        stage.unknown.withLock { _ = $0.insert(Fixture.carol) }
        await #expect(throws: HaloError.invalidInput("COIN_NOT_MEMBER")) {
            try await service.request(.transfer(to: Fixture.carol), amount: 5, ledger: Fixture.ledger, in: Fixture.room)
        }
        #expect(stage.transport.sent.count == before)
        stage.unknown.withLock { $0.removeAll() }
        try await service.request(.transfer(to: Fixture.carol), amount: 5, ledger: Fixture.ledger, in: Fixture.room)
        #expect(stage.transport.sent.count == before + 1)
        // Giving back has no recipient: no membership needed.
        stage.left.withLock { _ = $0.insert(Fixture.carol) }
        try await service.request(.burn, amount: 1, ledger: Fixture.ledger, in: Fixture.room)
    }

    @Test("The coordinator adds points only for members; the treasury needs none")
    func mintOnlyToMembers() async throws {
        let stage = Fixture.Stage(), service = stage.service()
        try await stage.funded(service)
        stage.left.withLock { _ = $0.insert(Fixture.carol) }
        await #expect(throws: HaloError.invalidInput("COIN_NOT_MEMBER")) {
            try await service.append(.mint(to: CoinAccount(Fixture.carol), amount: 5), ledger: Fixture.ledger, in: Fixture.room)
        }
        try await service.append(.mint(to: .treasury, amount: 5), ledger: Fixture.ledger, in: Fixture.room)
    }

    @Test("A request to someone whose membership can't be read waits: neither settled nor refused, until it can be read")
    func settleWaitsOnUnknownMembership() async throws {
        let stage = Fixture.Stage(), service = stage.service()
        try await stage.funded(service)
        try await stage.echo(.intent(CoinWire.Intent(opID: "op-1", action: .transfer(to: Fixture.carol), amount: 5), ledger: Fixture.ledger),
                             from: Fixture.bob, device: Fixture.bobDevice)
        stage.unknown.withLock { _ = $0.insert(Fixture.carol) }
        let before = stage.transport.sent.count
        await service.settle(rooms: nil)
        #expect(stage.transport.sent.count == before)
        stage.unknown.withLock { $0.removeAll() }
        stage.left.withLock { _ = $0.insert(Fixture.carol) }
        await service.settle(rooms: nil)
        let settlement = try #require(stage.transport.sent.last).event
        try await stage.echo(settlement)
        #expect(try await stage.state(service).history.last?.op == "reject")
    }
}
