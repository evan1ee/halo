import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// An in-memory homeserver for Halo Badge: one per test, shared by every user's and device's `FakeHaloBadgeTransport`. It enforces
/// what a real homeserver enforces and nothing more: only members can send, only a high-enough power level can write anchor state,
/// and the sender of every event is the authenticated user.
public final class FakeHaloBadgeServer: Sendable {
    private struct Room {
        var members: Set<UserID> = []
        var powerLevels: [UserID: Int64] = [:]
        var anchorLevel: Int64 = 50
        var anchors: [String: HaloBadgeAnchor] = [:]
        var events: [HaloBadgeEvent] = []
        var notices: [HaloBadgeNotice] = []
        var isEncrypted = true
    }

    private struct State {
        var rooms: [RoomID: Room] = [:]
        var clock: Int64 = 1_000
        var nextEvent = 0
        var offline: Set<UserID> = []
    }

    private let state = Mutex(State())
    public init() {}

    public func join(_ user: UserID, _ room: RoomID, powerLevel: Int64 = 0) {
        state.withLock {
            $0.rooms[room, default: Room()].members.insert(user)
            $0.rooms[room, default: Room()].powerLevels[user] = powerLevel
        }
    }

    public func leave(_ user: UserID, _ room: RoomID) { _ = state.withLock { $0.rooms[room]?.members.remove(user) } }
    public func setPowerLevel(_ level: Int64, for user: UserID, in room: RoomID) { state.withLock { $0.rooms[room]?.powerLevels[user] = level } }
    /// Every request of `user` fails with a retryable network error until set back.
    public func setOffline(_ user: UserID, _ offline: Bool) {
        state.withLock { if offline { $0.offline.insert(user) } else { $0.offline.remove(user) } }
    }

    public func setEncrypted(_ isEncrypted: Bool, in room: RoomID) { state.withLock { $0.rooms[room]?.isEncrypted = isEncrypted } }
    /// What the SDK says of an event's sender.
    public func setOrigin(_ origin: EventOrigin, of event: EventID, in room: RoomID) {
        state.withLock { state in
            let events = state.rooms[room]?.events ?? []
            state.rooms[room]?.events = events.map { $0.eventID == event ? $0.with(origin: origin) : $0 }
        }
    }
    fileprivate func isEncrypted(_ room: RoomID) -> Bool { state.withLock { $0.rooms[room]?.isEncrypted ?? true } }

    public func anchorLevel(in room: RoomID) -> Int64 { state.withLock { $0.rooms[room]?.anchorLevel ?? 50 } }
    public func notices(in room: RoomID) -> [HaloBadgeNotice] { state.withLock { $0.rooms[room]?.notices ?? [] } }
    public func events(in room: RoomID) -> [HaloBadgeEvent] { state.withLock { $0.rooms[room]?.events ?? [] } }

    /// Writes an anchor as `user` with no client checks: what a modified client could try.
    public func rawAnchor(_ key: HaloBadgeAnchor.Key, event: EventID, hash: String, as user: UserID, in room: RoomID) throws(HaloError) {
        try anchor(key, event: event, hash: hash, as: user, in: room)
    }

    /// Sends an event as `user` with no client checks.
    public func rawSend(_ outgoing: HaloBadgeOutgoing, as user: UserID, in room: RoomID) throws(HaloError) -> EventID {
        try send(outgoing, as: user, in: room)
    }

    fileprivate func ensureOnline(_ user: UserID) throws(HaloError) {
        if state.withLock({ $0.offline.contains(user) }) { throw .network(retryable: true) }
    }

    fileprivate func send(_ outgoing: HaloBadgeOutgoing, as user: UserID, in room: RoomID) throws(HaloError) -> EventID {
        try ensureOnline(user)
        return try state.withLock { state throws(HaloError) -> EventID in
            guard state.rooms[room]?.members.contains(user) == true else { throw .forbidden }
            state.clock += 1_000
            state.nextEvent += 1
            let eventID = try EventID("$e\(state.nextEvent)")
            let relation = outgoing.content["award"]?.string.flatMap { try? EventID($0) }
            state.rooms[room]?.events.append(HaloBadgeEvent(eventID: eventID, room: room, sender: user, timestamp: state.clock,
                                                            type: outgoing.type.rawValue, relatesTo: outgoing.type == .response || outgoing.type == .revoke ? relation : nil,
                                                            payload: .content(.object(outgoing.content))))
            return eventID
        }
    }

