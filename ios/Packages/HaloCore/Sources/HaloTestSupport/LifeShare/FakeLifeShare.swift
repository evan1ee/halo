import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// Controllable in-memory `HealthDataPort` (LIFESHARE §12).
public final class FakeHealthDataPort: HealthDataPort, Sendable {
    private struct State {
        var access: HealthAccess
        var sleep: [SleepSample] = []
        var activity: ActivitySummary?
        var workouts: [WorkoutSummary] = []
        var failing: Set<LifeSignal> = []
        var queries = 0
        var requests = 0
    }

    private let state: Mutex<State>

    public init(access: HealthAccess = .requested) { state = Mutex(State(access: access)) }

    public func set(sleep: [SleepSample]) { state.withLock { $0.sleep = sleep } }
    public func set(activity: ActivitySummary?) { state.withLock { $0.activity = activity } }
    public func set(workouts: [WorkoutSummary]) { state.withLock { $0.workouts = workouts } }
    public func set(access: HealthAccess) { state.withLock { $0.access = access } }
    /// Queries for these signals throw a retryable network-free storage error.
    public func fail(_ signals: Set<LifeSignal>) { state.withLock { $0.failing = signals } }
    /// How many reads the port served (sleep, activity and workouts count one each).
    public var queryCount: Int { state.withLock { $0.queries } }
    public var requestCount: Int { state.withLock { $0.requests } }

    public func access() async -> HealthAccess { state.withLock { $0.access } }

    public func requestAccess() async throws(HaloError) {
        try state.withLock { state throws(HaloError) in
            guard state.access != .unavailable else { throw HaloError.unsupported("HEALTH_UNAVAILABLE") }
            state.requests += 1
            state.access = .requested
        }
    }

    public func sleepSamples(in interval: DateInterval) async throws(HaloError) -> [SleepSample] {
        try read(.sleep) { $0.sleep.filter { $0.end > interval.start && $0.start < interval.end } }
    }

    public func activity(in interval: DateInterval, day: LocalDay, timeZone: TimeZone) async throws(HaloError) -> ActivitySummary? {
        try read(.activity) { state in state.activity.flatMap { $0.start < interval.end && $0.end > interval.start ? $0 : nil } }
    }

    public func workouts(in interval: DateInterval) async throws(HaloError) -> [WorkoutSummary] {
        try read(.workout) { $0.workouts.filter { $0.end > interval.start && $0.end <= interval.end } }
    }

    private func read<T>(_ signal: LifeSignal, _ body: (State) -> T) throws(HaloError) -> T {
        try state.withLock { state throws(HaloError) in
            state.queries += 1
            if state.failing.contains(signal) { throw HaloError.storage(.unavailable) }
            return body(state)
        }
    }
}

/// Records what LifeShare queued; can fail the next sends.
public final class FakeLifeShareSendPort: LifeShareSendPort, Sendable {
    public struct Sent: Equatable, Sendable {
        public let room: RoomID
        public let content: Data
    }

    private struct State {
        var sent: [Sent] = []
        var locations: [(RoomID, OutgoingLocation)] = []
        var failures: [HaloError] = []
    }

    private let state = Mutex(State())

    public init() {}

    public var sent: [Sent] { state.withLock { $0.sent } }
    public var locationCount: Int { state.withLock { $0.locations.count } }
    /// The next sends throw these, in order.
    public func failNext(_ errors: HaloError...) { state.withLock { $0.failures.append(contentsOf: errors) } }

    public func send(content: Data, to room: RoomID) async throws(HaloError) {
        try state.withLock { state throws(HaloError) in
            if !state.failures.isEmpty { throw state.failures.removeFirst() }
            state.sent.append(Sent(room: room, content: content))
        }
    }

    public func sendLocation(_ location: OutgoingLocation, to room: RoomID) async throws(HaloError) {
        try state.withLock { state throws(HaloError) in
            if !state.failures.isEmpty { throw state.failures.removeFirst() }
            state.locations.append((room, location))
        }
    }
}

/// In-memory `LifeShareStorePort` with the same reservation semantics as the GRDB store.
public final class FakeLifeShareStore: LifeShareStorePort, Sendable {
    private struct State {
        var policy = LifeSharePolicy.default
        var records: [LifeShareRecord] = []
    }

    private let state = Mutex(State())

    public init(policy: LifeSharePolicy = .default) { state.withLock { $0.policy = policy } }

    public var records: [LifeShareRecord] { state.withLock { $0.records } }

    public func policy() async throws(HaloError) -> LifeSharePolicy { state.withLock { $0.policy } }
    public func save(_ policy: LifeSharePolicy) async throws(HaloError) { state.withLock { $0.policy = policy } }

    public func latestRecord(room: RoomID, snapshot: LifeSnapshotID) async throws(HaloError) -> LifeShareRecord? {
        state.withLock { $0.records.filter { $0.room == room && $0.snapshotID == snapshot }.max { $0.revision < $1.revision } }
    }

    public func reserve(_ record: LifeShareRecord) async throws(HaloError) -> Bool {
        state.withLock { state in
            guard !state.records.contains(where: { $0.room == record.room && $0.snapshotID == record.snapshotID && $0.revision == record.revision })
            else { return false }
            state.records.append(record)
            return true
        }
    }

    public func markQueued(room: RoomID, snapshot: LifeSnapshotID, revision: Int) async throws(HaloError) {
        state.withLock { state in
            for index in state.records.indices
            where state.records[index].room == room && state.records[index].snapshotID == snapshot && state.records[index].revision == revision {
                state.records[index].state = .queued
            }
        }
    }

    public func release(room: RoomID, snapshot: LifeSnapshotID, revision: Int) async throws(HaloError) {
        state.withLock { $0.records.removeAll { $0.room == room && $0.snapshotID == snapshot && $0.revision == revision } }
    }

    public func recentRecords(limit: Int) async throws(HaloError) -> [LifeShareRecord] {
        state.withLock { Array($0.records.sorted { $0.sentAt > $1.sentAt }.prefix(limit)) }
    }
}
