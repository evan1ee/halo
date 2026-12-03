import Foundation
import HaloDomain
import HaloFoundation

/// Today's signals as LifeShare would share them (after the person's "leave out" settings), for the dashboard and previews.
public struct LifeOverview: Equatable, Sendable {
    public let day: LocalDay
    /// Last night (the night that ended this morning).
    public let sleep: LifeSnapshot?
    public let activity: LifeSnapshot?
    /// Today's finished workouts, newest first.
    public let workouts: [LifeSnapshot]
    /// Signals whose query failed (not "no data": a failure), so the dashboard can say so instead of "nothing recorded".
    public let failed: Set<LifeSignal>
    public let loadedAt: Date

    public init(day: LocalDay, sleep: LifeSnapshot?, activity: LifeSnapshot?, workouts: [LifeSnapshot], failed: Set<LifeSignal>, loadedAt: Date) {
        self.day = day
        self.sleep = sleep
        self.activity = activity
        self.workouts = workouts
        self.failed = failed
        self.loadedAt = loadedAt
    }

    public var isEmpty: Bool { sleep == nil && activity == nil && workouts.isEmpty }
}

/// What sharing one snapshot into one chat did.
public enum LifeShareOutcome: Equatable, Sendable {
    /// In the send queue as this revision (the queue retries offline sends by itself).
    case queued(revision: Int)
    case alreadyShared
    case notAllowed(LifeShareDecision)
    /// Automatic sharing found changed data after its earlier share and left it (manual sharing sends the update).
    case changedSinceAutomaticShare
}

/// One automatic-sharing run (LIFESHARE §3.7): what was queued and what failed, for the status line in Settings.
public struct LifeAutomationReport: Equatable, Sendable {
    public struct Failure: Equatable, Sendable {
        public let signal: LifeSignal
        public let room: RoomID
        public let error: HaloError
    }

    public var queued: [LifeSnapshotID] = []
    public var failures: [Failure] = []
    public let ranAt: Date

    public init(ranAt: Date) { self.ranAt = ranAt }
}

