import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// `HaloBadgeTransportPort` over the SDK (ADR-0033).
///
/// Reading a room: anchors come from the device's copy of room state; the events they name, and every response and revocation,
/// come from one live timeline (with the badge types let through by the patched `includeCustom` filter, ADR-0027) paged back
/// until every anchored event was seen. Responses and revocations always come after their award, so once the oldest anchored
/// event is reached nothing related to it is missing — no `/relations` request is needed, and the read works offline from the
/// SDK's event cache.
///
/// Scale: the timeline of the last few rooms read stays open, so a refresh costs only what arrived since, and each read pages
/// back at most `maximumPages` more. An award older than that (a very busy chat) shows as `missing` at first and resolves as
/// later reads reach it; nothing is ever counted without its anchored event.
public final class MatrixHaloBadgeTransport: HaloBadgeTransportPort {
    /// One read pages back at most this many pages of 100 events; the next read continues from there.
    static let maximumPages = 50
    /// Rooms whose badge timeline stays open between reads.
    static let openTimelines = 4

    private let session: MatrixSessionPort
    private let fetch: ClientServerAPI.Fetch
    private let timelines = Mutex<[RoomID: OpenBadgeTimeline]>([:])

    public convenience init(session: MatrixSessionPort) { self.init(session: session, fetch: ClientServerAPI.urlSessionFetch) }

    init(session: MatrixSessionPort, fetch: @escaping ClientServerAPI.Fetch) {
        self.session = session
        self.fetch = fetch
    }

    public func me() async -> UserID? {
        try? await UserID(session.ownUserID())  // best-effort: nil while signed out
    }

    // MARK: Power levels

    public func canAdminister(in room: RoomID) async -> Bool {
        // Fail-closed: no admin controls when power levels can't be read.
        guard let matrixRoom = try? await session.room(room), let own = try? await session.ownUserID(),  // best-effort: fail-closed
              let levels = try? await matrixRoom.getPowerLevels() else { return false }  // best-effort: fail-closed
        return (try? levels.canUserSendState(userId: own, stateEvent: stateEventTypeFromString(s: HaloBadgeEventType.anchor))) == true
    }

    public func canSetUp(in room: RoomID) async -> Bool {
        guard let matrixRoom = try? await session.room(room), let own = try? await session.ownUserID(),  // best-effort: fail-closed
              let levels = try? await matrixRoom.getPowerLevels(),  // best-effort: fail-closed
              (try? levels.canUserSendState(userId: own, stateEvent: .roomPowerLevels)) == true,
              let member = try? await matrixRoom.member(userId: own) else { return false }  // best-effort: fail-closed
        // Nobody can set a level above their own, so only power level 100 (or a room creator) can require 100.
        return MatrixRoomPort.powerLevel(member.powerLevel) >= .level(HaloBadgeProtocol.adminLevel)
    }

    public func anchorLevel(in room: RoomID) async -> Int64? {
        guard let content = try? await powerLevelsContent(in: room) else { return nil }  // best-effort: unknown shows the set-up choice again
        let events = content["events"] as? [String: Any]
        return (events?[HaloBadgeEventType.anchor] as? NSNumber)?.int64Value ?? (content["state_default"] as? NSNumber)?.int64Value ?? 50
    }

