import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization
import HaloApplication
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment

/// Halo Coin transport against the throwaway server (M27-2, V-COIN-DEVICE-1, docs/coin/CLIENT.md): Ann (issuer and coordinator)
/// creates a ledger in an encrypted room through `MatrixCoinTransport`, mints to Bob, Bob asks for a transfer to Ann, Ann settles it.
/// Bob sees each event live with Ann's device, then reads the whole ledger the way a rebuild does — relations
/// plus a forward timeline — with the device taken from the debug dump (D188), and reduces it to the same
/// balances. Sending into a clear room is refused. Run with `infra/test/run.sh interop coinLedgerEncrypted coinRefusedInClearRoom`.
extension InteropTests {
    @Test("A ledger sent through the Coin transport is read back live and from history with the coordinator's device", .timeLimit(.minutes(6)))
    func coinLedgerEncrypted() async throws {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? ""
        let direct = env["HALO_FAULT_DIRECT"] ?? "", server = env["HALO_FAULT_SERVER"] ?? ""
        let http = try await TestPeer(server: direct, user: user + "peer", password: password)
        Cleanup.current.add { await http.logout() }
        let room = try await http.makeEncryptedRoom()
        let joiner = try await TestPeer(server: direct, user: user, password: password)
        try await joiner.join(room)
        await joiner.logout()

        let ann = try await coinSession("coin-ann", as: user, password: password, server: server)
        let bob = try await coinSession("coin-bob", as: user + "peer", password: password, server: server)
        let annID = try UserID(try await ann.signedInClient().userId())
        let bobID = try UserID(try await bob.signedInClient().userId())
        let annDevice = try DeviceID(try await ann.signedInClient().deviceId())

        // Bob listens live for every Coin type, as the search lane's Coin listeners do (CLIENT §4).
        let live = Mutex<[CoinEvent]>([])
        let bobRoom = try await coinRoom(bob, room)
        var handles: [TaskHandle] = []
        for type in CoinEventExtractor.eventTypes {
            handles.append(bobRoom.subscribeToMessageLikeEvents(eventType: messageLikeEventTypeFromString(s: type), listener: CoinListener { event in
                if let coin = CoinEventExtractor.event(live: event, room: room) { live.withLock { $0.append(coin) } }
            }))
        }
        defer { for handle in handles { handle.cancel() } }
        func waitLive(_ what: String, _ found: @escaping ([CoinEvent]) -> CoinEvent?) async throws -> CoinEvent {
            for _ in 0..<120 {
                if let event = found(live.withLock { $0 }) { return event }
                try await Task.sleep(for: .milliseconds(500))
            }
            Issue.record("timed out waiting for \(what)")
            throw HaloError.internal(code: "COIN_TEST_TIMEOUT")
        }

        let annSend = MatrixCoinTransport(session: ann), bobSend = MatrixCoinTransport(session: bob)
        let genesisOut = CoinOutgoing.genesis(CoinWire.Genesis(currency: CoinCurrency(code: "STAR", name: "Stars", decimals: 0),
                                                               supplyCap: 1_000, coordinator: CoinCoordinator(user: annID, device: annDevice)))
        try await annSend.send(genesisOut, to: room)
        let genesis = try await waitLive("the genesis") { $0.first { $0.type == CoinEventType.config.rawValue && $0.relatesTo == nil } }
        #expect(genesis.senderDevice == annDevice)  // V-COIN-DEVICE-1, live
        let ledger = genesis.eventID

        let mint = CoinOutgoing.entry(CoinWire.Entry(seq: 1, prev: genesisOut.hash(sender: annID, room: room, ledger: nil), epoch: 0,
                                                     operation: .mint(to: CoinAccount(bobID), amount: 50)), ledger: ledger)
        try await annSend.send(mint, to: room)
        _ = try await waitLive("the mint") { $0.first { $0.type == CoinEventType.settlement.rawValue } }
        try await bobSend.send(.intent(CoinWire.Intent(opID: "op-1", action: .transfer(to: annID), amount: 20), ledger: ledger), to: room)
        let intent = try await waitLive("the intent") { $0.first { $0.type == CoinEventType.intent.rawValue } }
        let transfer = CoinOutgoing.entry(CoinWire.Entry(seq: 2, prev: mint.hash(sender: annID, room: room, ledger: ledger), epoch: 0,
                                                         operation: .transfer(intent: intent.eventID, from: bobID, to: annID, amount: 20)),
                                          ledger: ledger)
        try await annSend.send(transfer, to: room)
        _ = try await waitLive("the transfer") { events in events.filter { $0.type == CoinEventType.settlement.rawValue }.count >= 2 ? events.last : nil }

        let liveEvents = live.withLock { $0 }.filter { $0.eventID != ledger }
        let liveState = try #require(CoinReducer.reduce(genesis: genesis, events: liveEvents))
        #expect(liveState.status == .complete)
        #expect(liveState.balance(of: CoinAccount(bobID)) == 30 && liveState.balance(of: CoinAccount(annID)) == 20)

        // The rebuild path: relations of the genesis, then a forward timeline; the device from the debug dump (D188).
        let read = try await MatrixCoinTransport(session: bob).read(ledger: ledger, in: room)
        #expect(read.missing.isEmpty && !read.truncated)
        let readGenesis = try #require(read.genesis)
        #expect(read.events.count == 3)
        for event in read.events where event.sender == annID { #expect(event.senderDevice == annDevice) }  // V-COIN-DEVICE-1, history
        #expect(readGenesis.senderDevice == annDevice)
        let readState = try #require(CoinReducer.reduce(genesis: readGenesis, events: read.events))
        #expect(readState.status == .complete && readState.head == liveState.head)
        #expect(readState.balances == liveState.balances)
    }

    /// V-COIN-REBUILD-1: what a full ledger read (relations, then a forward timeline) costs for 5,000 entries. The events are
    /// sent over plain HTTP, so they are cleartext Coin-typed events with the right relation: the read's cost doesn't depend on
    /// their content. Prints `COIN rebuild …`.
    @Test("A ledger of 5,000 related events is read back whole, and the read is timed", .timeLimit(.minutes(20)))
    func coinRebuildCost() async throws {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? ""
        let direct = env["HALO_FAULT_DIRECT"] ?? "", server = env["HALO_FAULT_SERVER"] ?? ""
        let http = try await TestPeer(server: direct, user: user + "peer", password: password)
        Cleanup.current.add { await http.logout() }
        let room = try await http.makeEncryptedRoom()
        let joiner = try await TestPeer(server: direct, user: user, password: password)
        try await joiner.join(room)
        await joiner.logout()
        let genesis = try EventID(try await http.send(["v": 1], type: CoinEventType.config.rawValue, to: room))
        let count = 5_000
        let target = genesis.rawValue
        let sendStart = ContinuousClock.now
        for batch in stride(from: 0, to: count, by: 50) {
            try await withThrowingTaskGroup(of: Void.self) { group in
                for n in batch..<min(batch + 50, count) {
                    group.addTask {
                        let relation: [String: Any] = ["rel_type": "m.reference", "event_id": target]
                        _ = try await http.send(["v": 1, "seq": n + 1, "m.relates_to": relation], type: CoinEventType.settlement.rawValue, to: room)
                    }
                }
                try await group.waitForAll()
            }
        }
        print("COIN rebuild: sent \(count) events in \(ContinuousClock.now - sendStart)")

        let reader = try await coinSession("coin-rebuild", as: user, password: password, server: server)
        _ = try await coinRoom(reader, room)
        let start = ContinuousClock.now
        let read = try await MatrixCoinTransport(session: reader).read(ledger: genesis, in: room)
        let took = ContinuousClock.now - start
        print("COIN rebuild: read \(read.events.count) of \(count) events, missing \(read.missing.count), truncated \(read.truncated), in \(took)")
        #expect(read.genesis?.eventID == genesis)
        #expect(read.events.count == count && read.missing.isEmpty && !read.truncated)
    }

    @Test("Coin events are refused in a clear room and nothing is queued", .timeLimit(.minutes(3)))
    func coinRefusedInClearRoom() async throws {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? ""
        let direct = env["HALO_FAULT_DIRECT"] ?? "", server = env["HALO_FAULT_SERVER"] ?? ""
        let http = try await TestPeer(server: direct, user: user + "peer", password: password)
        Cleanup.current.add { await http.logout() }
        let room = try await http.makeRoom()
        let joiner = try await TestPeer(server: direct, user: user, password: password)
        try await joiner.join(room)
        await joiner.logout()
        let ann = try await coinSession("coin-clear", as: user, password: password, server: server)
        _ = try await coinRoom(ann, room)
        let annID = try UserID(try await ann.signedInClient().userId())
        let annDevice = try DeviceID(try await ann.signedInClient().deviceId())
        let genesis = CoinOutgoing.genesis(CoinWire.Genesis(currency: CoinCurrency(code: "STAR", name: "Stars", decimals: 0), supplyCap: nil,
                                                            coordinator: CoinCoordinator(user: annID, device: annDevice)))
        await #expect(throws: HaloError.invalidInput("COIN_ROOM_NOT_ENCRYPTED")) {
            try await MatrixCoinTransport(session: ann).send(genesis, to: room)
        }
    }

