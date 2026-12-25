import Foundation
import HaloDomain
import HaloFoundation

/// One room's badges as this account sees them.
public struct HaloBadgeRoomSnapshot: Sendable, Equatable {
    public let state: HaloBadgeRoomState
    public let viewer: HaloBadgeViewer
    public let members: Set<UserID>
    /// Whether this user may run "Set up Badges" (raise the anchor's power level).
    public let canSetUp: Bool
    /// Whether only power level 100 may anchor (set up done); nil when unknown.
    public let restrictedToAdmins: Bool?
    /// This device's writes still on their way: shown as "Issuing…", never as done (Invariant 3).
    public let inFlight: [HaloBadgeOutboxEntry]

    /// Grants this viewer may see (D3: UI policy, not cryptography).
    public var visibleGrants: [HaloBadgeGrant] { HaloBadgeCollection.visible(state, to: viewer) }

    public var shelf: HaloBadgeShelf {
        HaloBadgeCollection.shelf(of: viewer.user, in: visibleGrants, isMember: members.contains(viewer.user))
    }

    public var pending: [HaloBadgeGrant] { HaloBadgeCollection.pending(for: viewer.user, in: state.grants) }
}

/// Halo Badge for the signed-in account (docs/badge/DESIGN.md, ADR-0033). Nothing is stored as truth: every read reduces the room's
/// Matrix events with `HaloBadgeReducer`. Writes go through a persisted outbox (send → anchor → notify) so they survive a crash or
/// going offline, and `resume()` finishes them.
public actor HaloBadgeService {
    private let transport: any HaloBadgeTransportPort
    private let outbox: any HaloBadgeOutboxPort
    private let identities: any IdentityChangePort
    private let now: @Sendable () -> Int64
    private let newID: @Sendable () -> String
    private let log: HaloLog?

    /// - Parameters:
    ///   - now: milliseconds since 1970.
    ///   - newID: a fresh random identifier (`HaloBadgeWire.isIdentifier`); injected so tests are deterministic.
    public init(transport: any HaloBadgeTransportPort, outbox: any HaloBadgeOutboxPort, identities: any IdentityChangePort,
                now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) },
                newID: @escaping @Sendable () -> String = {
                    var generator = SystemRandomNumberGenerator()
                    return HaloBadgeWire.newIdentifier(using: &generator)
                },
                log: HaloLog? = nil) {
        self.transport = transport
        self.outbox = outbox
        self.identities = identities
        self.now = now
        self.newID = newID
        self.log = log
    }

    // MARK: Reading

    public func snapshot(of room: RoomID) async throws(HaloError) -> HaloBadgeRoomSnapshot {
        guard let me = await transport.me() else { throw .forbidden }
        let read = try await read(room, changed: try await unaccepted(in: room))
        let members = try await transport.members(of: room)
        let isAdmin = await transport.canAdminister(in: room)
        let canSetUp = await transport.canSetUp(in: room)
        let anchorLevel = await transport.anchorLevel(in: room)
        let inFlight = ((try? await outbox.badgeOutbox()) ?? []).filter { $0.room == room }  // best-effort: a locked outbox shows nothing in flight
        return HaloBadgeRoomSnapshot(state: HaloBadgeReducer.reduce(read), viewer: HaloBadgeViewer(user: me, isAdmin: isAdmin), members: members,
                                     canSetUp: canSetUp, restrictedToAdmins: anchorLevel.map { $0 >= HaloBadgeProtocol.adminLevel }, inFlight: inFlight)
    }

    /// Who can't be told from the homeserver's word in `room`; nil when it isn't encrypted and that word is all there is.
    private func unaccepted(in room: RoomID) async throws(HaloError) -> Set<UserID>? {
        guard await transport.isEncrypted(room) else { return nil }
        return try await identities.unaccepted(in: [room])
    }

    private func read(_ room: RoomID, changed: Set<UserID>?) async throws(HaloError) -> HaloBadgeRoomRead {
        var read = try await transport.read(room: room)
        guard let changed else { return read }
        read.events = read.events.map { $0.with(origin: $0.origin.judged(senderChanged: changed.contains($0.sender), roomIsEncrypted: true)) }
        return read
    }

    /// Whether anything was ever anchored in `room`; see `HaloBadgeTransportPort.hasRecords`.
    public func hasRecords(in room: RoomID) async -> Bool { await transport.hasRecords(in: room) }

    /// Whether `award` is an anchored award of `room`: what a chat notice is checked against. Nil when the room can't be read now.
    /// Awards never stop being awards (a revoked one is still in history), so one read answers every notice it lists.
    public func isAward(_ award: EventID, in room: RoomID) async -> Bool? {
        do {
            let changed = try await unaccepted(in: room)
            if let known = knownAwards[room], known.changed == changed, known.awards.contains(award) { return true }
            let awards = Set(HaloBadgeReducer.reduce(try await read(room, changed: changed)).grants.map(\.awardEventID))
            knownAwards[room] = (changed, awards)
            return awards.contains(award)
        } catch { return nil }  // the notice stays "checking"
    }

    /// Of the last read, with whose identity was in doubt then.
    private var knownAwards: [RoomID: (changed: Set<UserID>?, awards: Set<EventID>)] = [:]

    // MARK: Administration

    /// "Set up Badges": only power level 100 may anchor from now on.
    public func setUp(in room: RoomID) async throws(HaloError) {
        guard await transport.canSetUp(in: room) else { throw .forbidden }
        try await transport.requireAnchorLevel(HaloBadgeProtocol.adminLevel, in: room)
    }

    @discardableResult
    public func createBadge(name: String, description: String, artwork: HaloBadgeArtwork, in room: RoomID) async throws(HaloError) -> String {
        try await requireAdmin(in: room)
        let definition = HaloBadgeDefinition(badgeID: newID(), revision: 1, status: .active, name: name, description: description, artwork: artwork)
        try await write(definition, in: room)
        return definition.badgeID
    }

    /// A new revision; awards already issued keep the revision they were issued with.
    public func editBadge(_ badgeID: String, name: String, description: String, artwork: HaloBadgeArtwork, in room: RoomID) async throws(HaloError) {
        let current = try await currentRevision(of: badgeID, in: room)
        try await write(HaloBadgeDefinition(badgeID: badgeID, revision: current.definition.revision + 1, status: current.definition.status, name: name,
                                            description: description, artwork: artwork), in: room)
    }

    /// Archived badges can't be awarded; every award of them stays in history.
    public func archiveBadge(_ badgeID: String, in room: RoomID) async throws(HaloError) {
        let current = try await currentRevision(of: badgeID, in: room).definition
        guard current.status == .active else { return }
        try await write(HaloBadgeDefinition(badgeID: badgeID, revision: current.revision + 1, status: .archived, name: current.name,
                                            description: current.description, artwork: current.artwork), in: room)
    }

    /// Awards `badgeID` to `recipients`. Refused unless every recipient is eligible (a member, not the issuer, without an active
    /// copy of the badge): `BADGE_RECIPIENT_<reason>`. Returns the award ID.
    @discardableResult
    public func award(_ badgeID: String, to recipients: [UserID], message: String?, in room: RoomID) async throws(HaloError) -> String {
        let snapshot = try await snapshot(of: room)
        guard snapshot.viewer.isAdmin else { throw .forbidden }
        guard let badge = snapshot.state.badges[badgeID] else { throw .notFound }
        for recipient in recipients {
            switch HaloBadgeCollection.eligibility(of: recipient, for: badgeID, in: snapshot.state, members: snapshot.members, issuer: snapshot.viewer.user) {
            case .eligible: continue
            case .alreadyHolds: throw .invalidInput("BADGE_RECIPIENT_ALREADY_HOLDS")  // l10n:exempt: error code
            case .notMember: throw .invalidInput("BADGE_RECIPIENT_NOT_MEMBER")  // l10n:exempt: error code
            case .issuer: throw .invalidInput("BADGE_RECIPIENT_ISSUER")  // l10n:exempt: error code
            case .badgeArchived: throw .invalidInput("BADGE_ARCHIVED")  // l10n:exempt: error code
            }
        }
        // A write of this device still on its way for the same badge and recipient would make a duplicate.
        let inFlightRecipients = snapshot.inFlight.filter { $0.outgoing.type == .award && $0.outgoing.content["badge_id"]?.string == badgeID }
            .flatMap { $0.outgoing.content["recipients"]?.array?.compactMap(\.string) ?? [] }
        if recipients.contains(where: { inFlightRecipients.contains($0.rawValue) }) { throw .invalidInput("BADGE_RECIPIENT_ALREADY_HOLDS") }  // l10n:exempt: error code

        let trimmed = message?.trimmingCharacters(in: .whitespacesAndNewlines)
        let award = HaloBadgeAward(awardID: newID(), badgeID: badgeID, definition: badge.current.eventID, recipients: recipients,
                                   message: trimmed?.isEmpty == false ? trimmed : nil)
        try await start(HaloBadgeOutboxEntry(room: room, outgoing: try HaloBadgeWire.award(award, salt: newID()), anchorKey: .award(awardID: award.awardID),
                                             notify: recipients, attemptedAt: now()))
        return award.awardID
    }

    /// Revokes one recipient's award; a grant already revoked or declined is left as it is.
    public func revoke(_ grant: HaloBadgeGrant, reason: String?, in room: RoomID) async throws(HaloError) {
        try await requireAdmin(in: room)
        guard grant.room == room else { throw .invalidInput("BADGE_WRONG_ROOM") }  // l10n:exempt: error code
        guard grant.status == .pending || grant.status == .accepted else { return }
        let trimmed = reason?.trimmingCharacters(in: .whitespacesAndNewlines)
        let revocation = HaloBadgeRevocation(award: grant.awardEventID, awardID: grant.awardID, recipient: grant.recipient,
                                             reason: trimmed?.isEmpty == false ? trimmed : nil)
        try await start(HaloBadgeOutboxEntry(room: room, outgoing: try HaloBadgeWire.revoke(revocation, salt: newID()),
                                             anchorKey: .revoke(awardID: grant.awardID, recipient: grant.recipient), notify: [], attemptedAt: now()))
    }

    // MARK: Recipient

    /// Accepts or declines. Only the recipient's own pending grant; answering twice is harmless (the first answer wins).
    public func respond(_ answer: HaloBadgeAnswer, to grant: HaloBadgeGrant) async throws(HaloError) {
        guard let me = await transport.me(), grant.recipient == me else { throw .forbidden }
        guard grant.status == .pending else { return }
        let response = HaloBadgeResponse(award: grant.awardEventID, answer: answer, opID: newID())
        try await start(HaloBadgeOutboxEntry(room: grant.room, outgoing: try HaloBadgeWire.response(response), anchorKey: nil, notify: [],
                                             attemptedAt: now()))
    }

    // MARK: Outbox

    /// Finishes every write this device started: call on launch and when the connection returns.
    public func resume() async {
        guard let entries = try? await outbox.badgeOutbox() else { return }  // best-effort: a locked outbox is retried on the next resume
        for entry in entries {
            // Sent now it would count for nobody; it waits until this device is verified.
            if entry.step == .send, await transport.isEncrypted(entry.room), await !identities.isThisDeviceVerified() { continue }
            do { try await drive(entry) } catch {
                log?.info("badge: a queued write was dropped", error: error)
            }
        }
    }

    private func start(_ entry: HaloBadgeOutboxEntry) async throws(HaloError) {
        try await identities.requireProof(roomIsEncrypted: await transport.isEncrypted(entry.room))
        try await outbox.record(entry)
        try await drive(entry)
    }

    /// Runs the entry's remaining steps. A retryable network failure keeps it for `resume()` and is not an error; any other failure
    /// (refused by the server, the room gone) drops it and throws, so the UI never shows a write that can't finish as pending.
    private func drive(_ start: HaloBadgeOutboxEntry) async throws(HaloError) {
        var entry = start
        do {
            while true {
                entry.attemptedAt = now()
                switch entry.step {
                case .send:
                    entry.eventID = try await transport.send(entry.outgoing, in: entry.room)
                    entry.step = entry.anchorKey == nil ? .notify : .anchor
                case .anchor:
                    guard let key = entry.anchorKey, let eventID = entry.eventID else { entry.step = .send; continue }
                    guard let me = await transport.me() else { throw HaloError.forbidden }
                    try await transport.anchor(key, event: eventID, hash: entry.outgoing.hash(sender: me, room: entry.room), in: entry.room)
                    entry.step = .notify
                case .notify:
                    if let eventID = entry.eventID, !entry.notify.isEmpty {
                        do { try await transport.notify(.awarded(eventID, to: entry.notify), in: entry.room) } catch {
                            // The award stands without its notice: recipients see it when they open the room.
                            log?.info("badge: the award notice wasn't sent", error: error)
                        }
                    }
                    try await outbox.removeBadgeOutbox(id: entry.id)
                    return
                }
                try await outbox.record(entry)
            }
        } catch let error as HaloError {
            if case .network(retryable: true) = error {
                entry.failures += 1
                if !entry.isExhausted(at: now()) {
                    try? await outbox.record(entry)  // best-effort: the last recorded step is retried
                    return
                }
                log?.info("badge: a queued write kept failing and was given up", error: error)
            }
            try? await outbox.removeBadgeOutbox(id: entry.id)  // best-effort: a stale entry is dropped again on the next resume
            throw error
        } catch {
            throw .internal(code: "BADGE_OUTBOX")
        }
    }

    // MARK: Helpers

    private func requireAdmin(in room: RoomID) async throws(HaloError) {
        guard await transport.canAdminister(in: room) else { throw .forbidden }
    }

    private func currentRevision(of badgeID: String, in room: RoomID) async throws(HaloError) -> HaloBadgeRevision {
        try await requireAdmin(in: room)
        guard let badge = HaloBadgeReducer.reduce(try await read(room, changed: try await unaccepted(in: room))).badges[badgeID] else { throw .notFound }
        return badge.current
    }

    private func write(_ definition: HaloBadgeDefinition, in room: RoomID) async throws(HaloError) {
        try await requireAdmin(in: room)
        try await start(HaloBadgeOutboxEntry(room: room, outgoing: try HaloBadgeWire.definition(definition, salt: newID()),
                                             anchorKey: .definition(badgeID: definition.badgeID, revision: definition.revision), notify: [],
                                             attemptedAt: now()))
    }
}
