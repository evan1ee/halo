import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// `RoomListPort` over the client's rooms and the classic sync loop: `Client.rooms()` is every known room, a sync
/// response names the rooms it changed, and only those summaries are rebuilt. The list is ordered by the latest event
/// (invites first) and every change is published as a `.reset` of the whole list, which the coordinator's reducer
/// applies like any other diff. There is nothing to page: all rooms are present at once.
public final class MatrixRoomListPort: RoomListPort {
    private struct Subscription {
        let id: UUID
        let filterRefresh: @Sendable () -> Void
        let filter: FilterBox
    }

    /// Merges queued sync responses, push-rule updates, and UI filter switches while a rebuild runs:
    /// a catch-up burst produces one coalesced rebuild instead of N sequential rebuilds.
    final class EventCoalescer: Sendable {
        struct Batch: Sendable, Equatable {
            var changed: Set<String> = []
            var isCatchUp: Bool = false
            var forceAll: Bool = false
            var filterChanged: Bool = false
            var hasSync: Bool = false

            var isEmpty: Bool { !hasSync && !forceAll && !filterChanged && changed.isEmpty }
        }

        private struct State {
            var pending = Batch()
            var finished = false
            var waiter: CheckedContinuation<Batch?, Never>?
        }

        private let state = Mutex(State())

        func enqueueSync(changed: Set<String>, isCatchUp: Bool) {
            let resumed: (CheckedContinuation<Batch?, Never>, Batch)? = state.withLock { state in
                guard !state.finished else { return nil }
                state.pending.hasSync = true
                state.pending.changed.formUnion(changed)
                state.pending.isCatchUp = state.pending.isCatchUp || isCatchUp
                if let waiter = state.waiter {
                    state.waiter = nil
                    let batch = state.pending
                    state.pending = Batch()
                    return (waiter, batch)
                }
                return nil
            }
            resumed?.0.resume(returning: resumed?.1)
        }

        /// A room changed on this device without a sync response: a message was queued, sent or failed.
        func enqueueLocalChange(_ room: String) {
            let resumed: (CheckedContinuation<Batch?, Never>, Batch)? = state.withLock { state in
                guard !state.finished else { return nil }
                state.pending.changed.insert(room)
                if let waiter = state.waiter {
                    state.waiter = nil
                    let batch = state.pending
                    state.pending = Batch()
                    return (waiter, batch)
                }
                return nil
            }
            resumed?.0.resume(returning: resumed?.1)
        }

        func enqueuePushRulesRefresh() {
            let resumed: (CheckedContinuation<Batch?, Never>, Batch)? = state.withLock { state in
                guard !state.finished else { return nil }
                state.pending.forceAll = true
                if let waiter = state.waiter {
                    state.waiter = nil
                    let batch = state.pending
                    state.pending = Batch()
                    return (waiter, batch)
                }
                return nil
            }
            resumed?.0.resume(returning: resumed?.1)
        }

        func enqueueFilterRefresh() {
            let resumed: (CheckedContinuation<Batch?, Never>, Batch)? = state.withLock { state in
                guard !state.finished else { return nil }
                state.pending.filterChanged = true
                if let waiter = state.waiter {
                    state.waiter = nil
                    let batch = state.pending
                    state.pending = Batch()
                    return (waiter, batch)
                }
                return nil
            }
            resumed?.0.resume(returning: resumed?.1)
        }

        func finish() {
            let waiter: CheckedContinuation<Batch?, Never>? = state.withLock { state in
                state.finished = true
                defer { state.waiter = nil }
                return state.waiter
            }
            waiter?.resume(returning: nil)
        }

