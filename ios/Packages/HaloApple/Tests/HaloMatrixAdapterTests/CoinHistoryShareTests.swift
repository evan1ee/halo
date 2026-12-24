import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloPersistence
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment

/// V-COIN-E2EE-1: whether a member who arrives after a ledger started can read it, with MSC4268 (history shared on invite) off and
/// on. The switch is test-only (`MatrixSessionPort.sharesHistoryOnInvite`); the app never sets it. Every member is a fresh account's
/// first device, which signs itself: the SDK refuses to send from an unverified device while the switch is on. Each view is read
/// the way a rebuild does (`MatrixCoinTransport.read`), then through the search indexer's repair into the index and the reducer,
/// and checked against the coordinator's own decrypted ledger: what decrypts is what was sent, and a ledger with any event its
/// device can't decrypt is never `complete`. Prints `COIN share …`. Run with
/// `infra/test/run.sh interop 'coinInvitedMember(sharesHistory:)' coinReinvitedMember coinPartialKeys`.
extension InteropTests {
    @Test("Scenarios 1–3: a member invited after the ledger started reads its history only when history is shared on invite",
          .timeLimit(.minutes(10)), arguments: [false, true])
    func coinInvitedMember(sharesHistory: Bool) async throws {
        let user = env["HALO_FAULT_USER"] ?? ""
        let accounts = sharesHistory ? ("h3", "h4") : ("h1", "h2")
        let ann = try await CoinMember(user + accounts.0, sharesHistory: sharesHistory)
        let room = try await ann.openRoom()
        let issuer = try await CoinIssuer(ann, room: room)
        try await issuer.mint(5)
        try await issuer.mint(7)
        let truth = try await issuer.truth(count: 3)

        let dave = try await CoinMember(user + accounts.1, sharesHistory: sharesHistory)
        try await ann.invite(dave.id, to: room)
        try await dave.acceptInvite(room)
        let view = try await dave.view(truth.ledgerID, in: room, expecting: 3)
        print("COIN share invited (history shared: \(sharesHistory)): \(view.summary)")
        check(view, against: truth, "invited, sharing \(sharesHistory)")
        if sharesHistory {
            #expect(view.readable.count == 3, "MSC4268: the invitee decrypts the history the inviter shared")
            // The SDK gives no sending device for events decrypted with a key from the bundle, so Coin can't check them: the
            // ledger is incomplete, not complete (D192).
            #expect(view.unattributed > 0 ? view.state?.status == .incomplete : view.state?.status == .complete)
        } else {
            #expect(view.genesisReadable == false && view.state == nil, "without sharing the genesis can't be read: no ledger")
        }

        // Another room, joined without an invite: nothing is shared there, the switch only acts through invites.
        guard sharesHistory else { return }
        let other = try await ann.openRoom()
        let otherIssuer = try await CoinIssuer(ann, room: other)
        try await otherIssuer.mint(1)
        let otherTruth = try await otherIssuer.truth(count: 2)
        try await dave.join(other)
        let otherView = try await dave.view(otherTruth.ledgerID, in: other, expecting: 2, patience: 10)
        print("COIN share other room joined without invite: \(otherView.summary)")
        check(otherView, against: otherTruth, "other room")
        #expect(otherView.genesisReadable == false && otherView.state == nil)
        #expect(try await dave.view(truth.ledgerID, in: room, expecting: 3).state?.status == view.state?.status)  // the first room is unchanged
    }