    @Test("The coordinator's CoinService settles an intent through the search lanes and the outbox", .timeLimit(.minutes(6)))
    func coinServiceSettles() async throws {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? ""
        let direct = env["HALO_FAULT_DIRECT"] ?? "", server = env["HALO_FAULT_SERVER"] ?? ""
        let http = try await TestPeer(server: direct, user: user + "peer", password: password)
        Cleanup.current.add { await http.logout() }
        let room = try await http.makeEncryptedRoom()
        let joiner = try await TestPeer(server: direct, user: user, password: password)
        try await joiner.join(room)
        await joiner.logout()

        // Ann as the app wires her: search lanes with Coin into the index store, and the Coin service over it.
        let ann = try await coinSession("coin-svc-ann", as: user, password: password, server: server, sync: false)
        let stage = try SearchStage(ann, coin: true)
        try await stage.start()
        Cleanup.current.add { await stage.kill() }
        let annTransport = MatrixCoinTransport(session: ann)
        let me = try #require(await annTransport.identity())
        let outbox: any CoinOutboxPort = stage.coinOutbox
        let service = CoinService(index: stage.store, repair: stage.indexer, transport: annTransport, outbox: outbox,
                                  identity: { await annTransport.identity() }, isMember: { await annTransport.isJoinedMember($0, in: $1) })
        let bob = try await coinSession("coin-svc-bob", as: user + "peer", password: password, server: server)
        _ = try await coinRoom(bob, room)
        let bobID = try UserID(try await bob.signedInClient().userId())

        func waitState(_ what: String, _ done: (CoinLedgerState) -> Bool) async throws -> CoinLedgerState {
            for _ in 0..<120 {
                await service.settle(rooms: nil)
                if let state = try? await service.ledgers(in: room).first, done(state) { return state }  // best-effort: polled until it holds
                try await Task.sleep(for: .milliseconds(500))
            }
            Issue.record("timed out waiting for \(what)")
            throw HaloError.internal(code: "COIN_TEST_TIMEOUT")
        }

        _ = try await coinRoom(ann, room)
        try await service.createLedger(in: room, currency: CoinCurrency(code: "STAR", name: "Stars", decimals: 0), supplyCap: nil)
        let created = try await waitState("the genesis in the index") { _ in true }
        #expect(created.coordinator == me)
        try await service.append(.mint(to: CoinAccount(bobID), amount: 50), ledger: created.ledgerID, in: room)
        _ = try await waitState("the mint") { $0.head.seq == 1 }
        try await MatrixCoinTransport(session: bob).send(
            .intent(CoinWire.Intent(opID: "op-svc", action: .transfer(to: me.user), amount: 20), ledger: created.ledgerID), to: room)
        let settled = try await waitState("the settlement") { $0.head.seq == 2 }
        #expect(settled.status == .complete && settled.issues.isEmpty && settled.pendingIntents.isEmpty)
        #expect(settled.balance(of: CoinAccount(bobID)) == 30 && settled.balance(of: CoinAccount(me.user)) == 20)
        await service.settle(rooms: nil)
        #expect(try await outbox.outbox(ledger: created.ledgerID, in: room) == nil)

        // Bob rebuilds from the server and agrees.
        let read = try await MatrixCoinTransport(session: bob).read(ledger: created.ledgerID, in: room)
        let readGenesis = try #require(read.genesis)
        let rebuilt = try #require(CoinReducer.reduce(genesis: readGenesis, events: read.events))
        #expect(rebuilt.head == settled.head && rebuilt.balances == settled.balances)
    }
}

