import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment

/// The ledger discovery marker against the throwaway server (PROTOCOL §4.7, D193). History sharing stays off throughout. Ann
/// issues a ledger in an open encrypted room; her device sets the marker. Bob is there from the start; Dave arrives later and
/// can't decrypt the genesis. Run with `infra/test/run.sh interop coinDiscoveryMarker`.
extension InteropTests {
    @Test("A marker makes an unreadable ledger visible as incomplete, never complete; without a trustworthy one nothing is inferred",
          .timeLimit(.minutes(10)))
    func coinDiscoveryMarker() async throws {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? "", direct = env["HALO_FAULT_DIRECT"] ?? ""
        let ann = try await CoinMember(user + "h10", sharesHistory: false)
        let bob = try await CoinMember(user + "h11", sharesHistory: false)
        let room = try await ann.openRoom()
        try await bob.join(room)
        try await ann.waitMembership(of: bob.id, in: room, joined: true)
        let issuer = try await CoinIssuer(ann, room: room)
        await issuer.settle()
        try await issuer.mint(5)
        let ledger = issuer.ledger

        // The marker holds nothing but the protocol, the version and the ledger ID.
        let annHTTP = try await TestPeer(server: direct, user: user + "h10", password: password)
        Cleanup.current.add { await annHTTP.logout() }
        var marker: [String: Any]?
        try await SearchStage.wait(30, "the marker in the room state") {
            marker = try await annHTTP.state(CoinDiscoveryMarker.eventType, key: ledger.rawValue, in: room)
            return marker != nil
        }
        #expect(Set(try #require(marker).keys) == ["protocol", "v", "ledger"])
        #expect(marker?["protocol"] as? String == "one.mbm.halo.coin" && marker?["v"] as? Int == 1 && marker?["ledger"] as? String == ledger.rawValue)

        // 1. Genesis decryptable: Bob reads the ledger from its genesis; the marker adds nothing.
        let bobService = bob.service()
        let bobView = try await bob.view(ledger, in: room, expecting: 2)
        #expect(bobView.state?.status == .complete)
        #expect(try await bobService.declaredLedgers(in: [room]).isEmpty)

        // A second room whose ledger has no marker (sent straight through the transport, never through the issuer's loop).
        let bare = try await ann.openRoom()
        let annID = ann.id, annDevice = try DeviceID(try await ann.session.signedInClient().deviceId())
        try await MatrixCoinTransport(session: ann.session).send(.genesis(CoinWire.Genesis(
            currency: CoinCurrency(code: "BARE", name: "Bare", decimals: 0), supplyCap: nil, coordinator: CoinCoordinator(user: annID, device: annDevice))), to: bare)
        var bareGenesis: EventID?
        try await SearchStage.wait(30, "the bare genesis") {
            bareGenesis = try? await ann.stage.store.coinLedgers(in: [bare]).first?.ledgerID  // best-effort: polled until indexed
            return bareGenesis != nil
        }

        // Malformed and inconsistent markers next to the real one.
        let bobMessage = try await bob.sendEncryptedText("hello", in: room)
        let clear = try EventID(try await annHTTP.send("in the clear", to: room))
        let protocolKeys: [String: Any] = ["protocol": CoinDiscoveryMarker.protocolID, "v": 1]
        let fakes: [(String, [String: Any])] = [
            ("$extra:x", protocolKeys.merging(["ledger": "$extra:x", "balance": 5]) { $1 }),     // malformed: a key besides the three
            ("$other:x", protocolKeys.merging(["ledger": "$elsewhere:x"]) { $1 }),              // the state key isn't the ledger
            ("$missing:x", protocolKeys.merging(["ledger": "$missing:x"]) { $1 }),              // no such event
            (bobMessage.rawValue, protocolKeys.merging(["ledger": bobMessage.rawValue]) { $1 }), // someone else's event
            (clear.rawValue, protocolKeys.merging(["ledger": clear.rawValue]) { $1 }),           // not encrypted
        ]
        for (key, content) in fakes { try await annHTTP.setState(CoinDiscoveryMarker.eventType, key: key, content, in: room) }

        // 4. Bob leaves, an entry is sent, he comes back: the genesis still reads, the gap makes it incomplete; the marker
        //    doesn't change that and doesn't list it twice.
        try await bob.leave(room)
        try await ann.waitMembership(of: bob.id, in: room, joined: false)
        try await issuer.mint(7)
        try await bob.join(room)
        try await ann.waitMembership(of: bob.id, in: room, joined: true)
        try await issuer.mint(1)
        _ = try await issuer.truth(count: 4)
        let gapped = try await bob.view(ledger, in: room, expecting: 4, patience: 10)
        print("COIN marker, Bob after a gap: \(gapped.summary)")
        #expect(gapped.genesisReadable && gapped.state?.status == .incomplete)
        #expect(try await bobService.declaredLedgers(in: [room]).isEmpty)

        // Dave joins both rooms afterwards and can't decrypt either genesis.
        let dave = try await CoinMember(user + "h12", sharesHistory: false)
        try await dave.join(room)
        try await dave.join(bare)
        let daveService = dave.service()
        var declared: [CoinDeclaredLedger] = []
        try await SearchStage.wait(30, "Dave's copy of the room state") {
            declared = try await daveService.declaredLedgers(in: [room, bare])
            return !declared.isEmpty
        }
        print("COIN marker, Dave: declared \(declared.map(\.id.rawValue)), from \(declared.map(\.issuer.rawValue))")

        // 2. Genesis undecryptable, marker available: listed, incomplete, from Ann; 5. none of the bad markers is.
        #expect(declared.map(\.id) == [ledger] && declared.first?.status == .incomplete && declared.first?.issuer == annID)
        // Every bad marker was read from the room state and refused for its own reason.
        let reads = try await MatrixCoinTransport(session: dave.session).markers(in: [room], known: [])
        let problems = Dictionary(uniqueKeysWithValues: reads.map { read -> (String, String) in
            switch CoinDiscovery.check(read) {
            case .success: (read.stateKey, "ok")
            case .failure(let problem): (read.stateKey, problem.rawValue)
            }
        })
        print("COIN marker, checks: \(problems.sorted { $0.key < $1.key })")
        #expect(problems == [ledger.rawValue: "ok", "$extra:x": "malformed", "$other:x": "keyMismatch", "$missing:x": "genesisMissing",
                             bobMessage.rawValue: "senderMismatch", clear.rawValue: "notEncrypted"])
                // 3. Genesis undecryptable, no marker: nothing; an encrypted event is never taken for a Coin event on its own.
        #expect(!declared.contains { $0.room == bare })
        #expect(try await daveService.ledgers(in: bare).isEmpty)

        // 6. A marker alone gives no ledger state and no balance, and nothing can be asked of it.
        let daveView = try await dave.view(ledger, in: room, expecting: 4, patience: 5)
        print("COIN marker, Dave's read: \(daveView.summary)")
        #expect(!daveView.genesisReadable && daveView.state == nil)
        #expect(try await daveService.ledgers(in: room).isEmpty)
        await #expect(throws: HaloError.invalidInput("COIN_LEDGER_NOT_READY")) {
            try await daveService.request(.transfer(to: annID), amount: 1, ledger: ledger, in: room)
        }
    }
}

extension CoinMember {
    /// A Coin service over this member's index, as the app wires it.
    func service() -> CoinService {
        let transport = MatrixCoinTransport(session: session)
        return CoinService(index: stage.store, repair: stage.indexer, transport: transport, outbox: stage.store, identity: { await transport.identity() })
    }

    /// Sends an encrypted text message through the SDK and returns its ID once the server has it.
    func sendEncryptedText(_ text: String, in room: RoomID) async throws -> EventID {
        let content = #"{"msgtype":"m.text","body":"\#(text)"}"#
        return try EventID(try await coinRoom(session, room).sendRaw(eventType: "m.room.message", content: content))
    }
}