    @Test("Scenarios 4–5: a member who left and is invited again reads what was sent while away only if it was shared",
          .timeLimit(.minutes(10)))
    func coinReinvitedMember() async throws {
        let user = env["HALO_FAULT_USER"] ?? ""
        let ann = try await CoinMember(user + "h5", sharesHistory: true)
        let room = try await ann.openRoom()
        let issuer = try await CoinIssuer(ann, room: room)
        try await issuer.mint(5)
        let dave = try await CoinMember(user + "h6", sharesHistory: true)
        try await ann.invite(dave.id, to: room)
        try await dave.acceptInvite(room)
        let first = try await dave.view(try await issuer.truth(count: 2).ledgerID, in: room, expecting: 2)
        print("COIN share before leaving: \(first.summary)")

        try await dave.leave(room)
        try await ann.waitMembership(of: dave.id, in: room, joined: false)
        let sentAway = try await issuer.mint(7)  // while Dave is away: a new Megolm session he never got
        let truth = try await issuer.truth(count: 3)
        try await ann.invite(dave.id, to: room)
        try await dave.acceptInvite(room)
        try await ann.waitMembership(of: dave.id, in: room, joined: true)
        let back = try await dave.view(truth.ledgerID, in: room, expecting: 3)
        let away = back.readable[sentAway.eventID] != nil
        print("COIN share re-invited: \(back.summary); the entry sent while away \(away ? "decrypts" : "does not decrypt")")
        check(back, against: truth, "re-invited")
        try await issuer.mint(1)  // after coming back: shared with him as a member
        let later = try await dave.view(try await issuer.truth(count: 4).ledgerID, in: room, expecting: 4)
        print("COIN share re-invited, after a later entry: \(later.summary)")
        check(later, against: try await issuer.truth(count: 4), "re-invited, later")
    }

    @Test("Scenario 6: keys shared only in part leave the ledger incomplete, for the member and for whoever they invite",
          .timeLimit(.minutes(12)))
    func coinPartialKeys() async throws {
        let user = env["HALO_FAULT_USER"] ?? ""
        let ann = try await CoinMember(user + "h7", sharesHistory: true)
        let room = try await ann.openRoom()
        let issuer = try await CoinIssuer(ann, room: room)
        try await issuer.mint(5)
        let bob = try await CoinMember(user + "h8", sharesHistory: true)
        try await ann.invite(bob.id, to: room)
        try await bob.acceptInvite(room)
        _ = try await bob.view(try await issuer.truth(count: 2).ledgerID, in: room, expecting: 2)

        // Bob leaves; an entry is sent; he comes back on his own (the room is public): no invite, so nothing is shared.
        try await bob.leave(room)
        try await ann.waitMembership(of: bob.id, in: room, joined: false)
        let gap = try await issuer.mint(7)
        try await bob.join(room)
        try await ann.waitMembership(of: bob.id, in: room, joined: true)
        try await issuer.mint(1)
        let truth = try await issuer.truth(count: 4)
        let bobView = try await bob.view(truth.ledgerID, in: room, expecting: 4, patience: 10)
        print("COIN share partial, rejoined without invite: \(bobView.summary); the entry sent while away \(bobView.readable[gap.eventID] == nil ? "does not decrypt" : "decrypts")")
        check(bobView, against: truth, "rejoined")
        #expect(bobView.readable[gap.eventID] == nil, "nothing shares the key of an entry sent while Bob was away")
        #expect(bobView.genesisReadable && bobView.state?.status == .incomplete, "a missing key makes the ledger incomplete")

        // Bob invites Dave: Bob can only share the keys he has.
        let dave = try await CoinMember(user + "h9", sharesHistory: true)
        try await bob.invite(dave.id, to: room)
        try await dave.acceptInvite(room)
        let daveView = try await dave.view(truth.ledgerID, in: room, expecting: 4, patience: 10)
        print("COIN share partial, invited by Bob: \(daveView.summary)")
        check(daveView, against: truth, "invited by Bob")
        #expect(daveView.readable[gap.eventID] == nil)
        #expect(daveView.state?.status != .complete)
    }

    /// The rules every view keeps: each decrypted event is exactly what the sender's device has; a ledger read with an event its
    /// device can't decrypt or attribute to a device is never `complete`; a complete one reduces to the sender's head and balances.
    private func check(_ view: CoinView, against truth: CoinIndexedLedger, _ who: String) {
        let sent = Dictionary(uniqueKeysWithValues: ([truth.genesis] + truth.events).compactMap { event -> (EventID, CanonicalJSON.Value)? in
            if case .content(let value) = event.payload { (event.eventID, value) } else { nil }
        })
        for (id, value) in view.readable { #expect(sent[id] == value, "\(who): \(id.rawValue) decrypted to other content") }
        if view.readable.count < view.total || view.unattributed > 0 {
            #expect(view.state?.status != .complete, "\(who): an event it can't decrypt or attribute, yet the ledger is complete")
        } else if view.total == sent.count {
            #expect(view.state?.status == .complete, "\(who): every event decrypts from a known device, yet the ledger isn't complete")
        }
        if view.state?.status == .complete {
            let expected = truth.reduced()
            #expect(view.state?.head == expected?.head && view.state?.balances == expected?.balances, "\(who): complete but not the sender's")
        }
    }
}

/// A member in a history-sharing scenario: the session and its search lanes with Coin, as the app wires them.
struct CoinMember {
    let session: MatrixSessionPort
    let stage: SearchStage
    let id: UserID
    let account: String

