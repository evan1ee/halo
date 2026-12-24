import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

public final class MatrixCoinTransport: CoinTransportPort, CoinLedgerSourcePort {
    /// A ledger read stops here and reports itself truncated.
    static let maximumRelationPages = 100
    static let maximumTimelinePages = 100

    private let session: MatrixSessionPort
    private let fetch: ClientServerGET.Fetch

    public convenience init(session: MatrixSessionPort) { self.init(session: session, fetch: ClientServerGET.urlSessionFetch) }

    init(session: MatrixSessionPort, fetch: @escaping ClientServerGET.Fetch) {
        self.session = session
        self.fetch = fetch
    }

    /// This session's user and device: the coordinator a ledger created here pins, and the one the loop settles as.
    public func identity() async -> CoinCoordinator? {
        guard let client = try? await session.signedInClient(), let user = try? UserID(client.userId()),  // best-effort: nil while signed out
              let device = try? DeviceID(client.deviceId()) else { return nil }
        return CoinCoordinator(user: user, device: device)
    }

    /// Whether `user` is a joined member of `room` now (transfers to non-members are rejected); nil when it can't be told.
    public func isJoinedMember(_ user: UserID, in room: RoomID) async -> Bool? {
        guard let matrixRoom = try? await session.room(room), let member = try? await matrixRoom.member(userId: user.rawValue) else {  // best-effort: unknown is never a rejection
            return nil
        }
        return member.membership == .join
    }

    // MARK: Sending

    public func send(_ event: CoinOutgoing, to room: RoomID) async throws(HaloError) {
        try await queue(type: event.type.rawValue, content: event.contentJSON, in: room)
    }

    public func notify(_ notice: CoinNotice, in room: RoomID) async throws(HaloError) {
        try await queue(type: "m.room.message", content: notice.contentJSON, in: room)
    }

    private func queue(type: String, content: Data, in room: RoomID) async throws(HaloError) {
        let matrixRoom = try await session.room(room)
        do {
            // Coin lives in encrypted rooms only: ask the server rather than a cached flag.
            guard try await matrixRoom.latestEncryptionState() == .encrypted else { throw HaloError.invalidInput("COIN_ROOM_NOT_ENCRYPTED") }
            let timeline = try await matrixRoom.timelineWithConfiguration(configuration: MatrixTimelinePort.liveConfiguration())
            _ = try await timeline.sendRawQueued(eventType: type, contentJson: String(decoding: content, as: UTF8.self))
        } catch let error as HaloError {
            throw error
        } catch { throw ErrorMapper.map(error) }
    }

    // MARK: Discovery marker

    /// A cleartext state event, so members who can't decrypt the genesis still see that a ledger exists. Its content is only the
    /// protocol, the version and the ledger ID: the server learns that the room has a Coin ledger and which event starts it.
    public func declare(ledger: EventID, in room: RoomID) async throws(HaloError) {
        let matrixRoom = try await session.room(room)
        do {
            _ = try await matrixRoom.sendStateEventRaw(eventType: CoinDiscoveryMarker.eventType, stateKey: ledger.rawValue,
                                                       content: String(decoding: CoinDiscoveryMarker.contentJSON(ledger: ledger), as: UTF8.self))
        } catch { throw ErrorMapper.map(error) }
    }

