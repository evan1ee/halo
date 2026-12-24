import Foundation
@testable import HaloDomain
import HaloFoundation
import Testing

/// What goes on the wire and what comes back: an event built by `CoinOutgoing`, read back through
/// `CoinEvent.decoded` the way the adapter reads it, reduces exactly like the fixtures do.
@Suite("Coin transport values (M27-2)")
struct CoinTransportTests {
    typealias F = CoinFixture

    /// As the adapter would hand it over: the queued bytes, decrypted by a reader.
    func received(_ outgoing: CoinOutgoing, id raw: String, from sender: UserID = F.alice, device: DeviceID? = F.aliceDevice,
                  at timestamp: Int64 = 1_000) throws -> CoinEvent {
        try #require(CoinEvent.decoded(eventID: F.id(raw), room: F.room, sender: sender, senderDevice: device, timestamp: timestamp,
                                       type: outgoing.type.rawValue, contentJSON: outgoing.contentJSON, isProven: true))
    }

    @Test("A ledger sent through CoinOutgoing and read back reduces as sent")
    func roundTrip() throws {
        let genesisOut = CoinOutgoing.genesis(CoinWire.Genesis(currency: F.currency, supplyCap: 1_000, coordinator: F.coordinator))
        let genesis = try #require(CoinEvent.decoded(eventID: F.ledger, room: F.room, sender: F.alice, senderDevice: F.aliceDevice,
                                                     timestamp: 1, type: genesisOut.type.rawValue, contentJSON: genesisOut.contentJSON, isProven: true))
        #expect(genesis.relatesTo == nil)
        let genesisHash = genesisOut.hash(sender: F.alice, room: F.room, ledger: nil)

        let mint = CoinOutgoing.entry(CoinWire.Entry(seq: 1, prev: genesisHash, epoch: 0,
                                                     operation: .mint(to: CoinAccount(F.bob), amount: 50)), ledger: F.ledger)
        let mintHash = mint.hash(sender: F.alice, room: F.room, ledger: F.ledger)
        let intent = CoinOutgoing.intent(CoinWire.Intent(opID: "op-1", action: .transfer(to: F.carol), amount: 20), ledger: F.ledger)
        let transfer = CoinOutgoing.entry(CoinWire.Entry(seq: 2, prev: mintHash, epoch: 0,
                                                         operation: .transfer(intent: F.id("i1"), from: F.bob, to: F.carol, amount: 20)), ledger: F.ledger)
        let events = [try received(mint, id: "m"), try received(intent, id: "i1", from: F.bob, device: F.bobDevice, at: 1_500),
                      try received(transfer, id: "t", at: 2_000)]
        #expect(events.allSatisfy { $0.relatesTo == F.ledger })
        let state = try #require(CoinReducer.reduce(genesis: genesis, events: events))
        #expect(state.status == .complete && state.issues.isEmpty)
        #expect(state.balance(of: CoinAccount(F.bob)) == 30 && state.balance(of: CoinAccount(F.carol)) == 20)
        #expect(state.head.hash == transfer.hash(sender: F.alice, room: F.room, ledger: F.ledger))
    }

    @Test("Queued bytes are canonical: parsing and encoding them again changes nothing")
    func canonicalBytes() throws {
        let out = CoinOutgoing.intent(CoinWire.Intent(opID: "x", action: .burn, amount: 3, memo: "für dich ✨", expiresAt: 9),
                                      ledger: F.ledger)
        let parsed = try CanonicalJSON.parse(out.contentJSON)
        #expect(CanonicalJSON.encode(parsed) == out.contentJSON)
    }

    @Test("Decoding: other types, redacted, undecryptable and malformed content")
    func decoding() throws {
        #expect(CoinEvent.decoded(eventID: F.id("a"), room: F.room, sender: F.bob, senderDevice: nil, timestamp: 0,
                                  type: "m.room.message", contentJSON: Data("{}".utf8), isProven: true) == nil)
        let redacted = try #require(CoinEvent.decoded(eventID: F.id("r"), room: F.room, sender: F.alice, senderDevice: nil, timestamp: 0,
                                                      type: CoinEventType.settlement.rawValue, contentJSON: nil, isRedacted: true,
                                                      relatesTo: F.ledger, isProven: true))
        #expect(redacted.payload == .redacted && redacted.relatesTo == F.ledger)
        let locked = try #require(CoinEvent.decoded(eventID: F.id("u"), room: F.room, sender: F.alice, senderDevice: nil, timestamp: 0,
                                                    type: nil, contentJSON: nil, relatesTo: F.ledger, isProven: true))
        #expect(locked.payload == .undecryptable && locked.type == nil)
        let floaty = try #require(CoinEvent.decoded(eventID: F.id("f"), room: F.room, sender: F.alice, senderDevice: F.aliceDevice,
                                                    timestamp: 0, type: CoinEventType.settlement.rawValue,
                                                    contentJSON: Data(#"{"v":1,"amount":1.5}"#.utf8), relatesTo: F.ledger, isProven: true))
        #expect(floaty.payload == .content(.object([:])) && floaty.relatesTo == F.ledger)
        let state = try #require(CoinReducer.reduce(genesis: F.genesis(), events: [floaty]))
        #expect(state.issues.contains(CoinIssue(eventID: F.id("f"), reason: .malformed)))
    }
}
