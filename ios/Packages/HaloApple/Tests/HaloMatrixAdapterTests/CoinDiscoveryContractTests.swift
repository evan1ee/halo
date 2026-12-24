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
        // Ann's own encrypted events that can't be a genesis: one with a relation, one redacted.
        let reply = try await ann.sendEncrypted(#"{"msgtype":"m.text","body":"re","m.relates_to":{"rel_type":"m.reference","event_id":"\#(ledger.rawValue)"}}"#, in: room)
        let gone = try await ann.sendEncrypted(#"{"msgtype":"m.text","body":"soon gone"}"#, in: room)
        try await annHTTP.redact(gone.rawValue, in: room)
        let protocolKeys: [String: Any] = ["protocol": CoinDiscoveryMarker.protocolID, "v": 1]
        let fakes: [(String, [String: Any])] = [
            ("$extra:x", protocolKeys.merging(["ledger": "$extra:x", "balance": 5]) { $1 }),     // malformed: a key besides the three
            ("$other:x", protocolKeys.merging(["ledger": "$elsewhere:x"]) { $1 }),              // the state key isn't the ledger
            ("$missing:x", protocolKeys.merging(["ledger": "$missing:x"]) { $1 }),              // no such event
            (bobMessage.rawValue, protocolKeys.merging(["ledger": bobMessage.rawValue]) { $1 }), // someone else's event
            (clear.rawValue, protocolKeys.merging(["ledger": clear.rawValue]) { $1 }),           // not encrypted
            (reply.rawValue, protocolKeys.merging(["ledger": reply.rawValue]) { $1 }),           // has a relation: no genesis
            (gone.rawValue, protocolKeys.merging(["ledger": gone.rawValue]) { $1 }),             // redacted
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
        #expect(declared.map(\.id) == [ledger] && declared.first?.status == .declaredUnreadable && declared.first?.issuer == annID)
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
                             bobMessage.rawValue: "senderMismatch", clear.rawValue: "notEncrypted", reply.rawValue: "notGenesis",
                             gone.rawValue: "genesisRedacted"])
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

extension InteropTests {
    /// D193 review: what happens to the marker over time, and on two devices of one person. Run with
    /// `infra/test/run.sh interop coinMarkerLifecycle`.
    @Test("The marker survives an index rebuild; a deleted or replaced one hides the ledger until the issuer sets it again",
          .timeLimit(.minutes(10)))
    func coinMarkerLifecycle() async throws {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? "", direct = env["HALO_FAULT_DIRECT"] ?? ""
        let ann = try await CoinMember(user + "h13", sharesHistory: false)
        let room = try await ann.openRoom()
        let issuer = try await CoinIssuer(ann, room: room)  // no coordinator pass yet: no marker
        try await issuer.mint(5)
        let ledger = issuer.ledger
        let annHTTP = try await TestPeer(server: direct, user: user + "h13", password: password)
        Cleanup.current.add { await annHTTP.logout() }
        let type = CoinDiscoveryMarker.eventType

        // Dave on two devices, both joined after the genesis: neither can decrypt it.
        let phone = try await CoinMember(user + "h15", sharesHistory: false)
        try await phone.join(room)
        let tablet = try await CoinMember(user + "h15", sharesHistory: false)
        _ = try await coinRoom(tablet.session, room)
        let phoneService = phone.service(), tabletService = tablet.service()
        func declared(_ service: CoinService) async throws -> [EventID] { try await service.declaredLedgers(in: [room]).map(\.id) }
        func waitDeclared(_ service: CoinService, _ expected: [EventID], _ what: String) async throws {
            try await SearchStage.wait(30, what) { try await declared(service) == expected }
        }
        #expect(try await declared(phoneService).isEmpty)  // not discovered
        #expect(try await declared(tabletService).isEmpty)

        // The tablet stops syncing; the issuer's device declares the ledger: the phone sees it, the tablet doesn't yet.
        await tablet.session.stopSync()
        await issuer.settle()
        try await waitDeclared(phoneService, [ledger], "the phone to see the marker")
        #expect(try await declared(tabletService).isEmpty)
        print("COIN lifecycle: phone declared, tablet (not syncing) not yet")
        // A marker alone authorises nothing, on either device.
        await #expect(throws: HaloError.invalidInput("COIN_LEDGER_NOT_READY")) {
            try await phoneService.request(.transfer(to: ann.id), amount: 1, ledger: ledger, in: room)
        }
        try await tablet.session.startSync()
        try await waitDeclared(tabletService, [ledger], "the tablet to catch up")
        let original = try #require(try await annHTTP.stateEvent(type, key: ledger.rawValue, in: room))
        #expect(original["sender"] as? String == ann.id.rawValue)

        // A full local index rebuild: a new, empty index on the phone still finds it; the marker lives in the room.
        let rebuilt = try SearchStage(phone.session, coin: true)
        let rebuiltService = CoinService(index: rebuilt.store, repair: rebuilt.indexer, transport: MatrixCoinTransport(session: phone.session),
                                         outbox: rebuilt.coinOutbox, identity: { nil })
        #expect(try await rebuilt.store.coinLedgers(in: nil).isEmpty)
        #expect(try await declared(rebuiltService) == [ledger])
        // The issuer's own index rebuilt: its new service sees the marker and doesn't set it again.
        let annRebuilt = try SearchStage(ann.session, coin: true)
        let annTransport = MatrixCoinTransport(session: ann.session)
        try await annRebuilt.indexer.repairCoin(ledger: ledger, in: room)
        let annService = CoinService(index: annRebuilt.store, repair: annRebuilt.indexer, transport: annTransport, outbox: annRebuilt.coinOutbox,
                                     identity: { await annTransport.identity() })
        await annService.settle(rooms: [room])
        #expect(try await annHTTP.stateEvent(type, key: ledger.rawValue, in: room)?["event_id"] as? String == original["event_id"] as? String)

        // Replaced by another member allowed to set state, with the same content: not the issuer's declaration, so hidden.
        let bob = try await CoinMember(user + "h14", sharesHistory: false)
        try await bob.join(room)
        try await annHTTP.setPower(bob.id.rawValue, 50, in: room)
        let bobHTTP = try await TestPeer(server: direct, user: user + "h14", password: password)
        Cleanup.current.add { await bobHTTP.logout() }
        try await bobHTTP.setState(type, key: ledger.rawValue, ["protocol": CoinDiscoveryMarker.protocolID, "v": 1, "ledger": ledger.rawValue], in: room)
        try await waitDeclared(phoneService, [], "the phone to drop the replaced marker")
        let reads = try await MatrixCoinTransport(session: phone.session).markers(in: [room], known: [])
        #expect(reads.map { read -> String in if case .failure(let p) = CoinDiscovery.check(read) { p.rawValue } else { "ok" } } == ["senderMismatch"])
        print("COIN lifecycle: replaced by Bob → senderMismatch, hidden")
        // The issuer's device sets it again at its next start (a new service: nothing remembered).
        let restarted = CoinService(index: annRebuilt.store, repair: annRebuilt.indexer, transport: annTransport, outbox: annRebuilt.coinOutbox,
                                    identity: { await annTransport.identity() })
        await restarted.settle(rooms: [room])
        try await waitDeclared(phoneService, [ledger], "the issuer's marker again")
        #expect(try await annHTTP.stateEvent(type, key: ledger.rawValue, in: room)?["sender"] as? String == ann.id.rawValue)

        // "Deleted" (state can only be emptied): hidden on both devices until the issuer sets it again.
        try await annHTTP.setState(type, key: ledger.rawValue, [:], in: room)
        try await waitDeclared(phoneService, [], "the phone to drop the emptied marker")
        try await waitDeclared(tabletService, [], "the tablet to drop the emptied marker")
        let again = CoinService(index: annRebuilt.store, repair: annRebuilt.indexer, transport: annTransport, outbox: annRebuilt.coinOutbox,
                                identity: { await annTransport.identity() })
        await again.settle(rooms: [room])
        try await waitDeclared(tabletService, [ledger], "the tablet to see it again")
        print("COIN lifecycle: emptied → hidden on both devices → set again by the issuer")
        // Never a state or a balance on either device, whatever the marker did.
        #expect(try await phoneService.ledgers(in: room).isEmpty)
        #expect(try await tabletService.ledgers(in: room).isEmpty)
    }
}

extension CoinMember {
    /// A Coin service over this member's index, as the app wires it.
    func service() -> CoinService {
        let transport = MatrixCoinTransport(session: session)
        return CoinService(index: stage.store, repair: stage.indexer, transport: transport, outbox: stage.coinOutbox, identity: { await transport.identity() })
    }

    /// Sends an encrypted text message through the SDK and returns its ID once the server has it.
    func sendEncryptedText(_ text: String, in room: RoomID) async throws -> EventID {
        try await sendEncrypted(#"{"msgtype":"m.text","body":"\#(text)"}"#, in: room)
    }

    /// Sends `content` as an encrypted `m.room.message` (a relation stays cleartext) and returns its ID.
    func sendEncrypted(_ content: String, in room: RoomID) async throws -> EventID {
        try EventID(try await coinRoom(session, room).sendRaw(eventType: "m.room.message", content: content))
    }
}
