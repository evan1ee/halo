import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// SHA-256 through swift-crypto (D187) and the entry hash of PROTOCOL §5. The golden values were computed outside Swift (Python's
/// `hashlib` over the canonical bytes), so a platform or library difference shows up here first.
@Suite("Coin hashes (M27-1)")
struct CoinHashTests {
    // swiftlint:disable force_try
    static let alice = try! UserID("@alice:x.org")
    static let bob = try! UserID("@bob:x.org")
    static let room = try! RoomID("!room:x.org")
    static let otherRoom = try! RoomID("!other:x.org")
    static let ledger = try! EventID("$genesis")
    // swiftlint:enable force_try

    static let genesisContent: CoinWire.Object = [
        "v": .integer(1), "seq": .integer(0), "epoch": .integer(0), "op": .string("genesis"),
        "currency": .object(["code": .string("STAR"), "name": .string("Book club stars"), "decimals": .integer(0)]),
        "supply_cap": .integer(1_000_000),
        "coordinator": .object(["user": .string("@alice:x.org"), "device": .string("ALICEDEV")]),
    ]

    @Test("FIPS 180-4 test vectors")
    func sha256Vectors() {
        #expect(CoinHash.sha256Hex(Data()) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(CoinHash.sha256Hex(Data("abc".utf8)) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(CoinHash.sha256Hex(Data("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8))
                == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
    }

    @Test("Genesis hash matches the value computed independently")
    func goldenGenesisHash() {
        let hash = CoinHash.entryHash(type: CoinEventType.config.rawValue, content: Self.genesisContent, sender: Self.alice,
                                      room: Self.room, ledger: nil)
        #expect(hash == "6b3765ff7dbc936bf531ccb66fb091440b06380182019821c737a38ef988898b")
        #expect(CoinHash.isHash(hash))
    }

    @Test("The relation is not hashed; sender, room, ledger, type and every content field are")
    func hashInputs() {
        func hash(_ content: CoinWire.Object, sender: UserID = Self.alice, room: RoomID = Self.room, ledger: EventID? = Self.ledger,
                  type: CoinEventType = .settlement) -> String {
            CoinHash.entryHash(type: type.rawValue, content: content, sender: sender, room: room, ledger: ledger)
        }
        let base: CoinWire.Object = ["v": .integer(1), "seq": .integer(1), "amount": .integer(5)]
        var related = base
        related["m.relates_to"] = .object(["rel_type": .string("m.reference"), "event_id": .string("$genesis")])
        #expect(hash(base) == hash(related))
        #expect(hash(base) != hash(base, sender: Self.bob))
        #expect(hash(base) != hash(base, room: Self.otherRoom))
        #expect(hash(base) != hash(base, ledger: nil))
        #expect(hash(base) != hash(base, type: .checkpoint))
        var unknownField = base
        unknownField["note"] = .string("x")
        #expect(hash(base) != hash(unknownField))
        var changedAmount = base
        changedAmount["amount"] = .integer(6)
        #expect(hash(base) != hash(changedAmount))
    }

    @Test("Hash shape")
    func shape() {
        #expect(CoinHash.isHash(String(repeating: "a", count: 64)))
        #expect(!CoinHash.isHash(String(repeating: "A", count: 64)))
        #expect(!CoinHash.isHash(String(repeating: "a", count: 63)))
        #expect(!CoinHash.isHash(String(repeating: "g", count: 64)))
    }
}