    fileprivate func anchor(_ key: HaloBadgeAnchor.Key, event: EventID, hash: String, as user: UserID, in room: RoomID) throws(HaloError) {
        try ensureOnline(user)
        try state.withLock { state throws(HaloError) in
            guard let current = state.rooms[room], current.members.contains(user), (current.powerLevels[user] ?? 0) >= current.anchorLevel else {
                throw .forbidden
            }
            state.rooms[room]?.anchors[key.stateKey] = HaloBadgeAnchor(room: room, stateKey: key.stateKey, sender: user,
                                                                       contentJSON: HaloBadgeWire.anchorContentJSON(event: event, hash: hash))
        }
    }

    fileprivate func notify(_ notice: HaloBadgeNotice, as user: UserID, in room: RoomID) throws(HaloError) {
        try ensureOnline(user)
        state.withLock { $0.rooms[room]?.notices.append(notice) }
    }

    fileprivate func setAnchorLevel(_ level: Int64, as user: UserID, in room: RoomID) throws(HaloError) {
        try ensureOnline(user)
        try state.withLock { state throws(HaloError) in
            guard (state.rooms[room]?.powerLevels[user] ?? 0) >= 100 else { throw .forbidden }
            state.rooms[room]?.anchorLevel = level
        }
    }

    fileprivate func read(_ room: RoomID, as user: UserID) throws(HaloError) -> HaloBadgeRoomRead {
        try ensureOnline(user)
        return state.withLock { state in
            let current = state.rooms[room] ?? Room()
            return HaloBadgeRoomRead(room: room, anchors: Array(current.anchors.values), events: current.events)
        }
    }

    fileprivate func hasAnchors(_ room: RoomID) -> Bool { state.withLock { !($0.rooms[room]?.anchors.isEmpty ?? true) } }

    fileprivate func members(_ room: RoomID) -> Set<UserID> { state.withLock { $0.rooms[room]?.members ?? [] } }

    fileprivate func level(of user: UserID, in room: RoomID) -> (user: Int64, anchor: Int64) {
        state.withLock { ($0.rooms[room]?.powerLevels[user] ?? 0, $0.rooms[room]?.anchorLevel ?? 50) }
    }
}

/// `HaloBadgeTransportPort` for one signed-in user (one device) over a `FakeHaloBadgeServer`.
public final class FakeHaloBadgeTransport: HaloBadgeTransportPort {
    private let server: FakeHaloBadgeServer
    private let user: UserID

    public init(server: FakeHaloBadgeServer, user: UserID) {
        self.server = server
        self.user = user
    }

    public func me() async -> UserID? { user }

    public func canAdminister(in room: RoomID) async -> Bool {
        let level = server.level(of: user, in: room)
        return level.user >= level.anchor
    }

    public func canSetUp(in room: RoomID) async -> Bool { server.level(of: user, in: room).user >= 100 }
    public func anchorLevel(in room: RoomID) async -> Int64? { server.anchorLevel(in: room) }
    public func hasRecords(in room: RoomID) async -> Bool { server.hasAnchors(room) }
    public func isEncrypted(_ room: RoomID) async -> Bool { server.isEncrypted(room) }
    public func members(of room: RoomID) async throws(HaloError) -> Set<UserID> { server.members(room) }

    public func send(_ event: HaloBadgeOutgoing, in room: RoomID) async throws(HaloError) -> EventID {
        try server.send(event, as: user, in: room)
    }

    public func anchor(_ key: HaloBadgeAnchor.Key, event: EventID, hash: String, in room: RoomID) async throws(HaloError) {
        try server.anchor(key, event: event, hash: hash, as: user, in: room)
    }

    public func notify(_ notice: HaloBadgeNotice, in room: RoomID) async throws(HaloError) { try server.notify(notice, as: user, in: room) }

    public func requireAnchorLevel(_ level: Int64, in room: RoomID) async throws(HaloError) {
        try server.setAnchorLevel(level, as: user, in: room)
    }

    public func read(room: RoomID) async throws(HaloError) -> HaloBadgeRoomRead { try server.read(room, as: user) }
}

/// `HaloBadgeOutboxPort` in memory: one per device.
public final class FakeHaloBadgeOutbox: HaloBadgeOutboxPort {
    private let state = Mutex<[String: HaloBadgeOutboxEntry]>([:])
    public init() {}

    public var entries: [HaloBadgeOutboxEntry] { state.withLock { Array($0.values) } }

    public func badgeOutbox() async throws(HaloError) -> [HaloBadgeOutboxEntry] {
        state.withLock { $0.values.sorted { $0.attemptedAt == $1.attemptedAt ? $0.id < $1.id : $0.attemptedAt < $1.attemptedAt } }
    }

    public func record(_ entry: HaloBadgeOutboxEntry) async throws(HaloError) { state.withLock { $0[entry.id] = entry } }
    public func removeBadgeOutbox(id: String) async throws(HaloError) { _ = state.withLock { $0.removeValue(forKey: id) } }
}
