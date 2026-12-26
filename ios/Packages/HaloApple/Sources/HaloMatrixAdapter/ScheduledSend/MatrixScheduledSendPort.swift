import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `ScheduledSendPort` over delayed events (MSC4140, ADR-0042). The SDK schedules, because it encrypts, and cancels; what it has no
/// call for (the server's limits, its list, and finding the sent message) goes through `ClientServerAPI`.
public final class MatrixScheduledSendPort: ScheduledSendPort {
    static let capability = "org.matrix.msc4140.delayed_events"
    static let delayIDKey = "org.matrix.msc4140.delay_id"
    static let listPath = "org.matrix.msc4140/delayed_events"
    /// A look-up reads at most this many pages of 100 events back.
    static let maximumPages = 20
    /// How far the phone's clock and the server's may differ when a message is recognised by its time.
    static let clockTolerance: TimeInterval = 120

    private let session: MatrixSessionPort
    private let api: ClientServerAPI

    public convenience init(session: MatrixSessionPort) { self.init(session: session, fetch: ClientServerAPI.urlSessionFetch) }

    init(session: MatrixSessionPort, fetch: @escaping ClientServerAPI.Fetch) {
        self.session = session
        api = ClientServerAPI(fetch: fetch)
    }

    public func limits() async throws(HaloError) -> ScheduledSendLimits? {
        let access = ClientServerAPI.Access(try await session.signedInClient())
        let response = try await api.send(.get, access, "capabilities")
        guard response.status == 200, let json = response.json else { throw ClientServerAPI.error(status: response.status, code: "CAPABILITIES_HTTP") }
        return Self.limits(json)
    }

    /// The stable name of the capability isn't read: its endpoints differ from the ones the SDK calls.
    static func limits(_ json: [String: Any]) -> ScheduledSendLimits? {
        guard let value = (json["capabilities"] as? [String: Any])?[capability] as? [String: Any],
              let delay = (value["max_delay_ms"] as? NSNumber)?.doubleValue, let count = (value["max_scheduled"] as? NSNumber)?.intValue else { return nil }
        return ScheduledSendLimits(maximumDelay: delay / 1000, maximumWaiting: count)
    }

    public func isEncrypted(_ room: RoomID) async throws(HaloError) -> Bool {
        let matrixRoom = try await session.room(room)
        // Asked of the server rather than a cached flag: it decides whether the text leaves the phone readable.
        do { return try await matrixRoom.latestEncryptionState() == .encrypted } catch { throw ErrorMapper.map(error) }
    }

    public func schedule(_ message: ScheduledMessage) async -> ScheduleOutcome {
        let content: String, room: Room
        do {
            content = try ScheduledMessageContent.json(message)
            room = try await session.room(message.room)
        } catch { return .refused(error) }
        // The SDK refuses this itself, with an error that looks like a lost answer.
        guard room.membership() == .joined else { return .refused(.forbidden) }
        do {
            return .accepted(delayID: try await room.sendDelayedEvent(
                eventType: "m.room.message", content: content, delayMs: UInt64(max(0, message.delayMilliseconds)), requestConfigOverride: nil))
        } catch { return Self.outcome(of: error) }
    }

    /// Only an answer of the server says that it doesn't have the message. A timeout and a failure inside the SDK look the same.
    static func outcome(of error: any Error) -> ScheduleOutcome {
        guard case ClientError.MatrixApi = error else { return .unclear }
        return .refused(ErrorMapper.map(error))
    }

    public func waiting() async throws(HaloError) -> [WaitingDelayedEvent] {
        let access = ClientServerAPI.Access(try await session.signedInClient())
        let response = try await api.send(.get, access, Self.listPath, version: "unstable")
        guard response.status == 200, let events = response.json?["delayed_events"] as? [[String: Any]] else {
            throw ClientServerAPI.error(status: response.status, code: "DELAYED_EVENTS_HTTP")
        }
        return events.compactMap { event in
            guard let id = event["delay_id"] as? String, let room = (event["room_id"] as? String).flatMap({ try? RoomID($0) }),
                  let delay = (event["delay_ms"] ?? event["delay"]) as? NSNumber else { return nil }
            return WaitingDelayedEvent(delayID: id, room: room, delayMilliseconds: delay.int64Value)
        }
    }

    public func cancel(delayID: String) async throws(HaloError) -> Bool { try await update(delayID, .cancel) }
    public func sendNow(delayID: String) async throws(HaloError) -> Bool { try await update(delayID, .send) }

