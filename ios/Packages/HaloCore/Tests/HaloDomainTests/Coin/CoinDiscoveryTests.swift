import Foundation
@testable import HaloDomain
import HaloFoundation
import Testing

/// The ledger discovery marker (PROTOCOL §4.7, D193): what makes one trustworthy, and that it never stands for a ledger's state.
@Suite("CoinDiscovery (D193)")
struct CoinDiscoveryTests {
    typealias F = CoinFixture
    let ledger = CoinFixture.id("genesis")

    func read(_ content: Data? = nil, key: String? = nil, sender: UserID = CoinFixture.alice,
              genesis: CoinGenesisEnvelope? = CoinGenesisEnvelope(sender: CoinFixture.alice, isEncrypted: true, isDecrypted: false)) -> CoinMarkerRead {
        CoinMarkerRead(room: F.room, stateKey: key ?? ledger.rawValue, sender: sender,
                       contentJSON: content ?? CoinDiscoveryMarker.contentJSON(ledger: ledger), genesis: genesis)
    }

    @Test("The marker is exactly protocol, version and ledger; the state key is the ledger")
    func content() throws {
        let value = try CanonicalJSON.parse(CoinDiscoveryMarker.contentJSON(ledger: ledger))
        #expect(value == .object(["protocol": .string("one.mbm.halo.coin"), "v": .integer(1), "ledger": .string(ledger.rawValue)]))
        #expect(try CoinDiscovery.check(read()).get() == CoinDiscoveryMarker(room: F.room, ledgerID: ledger, sender: F.alice))
    }

    @Test("A malformed or inconsistent marker declares nothing", arguments: [
        (#"{"protocol":"one.mbm.halo.coin","v":1,"ledger":"$genesis","balance":5}"#, CoinDiscoveryMarker.Problem.malformed),
        (#"{"protocol":"one.mbm.halo.coin","v":1}"#, .malformed),
        (#"{"protocol":"one.mbm.halo.coin","v":"1","ledger":"$genesis"}"#, .malformed),
        (#"{"protocol":"one.mbm.halo.coin","v":1,"ledger":"not an id"}"#, .malformed),
        (#"[1]"#, .malformed),
        (#"{"protocol":"other","v":1,"ledger":"$genesis"}"#, .wrongProtocol),
        (#"{"protocol":"one.mbm.halo.coin","v":2,"ledger":"$genesis"}"#, .unsupportedVersion),
        (#"{"protocol":"one.mbm.halo.coin","v":1,"ledger":"$other"}"#, .keyMismatch),
    ])
    func malformed(content: String, problem: CoinDiscoveryMarker.Problem) {
        let marker = read(Data(content.utf8))
        #expect(throws: problem) { try CoinDiscovery.check(marker).get() }
        #expect(CoinDiscovery.declared([marker], readable: []).isEmpty)
    }

    @Test("The event it names must exist, be from the marker's sender and be encrypted")
    func inconsistent() {
        #expect(throws: CoinDiscoveryMarker.Problem.genesisMissing) { try CoinDiscovery.check(read(genesis: nil)).get() }
        let eve = CoinGenesisEnvelope(sender: F.eve, isEncrypted: true, isDecrypted: false)
        #expect(throws: CoinDiscoveryMarker.Problem.senderMismatch) { try CoinDiscovery.check(read(genesis: eve)).get() }
        let clear = CoinGenesisEnvelope(sender: F.alice, isEncrypted: false, isDecrypted: true)
        #expect(throws: CoinDiscoveryMarker.Problem.notEncrypted) { try CoinDiscovery.check(read(genesis: clear)).get() }
        #expect(throws: CoinDiscoveryMarker.Problem.keyMismatch) { try CoinDiscovery.check(read(key: "", genesis: nil)).get() }
        let redacted = CoinGenesisEnvelope(sender: F.alice, isEncrypted: true, isDecrypted: false, isRedacted: true)
        #expect(throws: CoinDiscoveryMarker.Problem.genesisRedacted) { try CoinDiscovery.check(read(genesis: redacted)).get() }
        // A reply, an intent or a state event: it relates to something or isn't the event asked for, so it is no genesis.
        let related = CoinGenesisEnvelope(sender: F.alice, isEncrypted: true, isDecrypted: false, isGenesisShaped: false)
        #expect(throws: CoinDiscoveryMarker.Problem.notGenesis) { try CoinDiscovery.check(read(genesis: related)).get() }
    }

    @Test("A replacement by someone else is never the issuer's declaration; the status says only that it was declared")
    func replacement() {
        // The same content, set again by another member who may set state: the sender no longer matches the genesis.
        let replaced = read(sender: F.eve)
        #expect(throws: CoinDiscoveryMarker.Problem.senderMismatch) { try CoinDiscovery.check(replaced).get() }
        #expect(CoinDiscovery.declared([replaced], readable: []).isEmpty)
        // "Deleted": Matrix keeps state, so deleting means empty content (or a redaction, which empties it too).
        #expect(throws: CoinDiscoveryMarker.Problem.malformed) { try CoinDiscovery.check(read(Data("{}".utf8))).get() }
        #expect(CoinLedgerStatus.declaredUnreadable > .incomplete && CoinLedgerStatus.declaredUnreadable != .complete)
    }

    @Test("Only a genesis this device can't decrypt is declared, and always incomplete; a readable one is shown from the genesis")
    func declared() {
        let declared = CoinDiscovery.declared([read(), read()], readable: [])
        #expect(declared.map(\.id) == [ledger] && declared.allSatisfy { $0.status == .declaredUnreadable } && declared.first?.issuer == F.alice)
        #expect(CoinDiscovery.declared([read()], readable: [ledger]).isEmpty)
        // Decrypted, it decides by itself: a chat message the marker points at is no ledger.
        let decrypted = CoinGenesisEnvelope(sender: F.alice, isEncrypted: true, isDecrypted: true)
        #expect(CoinDiscovery.declared([read(genesis: decrypted)], readable: []).isEmpty)
    }
}
