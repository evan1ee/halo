import Foundation
import HaloDomain
import HaloFoundation

/// Halo Coin for the signed-in account: reads ledgers from the projection and reduces them, sends
/// intents and entries, and, on the device a ledger pins as coordinator, settles its pending intents one entry at a time.
/// Balances are never stored: every read reduces with `CoinReducer`.
public actor CoinService {
    /// A queued entry not seen on the chain after this long is sent again, with the same content (milliseconds).
    public static let resendAfter: Int64 = 600_000

    private let index: any CoinIndexPort
    private let repair: any CoinIndexRepairPort
    private let transport: any CoinTransportPort
    private let outbox: any CoinOutboxPort
    private let identity: @Sendable () async -> CoinCoordinator?
    private let isMember: @Sendable (UserID, RoomID) async -> Bool?
    private let isVerified: @Sendable () async -> Bool
    private let now: @Sendable () -> Int64
    private let log: HaloLog?

    private var settling = false
    private var again = false
    /// Ledgers repaired at a head, so an incomplete ledger is read from the server once per change, not on every write.
    private var repairedAt: [EventID: Int64] = [:]
    /// When a ledger was last read again because of unproven events (milliseconds since 1970).
    private var askedAgainAt: [EventID: Int64] = [:]
    /// A sender's device is often known a moment after its first event, or verified later. Anyone can send unproven events, so asking is paced.
    static let askAgainAfter: Int64 = 60_000
    /// Ledgers this device, as issuer, has seen declared (or declared itself) since it started.
    private var declared: Set<EventID> = []

    /// - Parameters:
    ///   - identity: this session's user and device; nil while signed out.
    ///   - isVerified: whether the account signed this device. Others count nothing an unverified device sends, so it sends nothing.
    ///   - now: milliseconds since 1970.
    public init(
        index: any CoinIndexPort, repair: any CoinIndexRepairPort, transport: any CoinTransportPort, outbox: any CoinOutboxPort,
        identity: @escaping @Sendable () async -> CoinCoordinator?,
        isMember: @escaping @Sendable (UserID, RoomID) async -> Bool? = { _, _ in nil },
        isVerified: @escaping @Sendable () async -> Bool = { true },
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }, log: HaloLog? = nil
    ) {
        self.index = index
        self.repair = repair
        self.transport = transport
        self.outbox = outbox
        self.identity = identity
        self.isMember = isMember
        self.isVerified = isVerified
        self.now = now
        self.log = log
    }

    // MARK: Reading

    /// Every ledger of `room` the projection has, reduced; ledgers with an invalid genesis are left out.
    public func ledgers(in room: RoomID) async throws(HaloError) -> [CoinLedgerState] {
        CoinIndexedLedger.roomLedgers(try await index.coinLedgers(in: [room])).compactMap { $0.reduced() }
    }

    /// Each room's ledger the projection has (the wallet): one per room, the earliest valid genesis.
    public func allLedgers() async throws(HaloError) -> [CoinIndexedLedger] {
        CoinIndexedLedger.roomLedgers(try await index.coinLedgers(in: nil))
    }

    /// The room's ledger, if `ledger` is it; nil for a later genesis in the same room or one the index lacks.
    private func roomLedger(_ ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinIndexedLedger? {
        CoinIndexedLedger.roomLedgers(try await index.coinLedgers(in: [room])).first { $0.ledgerID == ledger }
    }

    /// Ledgers a trustworthy discovery marker declares in `rooms` (all joined rooms when nil) whose genesis this device can't
    /// decrypt. Each is `incomplete` and has no balance: nothing may be sent or settled on it.
    public func declaredLedgers(in rooms: Set<RoomID>? = nil) async throws(HaloError) -> [CoinDeclaredLedger] {
        let indexed = try await index.coinLedgers(in: rooms)
        let readable = indexed.filter { $0.reduced() != nil }
        let known = Set(readable.map(\.ledgerID))
        // One ledger per room: a room whose ledger this device reads shows no declared one beside it.
        let readRooms = Set(readable.map(\.room))
        return CoinDiscovery.declared(try await transport.markers(in: rooms, known: known), readable: known,
                                      unproven: Set(indexed.filter(\.isStartUnproven).map(\.ledgerID)))
            .filter { !readRooms.contains($0.room) }
    }

    /// This session's user and device; nil while signed out.
    public func me() async -> CoinCoordinator? { await identity() }

    /// One ledger as this device's index has it, reduced; no server read. What a transfer notice is checked against.
    public func ledgerState(_ ledger: EventID, in room: RoomID) async -> CoinLedgerState? {
        (try? await index.coinLedger(ledger, in: room))?.reduced()  // best-effort: a locked or missing index reads as "not known here"
    }

    /// Brings the ledger in line with the server first (a ledger is repaired when opened), then reduces it. Offline,
    /// the projection's rows are used as they are.
    public func open(_ ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinLedgerState? {
        do { try await repair.repairCoin(ledger: ledger, in: room) } catch {
            log?.info("coin: repairing a ledger failed; the stored rows are used", error: error)
        }
        return try await index.coinLedger(ledger, in: room)?.reduced()
    }

    // MARK: Sending

    /// Starts a ledger with this device as its coordinator. Refused in an unencrypted room by the transport.
    /// One ledger per room: refused with `COIN_ROOM_HAS_LEDGER` when this device knows one there, read or declared.
    public func createLedger(in room: RoomID, currency: CoinCurrency, supplyCap: Int64?) async throws(HaloError) {
        guard let me = await identity() else { throw .forbidden }
        try await requireVerified()
        let indexed = try await index.coinLedgers(in: [room])
        if indexed.contains(where: { $0.reduced() != nil }) {
            throw .invalidInput("COIN_ROOM_HAS_LEDGER")  // l10n:exempt: error code
        }
        let unproven = Set(indexed.filter(\.isStartUnproven).map(\.ledgerID))
        let markers = (try? await transport.markers(in: [room], known: [])) ?? []  // best-effort: without room state the index's answer stands; the earliest genesis still wins
        if !CoinDiscovery.declared(markers, readable: [], unproven: unproven).isEmpty {
            throw .invalidInput("COIN_ROOM_HAS_LEDGER")  // l10n:exempt: error code
        }
        try await transport.send(.genesis(CoinWire.Genesis(currency: currency, supplyCap: supplyCap, coordinator: me)), to: room)
    }

    /// Asks the coordinator to move or burn the sender's coins. Returns the intent's `op_id`.
    @discardableResult
    public func request(_ action: CoinWire.Action, amount: Int64, memo: String? = nil, expiresAt: Int64? = nil, ledger: EventID,
                        in room: RoomID) async throws(HaloError) -> String {
        try await requireVerified()
        // A balance is only known on a complete ledger (never from missing history); only the room's ledger counts.
        guard let state = try await roomLedger(ledger, in: room)?.reduced() else { throw .invalidInput("COIN_LEDGER_NOT_READY") }  // l10n:exempt: error code
        guard state.status == .complete else { throw .invalidInput("COIN_LEDGER_INCOMPLETE") }  // l10n:exempt: error code
        // Only to a member of the room; the coordinator checks again when it settles (`not_member`).
        if case .transfer(let to) = action { try await requireMember(to, in: room) }
        let opID = UUID().uuidString.lowercased()
        let intent = CoinWire.Intent(opID: opID, action: action, amount: amount, memo: memo, expiresAt: expiresAt)
        try await transport.send(.intent(intent, ledger: ledger), to: room)
        return opID
    }

    /// A chain entry written by a person (mint, reward, update, authority, takeover, resolve, checkpoint), through the same
    /// one-in-flight outbox as the settlement loop. Throws `.invalidInput("COIN_ENTRY_IN_FLIGHT")` while an entry of this device is still on its way, and
    /// `.invalidInput("COIN_LEDGER_NOT_READY")` while the ledger can't be reduced, `.invalidInput("COIN_LEDGER_INCOMPLETE")` while it
    /// is incomplete (an entry on a head that may not be the real one could fork), unless only unproven entries hold it and this device is the
    /// coordinator: its entry then beats them. A person decides that, never the settlement loop. `takeover` and `resolve` go on a degraded or
    /// frozen ledger: they are how the issuer repairs it.
    public func append(_ operation: CoinWire.Operation, ledger: EventID, in room: RoomID) async throws(HaloError) {
        guard let me = await identity() else { throw .forbidden }
        try await requireVerified()
        guard let indexed = try await roomLedger(ledger, in: room), let state = indexed.reduced() else {
            throw .invalidInput("COIN_LEDGER_NOT_READY")  // l10n:exempt: error code
        }
        switch operation {  // points go only to members of the room
        case .mint(let to, _): if let user = to.user { try await requireMember(user, in: room) }
        case .reward(let to, _, _), .systemTransfer(let to, _, _): try await requireMember(to, in: room)
        default: break
        }
        guard state.status != .incomplete || (state.isHeldByUnprovenOnly && state.coordinator == me) else { throw .invalidInput("COIN_LEDGER_INCOMPLETE") }  // l10n:exempt: error code
        if let pending = try await outbox.outbox(ledger: ledger, in: room), pending.seq > state.head.seq { throw .invalidInput("COIN_ENTRY_IN_FLIGHT") }  // l10n:exempt: error code
        try await write(CoinSettler.entry(state, operation), state: state, sender: me.user)
    }

    /// `COIN_NOT_MEMBER` unless `user` is known to be joined to `room`: an unknown answer refuses too.
    private func requireMember(_ user: UserID, in room: RoomID) async throws(HaloError) {
        guard await isMember(user, room) == true else { throw .invalidInput("COIN_NOT_MEMBER") }  // l10n:exempt: error code
    }

    private func requireVerified() async throws(HaloError) {
        guard await isVerified() else { throw .invalidInput("COIN_DEVICE_NOT_VERIFIED") }  // l10n:exempt: error code
    }

    // MARK: Coordinator loop

    /// Reads ledgers with unproven events again: after a device was verified or an identity accepted, the SDK may prove them.
    public func readUnprovenAgain() async {
        guard let ledgers = try? await index.coinLedgers(in: nil) else { return }  // best-effort: opening a ledger reads it again too
        for ledger in ledgers where ledger.hasUnprovenContent {
            do { try await repair.repairCoin(ledger: ledger.ledgerID, in: ledger.room) } catch {
                log?.info("coin: reading unproven entries again failed", error: error)
            }
        }
    }

    /// Settles every ledger the projection has, then again after each index write that touches a room, until `changes` ends.
    public func run(changes: AsyncStream<Set<RoomID>>) async {
        await settle(rooms: nil)
        for await rooms in changes {
            await settle(rooms: rooms)
        }
    }

    /// One pass over the ledgers of `rooms` (all when nil) that this device coordinates. Never runs twice at once: a call
    /// during a pass makes the pass repeat over all ledgers.
    public func settle(rooms: Set<RoomID>?) async {
        guard !settling else {
            again = true
            return
        }
        settling = true
        defer { settling = false }
        var scope = rooms
        repeat {
            again = false
            await pass(scope)
            scope = nil
        } while again
    }

    private func pass(_ rooms: Set<RoomID>?) async {
        guard let me = await identity() else { return }
        let ledgers: [CoinIndexedLedger]
        // Only each room's ledger is settled; a later genesis in the same room gets no entries.
        do { ledgers = CoinIndexedLedger.roomLedgers(try await index.coinLedgers(in: rooms)) } catch { return }  // locked: the next write brings another pass
        for ledger in ledgers {
            guard let state = ledger.reduced() else { continue }
            if state.issuer == me.user { await declareIfNeeded(state) }
            guard state.coordinator == me, await isVerified() else { continue }
            do { try await step(ledger, state, me: me) } catch {
                log?.warning("coin: settling a ledger failed", error: error)
            }
        }
    }

    private func step(_ ledger: CoinIndexedLedger, _ state: CoinLedgerState, me: CoinCoordinator) async throws(HaloError) {
        if let pending = try await outbox.outbox(ledger: ledger.ledgerID, in: ledger.room) {
            guard pending.seq <= state.head.seq else {
                if now() - pending.sentAt >= Self.resendAfter {
                    var resent = pending
                    resent.sentAt = now()
                    try await outbox.record(resent)
                    try await transport.send(pending.outgoing, to: ledger.room)
                }
                return
            }
            // On the chain now, or overtaken by another entry at its seq: either way the next decision starts from the head.
            try await outbox.removeOutbox(ledger: ledger.ledgerID, in: ledger.room)
            // The notice is built from the entry as the verified chain has it, never from the outbox copy or an intent.
            // The outbox row is already gone, so a notice that fails or is lost never sends the entry again.
            let landed = state.history.first { $0.position.seq == pending.seq && $0.position.hash == pending.hash }
            if let landed, let notice = CoinNotice.after(landed, in: state) {
                do { try await transport.notify(notice, in: ledger.room) } catch {
                    log?.info("coin: the transfer notice wasn't queued", error: error)
                }
            }
        }
        if state.status == .incomplete, repairedAt[ledger.ledgerID] != state.head.seq {
            repairedAt[ledger.ledgerID] = state.head.seq
            try await repair.repairCoin(ledger: ledger.ledgerID, in: ledger.room)  // the write it causes brings the next pass
            return
        }
        if ledger.hasUnprovenContent, now() - (askedAgainAt[ledger.ledgerID] ?? 0) >= Self.askAgainAfter {
            askedAgainAt[ledger.ledgerID] = now()
            do { try await repair.repairCoin(ledger: ledger.ledgerID, in: ledger.room) } catch {
                log?.info("coin: reading unproven entries again failed", error: error)  // the proven ones don't wait for it
            }
        }
        // The settler is pure: the one membership it may need (the oldest intent's recipient) is asked first.
        var recipient: (user: UserID, member: Bool?)?
        if let id = state.pendingIntents.first, let event = ledger.events.first(where: { $0.eventID == id }), case .content(let value) = event.payload,
           case .transfer(let to)? = CoinWire.intent(value, sender: event.sender, ledger: state.ledgerID)?.action {
            recipient = (to, await isMember(to, ledger.room))
            // Membership unknown (the member list can't be read now): wait for a later pass, neither settle nor refuse.
            if recipient?.member == nil { return }
        }
        guard let entry = CoinSettler.next(state: state, events: ledger.events, me: me, now: now(),
                                           isMember: { user in user == recipient?.user ? recipient?.member : nil }) else { return }
        try await write(entry, state: state, sender: me.user)
    }

    /// The issuer's device sets the ledger's discovery marker once if the room has none from the issuer. A refusal
    /// (the issuer may not set state) is logged: the ledger works without one, newcomers who can't decrypt it just don't see it.
    private func declareIfNeeded(_ state: CoinLedgerState) async {
        guard !declared.contains(state.ledgerID) else { return }
        do {
            let reads = try await transport.markers(in: [state.room], known: [state.ledgerID])
            let present = reads.contains { read in
                guard case .success(let marker) = CoinDiscoveryMarker.parse(room: read.room, stateKey: read.stateKey, sender: read.sender,
                                                                           contentJSON: read.contentJSON) else { return false }
                return marker.ledgerID == state.ledgerID && marker.sender == state.issuer
            }
            if !present { try await transport.declare(ledger: state.ledgerID, in: state.room) }
            declared.insert(state.ledgerID)
        } catch {
            if error == .forbidden { declared.insert(state.ledgerID) }  // not allowed: not asked again until the next start
            log?.info("coin: the ledger's discovery marker wasn't set", error: error)
        }
    }

    /// Records the entry, then queues it: after a crash the outbox still has it, so nothing else is decided for the ledger.
    private func write(_ entry: CoinWire.Entry, state: CoinLedgerState, sender: UserID) async throws(HaloError) {
        let outgoing = CoinOutgoing.entry(entry, ledger: state.ledgerID)
        try await outbox.record(CoinOutboxEntry(
            room: state.room, ledger: state.ledgerID, seq: entry.seq, hash: outgoing.hash(sender: sender, room: state.room, ledger: state.ledgerID),
            outgoing: outgoing, sentAt: now()))
        try await transport.send(outgoing, to: state.room)
    }
}