/// LifeShare's use cases (docs/features/LIFESHARE.md §8): reading today's signals, the policy, manual and automatic sharing.
/// An actor: the health store, the ledger and the send queue are all reached from here only. Nothing in it depends on
/// Interactive Messages.
public actor LifeShareCoordinator {
    /// Overviews younger than this are reused (LIFESHARE NFR-2); pull to refresh asks again.
    public static let cacheLifetime: TimeInterval = 5 * 60
    /// A night counts as over this long after its last sleep (no sharing of a night still going on).
    public static let sleepSettleTime: TimeInterval = 30 * 60
    /// A workout is shared automatically this long after it ended (the store may still be adding its samples).
    public static let workoutSettleTime: TimeInterval = 10 * 60
    /// Automatic activity and recap shares wait until this hour of the day…
    public static let daySummaryHour = 21
    /// …and are still sent the next morning until this hour if iOS didn't run Halo in the evening.
    public static let daySummaryLateHour = 12

    private let health: any HealthDataPort
    private let sender: any LifeShareSendPort
    private let store: any LifeShareStorePort
    private let now: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone

    private var cached: LifeOverview?
    private var cachedPolicy: LifeSharePolicy?
    private var loading: Task<LifeOverview, Never>?
    public private(set) var lastAutomation: LifeAutomationReport?

    public init(health: any HealthDataPort, sender: any LifeShareSendPort, store: any LifeShareStorePort,
                now: @escaping @Sendable () -> Date = { Date() }, timeZone: @escaping @Sendable () -> TimeZone = { .current }) {
        self.health = health
        self.sender = sender
        self.store = store
        self.now = now
        self.timeZone = timeZone
    }

    // MARK: Health access

    public func access() async -> HealthAccess { await health.access() }

    public func connectHealth() async throws(HaloError) {
        try await health.requestAccess()
        invalidate()
    }

    // MARK: Policy

    public func policy() async throws(HaloError) -> LifeSharePolicy {
        if let cachedPolicy { return cachedPolicy }
        let loaded = try await store.policy()
        cachedPolicy = loaded
        return loaded
    }

    /// Saves the policy. Turning automatic sharing on starts it from now: nothing recorded earlier is shared retroactively.
    public func update(_ policy: LifeSharePolicy) async throws(HaloError) {
        var policy = policy
        let previous = try await self.policy()
        if policy.automaticSharing, !previous.automaticSharing || policy.automaticSince == nil { policy.automaticSince = now() }
        if !policy.automaticSharing { policy.automaticSince = nil }
        try await store.save(policy)
        cachedPolicy = policy
        if previous.includesSleepStages != policy.includesSleepStages || previous.includesHeartRate != policy.includesHeartRate { invalidate() }
    }

    // MARK: Overview

    public func invalidate() {
        cached = nil
        loading?.cancel()
        loading = nil
    }

    /// Today's signals; reused for `cacheLifetime` unless `refresh`. Concurrent callers share one load.
    public func overview(refresh: Bool = false) async -> LifeOverview {
        let current = now()
        let today = LocalDay(current, in: timeZone())
        if !refresh, let cached, cached.day == today, current.timeIntervalSince(cached.loadedAt) < Self.cacheLifetime { return cached }
        if refresh { loading?.cancel(); loading = nil }
        if let loading { return await loading.value }
        let policy = (try? await policy()) ?? .default  // best-effort: a read; the defaults leave nothing out
        let task = Task { [health, timeZone] in
            await Self.load(day: today, at: current, zone: timeZone(), health: health, policy: policy)
        }
        loading = task
        let result = await task.value
        if loading == task { loading = nil }
        if !Task.isCancelled { cached = result }
        return result
    }

    static func load(day: LocalDay, at moment: Date, zone: TimeZone, health: any HealthDataPort, policy: LifeSharePolicy) async -> LifeOverview {
        var failed: Set<LifeSignal> = []
        func snapshot(_ id: LifeSnapshotID, _ payload: LifePayload) -> LifeSnapshot {
            LifeSnapshot(id: id, createdAt: moment, timeZoneID: zone.identifier, day: day, payload: policy.applied(to: payload))
        }
        let dayInterval = DateInterval(start: day.start(in: zone), end: max(day.start(in: zone), moment))
        // One read covers last night and the earlier nights whose bedtimes Halo's sleep score compares against (D164).
        let tonight = SleepNormalizer.window(endingOn: day, in: zone)
        let sleepHistory = DateInterval(
            start: SleepNormalizer.window(endingOn: day.adding(days: -SleepScoreCalculator.historyNights), in: zone).start, end: tonight.end)
        async let sleepSamples = attempt { () async throws(HaloError) in try await health.sleepSamples(in: sleepHistory) }
        async let activityValue = attempt { () async throws(HaloError) in try await health.activity(in: dayInterval, day: day, timeZone: zone) }
        async let workoutValues = attempt { () async throws(HaloError) in try await health.workouts(in: dayInterval) }

        var sleep: LifeSnapshot?
        switch await sleepSamples {
        case .success(let samples):
            if let night = SleepNormalizer.summarize(samples, in: tonight), night.end <= moment {
                let earlier = (1...SleepScoreCalculator.historyNights).compactMap { back in
                    SleepNormalizer.summarize(samples, in: SleepNormalizer.window(endingOn: day.adding(days: -back), in: zone))?.start
                }
                let score = SleepScoreCalculator.score(night: night, earlierBedtimes: earlier, timeZone: zone)
                sleep = snapshot(.day(.sleep, day), .sleep(night.with(score: score)))
            }
        case .failure: failed.insert(.sleep)
        }
        var activity: LifeSnapshot?
        switch await activityValue {
        case .success(let value): activity = value.map { snapshot(.day(.activity, day), .activity($0)) }
        case .failure: failed.insert(.activity)
        }
        var workouts: [LifeSnapshot] = []
        switch await workoutValues {
        case .success(let values):
            workouts = values.filter { $0.end <= moment }.sorted { $0.start > $1.start }
                .map { snapshot(.workout(startingAt: $0.start), .workout($0)) }
        case .failure: failed.insert(.workout)
        }
        return LifeOverview(day: day, sleep: sleep, activity: activity, workouts: workouts, failed: failed, loadedAt: moment)
    }

    private static func attempt<T: Sendable>(_ body: () async throws(HaloError) -> T) async -> Result<T, HaloError> {
        do { return .success(try await body()) } catch { return .failure(error) }
    }

    /// The day's recap from an overview, with an optional place the person typed; `nil` when there is nothing to recap.
    public func recap(from overview: LifeOverview, place: String? = nil) -> LifeSnapshot? {
        func value<T>(_ snapshot: LifeSnapshot?, _ extract: (LifePayload) -> T?) -> T? { snapshot.flatMap { extract($0.payload) } }
        let recap = DailyRecap(
            sleep: value(overview.sleep) { if case .sleep(let s) = $0 { s } else { nil } },
            activity: value(overview.activity) { if case .activity(let a) = $0 { a } else { nil } },
            workouts: overview.workouts.compactMap { if case .workout(let w) = $0.payload { w } else { nil } },
            place: place)
        guard !recap.isEmpty else { return nil }
        let zone = overview.sleep?.timeZoneID ?? overview.activity?.timeZoneID ?? overview.workouts.first?.timeZoneID ?? timeZone().identifier
        return LifeSnapshot(id: .day(.recap, overview.day), createdAt: overview.loadedAt, timeZoneID: zone, day: overview.day, payload: .recap(recap))
    }

    // MARK: Sharing

    /// Shares one snapshot into one chat after the policy and the ledger agree (FR-P1…P5, PROTOCOL §6). The ledger row is
    /// written before the send, so two taps or a tap racing automatic sharing send once; a failed send removes it again.
    public func share(_ snapshot: LifeSnapshot, to room: RoomID, origin: LifeShareOrigin = .manual) async throws(HaloError) -> LifeShareOutcome {
        let policy = try await policy()
        let decision = policy.manualDecision(snapshot.signal, in: room)
        guard decision == .allowed else { return .notAllowed(decision) }
        let payload = policy.applied(to: snapshot.payload)
        let fingerprint = LifeShareCodec.fingerprint(of: payload)
        let latest = try await store.latestRecord(room: room, snapshot: snapshot.id)
        let revision: Int
        switch LifeShareLedger.plan(fingerprint: fingerprint, latest: latest, origin: origin) {
        case .send(let next): revision = next
        case .alreadyShared: return .alreadyShared
        case .changedSinceAutomaticShare: return .changedSinceAutomaticShare
        }
        let sentAt = now()
        let outgoing = LifeSnapshot(id: snapshot.id, revision: revision, createdAt: sentAt, timeZoneID: snapshot.timeZoneID,
                                    day: snapshot.day, payload: payload)
        let content = try LifeShareCodec.encodeContent(outgoing)
        let record = LifeShareRecord(room: room, snapshotID: snapshot.id, revision: revision, fingerprint: fingerprint,
                                     sentAt: sentAt, origin: origin)
        guard try await store.reserve(record) else { return .alreadyShared }
        do {
            try await sender.send(content: content, to: room)
        } catch {
            try? await store.release(room: room, snapshot: snapshot.id, revision: revision)  // best-effort: if it stays, it counts as sent (no duplicate)
            throw error
        }
        try? await store.markQueued(room: room, snapshot: snapshot.id, revision: revision)  // best-effort: a reserved row already blocks repeats
        return .queued(revision: revision)
    }

    /// Shares a location with Halo's existing location message (LIFESHARE §3.4).
    public func shareLocation(_ location: OutgoingLocation, to room: RoomID) async throws(HaloError) {
        try location.validate()
        try await sender.sendLocation(location, to: room)
    }

    public func recentShares(limit: Int = 20) async -> [LifeShareRecord] {
        (try? await store.recentRecords(limit: limit)) ?? []  // best-effort: a read; the list is informational
    }

    // MARK: Automatic sharing

    /// One pass of automatic sharing (FR-A1…A6). Safe to call any time and often (app foreground, background refresh): it
    /// shares only what is due, only into opted-in chats, each snapshot once; a failure leaves it due for the next pass.
    public func runAutomaticSharing() async -> LifeAutomationReport {
        let moment = now()
        var report = LifeAutomationReport(ranAt: moment)
        guard let policy = try? await policy(), policy.automaticSharing,  // best-effort: no policy means nothing is opted in
              LifeSignal.allCases.contains(where: { !policy.automaticRooms(for: $0).isEmpty }),
              await health.access() == .requested
        else { return report }
        let zone = timeZone()
        var due: [LifeSnapshot] = []
        let today = await overview()
        due += Self.dueSnapshots(in: today, at: moment, zone: zone, since: policy.automaticSince)
        if let recap = recap(from: today), Self.isDaySummaryDue(day: today.day, at: moment, zone: zone) { due.append(recap) }
        // The evening may have passed without a run: yesterday's activity and recap are still sent until late morning.
        let yesterday = today.day.adding(days: -1)
        if Self.isDaySummaryDue(day: yesterday, at: moment, zone: zone), let since = policy.automaticSince,
           since <= yesterday.start(in: zone, plusHours: 24) {
            let previous = await Self.load(day: yesterday, at: yesterday.start(in: zone, plusHours: 24), zone: zone, health: health, policy: policy)
            if let activity = previous.activity { due.append(activity) }
            if let recap = recap(from: previous) { due.append(recap) }
        }
        for snapshot in due {
            for room in policy.automaticRooms(for: snapshot.signal) {
                do {
                    if case .queued = try await share(snapshot, to: room, origin: .automatic) { report.queued.append(snapshot.id) }
                } catch {
                    report.failures.append(.init(signal: snapshot.signal, room: room, error: error))
                }
            }
        }
        lastAutomation = report
        return report
    }

    /// Sleep once the night is over, workouts once they settled; only what happened after automatic sharing was turned on.
    static func dueSnapshots(in overview: LifeOverview, at moment: Date, zone: TimeZone, since: Date?) -> [LifeSnapshot] {
        guard let since else { return [] }
        var due: [LifeSnapshot] = []
        if let sleep = overview.sleep, case .sleep(let night) = sleep.payload,
           night.end >= since, moment.timeIntervalSince(night.end) >= sleepSettleTime { due.append(sleep) }
        if let activity = overview.activity, isDaySummaryDue(day: overview.day, at: moment, zone: zone),
           overview.day.start(in: zone, plusHours: 24) > since { due.append(activity) }
        for workout in overview.workouts {
            if case .workout(let value) = workout.payload, value.end >= since, moment.timeIntervalSince(value.end) >= workoutSettleTime {
                due.append(workout)
            }
        }
        return due
    }

    /// From 21:00 on the day until 12:00 the next day.
    static func isDaySummaryDue(day: LocalDay, at moment: Date, zone: TimeZone) -> Bool {
        moment >= day.start(in: zone, plusHours: daySummaryHour) && moment < day.start(in: zone, plusHours: 24 + daySummaryLateHour)
    }
}
