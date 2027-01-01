import Foundation
import HaloDomain
import HaloFoundation

/// Fills Halo's search index (ADR-0024): the live lane writes what each sync brings, the history lane reads
/// every room back to its start while nothing speaks against it. One writer; the index and the rooms decide what comes next, so killing
/// the app at any point repeats at most one slice.
public actor SearchIndexer: CardIndexRepairPort, CoinIndexRepairPort {
    public typealias Sleep = @Sendable (Duration) async throws -> Void

    /// Wait before history starts after a launch: sync and the first screen come first.
    public static let settleDelay: Duration = .seconds(5)
    /// While history can't be read (or is done), the conditions are looked at again after this.
    public static let idleInterval: Duration = .seconds(30)
    /// How long history waits after the person did something.
    public static let busyInterval: Duration = .seconds(3)
    static let statusInterval: Duration = .seconds(2)

    public private(set) var status = SearchIndexStatus() {
        didSet { if status != oldValue { broadcaster.publish(status) } }
    }

    private let index: any LocalSearchIndexPort
    private let source: any MessageIndexSourcePort
    private let rooms: @Sendable () async -> [RoomID]
    private let conditions: @Sendable () async -> SearchIndexPolicy.Conditions
    private let onWrite: (@Sendable (Set<RoomID>) async -> Void)?
    private let onDeleted: (@Sendable (SearchDeletions) async -> Void)?
    private let sleep: Sleep
    private let clock: @Sendable () -> ContinuousClock.Instant
    private let log: HaloLog?
    private let coin: Coin?
    private var broadcaster = SnapshotBroadcaster<SearchIndexStatus>()
    private var liveTask: Task<Void, Never>?
    private var historyTask: Task<Void, Never>?
    private var settleTask: Task<Void, Never>?
    private var nap: Task<Void, Never>?
    private var isWorking = false
    private var busyUntil: ContinuousClock.Instant?
    private var activeQuery: SearchQuery?
    private var eventsInClient = 0
    private var roomsInClient: Set<RoomID> = []
    private var failures = 0
    private var statusAt: ContinuousClock.Instant?
    private var hasWritten = false

    /// Where Coin ledgers come from and where their rows are; without it Coin events are still
    /// written by the lanes but never repaired.
    public struct Coin: Sendable {
        public let source: any CoinLedgerSourcePort
        public let index: any CoinIndexPort
        public init(source: any CoinLedgerSourcePort, index: any CoinIndexPort) {
            self.source = source
            self.index = index
        }
    }

    /// - Parameters:
    ///   - rooms: the joined rooms, most recent first.
    ///   - conditions: what speaks for or against reading history now.
    ///   - onWrite: notified whenever new messages, edits, deletions or history slices are committed to the index.
    ///   - onDeleted: told what a sync deleted, whether or not the index could be written.
    public init(
        index: any LocalSearchIndexPort, source: any MessageIndexSourcePort, rooms: @escaping @Sendable () async -> [RoomID],
        conditions: @escaping @Sendable () async -> SearchIndexPolicy.Conditions, log: HaloLog? = nil,
        onWrite: (@Sendable (Set<RoomID>) async -> Void)? = nil, onDeleted: (@Sendable (SearchDeletions) async -> Void)? = nil, coin: Coin? = nil,
        sleep: @escaping Sleep = { try await Task.sleep(for: $0) }, clock: @escaping @Sendable () -> ContinuousClock.Instant = { .now }
    ) {
        self.index = index
        self.source = source
        self.rooms = rooms
        self.conditions = conditions
        self.onWrite = onWrite
        self.onDeleted = onDeleted
        self.coin = coin
        self.log = log
        self.sleep = sleep
        self.clock = clock
    }

    deinit {
        liveTask?.cancel()
        historyTask?.cancel()
        settleTask?.cancel()
        nap?.cancel()
    }

    public func statuses() -> AsyncStream<SearchIndexStatus> { broadcaster.subscribe(current: status) }

    // MARK: Running

    /// Listens to sync, then reads history. Call before sync starts, so the first response is heard.
    public func begin() async {
        guard liveTask == nil else { return }
        let batches = source.batches()
        liveTask = Task { [weak self] in
            for await batch in batches { await self?.receive(batch) }
        }
        await source.followKnownRooms()
        historyTask = Task { [weak self] in
            guard let self else { return }
            await self.noteNewestMessages()
            await self.followJoinedRooms()
            await self.followCoinRooms()
            await self.waitInitialSettle()
            guard !Task.isCancelled else { return }
            await self.runHistory()
        }
    }

    private func waitInitialSettle() async {
        guard activeQuery == nil else { return }
        let wait = sleep
        let task = Task { _ = try? await wait(Self.settleDelay) }  // best-effort: cancelled early when an active search begins or indexer stops
        settleTask = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        settleTask = nil
    }

    /// Stops for good (sign-out, revocation). Returns when nothing is being read any more, or after two seconds: a call into the SDK can
    /// take long to fail without a network, and what it returns is dropped.
    public func stop() async {
        liveTask?.cancel()
        historyTask?.cancel()
        settleTask?.cancel()
        nap?.cancel()
        liveTask = nil
        activeQuery = nil
        let history = historyTask
        historyTask = nil
        await source.stop()
        let (ended, continuation) = AsyncStream<Void>.makeStream()
        Task {
            await history?.value
            continuation.finish()
        }
        let timeout = Task { [sleep] in
            try? await sleep(.seconds(2))
            continuation.finish()
        }
        for await _ in ended {}
        timeout.cancel()
        status = SearchIndexStatus()
    }

    /// The person is doing something (scrolling, opening a chat): passive history waits a moment.
    public func noteActivity() { busyUntil = clock() + Self.busyInterval }

    /// Activates or clears progressive remote fetching for an active search query: skips launch/idle waits and prioritizes `query.room` when set.
    public func setActiveQuery(_ query: SearchQuery?) {
        activeQuery = query
        if query != nil {
            busyUntil = nil
            settleTask?.cancel()
            nudge()
        }
    }

    /// The conditions changed (the app came to the front, a setting): look at them now.
    public func conditionsChanged() { nudge() }

    /// The set of joined rooms changed. An empty list is one that isn't loaded yet.
    public func roomsChanged() async {
        guard await followJoinedRooms() else { return }
        nudge()
    }

    /// False while the room list isn't loaded yet.
    @discardableResult
    private func followJoinedRooms() async -> Bool {
        let joined = await rooms()
        guard !joined.isEmpty else { return false }
        // The history lane may have read a new room already, and what came between that and its listeners reached nobody.
        missed.formUnion(await source.follow(joined))
        return true
    }

    /// The SDK saves its sync token before the index hears of the response. Killed in between, the app never gets those messages from
    /// sync again, and the next catch-up doesn't even name the room. The SDK's own store still knows them.
    private func noteNewestMessages() async { newestAtStart = await source.newestMessageTimes() }

    /// A key backup was connected or keys were imported: messages without a key are asked for again at once.
    public func keysArrived() async {
        try? await index.retryUndecryptableNow()  // best-effort: the index repairs itself: the next pass redoes what is missing
        nudge()
    }

    /// Empties the index and reads everything again (Settings → Storage).
    public func rebuild() async throws(HaloError) {
        await source.endBatch()
        try await index.clear()
        statusAt = nil
        await refreshStatus()
        nudge()
    }

    /// Reads history until it is done, the conditions end it or the task is cancelled (a processing task on the charger).
    public func runInBackground() async {
        while !Task.isCancelled {
            switch await step() {
            case .worked: continue
            case .occupied: await rest(.seconds(1))
            case .idle, .failed: return await endBatch()
            }
        }
        await endBatch()
    }

    // MARK: Live lane

    private func receive(_ batch: SearchLiveBatch) async {
        if let onDeleted {
            let deletions = SearchDeletions(batch)
            if !deletions.isEmpty { await onDeleted(deletions) }
        }
        var operations: [SearchIndexOperation] = []
        if !batch.left.isEmpty { operations.append(.removeRooms(batch.left.sorted { $0.rawValue < $1.rawValue })) }
        let events = batch.events.filter { !batch.left.contains($0.room) }
        if !events.isEmpty { operations.append(.live(events)) }
        let check = SearchIndexPolicy.roomsToCheck(batch)
        if !check.isEmpty { operations.append(.check(check.sorted { $0.rawValue < $1.rawValue })) }
        // The index drops a check of a room whose first read is under way, and the end of a running check ends this one too; either
        // may have asked the server before these messages were there. So the room is looked at again afterwards.
        if let reading, check.contains(reading) { missed.insert(reading) }
        if !operations.isEmpty {
            hasWritten = true
            do {
                try await index.apply(operations)
                let changedRooms = Set(events.map(\.room)).union(batch.left)
                let newLedgerRooms = Set(events.compactMap { event -> RoomID? in
                    guard case .coin(let coin) = event, coin.relatesTo == nil else { return nil }
                    return coin.room
                })
                if !newLedgerRooms.isEmpty { await source.followCoin(newLedgerRooms) }
                if !changedRooms.isEmpty, let onWrite {
                    Task { await onWrite(changedRooms) }
                }
                await refreshStatus()
            } catch {
                // What sync brought is gone from here: the rooms are read again from the server later.
                log?.error("search: writing a sync response failed", error: error)
                missed.formUnion(check.union(events.map(\.room)))
            }
        }
        if batch.isCatchUp {
            await removeStaleRooms()
        }
        if !check.isEmpty { nudge() }
    }

    /// Rooms that may lack messages, to be compared with the server before the next piece of work.
    private var missed: Set<RoomID> = []
    /// The newest messages the SDK had when listening began, until the index could be asked about them.
    private var newestAtStart: [RoomID: Date] = [:]
    /// The room the history lane is reading.
    private var reading: RoomID?

    private func checkMissed() async {
        if !newestAtStart.isEmpty, let lacking = try? await index.lacking(newestAtStart) {  // best-effort: asked again at the next step
            newestAtStart = [:]
            missed.formUnion(lacking)
        }
        let rooms = missed
        guard !rooms.isEmpty, (try? await index.apply([.check(rooms.sorted { $0.rawValue < $1.rawValue })])) != nil else { return }  // best-effort: asked again at the next step
        missed.subtract(rooms)
    }

    /// Rooms left while the app wasn't listening.
    private func removeStaleRooms() async {
        guard let joined = await source.joinedRooms(), !joined.isEmpty, let indexed = try? await index.indexedRooms() else { return }  // best-effort: the index repairs itself: the next pass redoes what is missing
        let stale = indexed.subtracting(joined)
        if !stale.isEmpty { try? await index.apply([.removeRooms(stale.sorted { $0.rawValue < $1.rawValue })]) }  // best-effort: the index repairs itself: the next pass redoes what is missing
    }

    // MARK: History lane

    private enum Step: Equatable { case worked, idle, failed, occupied }

    private func runHistory() async {
        while !Task.isCancelled {
            switch await step() {
            case .worked:
                // Leaves the device room to breathe during passive indexing; while fulfilling an active search, paces lightly.
                let pause = activeQuery != nil ? min(lastDuration, .milliseconds(40)) : lastDuration
                await rest(pause)
            case .idle, .occupied: await rest(status.phase == .paused(.busy) ? Self.busyInterval : Self.idleInterval)
            case .failed: await rest(SearchIndexPolicy.backoff(afterFailures: failures))
            }
        }
    }

    private var lastDuration: Duration = .zero

    /// Looks again now; kept when the lane isn't asleep yet, so it isn't lost between deciding to wait and waiting.
    private func nudge() {
        isNudged = true
        nap?.cancel()
    }

    private var isNudged = false

    private func rest(_ duration: Duration) async {
        guard duration > .zero, !Task.isCancelled, !isNudged else { return }
        let wait = sleep
        let task = Task { _ = try? await wait(duration) }  // best-effort: the index repairs itself: the next pass redoes what is missing
        nap = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        nap = nil
    }

    private func step() async -> Step {
        // Before the guard: a nudge kept while a repair holds the lane would make every rest return at once, and the repair could never
        // get back onto this actor to end. A repair nudges again when it ends.
        isNudged = false
        guard !isWorking else { return .occupied }
        isWorking = true
        defer { isWorking = false }
        var conditions = await conditions()
        if activeQuery == nil, let busyUntil, clock() < busyUntil { conditions.isBusy = true }
        if let pause = SearchIndexPolicy.pause(conditions) {
            if pause != .busy { await endBatch() }
            await refreshStatus(phase: .paused(pause))
            return .idle
        }
        await checkMissed()
        let joined = prioritized(await rooms())
        let work: SearchHistoryWork?
        do { work = try await index.nextWork(rooms: joined, limit: 1).first } catch {
            await refreshStatus(phase: error == .storage(.unavailable) ? .unavailable : .indexing)
            return .idle
        }
        guard let work else {
            await endBatch()
            await refreshStatus(phase: .done)
            return .idle
        }
        await refreshStatus(phase: .indexing)
        let began = clock()
        hasWritten = true
        reading = work.room
        defer { reading = nil }
        do {
            try await perform(work)
            failures = 0
            lastDuration = clock() - began
            return Task.isCancelled ? .idle : .worked
        } catch {
            return await failed(work, error)
        }
    }

    private func perform(_ work: SearchHistoryWork) async throws(HaloError) {
        switch work {
        case .check(let room):
            let recent = try await source.recentMessages(in: room, limit: SearchIndexPolicy.checkedEvents)
            let known = try await index.known(recent.map(\.event), in: room)
            let from: EventID? = switch SearchIndexPolicy.gapStart(recent: recent, known: known) {
            case .none: nil
            case .from(let event): event
            case .newest: try await source.newestEvent(in: room)
            }
            try await index.apply([.checked(room, gapFrom: from)])
        case .gap(let room, let event):
            // A page is usually enough; a longer gap goes on from where this one ends.
            let slice = try await read(room, from: event, pages: 1)
            try await index.apply([.slice(slice, .gap(room, before: event))])
            notifySlice(slice, room: room)
        case .retry(let room, let event):
            let slice = try await read(room, from: event, pages: 1)
            try await index.apply([.slice(slice, .retry(room, around: event))])
            notifySlice(slice, room: room)
        case .start(let room):
            guard let newest = try await source.newestEvent(in: room) else {
                try await index.apply([.slice(SearchHistorySlice(reachedStart: true), .history(room))])
                return
            }
            let slice = try await read(room, from: newest, pages: SearchIndexPolicy.pagesPerSlice)
            try await index.apply([.slice(slice, .history(room))])
            notifySlice(slice, room: room)
        case .history(let room, let event):
            let slice = try await read(room, from: event, pages: SearchIndexPolicy.pagesPerSlice)
            try await index.apply([.slice(slice, .history(room))])
            notifySlice(slice, room: room)
        }
    }

    private func prioritized(_ joined: [RoomID]) -> [RoomID] {
        guard let target = activeQuery?.room, let index = joined.firstIndex(of: target), index > 0 else { return joined }
        var ordered = joined
        ordered.remove(at: index)
        ordered.insert(target, at: 0)
        return ordered
    }

    private func notifySlice(_ slice: SearchHistorySlice, room: RoomID) {
        guard !slice.entries.isEmpty || !slice.other.isEmpty || !slice.steps.isEmpty, let onWrite else { return }
        Task { await onWrite([room]) }
    }

    private func read(_ room: RoomID, from event: EventID, pages: Int) async throws(HaloError) -> SearchHistorySlice {
        if roomsInClient.count >= SearchIndexPolicy.roomsPerClient || eventsInClient >= SearchIndexPolicy.eventsPerClient { await endBatch() }
        roomsInClient.insert(room)
        let slice = try await source.history(in: room, from: event, pages: pages)
        eventsInClient += slice.eventCount
        return slice
    }

    private func endBatch() async {
        guard !roomsInClient.isEmpty else { return }
        roomsInClient = []
        eventsInClient = 0
        await source.endBatch()
    }

    private func failed(_ work: SearchHistoryWork, _ error: HaloError) async -> Step {
        switch error {
        case .cancelled: return .idle
        case .notFound, .forbidden:
            // The server doesn't give this part of the room: other rooms go on.
            let operation: SearchIndexOperation = switch work {
            case .gap(let room, let event): .slice(SearchHistorySlice(reachedStart: true), .gap(room, before: event))
            case .retry(let room, let event): .slice(SearchHistorySlice(), .retry(room, around: event))
            case .check(let room): .checked(room, gapFrom: nil)
            case .start(let room), .history(let room, _): .blocked(room)
            }
            guard (try? await index.apply([operation])) != nil else { break }  // best-effort: the index repairs itself: the next pass redoes what is missing
            log?.info("search: part of a room isn't readable", error: error)
            return .worked
        default: break
        }
        failures += 1
        await endBatch()
        log?.info("search: reading history failed", error: error)
        return .failed
    }

    // MARK: Card resync (ADR-0030)

    /// Brings the card rows of `cards` in line with the server (`CardIndexRepairPort`): reads each step the server relates to a root
    /// and the index lacks (a sync gap made only of steps, a write that failed), and removes indexed steps the server no longer relates
    /// once a recheck says they are gone (redacted). Waits for a history slice being read, then holds the lane: one reader at a time.
    public func repair(_ cards: [CardResyncRequest]) async throws(HaloError) -> Set<RoomID> {
        while isWorking {
            guard !Task.isCancelled else { throw .cancelled }
            try? await sleep(.milliseconds(50))  // best-effort: only paces the wait for the slice being read
        }
        isWorking = true
        var changed: Set<RoomID> = []
        do throws(HaloError) {
            for card in cards {
                if Task.isCancelled { throw .cancelled }
                if try await repair(card) { changed.insert(card.room) }
            }
        } catch {
            await finishRepair(changed)
            throw error
        }
        await finishRepair(changed)
        return changed
    }

    private func repair(_ card: CardResyncRequest) async throws(HaloError) -> Bool {
        let related = Set(try await source.references(to: card.root, in: card.room))
        var operations: [SearchIndexOperation] = []
        for event in related.subtracting(card.indexedSteps).sorted(by: { $0.rawValue < $1.rawValue }) {
            do {
                let slice = try await read(card.room, from: event, pages: 0)
                // Like a key retry: the step's row is written, the room's position doesn't move; without a key it waits for one.
                operations.append(.slice(slice, .retry(card.room, around: event)))
            } catch .notFound, .forbidden {
                continue  // not readable for this user: nothing to index
            }
        }
        for event in card.indexedSteps.subtracting(related).sorted(by: { $0.rawValue < $1.rawValue }) {
            if try await source.recheck(event, in: card.room) == .gone { operations.append(.live([.removed(card.room, event)])) }
        }
        guard !operations.isEmpty else { return false }
        hasWritten = true
        try await index.apply(operations)
        return true
    }

    // MARK: Coin

    /// Rooms whose ledgers the index already has get the Coin listeners.
    private func followCoinRooms() async {
        guard let coin, let ledgers = try? await coin.index.coinLedgers(in: nil) else { return }  // best-effort: a read; the live lane adds rooms as ledgers appear
        let rooms = Set(ledgers.map(\.room))
        if !rooms.isEmpty { await source.followCoin(rooms) }
    }

    /// Replaces one ledger's rows with what the server and the SDK have now (`CoinIndexRepairPort`). Waits for a history
    /// slice being read, then holds the lane: one reader at a time.
    public func repairCoin(ledger: EventID, in room: RoomID) async throws(HaloError) {
        guard let coin else { return }
        while isWorking {
            guard !Task.isCancelled else { throw .cancelled }
            try? await sleep(.milliseconds(50))  // best-effort: only paces the wait for the slice being read
        }
        isWorking = true
        do throws(HaloError) {
            let read = try await coin.source.read(ledger: ledger, in: room)
            hasWritten = true
            try await index.apply([.coinLedger(room, ledger: ledger, read)])
            await source.followCoin([room])
        } catch {
            await finishRepair([])
            throw error
        }
        await finishRepair([room])
    }

    private func finishRepair(_ changed: Set<RoomID>) async {
        await endBatch()
        isWorking = false
        if !changed.isEmpty, let onWrite { Task { await onWrite(changed) } }
        nudge()
    }

    // MARK: Status

    /// Counting costs a moment on a large index: only when something was written, throttled during background sweeps (faster while searching), and at every change of phase.
    private func refreshStatus(phase: SearchIndexStatus.Phase? = nil) async {
        let phase = phase ?? status.phase
        let interval = activeQuery != nil ? Duration.milliseconds(400) : Self.statusInterval
        if phase == status.phase, let statusAt, !hasWritten || clock() - statusAt < interval { return }
        statusAt = clock()
        hasWritten = false
        var new = status
        new.phase = phase
        let joined = await rooms()
        if let coverage = try? await index.coverage(), let statistics = try? await index.statistics() {  // best-effort: the index repairs itself: the next pass redoes what is missing
            new.totalRooms = joined.count
            new.completeRooms = joined.reduce(0) { count, room in count + (coverage[room].map { $0.state != .partial } ?? false ? 1 : 0) }
            new.searchedBackTo = SearchIndexPolicy.searchedBackTo(joined, coverage: coverage)
            new.statistics = statistics
        }
        status = new
    }
}
