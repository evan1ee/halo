import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment

/// Two homeservers that federate (`infra/test/docker-compose.fed.yml`): `infra/test/run.sh federation`; skipped otherwise.
enum FederationServer {
    static var configured: Bool { !(env["HALO_FED_SERVER2"] ?? "").isEmpty }
    static var first: String { env["HALO_FED_SERVER1"] ?? "" }
    static var second: String { env["HALO_FED_SERVER2"] ?? "" }
    static var user: String { env["HALO_FED_USER"] ?? "" }
    static var password: String { env["HALO_FED_PASSWORD"] ?? "" }
    /// Each server's federation gate (`tcp_gate.py`): `POST /down` cuts federation to that server, `POST /up` restores it.
    static var gates: [String] { [env["HALO_FED_GATE1"] ?? "", env["HALO_FED_GATE2"] ?? ""] }

    static func federation(up: Bool) async throws {
        for gate in gates {
            guard let url = URL(string: gate + (up ? "/up" : "/down")) else { throw HaloError.internal(code: "FED_GATE_URL") }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            _ = try await URLSession.shared.data(for: request)
        }
    }
}

/// V-COIN-FED-1 (ROADMAP M27-5): a ledger whose issuer and coordinator are on one homeserver and whose holder is on another
/// reduces identically on both, also after a federation outage and the backfill that follows.
@Suite("Federation", .serialized, .cleansUp, .enabled(if: FederationServer.configured, "needs infra/test/run.sh federation"))
struct FederationContractTests {
    @Test("A Coin ledger across two homeservers agrees on both, before and after a federation outage", .timeLimit(.minutes(8)))
    func coinFederated() async throws {
        let user = FederationServer.user, password = FederationServer.password
        // Ann on hs1 (issuer and coordinator); Carol on hs2 (holder).
        let annHTTP = try await TestPeer(server: FederationServer.first, user: user, password: password)
        let room = try await annHTTP.makeEncryptedRoom()
        let carolHTTP = try await TestPeer(server: FederationServer.second, user: user, password: password)
        try await carolHTTP.join(room, via: "hs1:8448")
        Cleanup.current.add { try? await FederationServer.federation(up: true) }  // best-effort: the next test needs it open

        let ann = try await coinSession("fed-ann", as: user, password: password, server: FederationServer.first, sync: false)
        let stage = try SearchStage(ann, coin: true)
        try await stage.start()
        Cleanup.current.add { await stage.kill() }
        let annTransport = MatrixCoinTransport(session: ann)
        let me = try #require(await annTransport.identity())
        let service = CoinService(index: stage.store, repair: stage.indexer, transport: annTransport, outbox: stage.coinOutbox,
                                  identity: { await annTransport.identity() }, isMember: { await annTransport.isJoinedMember($0, in: $1) })
        let carol = try await coinSession("fed-carol", as: user, password: password, server: FederationServer.second)
        _ = try await coinRoom(carol, room)
        let carolID = try UserID(try await carol.signedInClient().userId())
        #expect(carolID.rawValue.hasSuffix(":hs2:8448"))
        let carolSend = MatrixCoinTransport(session: carol)

        func waitState(_ what: String, _ done: (CoinLedgerState) -> Bool) async throws -> CoinLedgerState {
            for _ in 0..<240 {
                await service.settle(rooms: nil)
                if let state = try? await service.ledgers(in: room).first, done(state) { return state }  // best-effort: polled until it holds
                try await Task.sleep(for: .milliseconds(500))
            }
            Issue.record("timed out waiting for \(what)")
            throw HaloError.internal(code: "COIN_TEST_TIMEOUT")
        }

        /// Carol rebuilds from her own server until it reaches `head`, and must agree with Ann.
        func carolAgrees(with state: CoinLedgerState) async throws {
            for _ in 0..<120 {
                let read = try await carolSend.read(ledger: state.ledgerID, in: room)
                if let genesis = read.genesis, let rebuilt = CoinReducer.reduce(genesis: genesis, events: read.events), rebuilt.head == state.head {
                    #expect(rebuilt.balances == state.balances && rebuilt.status == .complete)
                    for event in read.events where event.sender == me.user { #expect(event.senderDevice == me.device) }
                    return
                }
                try await Task.sleep(for: .milliseconds(500))
            }
            Issue.record("hs2 never reached seq \(state.head.seq)")
        }

        _ = try await coinRoom(ann, room)
        for session in [ann, carol] { try await coinDeviceSigned(session) }
        try await service.createLedger(in: room, currency: CoinCurrency(code: "STAR", name: "Stars", decimals: 0), supplyCap: nil)
        let ledger = try await waitState("the genesis") { _ in true }.ledgerID
        try await service.append(.mint(to: CoinAccount(carolID), amount: 50), ledger: ledger, in: room)
        _ = try await waitState("the mint") { $0.head.seq == 1 }
        try await carolSend.send(.intent(CoinWire.Intent(opID: "fed-1", action: .transfer(to: me.user), amount: 20), ledger: ledger), to: room)
        let settled = try await waitState("the cross-server settlement") { $0.head.seq == 2 }
        #expect(settled.balance(of: CoinAccount(carolID)) == 30 && settled.balance(of: CoinAccount(me.user)) == 20)
        try await carolAgrees(with: settled)

        // Outage: both directions closed. Ann mints on hs1; Carol's request waits on hs2. Then federation returns and backfills.
        try await FederationServer.federation(up: false)
        try await service.append(.mint(to: CoinAccount(carolID), amount: 7), ledger: ledger, in: room)
        _ = try await waitState("the mint during the outage") { $0.head.seq == 3 }
        try await carolSend.send(.intent(CoinWire.Intent(opID: "fed-2", action: .burn, amount: 5), ledger: ledger), to: room)
        try await Task.sleep(for: .seconds(3))
        #expect(try await service.ledgers(in: room).first?.head.seq == 3)  // the burn hasn't crossed
        try await FederationServer.federation(up: true)
        let after = try await waitState("the burn after the outage") { $0.head.seq == 4 }
        #expect(after.status == .complete && after.issues.isEmpty)
        #expect(after.balance(of: CoinAccount(carolID)) == 32 && after.supply == 52)
        try await carolAgrees(with: after)
    }
}