    init(_ account: String, sharesHistory: Bool) async throws {
        let password = env["HALO_FAULT_PASSWORD"] ?? "", server = env["HALO_FAULT_SERVER"] ?? ""
        self.account = account
        session = try await coinSession("share-\(account)", as: account, password: password, server: server, sync: false, sharesHistory: sharesHistory)
        let stage = try SearchStage(session, coin: true)
        try await stage.start()
        Cleanup.current.add { await stage.kill() }
        self.stage = stage
        let client = try await session.signedInClient()
        id = try UserID(try client.userId())
        // The device signs itself a moment after the first login; until then nobody shares a bundle with it (the SDK
        // sends to cross-signed devices only) and it can't send with the switch on.
        if sharesHistory {
            try await SearchStage.wait(30, "\(account)'s device to be verified") { client.encryption().verificationState() == .verified }
        }
    }

    /// A new encrypted public room this member creates, so they may invite and others may come back without an invite. Made over
    /// plain HTTP, whose device logs out before anything is sent.
    func openRoom() async throws -> RoomID {
        let http = try await TestPeer(server: env["HALO_FAULT_DIRECT"] ?? "", user: account, password: env["HALO_FAULT_PASSWORD"] ?? "")
        let room = try await http.makeOpenEncryptedRoom()
        await http.logout()
        _ = try await coinRoom(session, room)
        return room
    }

    func join(_ room: RoomID) async throws {
        _ = try await session.signedInClient().joinRoomById(roomId: room.rawValue)
        _ = try await coinRoom(session, room)
    }

    /// Joins once this member's client has seen the invite: the SDK imports a key bundle on join only from an inviter it knows.
    func acceptInvite(_ room: RoomID) async throws {
        let session = session
        try await SearchStage.wait(30, "the invite to \(room.rawValue)") { (try? await session.room(room))?.membership() == .invited }
        try await join(room)
    }

    func leave(_ room: RoomID) async throws { try await coinRoom(session, room).leave() }

    func invite(_ user: UserID, to room: RoomID) async throws { try await coinRoom(session, room).inviteUserById(userId: user.rawValue) }

    /// Waits until this member's client sees `user` joined (or not), so what it sends next is encrypted for the right members.
    func waitMembership(of user: UserID, in room: RoomID, joined: Bool) async throws {
        let transport = MatrixCoinTransport(session: session)
        try await SearchStage.wait(30, "\(user.rawValue) joined \(joined)") { await transport.isJoinedMember(user, in: room) == joined }
        try await Task.sleep(for: .seconds(1))
    }

    /// What this member's device decrypts of a ledger, and what the indexer and the reducer make of it. Keys from a bundle arrive
    /// a moment after the join, so it reads again until `count` events decrypt or `patience` seconds pass.
    func view(_ ledger: EventID, in room: RoomID, expecting count: Int, patience: Double = 30) async throws -> CoinView {
        let deadline = ContinuousClock.now + .seconds(patience)
        while true {
            let read = try await MatrixCoinTransport(session: session).read(ledger: ledger, in: room)
            try await stage.indexer.repairCoin(ledger: ledger, in: room)
            let view = CoinView(read: read, indexed: try await stage.store.coinLedger(ledger, in: room))
            if view.readable.count >= count || ContinuousClock.now > deadline { return view }
            try await Task.sleep(for: .seconds(1))
        }
    }
}

/// The coordinator: creates a ledger in a room and mints to itself through `CoinService`, one entry at a time.
struct CoinIssuer {
    let member: CoinMember
    let room: RoomID
    let service: CoinService
    let ledger: EventID