    public func markers(in rooms: Set<RoomID>?, known: Set<EventID>) async throws(HaloError) -> [CoinMarkerRead] {
        let client = try await session.signedInClient()
        let targets = client.rooms().filter { room in
            guard room.membership() == .joined, let id = try? RoomID(room.id()) else { return false }  // best-effort: an unparsable ID isn't a room Halo shows
            return rooms?.contains(id) ?? true
        }
        var reads: [CoinMarkerRead] = []
        for matrixRoom in targets {
            guard let room = try? RoomID(matrixRoom.id()) else { continue }  // best-effort: as above
            // The device's copy of room state: classic /sync keeps every state event, custom types included.
            let events: [RoomStateEvent]
            do { events = try await matrixRoom.stateEvents(eventType: stateEventTypeFromString(s: CoinDiscoveryMarker.eventType)) } catch {
                throw ErrorMapper.map(error)
            }
            for event in events {
                guard let sender = try? UserID(event.sender) else { continue }  // best-effort: a state event without a valid sender is no marker
                let ledger = try? EventID(event.stateKey)
                let genesis = ledger.flatMap { known.contains($0) } == true ? nil : await envelope(ledger, in: matrixRoom, room: room, client: client)
                reads.append(CoinMarkerRead(room: room, stateKey: event.stateKey, sender: sender, contentJSON: Data(event.contentJson.utf8), genesis: genesis))
            }
        }
        return reads
    }

    /// The named event's sender and whether it went over the wire encrypted (asked of the server), and whether this device
    /// decrypts it (asked of the SDK). Nil when the server has no such event in the room.
    private func envelope(_ ledger: EventID?, in matrixRoom: Room, room: RoomID, client: Client) async -> CoinGenesisEnvelope? {
        guard let ledger else { return nil }
        let path = "rooms/\(ClientServerGET.escape(room.rawValue))/event/\(ClientServerGET.escape(ledger.rawValue))"
        guard let data = try? await ClientServerGET(fetch: fetch).get(client, path),  // best-effort: unknown is no envelope, so no ledger is shown
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sender = (object["sender"] as? String).flatMap({ try? UserID($0) }) else { return nil }
        let isEncrypted = object["type"] as? String == "m.room.encrypted"
        // Bound to exactly this event: its ID and room, not state, and no cleartext relation (a genesis has none).
        let content = object["content"] as? [String: Any] ?? [:]
        let isGenesisShaped = object["event_id"] as? String == ledger.rawValue && object["room_id"] as? String == room.rawValue
            && object["state_key"] == nil && content["m.relates_to"] == nil
        let isRedacted = (object["unsigned"] as? [String: Any])?["redacted_because"] != nil || (isEncrypted && content["ciphertext"] == nil)
        guard isEncrypted, isGenesisShaped, !isRedacted else {
            return CoinGenesisEnvelope(sender: sender, isEncrypted: isEncrypted, isDecrypted: !isEncrypted, isRedacted: isRedacted,
                                       isGenesisShaped: isGenesisShaped)
        }
        var isDecrypted = true
        if let event = try? await matrixRoom.loadOrFetchEvent(eventId: ledger.rawValue),  // best-effort: an error counts as decrypted, so nothing is declared from it
           case .messageLike(.roomEncrypted)? = try? event.content() {
            isDecrypted = false
        }
        return CoinGenesisEnvelope(sender: sender, isEncrypted: true, isDecrypted: isDecrypted)
    }

    // MARK: Reading a ledger

    public func read(ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinLedgerRead {
        let (related, relationsComplete) = try await relations(of: ledger, in: room)
        let matrixRoom = try await session.room(room)
        do {
            var (read, cleartext) = try await events(from: ledger, in: matrixRoom, room: room, until: related)
            read.events = read.events.filter { $0.relatesTo == ledger }
            let seen = Set(read.events.map(\.eventID))
            read.missing = related.subtracting(seen).subtracting(cleartext)
            read.truncated = read.truncated || !relationsComplete
            return read
        } catch let error as HaloError {
            throw error
        } catch { throw ErrorMapper.map(error) }
    }

    /// Every event ID the server relates to the genesis with `m.reference` (cleartext even in encrypted rooms), oldest first.
    func relations(of ledger: EventID, in room: RoomID) async throws(HaloError) -> (Set<EventID>, complete: Bool) {
        let client = try await session.signedInClient()
        let path = "rooms/\(ClientServerGET.escape(room.rawValue))/relations/\(ClientServerGET.escape(ledger.rawValue))/m.reference"
        var result: Set<EventID> = [], from: String?
        do {
            for _ in 0..<Self.maximumRelationPages {
                var query = [URLQueryItem(name: "limit", value: "100"), URLQueryItem(name: "dir", value: "f")]
                if let from { query.append(URLQueryItem(name: "from", value: from)) }
                guard let data = try await ClientServerGET(fetch: fetch).get(client, path, query: query, version: "v1") else { throw HaloError.notFound }
                guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any], let chunk = object["chunk"] as? [[String: Any]]
                else { throw HaloError.internal(code: "RELATIONS_MALFORMED") }
                result.formUnion(chunk.compactMap { ($0["event_id"] as? String).flatMap { try? EventID($0) } })
                guard let next = object["next_batch"] as? String else { return (result, true) }
                from = next
            }
            return (result, false)
        } catch is ClientServerGET.Forbidden { throw .forbidden } catch let error as HaloError { throw error } catch { throw ErrorMapper.map(error) }
    }