    private func update(_ delayID: String, _ action: DelayedEventUpdateAction) async throws(HaloError) -> Bool {
        let client = try await session.signedInClient()
        do {
            try await client.updateDelayedEvent(delayId: delayID, action: action, requestConfigOverride: nil)
            return true
        } catch {
            let mapped = ErrorMapper.map(error)
            if mapped == .notFound { return false }
            throw mapped
        }
    }

    public func proof(of message: ScheduledMessage, known: Set<String>) async throws(HaloError) -> DelayedEventProof {
        let access = ClientServerAPI.Access(try await session.signedInClient())
        let path = "rooms/\(ClientServerAPI.escape(message.room.rawValue))/messages"
        var from: String?
        for _ in 0..<Self.maximumPages {
            var query = [URLQueryItem(name: "dir", value: "b"), URLQueryItem(name: "limit", value: "100")]
            if let from { query.append(URLQueryItem(name: "from", value: from)) }
            let response = try await api.send(.get, access, path, query: query)
            if response.status == 403 || response.status == 404 { return .unreadable }  // removed from the chat
            guard response.status == 200, let json = response.json, let events = json["chunk"] as? [[String: Any]] else {
                throw ClientServerAPI.error(status: response.status, code: "MESSAGES_HTTP")
            }
            switch Self.look(for: message, in: events, known: known) {
            case .some(let proof): return proof
            case nil: break
            }
            guard let next = json["end"] as? String else { return .absent }
            from = next
        }
        return .unreadable
    }

    public func hasUnreadMessages(in room: RoomID) async throws(HaloError) -> Bool {
        let client = try await session.signedInClient()
        let matrixRoom = try await session.room(room)
        do {
            let settings = await client.getNotificationSettings()
            let isEncrypted = try await matrixRoom.latestEncryptionState() == .encrypted
            let mode = try await settings.getRoomNotificationSettings(roomId: room.rawValue, isEncrypted: isEncrypted, isOneToOne: await matrixRoom.isDirect()).mode
            guard mode == .allMessages else { return false }
        } catch { throw ErrorMapper.map(error) }
        // One room's counts and nothing else. Without `since` it acknowledges nothing, so the SDK's own sync isn't disturbed.
        let none = ["types": [String]()]
        let filter: [String: Any] = [
            "presence": none, "account_data": none,
            "room": ["rooms": [room.rawValue], "state": none, "ephemeral": none, "account_data": none, "timeline": ["limit": 1]] as [String: Any],
        ]
        let encoded: String
        do { encoded = String(decoding: try JSONSerialization.data(withJSONObject: filter), as: UTF8.self) } catch { throw .internal(code: "FILTER_ENCODE") }
        let response = try await api.send(.get, .init(client), "sync", query: [.init(name: "timeout", value: "0"), .init(name: "filter", value: encoded)])
        guard response.status == 200, let json = response.json else { throw ClientServerAPI.error(status: response.status, code: "UNREAD_HTTP") }
        return Self.unreadCount(json, room: room) > 0
    }

    static func unreadCount(_ sync: [String: Any], room: RoomID) -> Int {
        let joined = (sync["rooms"] as? [String: Any])?["join"] as? [String: Any]
        let counts = (joined?[room.rawValue] as? [String: Any])?["unread_notifications"] as? [String: Any]
        return (counts?["notification_count"] as? NSNumber)?.intValue ?? 0
    }

    /// `nil`: not here, read further back. The server puts the delay ID on a sent message, for its sender's devices only.
    static func look(for message: ScheduledMessage, in events: [[String: Any]], known: Set<String>) -> DelayedEventProof? {
        func time(_ event: [String: Any]) -> Date? {
            (event["origin_server_ts"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
        }
        for event in events {
            guard let id = (event["unsigned"] as? [String: Any])?[delayIDKey] as? String else { continue }
            if let wanted = message.delayID {
                if id == wanted { return .sent }
            } else if !known.contains(id), let sent = time(event), abs(sent.timeIntervalSince(message.sendAt)) <= clockTolerance {
                return .sent
            }
        }
        // Another server's clock may be wrong, so one old event doesn't end the search: the whole page has to be older.
        let start = message.requestedAt.addingTimeInterval(-clockTolerance)
        let times = events.compactMap(time)
        return !times.isEmpty && times.allSatisfy { $0 < start } ? .absent : nil
    }
}