    private func powerLevelsContent(in room: RoomID) async throws -> [String: Any] {
        let client = try await session.signedInClient()
        let path = "rooms/\(ClientServerAPI.escape(room.rawValue))/state/m.room.power_levels/"
        guard let data = try await ClientServerAPI(fetch: fetch).get(client, path),
              let content = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw HaloError.notFound }
        return content
    }

    public func requireAnchorLevel(_ level: Int64, in room: RoomID) async throws(HaloError) {
        let matrixRoom = try await session.room(room)
        do {
            // Read the whole current content and change one key, so no other field (users, notifications, unknown keys) is lost.
            var content = try await powerLevelsContent(in: room)
            var events = content["events"] as? [String: Any] ?? [:]
            events[HaloBadgeEventType.anchor] = level
            content["events"] = events
            let json = try JSONSerialization.data(withJSONObject: content, options: [.sortedKeys])
            _ = try await matrixRoom.sendStateEventRaw(eventType: "m.room.power_levels", stateKey: "", content: String(decoding: json, as: UTF8.self))
        } catch is ClientServerAPI.Forbidden { throw .forbidden } catch { throw Self.mapWrite(error) }
    }

    // MARK: Discovery

    public func hasRecords(in room: RoomID) async -> Bool {
        guard let matrixRoom = try? await session.room(room),  // best-effort: an unreadable room lists no badges
              let states = try? await matrixRoom.stateEvents(eventType: stateEventTypeFromString(s: HaloBadgeEventType.anchor))  // best-effort: as above
        else { return false }
        return !states.isEmpty
    }

    // MARK: Members

    public func members(of room: RoomID) async throws(HaloError) -> Set<UserID> {
        let matrixRoom = try await session.room(room)
        var members: Set<UserID> = []
        do {
            let iterator = try await matrixRoom.members()
            while let chunk = iterator.nextChunk(chunkSize: 500) {
                for member in chunk where member.membership == .join {
                    if let user = try? UserID(member.userId) { members.insert(user) }  // best-effort: an unparsable ID is no member Halo can award
                }
            }
        } catch { throw ErrorMapper.map(error) }
        return members
    }

    // MARK: Writing

    public func send(_ event: HaloBadgeOutgoing, in room: RoomID) async throws(HaloError) -> EventID {
        let matrixRoom = try await session.room(room)
        do {
            // Not the send queue: the outbox needs the event ID to anchor it, and keeps the write across restarts itself.
            // `send_raw` encrypts in an encrypted room.
            let raw = try await matrixRoom.sendRaw(eventType: event.type.rawValue, content: String(decoding: event.contentJSON, as: UTF8.self))
            return try EventID(raw)
        } catch { throw Self.mapWrite(error) }
    }

    public func anchor(_ key: HaloBadgeAnchor.Key, event: EventID, hash: String, in room: RoomID) async throws(HaloError) {
        let matrixRoom = try await session.room(room)
        do {
            _ = try await matrixRoom.sendStateEventRaw(eventType: HaloBadgeEventType.anchor, stateKey: key.stateKey,
                                                       content: String(decoding: HaloBadgeWire.anchorContentJSON(event: event, hash: hash), as: UTF8.self))
        } catch { throw Self.mapWrite(error) }
    }

    public func notify(_ notice: HaloBadgeNotice, in room: RoomID) async throws(HaloError) {
        let matrixRoom = try await session.room(room)
        do {
            let timeline = try await matrixRoom.timelineWithConfiguration(configuration: MatrixTimelinePort.liveConfiguration())
            _ = try await timeline.sendRawQueued(eventType: "m.room.message", contentJson: String(decoding: notice.contentJSON, as: UTF8.self))
        } catch { throw ErrorMapper.map(error) }
    }

    /// The server's refusal is final (`forbidden`, `notFound`); a failure the SDK reports without a Matrix error (no connection,
    /// timeout) is retryable, so the outbox keeps the write for `resume()` instead of dropping it.
    static func mapWrite(_ error: any Error) -> HaloError {
        if case ClientError.Generic = error { return .network(retryable: true) }
        if let error = error as? HaloError { return error }
        return ErrorMapper.map(error)
    }

    // MARK: Reading

    public func read(room: RoomID) async throws(HaloError) -> HaloBadgeRoomRead {
        let matrixRoom = try await session.room(room)
        do {
            let states = try await matrixRoom.stateEvents(eventType: stateEventTypeFromString(s: HaloBadgeEventType.anchor))
            let anchors = states.compactMap { state -> HaloBadgeAnchor? in
                guard let sender = try? UserID(state.sender) else { return nil }  // best-effort: a state event without a valid sender is no anchor
                return HaloBadgeAnchor(room: room, stateKey: state.stateKey, sender: sender, contentJSON: Data(state.contentJson.utf8))
            }
            let wanted = Set(anchors.compactMap { $0.target?.eventID })
            let events = try await timelineEvents(in: matrixRoom, room: room, until: wanted)
            return HaloBadgeRoomRead(room: room, anchors: anchors, events: events.filter { $0.type != nil || wanted.contains($0.eventID) })
        } catch let error as HaloError {
            throw error
        } catch { throw ErrorMapper.map(error) }
    }

    private func timelineEvents(in room: Room, room id: RoomID, until wanted: Set<EventID>) async throws -> [HaloBadgeEvent] {
        let open = try await openTimeline(in: room, room: id)
        do {
            var pages = 0
            while !open.reachedStart && pages < Self.maximumPages && !wanted.isSubset(of: open.mirror.eventIDs) {
                try Task.checkCancellation()
                let seen = open.mirror.updates
                if try await open.timeline.paginateBackwards(numEvents: 100) { open.reachedStart = true }
                await open.mirror.settle(after: seen)
                pages += 1
            }
            return try open.mirror.events()
        } catch {
            close(id)  // a timeline that failed is opened afresh next time
            throw error
        }
    }

    private func openTimeline(in room: Room, room id: RoomID) async throws -> OpenBadgeTimeline {
        if let open = timelines.withLock({ $0[id] }) {
            open.lastUsed = .now
            return open
        }
        let timeline = try await room.timelineWithConfiguration(configuration: TimelineConfiguration(
            focus: .live(hideThreadedEvents: false), filter: HaloBadgeEventExtractor.filter(), internalIdPrefix: "badge", dateDividerMode: .monthly,
            trackReadReceipts: .disabled, reportUtds: false))
        let mirror = HaloBadgeTimelineMirror(room: id)
        let handle = await timeline.addListener(listener: mirror)
        await mirror.settle(after: 0)
        let open = OpenBadgeTimeline(timeline: timeline, mirror: mirror, handle: handle)
        let evicted = timelines.withLock { timelines -> [OpenBadgeTimeline] in
            var evicted: [OpenBadgeTimeline] = []
            if let raced = timelines[id] { evicted.append(raced) }
            timelines[id] = open
            while timelines.count > Self.openTimelines, let oldest = timelines.min(by: { $0.value.lastUsed < $1.value.lastUsed }) {
                evicted.append(oldest.value)
                timelines.removeValue(forKey: oldest.key)
            }
            return evicted
        }
        for old in evicted { old.handle.cancel() }
        return open
    }

    private func close(_ room: RoomID) {
        timelines.withLock { $0.removeValue(forKey: room) }?.handle.cancel()
    }

    deinit {
        for open in timelines.withLock({ Array($0.values) }) { open.handle.cancel() }
    }
}