    init(_ member: CoinMember, room: RoomID) async throws {
        self.member = member
        self.room = room
        let transport = MatrixCoinTransport(session: member.session)
        service = CoinService(index: member.stage.store, repair: member.stage.indexer, transport: transport, outbox: member.stage.coinOutbox,
                              identity: { await transport.identity() },
                              isMember: { await transport.isJoinedMember($0, in: $1) })
        try await service.createLedger(in: room, currency: CoinCurrency(code: "STAR", name: "Stars", decimals: 0), supplyCap: nil)
        let store = member.stage.store
        var found: EventID?
        try await SearchStage.wait(30, "the genesis in the index") {
            found = try? await store.coinLedgers(in: [room]).first?.ledgerID  // best-effort: polled until the echo is indexed
            return found != nil
        }
        ledger = try #require(found)
    }

    /// One coordinator pass: the issuer's device sets the ledger's discovery marker (D193) and settles what is pending.
    func settle() async { await service.settle(rooms: [room]) }

    /// Appends a mint and returns its event once the coordinator's index has it.
    @discardableResult
    func mint(_ amount: Int64) async throws -> CoinEvent {
        let before = Set(try await truth(count: 0).events.map(\.eventID))
        try await service.append(.mint(to: CoinAccount(member.id), amount: amount), ledger: ledger, in: room)
        return try #require(try await truth(count: before.count + 2).events.first { !before.contains($0.eventID) })
    }

    /// The coordinator's own ledger once it has `count` events with the genesis, all decrypted.
    func truth(count: Int) async throws -> CoinIndexedLedger {
        let store = member.stage.store, ledger = ledger, room = room
        var read: CoinIndexedLedger?
        try await SearchStage.wait(30, "\(count) events in the coordinator's index") {
            read = try? await store.coinLedger(ledger, in: room)  // best-effort: polled until the echo is indexed
            return (read?.events.count ?? -1) + 1 >= count
        }
        return try #require(read)
    }
}

/// One device's view of a ledger.
struct CoinView {
    let read: CoinLedgerRead
    let indexed: CoinIndexedLedger?

    var all: [CoinEvent] { [read.genesis].compactMap { $0 } + read.events }
    /// Every event of the ledger the server knows of: what was read, and what the server relates to the genesis but the read
    /// never saw (an event the timeline couldn't place, such as one it can't decrypt).
    var total: Int { (read.genesis == nil ? 1 : 0) + all.count + read.missing.count }
    /// What the device decrypted, by event.
    var readable: [EventID: CanonicalJSON.Value] {
        Dictionary(all.compactMap { event -> (EventID, CanonicalJSON.Value)? in
            if case .content(let value) = event.payload { (event.eventID, value) } else { nil }
        }) { first, _ in first }
    }
    /// Decrypted coordinator entries with no sending device (the coordinator writes every entry in these scenarios).
    var unattributed: Int {
        all.filter { $0.senderDevice == nil && readable[$0.eventID] != nil && $0.eventID != read.genesis?.eventID }.count
    }
    var genesisReadable: Bool { read.genesis.map { readable[$0.eventID] != nil } ?? false }
    var state: CoinLedgerState? { indexed?.reduced() }
    /// The reducer's issues and the sending devices it saw, when there are issues.
    var issues: String {
        guard let state, !state.issues.isEmpty else { return "" }
        let devices = Set(all.map { $0.senderDevice?.rawValue ?? "none" }).sorted()
        return " (issues \(state.issues.map(\.reason.rawValue).sorted()), sending devices \(devices))"
    }
    var summary: String {
        "\(readable.count) of \(total) events decrypt (genesis \(genesisReadable ? "readable" : "not readable")), indexed ledger \(state.map { $0.status.rawValue } ?? "absent")\(issues)"
    }
}

/// The switch stays a test-only one (V-COIN-E2EE-1): the public initialiser the app uses never shares history on invite, and a
/// session that does leaves the next one unchanged (no global state).
@Suite("MSC4268 switch")
struct HistoryShareSwitchTests {
    @Test("The app's session never shares history on invite; turning it on for one session changes no other")
    func productionDefault() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("halo-share-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }  // best-effort: test cleanup
        let sharing = MatrixSessionPort(baseDirectory: folder, sharesHistoryOnInvite: true, initialisePlatform: { _ in })
        #expect(await sharing.sharesHistoryOnInvite)
        #expect(await MatrixSessionPort(baseDirectory: folder).sharesHistoryOnInvite == false)
        #expect(await MatrixSessionPort(baseDirectory: folder, initialisePlatform: { _ in }).sharesHistoryOnInvite == false)
    }
}