        func next() async -> Batch? {
            if Task.isCancelled { return nil }
            let immediate: (done: Bool, batch: Batch?) = state.withLock { state in
                if !state.pending.isEmpty {
                    let batch = state.pending
                    state.pending = Batch()
                    return (true, batch)
                }
                if state.finished { return (true, nil) }
                return (false, nil)
            }
            if immediate.done { return immediate.batch }
            return await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    let resolved: (Bool, Batch?) = state.withLock { state in
                        if !state.pending.isEmpty {
                            let batch = state.pending
                            state.pending = Batch()
                            return (true, batch)
                        }
                        if state.finished || Task.isCancelled { return (true, nil) }
                        state.waiter = continuation
                        return (false, nil)
                    }
                    if resolved.0 { continuation.resume(returning: resolved.1) }
                }
            } onCancel: {
                let waiter: CheckedContinuation<Batch?, Never>? = state.withLock { state in
                    defer { state.waiter = nil }
                    return state.waiter
                }
                waiter?.resume(returning: nil)
            }
        }
    }

    enum RebuildPlan: Equatable, Sendable {
        /// Idle long-poll with no changed rooms and no filter/push-rule update: zero FFI calls, zero sort/diff.
        case skipIdleSync
        /// Only the UI filter changed: zero FFI calls, re-filter and re-sort cached summaries only.
        case refilterCached
        /// Normal incremental sync with a non-empty changed set and an existing baseline: look up only `changed` via `getRoom`.
        case incremental(Set<String>)
        /// Initial load, catch-up reconciliation after reconnect, or push-rules change: scan `client.rooms()`.
        case fullScan(forceAll: Bool, changed: Set<String>?)
    }

    static func rebuildPlan(batch: EventCoalescer.Batch, hasBaseline: Bool) -> RebuildPlan {
        if !hasBaseline || batch.forceAll {
            return .fullScan(forceAll: true, changed: nil)
        }
        if batch.isCatchUp {
            return .fullScan(forceAll: false, changed: batch.changed)
        }
        if !batch.changed.isEmpty {
            return .incremental(batch.changed)
        }
        if batch.filterChanged {
            return .refilterCached
        }
        return .skipIdleSync
    }

    private final class FilterBox: Sendable {
        private let value: Mutex<RoomListFilter>
        init(_ filter: RoomListFilter) { value = Mutex(filter) }
        var current: RoomListFilter { get { value.withLock { $0 } } set { value.withLock { $0 = newValue } } }
    }

    final class EventTimeCache: Sendable {
        private struct State {
            var entries: [String: Date] = [:]
            var pendingFlush: Task<Void, Never>?
        }

        private let state = Mutex(State())
        private let limit: Int
        private let file: URL?

        init(limit: Int = 5_000, file: URL? = nil) {
            self.limit = limit
            self.file = file
            if let file, let loaded = Self.load(from: file) {
                state.withLock { $0.entries = loaded }
            }
        }

        func get(_ key: String) -> Date? { state.withLock { $0.entries[key] } }

        func set(_ key: String, _ value: Date) {
            let shouldScheduleFlush = state.withLock { state -> Bool in
                if state.entries[key] == value { return false }
                if state.entries[key] == nil, state.entries.count >= limit {
                    let keepCount = max(1, limit / 2)
                    let newest = state.entries.sorted { $0.value > $1.value }.prefix(keepCount)
                    state.entries = Dictionary(uniqueKeysWithValues: newest.map { ($0.key, $0.value) })
                }
                state.entries[key] = value
                guard file != nil, state.pendingFlush == nil else { return false }
                return true
            }
            if shouldScheduleFlush {
                let task = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(500))
                    self?.flushNow()
                }
                state.withLock { $0.pendingFlush = task }
            }
        }

        /// Writes current entries to disk immediately (used by tests and debounced flush). Derived, rebuildable cache.
        func flushNow() {
            let snapshot: [String: Date] = state.withLock { state in
                state.pendingFlush = nil
                return state.entries
            }
            guard let file else { return }
            Self.save(snapshot, to: file)
        }

        func clear() {
            let task = state.withLock { state -> Task<Void, Never>? in
                state.entries.removeAll()
                defer { state.pendingFlush = nil }
                return state.pendingFlush
            }
            task?.cancel()
            if let file { try? FileManager.default.removeItem(at: file) }
        }

        private static func load(from file: URL) -> [String: Date]? {
            guard let data = try? Data(contentsOf: file),
                  let raw = try? JSONDecoder().decode([String: Int64].self, from: data) else { return nil }
            return raw.mapValues { Date(timeIntervalSince1970: Double($0) / 1000) }
        }

        private static func save(_ entries: [String: Date], to file: URL) {
            let raw = entries.mapValues { Int64(($0.timeIntervalSince1970 * 1000).rounded()) }
            guard let data = try? JSONEncoder().encode(raw) else { return }
            let dir = file.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            var target = file
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? target.setResourceValues(values)
        }
    }

    private let session: MatrixSessionPort
    private let hasRecords: @Sendable (RoomID) -> Bool
    private let current = Mutex<Subscription?>(nil)
    private let leftObservers = Mutex<[UUID: AsyncStream<Set<RoomID>>.Continuation]>([:])
    /// Derived, rebuildable event id → origin_server_ts cache for resolved receipt targets; persisted across launches and cleared on sign-out.
    private let eventTimes: EventTimeCache

    public init(
        session: MatrixSessionPort,
        pageSize: UInt32 = 50,
        hasRecords: @escaping @Sendable (RoomID) -> Bool = { _ in false },
        eventTimeCacheFile: URL? = nil
    ) {
        self.session = session
        self.hasRecords = hasRecords
        self.eventTimes = EventTimeCache(file: eventTimeCacheFile)
    }

    /// Drops cached receipt event timestamps from memory and disk (called on sign-out / account switch).
    public func clearEventTimeCache() { eventTimes.clear() }

    public func updates(filter: RoomListFilter) -> AsyncStream<RoomListUpdate> {
        let (output, continuation) = AsyncStream<RoomListUpdate>.makeStream(bufferingPolicy: .unbounded)
        let id = UUID()
        let coalescer = EventCoalescer()
        let filterBox = FilterBox(filter)
        let eventTimes = self.eventTimes
        let task = Task { [session, hasRecords, eventTimes, coalescer, weak self] in
            do {
                _ = try Self.kind(for: filter)
                let client = try await session.signedInClient()
                let settings = await client.getNotificationSettings()
                // Push rules arrive in top-level `account_data` (`m.push_rules`), not `response.rooms.joined`, so a
                // mode change (on this device or another) does not name the room in `SyncChange.joined`.
                // `NotificationSettingsDelegate` fires whenever push rules change and triggers a full summary refresh.
                let settingsDelegate = PushRulesChangeDelegate { coalescer.enqueuePushRulesRefresh() }
                settings.setDelegate(delegate: settingsDelegate)
                defer { settings.setDelegate(delegate: nil); _ = settingsDelegate }
                let unsent = UnsentMessages { coalescer.enqueueLocalChange($0) }
                var summaries: [String: RoomSummary] = [:]
                var presentIDs: Set<RoomID> = []
                var last: [RoomSummary]?

                func emitList() throws(HaloError) {
                    var list: [RoomSummary] = []
                    list.reserveCapacity(summaries.count)
                    let chosen = filterBox.current
                    for summary in summaries.values {
                        if try Self.includes(chosen, summary: summary) { list.append(summary) }
                    }
                    list.sort(by: Self.order)
                    if let previous = last {
                        // Only what changed: a changed room is one `set`, a moved one a remove and an insert.
                        let diffs = RoomListDiffer.diffs(from: previous, to: list)
                        if !diffs.isEmpty {
                            last = list
                            continuation.yield(diffs.count == 1 ? .diff(diffs[0]) : .diffs(diffs))
                        }
                    } else {
                        last = list
                        continuation.yield(.diff(.reset(list)))
                    }
                }

                func publishFullScan(changed: Set<String>?, forceAll: Bool) async throws(HaloError) {
                    // Fetch `NotificationSettings` per pass so push-rule updates from sync are always visible.
                    let currentSettings = await client.getNotificationSettings()
                    let known = client.rooms().filter { !$0.isSpace() && [.joined, .invited].contains($0.membership()) }
                    var present: Set<String> = []
                    var nextPresentIDs: Set<RoomID> = []
                    var toRebuild: [(roomID: String, id: RoomID, room: Room)] = []
                    for room in known {
                        let roomID = room.id()
                        present.insert(roomID)
                        let id = try RoomID(roomID)
                        nextPresentIDs.insert(id)
                        if forceAll || summaries[roomID] == nil || changed?.contains(roomID) == true {
                            toRebuild.append((roomID, id, room))
                        }
                    }
                    if !toRebuild.isEmpty {
                        // Bounded per-room parallelism avoids serial FFI fan-out on large accounts
                        // without flooding the SDK's SQLite/crypto locks.
                        let rebuilt = try await Self.rebuildSummaries(
                            toRebuild, settings: currentSettings, hasRecords: hasRecords, eventTimes: eventTimes, unsent: unsent)
                        for (roomID, summary) in rebuilt { summaries[roomID] = summary }
                    }
                    summaries = summaries.filter { present.contains($0.key) }
                    presentIDs = nextPresentIDs
                    try emitList()
                }

                /// Incremental update using `client.getRoom(roomId:)` only for rooms named by sync:
                /// avoids scanning all rooms over FFI on every live message.
                func publishIncremental(changed: Set<String>) async throws(HaloError) {
                    let currentSettings = await client.getNotificationSettings()
                    var toRebuild: [(roomID: String, id: RoomID, room: Room)] = []
                    toRebuild.reserveCapacity(changed.count)
                    for roomID in changed {
                        let id = try RoomID(roomID)
                        let room: Room?
                        do {
                            room = try client.getRoom(roomId: roomID)
                        } catch {
                            throw ErrorMapper.map(error)
                        }
                        if let room, !room.isSpace(), [.joined, .invited].contains(room.membership()) {
                            presentIDs.insert(id)
                            toRebuild.append((roomID, id, room))
                        } else {
                            summaries.removeValue(forKey: roomID)
                            presentIDs.remove(id)
                        }
                    }
                    if !toRebuild.isEmpty {
                        let rebuilt = try await Self.rebuildSummaries(
                            toRebuild, settings: currentSettings, hasRecords: hasRecords, eventTimes: eventTimes, unsent: unsent)
                        for (roomID, summary) in rebuilt { summaries[roomID] = summary }
                    }
                    try emitList()
                }

                // Subscribed before the first load: a response that arrives while it runs is coalesced, not lost (its rooms
                // would keep their old counts until something else changed in them).
                let changes = await session.syncChanges()
                let forward = Task { [weak self] in
                    for await change in changes {
                        if !change.left.isEmpty {
                            let leftIDs = Set(change.left.compactMap { try? RoomID($0) })
                            self?.publishLeft(leftIDs)
                        }
                        coalescer.enqueueSync(changed: change.joined.union(change.invited).union(change.left), isCatchUp: change.isCatchUp)
                    }
                    coalescer.finish()
                }
                defer { forward.cancel(); coalescer.finish() }
                // Before the first rows, so one that failed in an earlier run shows it from the start.
                let following = await unsent.start(client)
                defer { following?.cancel() }
                try await publishFullScan(changed: nil, forceAll: true)
                while let batch = await coalescer.next() {
                    switch Self.rebuildPlan(batch: batch, hasBaseline: last != nil) {
                    case .skipIdleSync:
                        break
                    case .refilterCached:
                        try emitList()
                    case .incremental(let changed):
                        try await publishIncremental(changed: changed)
                    case .fullScan(let forceAll, let changed):
                        try await publishFullScan(changed: changed, forceAll: forceAll)
                    }
                    if batch.hasSync {
                        continuation.yield(.synced(presentIDs))
                    }
                }
            } catch {
                // The stream ends; the consumer resubscribes (RoomListCoordinator) and gets a fresh `.reset`.
            }
            continuation.finish()
        }
        current.withLock { $0 = Subscription(id: id, filterRefresh: { coalescer.enqueueFilterRefresh() }, filter: filterBox) }
        continuation.onTermination = { [weak self] _ in
            task.cancel()
            coalescer.finish()
            self?.current.withLock { if $0?.id == id { $0 = nil } }
        }
        return output
    }

    /// Nothing to page: classic sync delivers every room.
    public func loadMore() async throws(HaloError) {}

    public func setFilter(_ filter: RoomListFilter) async throws(HaloError) {
        guard let subscription = current.withLock({ $0 }) else { throw .internal(code: "NO_ROOM_LIST_SUBSCRIPTION") }
        _ = try Self.kind(for: filter)
        subscription.filter.current = filter
        subscription.filterRefresh()
    }

    public func leftRooms() -> AsyncStream<Set<RoomID>> {
        let (stream, continuation) = AsyncStream<Set<RoomID>>.makeStream(bufferingPolicy: .unbounded)
        let id = UUID()
        leftObservers.withLock { $0[id] = continuation }
        continuation.onTermination = { [weak self] _ in self?.leftObservers.withLock { _ = $0.removeValue(forKey: id) } }
        return stream
    }

    private func publishLeft(_ rooms: Set<RoomID>) {
        guard !rooms.isEmpty else { return }
        let continuations = leftObservers.withLock { Array($0.values) }
        for continuation in continuations { continuation.yield(rooms) }
    }

    // MARK: Mapping

    /// `.unread` needs read-state inputs; asking for it here is an explicit error, not a silently wrong list.
    static func kind(for filter: RoomListFilter) throws(HaloError) {
        if case .unread = filter { throw .unsupported("FILTER_UNREAD_M1") }
    }

    private static let maxRebuildConcurrency = 8

    private static func rebuildSummaries(
        _ rooms: [(roomID: String, id: RoomID, room: Room)],
        settings: NotificationSettings,
        hasRecords: @escaping @Sendable (RoomID) -> Bool,
        eventTimes: EventTimeCache?,
        unsent: UnsentMessages
    ) async throws(HaloError) -> [(String, RoomSummary)] {
        do {
            return try await withThrowingTaskGroup(of: (String, RoomSummary).self) { group in
                var iterator = rooms.makeIterator()
                for _ in 0..<min(maxRebuildConcurrency, rooms.count) {
                    guard let next = iterator.next() else { break }
                    let roomHasRecords = hasRecords(next.id)
                    group.addTask { (next.roomID, try await Self.summary(next.room, settings, hasRecords: roomHasRecords, eventTimes: eventTimes, unsent: unsent)) }
                }
                var results: [(String, RoomSummary)] = []
                results.reserveCapacity(rooms.count)
                while let pair = try await group.next() {
                    results.append(pair)
                    if let next = iterator.next() {
                        let roomHasRecords = hasRecords(next.id)
                        group.addTask { (next.roomID, try await Self.summary(next.room, settings, hasRecords: roomHasRecords, eventTimes: eventTimes, unsent: unsent)) }
                    }
                }
                return results
            }
        } catch let error as HaloError {
            throw error
        } catch {
            throw ErrorMapper.map(error)
        }
    }

    static func includes(_ filter: RoomListFilter, summary: RoomSummary) throws(HaloError) -> Bool {
        switch filter {
        case .all: return true
        case .invites: return summary.membership == .invited
        case .people: return summary.membership == .joined && summary.isDirect
        case .rooms: return summary.membership == .joined && !summary.isDirect
        case .favourites: return summary.membership == .joined && summary.isFavourite
        case .unread: throw .unsupported("FILTER_UNREAD_M1")
        }
    }

    /// Invites first, then the newest latest event first; rooms without events last, ties by id for a stable order.
    static func order(_ a: RoomSummary, _ b: RoomSummary) -> Bool {
        let aInvite = a.membership == .invited, bInvite = b.membership == .invited
        if aInvite != bInvite { return aInvite }
        switch (a.latestEvent?.timestamp, b.latestEvent?.timestamp) {
        case (let x?, let y?) where x != y: return x > y
        case (nil, .some): return false
        case (.some, nil): return true
        default: return a.id.rawValue < b.id.rawValue
        }
    }

    static func summary(
        _ room: Room, _ settings: NotificationSettings, hasRecords: Bool = false, eventTimes: EventTimeCache? = nil, unsent: UnsentMessages? = nil
    ) async throws(HaloError) -> RoomSummary {
        // Fetch RoomInfo once per room and reuse it across direct/encryption/counts/favourite/inviter.
        let info = try? await room.roomInfo()  // best-effort: a read; the caller falls back to a default and nothing changes
        let isDirect: Bool = if let info { info.isDirect } else { await room.isDirect() }
        let isEncrypted: Bool = if let info, info.encryptionState != .unknown {
            info.encryptionState == .encrypted
        } else {
            await room.isEncrypted()
        }
        let read = await readCounts(of: room, info: info, settings: settings, isEncrypted: isEncrypted, isOneToOne: isDirect)
        let inviter = await inviterInfo(room, cached: info?.inviter)
        let latest = await room.latestEvent()
        var line = preview(latest, ownUserID: room.ownUserId())
        if let unsent { line = unsent.resolve(line, in: room.id()) }
        let ownReceipt = await ownReadThrough(of: room, counts: read, hasRecords: hasRecords, eventTimes: eventTimes)
        let successor: RoomSuccessor? = (info?.successorRoom ?? room.successorRoom()).flatMap { s in
            (try? RoomID(s.roomId)).map { RoomSuccessor(roomID: $0, reason: s.reason) }
        }
        let photo = isDirect ? await personPhoto(in: room, serviceMembers: info?.serviceMembers ?? []) : nil
        return try RoomSummary(
            id: RoomID(room.id()),
            name: room.displayName(),
            isDirect: isDirect,
            isEncrypted: isEncrypted,
            membership: membership(room.membership()),
            read: read,
            latestEvent: latestEvent(latest),
            ownReadThrough: ownReceipt?.timestamp,
            ownReceiptEventID: ownReceipt?.eventID,
            isFavourite: info?.isFavourite ?? false,
            preview: line,
            avatar: avatar(room.avatarUrl()),
            inviter: inviter?.name,
            inviterID: inviter?.id,
            successor: successor,
            isLowPriority: info?.isLowPriority ?? false,
            personPhoto: photo
        )
    }

    /// The other person's photo in a direct chat; `nil` when more than one other person is in it. The room's own avatar is empty
    /// there, and Halo's sync gets no room heroes, only the members, all of them: reading the stored ones asks the server nothing.
    /// - Parameter serviceMembers: bots the room marks as such; they don't count as people.
    private static func personPhoto(in room: Room, serviceMembers: [String]) async -> MediaRef? {
        guard let members = try? await room.membersNoSync() else { return nil }  // best-effort: the notification then has no photo
        let skipped = Set(serviceMembers + [room.ownUserId()])
        var others: [MatrixRustSDK.RoomMember] = []
        while others.count < 2, let chunk = members.nextChunk(chunkSize: 50) {
            others += chunk.filter { ($0.membership == .join || $0.membership == .invite) && !skipped.contains($0.userId) }
        }
        return others.count == 1 ? avatar(others[0].avatarUrl) : nil
    }

    /// Who invited the user, for an invited room only (reuses `RoomInfo.inviter` when already loaded).
    static func inviterInfo(_ room: Room, cached: MatrixRustSDK.RoomMember? = nil) async -> (name: String, id: UserID?)? {
        guard room.membership() == .invited else { return nil }
        let member: MatrixRustSDK.RoomMember?
        if let cached { member = cached } else { member = try? await room.inviter() }  // best-effort: a read; the caller falls back to a default and nothing changes
        guard let member else { return nil }
        let name = member.displayName.flatMap { $0.isEmpty ? nil : $0 } ?? member.userId
        return (name, try? UserID(member.userId))
    }

    /// The avatar's media reference from its `mxc://` URI; `nil` for none or an unusable URI.
    static func avatar(_ url: String?) -> MediaRef? {
        guard let url, !url.isEmpty, let source = try? MediaSource.fromUrl(url: url) else { return nil }
        return TimelineMapper.ref(source)
    }

    /// The event ID and time of the event the user's newest own receipt points at (read from another device). Resolved for
    /// rooms that look unread or have pending notification records (so a UTD push read on another device is still covered);
    /// quiet rooms without records cost nothing. A failed lookup leaves the room as unread, the safe error.
    static func ownReadThrough(
        of room: Room, counts: RoomReadCounts, hasRecords: Bool = false, eventTimes: EventTimeCache? = nil
    ) async -> (eventID: EventID, timestamp: Date)? {
        let looksUnread = counts.server.notification > 0 || counts.server.highlight > 0 || counts.sdk.unreadMessages > 0
            || counts.sdk.unreadNotifications > 0 || counts.isMarkedUnread
        guard looksUnread || hasRecords else { return nil }
        let me = room.ownUserId()
        var newest: (eventId: String, receipt: UInt64)?
        for type in [ReceiptType.read, .readPrivate] {
            guard let found = try? await room.loadUserReceipt(receiptType: type, thread: .unthreaded, userId: me) else { continue }  // best-effort: a read; the caller falls back to a default and nothing changes
            let at = found.receipt.timestamp ?? 0
            if let current = newest {
                if at >= current.receipt { newest = (found.eventId, at) }
            } else {
                newest = (found.eventId, at)
            }
        }
        guard let rawEventId = newest?.eventId, let eventID = try? EventID(rawEventId) else { return nil }
        if let known = eventTimes?.get(rawEventId) { return (eventID, known) }
        guard let event = try? await room.loadOrFetchEvent(eventId: rawEventId) else { return nil }  // best-effort: a read; the caller falls back to a default and nothing changes
        let time = Date(timeIntervalSince1970: Double(event.timestamp()) / 1000)
        eventTimes?.set(rawEventId, time)
        return (eventID, time)
    }

    /// The room's unread counts and effective notification mode. A mode that can't be read counts as "all messages":
    /// showing too much attention is the safe error (a missed message is worse than an extra dot).
    static func readCounts(of room: Room, info: RoomInfo? = nil, settings: NotificationSettings, isEncrypted: Bool, isOneToOne: Bool) async -> RoomReadCounts {
        let resolvedInfo: RoomInfo?
        if let info { resolvedInfo = info } else { resolvedInfo = try? await room.roomInfo() }  // best-effort: a read; the caller falls back to a default and nothing changes
        var mode = NotificationMode.allMessages
        if let effective = try? await settings.getRoomNotificationSettings(roomId: room.id(), isEncrypted: isEncrypted, isOneToOne: isOneToOne) {  // best-effort: a read; the caller falls back to a default and nothing changes
            mode = Self.mode(effective.mode)
        }
        guard let resolvedInfo else { return RoomReadCounts(mode: mode, server: .zero, sdk: .zero, isMarkedUnread: false) }
        return RoomReadCounts(
            mode: mode,
            server: ServerCounts(notification: Int(resolvedInfo.notificationCount), highlight: Int(resolvedInfo.highlightCount)),
            sdk: SDKCounts(unreadMessages: Int(resolvedInfo.numUnreadMessages), unreadNotifications: Int(resolvedInfo.numUnreadNotifications), unreadMentions: Int(resolvedInfo.numUnreadMentions)),
            isMarkedUnread: resolvedInfo.isMarkedUnread)
    }

    /// The newest event for the read-state policy. Invites and rooms without events have none; a local echo is the
    /// user's own event (its time is when it was queued).
    static func latestEvent(_ value: LatestEventValue) -> LatestEventRef? {
        func date(_ ms: Timestamp) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }
        switch value {
        case .none, .remoteInvite: return nil
        case .remote(let timestamp, _, let isOwn, _, _): return LatestEventRef(timestamp: date(timestamp), senderIsSelf: isOwn)
        case .local(let timestamp, _, _, _, _): return LatestEventRef(timestamp: date(timestamp), senderIsSelf: true, isLocal: true)
        }
    }

    /// One line of the newest message. Messages show their text, media a label; a state change, call or unknown event has none.
    static func preview(_ value: LatestEventValue, ownUserID: String? = nil) -> LatestMessagePreview? {
        switch value {
        case .none, .remoteInvite: return nil
        // The SDK skips messages it can't decrypt when it picks the latest event, so an encrypted room often ends on a
        // membership change: say it as a sentence (no "Name:" prefix) rather than leave the line empty.
        case .remote(_, _, let isOwn, _, .roomMembership(_, let name, let change, _)):
            return membershipLine(who: isOwn ? String(localized: "You", bundle: .module) : (name ?? String(localized: "Someone", bundle: .module)), change).map { LatestMessagePreview(text: $0, senderName: nil, isOwn: false) }
        case .remote(_, let sender, let isOwn, let profile, let content):
            if let transfer = transferPreview(content, sender: sender, name: displayName(profile), ownUserID: ownUserID, isOwn: isOwn) { return transfer }
            return previewText(content).map {
                LatestMessagePreview(
                    text: $0, senderName: displayName(profile), isOwn: isOwn,
                    isReply: isReply(content), mentionsMe: !isOwn && mentions(content, userID: ownUserID), voice: voiceKey(content))
            }
        case .local(_, let sender, let profile, let content, let state):
            if let transfer = transferPreview(content, sender: sender, name: displayName(profile), ownUserID: ownUserID, isOwn: true) { return transfer.sending(sendState(state)) }
            return previewText(content).map {
                LatestMessagePreview(
                    text: $0, senderName: displayName(profile), isOwn: true,
                    isReply: isReply(content), mentionsMe: false, voice: voiceKey(content), sendState: sendState(state))
            }
        }
    }

    /// `hasBeenSent` means the server answered with an event ID, so it counts as sent before its copy arrives with a sync.
    /// The SDK reports a failure that it retries by itself (offline) as `isSending`.
    static func sendState(_ state: LatestEventValueLocalState) -> SendState {
        switch state {
        case .isSending: .sending
        case .hasBeenSent: .sent
        case .cannotBeSent: .failed(recoverable: false)
        }
    }

    /// A Points notice in short names: "You sent contractpeer 30 PTS". Anyone can type such a line, so when it speaks for
    /// someone other than its sender it keeps the sender's name in front, like any message.
    private static func transferPreview(
        _ content: TimelineItemContent, sender: String, name: String?, ownUserID: String?, isOwn: Bool
    ) -> LatestMessagePreview? {
        guard case .msgLike(let like) = content, case .message(let message) = like.kind, case .text(let text) = message.msgType,
              let stated = CoinTransferModule.stated(in: text.body) else { return nil }
        let me = isOwn ? sender : ownUserID
        let from = stated.from.rawValue == sender ? name ?? stated.from.localpart : stated.from.localpart
        let sentence = if stated.from.rawValue == me {
            String(localized: "You sent \(stated.to.localpart) \(stated.amount)", bundle: .module)
        } else if stated.to.rawValue == me {
            String(localized: "\(from) sent you \(stated.amount)", bundle: .module)
        } else {
            String(localized: "\(from) sent \(stated.to.localpart) \(stated.amount)", bundle: .module)
        }
        return LatestMessagePreview(
            text: sentence, senderName: name, isOwn: isOwn,
            isWholeSentence: isOwn || stated.from.rawValue == sender)
    }

    static func voiceKey(_ content: TimelineItemContent) -> VoiceAudioKey? {
        guard case .msgLike(let like) = content, case .message(let message) = like.kind, case .audio(let audio) = message.msgType,
              audio.voice != nil else { return nil }
        return VoiceAudioKey(size: audio.info?.size.map { Int(clamping: $0) }, duration: audio.info?.duration ?? audio.audio?.duration)  // as the timeline reads it
    }

    static func isReply(_ content: TimelineItemContent) -> Bool {
        guard case .msgLike(let like) = content else { return false }
        return like.inReplyTo != nil
    }

    static func mentions(_ content: TimelineItemContent, userID: String?) -> Bool {
        guard let userID, case .msgLike(let like) = content, case .message(let message) = like.kind,
              let mentions = message.mentions else { return false }
        return mentions.room || mentions.userIds.contains(userID)
    }

    /// "Ann joined", "You left"; `nil` for changes not worth a preview line.
    static func membershipLine(who: String, _ change: MatrixRustSDK.MembershipChange?) -> String? {
        switch change {
        case .joined, .invitationAccepted: String(localized: "\(who) joined", bundle: .module)
        case .left: String(localized: "\(who) left", bundle: .module)
        case .invited: String(localized: "\(who) was invited", bundle: .module)
        case .kicked, .kickedAndBanned: String(localized: "\(who) was removed", bundle: .module)
        case .banned: String(localized: "\(who) was banned", bundle: .module)
        default: nil
        }
    }

    static func displayName(_ profile: ProfileDetails) -> String? {
        if case .ready(let name, _, _, _, _) = profile { return name }
        return nil
    }

    static func previewText(_ content: TimelineItemContent) -> String? {
        guard case .msgLike(let like) = content else { return nil }
        func single(_ text: String) -> String {
            text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        }
        func labelled(_ kind: String, _ detail: String?) -> String {
            guard let detail = detail.map(single)?.trimmingCharacters(in: .whitespaces), !detail.isEmpty else { return kind }
            return "\(kind): \(detail)"
        }
        switch like.kind {
        case .message(let message):
            switch message.msgType {
            case .text(let text): return KlipyLink.summary(of: text.body) ?? single(text.body)  // a GIF or sticker, not its link
            case .notice(let notice): return single(notice.body)
            case .emote(let emote): return "* " + single(emote.body)
            // A caption or a file's name says more than the kind alone ("Photo: at the beach", "File: report.pdf").
            case .image(let image): return labelled(String(localized: "Photo", bundle: .module), image.caption)
            case .video(let video): return labelled(String(localized: "Video", bundle: .module), video.caption)
            case .audio(let audio):
                let kind = audio.voice == nil ? String(localized: "Audio", bundle: .module) : String(localized: "Voice message", bundle: .module)
                return labelled(kind, audio.caption)
            case .file(let file): return labelled(String(localized: "File", bundle: .module), file.filename)
            case .gallery: return String(localized: "Photos", bundle: .module)
            case .location: return String(localized: "Location", bundle: .module)
            case .other(_, let body): return single(body)
            }
        case .sticker(let body, _, _): return labelled(String(localized: "Sticker", bundle: .module), StickerName.readable(body))
        case .poll(let question, _, _, _, _, _, _): return String(localized: "Poll: ", bundle: .module) + single(question)
        case .redacted: return String(localized: "Message deleted", bundle: .module)
        case .unableToDecrypt: return String(localized: "Encrypted message", bundle: .module)
        case .liveLocation: return String(localized: "Live location", bundle: .module)
        case .other: return nil
        }
    }

    static func mode(_ mode: RoomNotificationMode) -> NotificationMode {
        switch mode {
        case .allMessages: .allMessages
        case .mentionsAndKeywordsOnly: .mentionsAndKeywords
        case .mute: .mute
        }
    }

    static func membership(_ value: MatrixRustSDK.Membership) -> HaloDomain.Membership {
        switch value {
        case .invited: .invited
        case .joined: .joined
        case .left: .left
        case .knocked: .knocked
        case .banned: .banned
        }
    }
}

private final class PushRulesChangeDelegate: NotificationSettingsDelegate {
    private let onChange: @Sendable () -> Void

    init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
    }

    func settingsDidChange() {
        // Never block the callback thread or call back into the FFI synchronously.
        onChange()
    }
}