/// A room's badge timeline kept open between reads, with how far back it has been paged.
private final class OpenBadgeTimeline: Sendable {
    let timeline: Timeline
    let mirror: HaloBadgeTimelineMirror
    let handle: TaskHandle
    private let lock = Mutex<(reachedStart: Bool, lastUsed: ContinuousClock.Instant)>((false, .now))

    init(timeline: Timeline, mirror: HaloBadgeTimelineMirror, handle: TaskHandle) {
        self.timeline = timeline
        self.mirror = mirror
        self.handle = handle
    }

    var reachedStart: Bool {
        get { lock.withLock { $0.reachedStart } }
        set { lock.withLock { $0.reachedStart = newValue } }
    }

    var lastUsed: ContinuousClock.Instant {
        get { lock.withLock { $0.lastUsed } }
        set { lock.withLock { $0.lastUsed = newValue } }
    }
}

/// Reads badge events out of timeline items. Mapped at once: no upstream type is kept.
enum HaloBadgeEventExtractor {
    static let eventTypes = HaloBadgeEventType.allCases.map(\.rawValue)

    static func filter() -> TimelineFilter { .includeCustom(eventTypes: eventTypes, msgtypes: [], allCustomMsgtypes: false) }

    /// A badge event, an undecryptable event (the reader keeps it only when an anchor names it), or nil.
    static func event(of item: EventTimelineItem, room: RoomID) -> HaloBadgeEvent? {
        guard case .eventId(let raw) = item.eventOrTransactionId, let id = try? EventID(raw), let sender = try? UserID(item.sender),
              case .msgLike(let content) = item.content else { return nil }
        let timestamp = Int64(clamping: item.timestamp)
        switch content.kind {
        case .other(let eventType):
            let type = eventType.description
            guard eventTypes.contains(type) else { return nil }
            // Halo never edits badge events: the original JSON is the record.
            let debug = item.lazyProvider.debugInfo()
            guard let json = debug.originalJson ?? item.lazyProvider.latestJson(), let object = jsonObject(json) else { return nil }
            return HaloBadgeEvent(eventID: id, room: room, sender: sender, timestamp: timestamp, type: type, relatesTo: reference(in: object),
                                  payload: .content(canonicalContent(ofEvent: json)))
        case .redacted:
            guard let json = item.lazyProvider.latestJson(), let object = jsonObject(json), let type = object["type"] as? String,
                  eventTypes.contains(type) else { return nil }
            return HaloBadgeEvent(eventID: id, room: room, sender: sender, timestamp: timestamp, type: type, relatesTo: nil, payload: .redacted)
        case .unableToDecrypt:
            let object = item.lazyProvider.latestJson().flatMap(jsonObject)
            return HaloBadgeEvent(eventID: id, room: room, sender: sender, timestamp: timestamp, type: nil,
                                  relatesTo: object.flatMap(reference(in:)), payload: .undecryptable)
        default:
            return nil
        }
    }