    /// The genesis and the Coin events after it, from a timeline focused on the genesis paged forwards until every related ID
    /// was seen, the end, or the bound; and the Coin-typed events in cleartext, which count as seen so that one of them can't
    /// make every read page to the bound.
    private func events(from ledger: EventID, in room: Room, room id: RoomID, until related: Set<EventID>) async throws -> (CoinLedgerRead, cleartext: Set<EventID>) {
        let timeline = try await room.timelineWithConfiguration(configuration: TimelineConfiguration(
            focus: .event(eventId: ledger.rawValue, numContextEvents: 0, threadMode: .automatic(hideThreadedEvents: false)),
            filter: CoinEventExtractor.filter(), internalIdPrefix: "coin", dateDividerMode: .monthly, trackReadReceipts: .disabled,
            reportUtds: false))
        let mirror = CoinTimelineMirror(room: id)
        let handle = await timeline.addListener(listener: mirror)
        defer { handle.cancel() }
        await mirror.settle(after: 0)
        var reachedEnd = false, pages = 0
        while !reachedEnd && pages < Self.maximumTimelinePages && !related.isSubset(of: mirror.eventIDs) {
            try Task.checkCancellation()
            let seen = mirror.updates
            reachedEnd = try await timeline.paginateForwards(numEvents: 100)
            await mirror.settle(after: seen)
            pages += 1
        }
        let events = try mirror.events()
        let genesis = events.first { $0.eventID == ledger }
        let cleartext = mirror.cleartext
        let truncated = !reachedEnd && !related.isSubset(of: cleartext.union(events.map(\.eventID)))
        return (CoinLedgerRead(genesis: genesis, events: events.filter { $0.eventID != ledger }, truncated: truncated), cleartext)
    }
}

/// The Coin events of a timeline, kept from its updates (mapped at once; no upstream type is kept).
final class CoinTimelineMirror: TimelineListener, Sendable {
    private struct State {
        var items: [CoinEventExtractor.Reading] = []
        var updates = 0
        var failure: HaloError?
    }

    private let room: RoomID
    private let state = Mutex(State())

    init(room: RoomID) { self.room = room }

    func onUpdate(diff: [MatrixRustSDK.TimelineDiff]) {
        let room = room
        func convert(_ item: MatrixRustSDK.TimelineItem) -> CoinEventExtractor.Reading {
            item.asEvent().map { CoinEventExtractor.read($0, room: room) } ?? .none
        }
        let mapped: [ListDiff<CoinEventExtractor.Reading>] = diff.map { diff in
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
    /// The Coin-typed events that weren't encrypted.
    var cleartext: Set<EventID> {
        state.withLock { Set($0.items.compactMap { if case .cleartext(let id) = $0 { id } else { nil } }) }
    }
    /// Every Coin-typed event seen, whether it counts or not.
    var eventIDs: Set<EventID> { cleartext.union(state.withLock { $0.items.compactMap { $0.event?.eventID } }) }

    func events() throws(HaloError) -> [CoinEvent] {
        try state.withLock { state throws(HaloError) -> [CoinEvent] in
            if let failure = state.failure { throw failure }
            return state.items.compactMap(\.event)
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