// Shared with the federation suite.
func coinSession(_ name: String, as account: String, password: String, server: String, sync: Bool = true,
                 sharesHistory: Bool = false) async throws -> MatrixSessionPort {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("halo-\(name)-\(UUID().uuidString)")
    Cleanup.current.add { try? FileManager.default.removeItem(at: folder) }  // best-effort: test cleanup
    let session = sharesHistory
        ? MatrixSessionPort(baseDirectory: folder, sharesHistoryOnInvite: true, initialisePlatform: MatrixBootstrap.initialise(lightweightRuntime:))
        : MatrixSessionPort(baseDirectory: folder)
    let details = try await session.loginDetails(server: server)
    _ = try await session.loginPassword(PasswordCredentials(username: account, password: password, deviceDisplayName: name), on: details)
    guard sync else {
        Cleanup.current.add { try? await session.logout() }  // best-effort: test cleanup
        return session
    }
    let sync = SyncFollower(MatrixSyncPort(session: session))
    try await sync.start()
    Cleanup.current.add {
        await sync.stop()
        try? await session.logout()  // best-effort: test cleanup
    }
    return session
}

/// The room once the session has synced it.
func coinRoom(_ session: MatrixSessionPort, _ room: RoomID) async throws -> Room {
    for _ in 0..<60 {
        if let found = try? await session.room(room) { return found }  // best-effort: retried until the room has synced
        try await Task.sleep(for: .milliseconds(500))
    }
    throw HaloError.notFound
}

private final class CoinListener: RoomMessageLikeEventsListener {
    private let handler: @Sendable (RoomMessageLikeEvent) -> Void
    init(_ handler: @escaping @Sendable (RoomMessageLikeEvent) -> Void) { self.handler = handler }
    func onEvent(event: RoomMessageLikeEvent) { handler(event) }
}