    /// The event's `content` from a strict canonical parse, so non-canonical JSON (a fraction, a duplicate key) can never hash the
    /// same as what the sender anchored; an empty object (malformed for the reducer) otherwise.
    static func canonicalContent(ofEvent json: String) -> CanonicalJSON.Value {
        guard case .object(let event)? = try? CanonicalJSON.parse(Data(json.utf8)), let content = event["content"] else { return .object([:]) }
        return content
    }

    private static func jsonObject(_ json: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
    }

    private static func reference(in event: [String: Any]) -> EventID? {
        guard let relation = (event["content"] as? [String: Any])?[HaloBadgeProtocol.relationKey] as? [String: Any],
              relation["rel_type"] as? String == "m.reference", let target = relation["event_id"] as? String else { return nil }
        return try? EventID(target)
    }
}

/// The badge events of a timeline, kept from its updates.
final class HaloBadgeTimelineMirror: TimelineListener, Sendable {
    private struct State {
        var items: [HaloBadgeEvent?] = []
        var updates = 0
        var failure: HaloError?
    }

    private let room: RoomID
    private let state = Mutex(State())

    init(room: RoomID) { self.room = room }

    func onUpdate(diff: [MatrixRustSDK.TimelineDiff]) {
        let room = room
        func convert(_ item: MatrixRustSDK.TimelineItem) -> HaloBadgeEvent? { item.asEvent().flatMap { HaloBadgeEventExtractor.event(of: $0, room: room) } }
        let mapped: [ListDiff<HaloBadgeEvent?>] = diff.map { diff in
            switch diff {
            case .append(let values): .append(values.map(convert))
            case .clear: .clear
            case .pushFront(let value): .pushFront(convert(value))
            case .pushBack(let value): .pushBack(convert(value))
            case .popFront: .popFront
            case .popBack: .popBack
            case .insert(let index, let value): .insert(index: Int(index), convert(value))
            case .set(let index, let value): .set(index: Int(index), convert(value))
            case .remove(let index): .remove(index: Int(index))
            case .truncate(let length): .truncate(length: Int(length))
            case .reset(let values): .reset(values.map(convert))
            }
        }
        state.withLock { state in
            for diff in mapped {
                if case .reset = diff { state.failure = nil }
                do { try ListReducer.apply(diff, to: &state.items) } catch { state.failure = ErrorMapper.map(error) }
            }
            state.updates += 1
        }
    }

    var updates: Int { state.withLock { $0.updates } }
    var eventIDs: Set<EventID> { state.withLock { Set($0.items.compactMap { $0?.eventID }) } }

    func events() throws(HaloError) -> [HaloBadgeEvent] {
        try state.withLock { state throws(HaloError) -> [HaloBadgeEvent] in
            if let failure = state.failure { throw failure }
            return state.items.compactMap { $0 }
        }
    }

    /// Updates arrive on another thread a moment after the call that caused them: waits for one, then until 10 ms pass without another.
    func settle(after count: Int) async {
        for _ in 0..<300 where updates <= count { try? await Task.sleep(for: .milliseconds(1)) }
        var last = updates
        for _ in 0..<200 {
            try? await Task.sleep(for: .milliseconds(10))
            if updates == last { return }
            last = updates
        }
    }
}
