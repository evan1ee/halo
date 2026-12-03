import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing

/// LifeShare use cases (docs/features/LIFESHARE.md §8, §12): overview, policy, manual and automatic sharing, dedupe, retry.
@Suite("LifeShare coordinator")
struct LifeShareCoordinatorTests {
    static let zone = TimeZone(identifier: "Asia/Singapore")!  // swiftlint:disable:this force_unwrapping
    static let room = try! RoomID("!family:example.org")  // swiftlint:disable:this force_try
    static let other = try! RoomID("!work:example.org")  // swiftlint:disable:this force_try

    static func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!  // swiftlint:disable:this force_unwrapping
    }

    final class Clock: Sendable {
        private let value: Mutex<Date>
        init(_ date: Date) { value = Mutex(date) }
        var now: Date { value.withLock { $0 } }
        func set(_ date: Date) { value.withLock { $0 = date } }
    }

    struct Harness {
        let health = FakeHealthDataPort()
        let sender = FakeLifeShareSendPort()
        let store: FakeLifeShareStore
        let clock: Clock
        let coordinator: LifeShareCoordinator

        init(now: Date = LifeShareCoordinatorTests.at(3, 9), policy: LifeSharePolicy = .default) {
            store = FakeLifeShareStore(policy: policy)
            let clock = Clock(now)
            self.clock = clock
            coordinator = LifeShareCoordinator(health: health, sender: sender, store: store, now: { clock.now }, timeZone: { LifeShareCoordinatorTests.zone })
            health.set(sleep: [
                SleepSample(stage: .core, start: at(2, 23), end: at(3, 3), source: "watch"),
                SleepSample(stage: .deep, start: at(3, 3), end: at(3, 4), source: "watch"),
                SleepSample(stage: .rem, start: at(3, 4), end: at(3, 7), source: "watch"),
            ])
            health.set(activity: ActivitySummary(start: at(3, 0), end: at(3, 9), steps: 3_200))
            health.set(workouts: [WorkoutSummary(kind: .running, start: at(3, 6), end: at(3, 6, 40), durationSeconds: 2_400, averageHeartRate: 150)])
        }
    }

    static func decodedSnapshots(_ sender: FakeLifeShareSendPort) -> [LifeSnapshot] {
        sender.sent.compactMap { sent in
            guard let content = try? JSONSerialization.jsonObject(with: sent.content) as? [String: Any],
                  let msgtype = content["msgtype"] as? String,
                  case .snapshot(let snapshot) = LifeShareCodec.decode(msgtype: msgtype, content: content) else { return nil }
            return snapshot
        }
    }

    // MARK: Overview

    @Test("The overview reads each signal once and is reused until refreshed")
    func overviewCaches() async throws {
        let h = Harness()
        let overview = await h.coordinator.overview()
        #expect(overview.day.description == "2026-12-03")
        guard case .sleep(let night) = try #require(overview.sleep).payload else { Issue.record("sleep"); return }
        #expect(night.asleepMinutes == 8 * 60 && night.deepMinutes == 60)
        #expect(overview.activity != nil && overview.workouts.count == 1 && overview.failed.isEmpty)
        #expect(h.health.queryCount == 3)
        _ = await h.coordinator.overview()
        #expect(h.health.queryCount == 3)
        h.clock.set(Self.at(3, 9, 6))
        _ = await h.coordinator.overview()
        #expect(h.health.queryCount == 6)  // older than five minutes
        _ = await h.coordinator.overview(refresh: true)
        #expect(h.health.queryCount == 9)
    }

    @Test("Last night gets Halo's sleep score from one read covering the earlier nights' bedtimes (D164)")
    func sleepScore() async throws {
        let h = Harness()
        var samples: [SleepSample] = []
        for day in [27, 28, 29, 30] {  // four earlier nights in November-December, bedtime 23:00 (day 0 = 30 Nov)
            samples.append(SleepSample(stage: .asleep, start: Self.at(day - 29, 23), end: Self.at(day - 28, 6), source: "watch"))
        }
        samples += [
            SleepSample(stage: .core, start: Self.at(2, 23, 10), end: Self.at(3, 2), source: "watch"),
            SleepSample(stage: .awake, start: Self.at(3, 2), end: Self.at(3, 2, 15), source: "watch"),
            SleepSample(stage: .deep, start: Self.at(3, 2, 15), end: Self.at(3, 7), source: "watch"),
        ]
        h.health.set(sleep: samples)
        let overview = await h.coordinator.overview()
        guard case .sleep(let night) = try #require(overview.sleep).payload else { Issue.record("sleep"); return }
        let score = try #require(night.score)
        #expect(score.source == .halo && score.durationPoints == 50 && score.bedtimePoints == 30 && score.interruptionPoints == 19)
        #expect(h.health.queryCount == 3)  // still one sleep read
    }

    @Test("Without earlier nights there is no sleep score, only the night")
    func noSleepScoreWithoutHistory() async throws {
        let h = Harness()
        h.health.set(sleep: [
            SleepSample(stage: .core, start: Self.at(2, 23), end: Self.at(3, 2), source: "watch"),
            SleepSample(stage: .awake, start: Self.at(3, 2), end: Self.at(3, 2, 15), source: "watch"),
            SleepSample(stage: .core, start: Self.at(3, 2, 15), end: Self.at(3, 7), source: "watch"),
        ])
        guard case .sleep(let night) = try #require(await h.coordinator.overview().sleep).payload else { Issue.record("sleep"); return }
        #expect(night.score == nil)
    }

    @Test("A failed query is reported as a failure, not as no data")
    func overviewFailure() async {
        let h = Harness()
        h.health.fail([.sleep])
        let overview = await h.coordinator.overview()
        #expect(overview.sleep == nil && overview.failed == [.sleep] && overview.activity != nil)
    }

    @Test("A night still going on isn't offered")
    func ongoingNight() async {
        let h = Harness(now: Self.at(3, 5))
        h.health.set(sleep: [SleepSample(stage: .asleep, start: Self.at(2, 23), end: Self.at(3, 5), source: "watch")])
        let overview = await h.coordinator.overview()
        #expect(overview.sleep?.payload != nil)  // ended at the current instant: offered
        h.health.set(sleep: [SleepSample(stage: .asleep, start: Self.at(2, 23), end: Self.at(3, 8), source: "watch")])
        #expect(await h.coordinator.overview(refresh: true).sleep == nil)
    }

    @Test("The recap combines what exists and is absent when nothing does")
    func recap() async throws {
        let h = Harness()
        let snapshot = try #require(await h.coordinator.recap(from: h.coordinator.overview(), place: "  Singapore "))
        guard case .recap(let recap) = snapshot.payload else { Issue.record("recap"); return }
        #expect(recap.sleep != nil && recap.sleep?.segments.isEmpty == true && recap.activity?.steps == 3_200 && recap.workouts.count == 1)
        #expect(recap.place == "Singapore")
        #expect(snapshot.id.rawValue == "recap:2026-12-03")
        let empty = LifeOverview(day: snapshot.day, sleep: nil, activity: nil, workouts: [], failed: [], loadedAt: Self.at(3, 9))
        #expect(await h.coordinator.recap(from: empty) == nil)
    }

    // MARK: Manual sharing

    @Test("Sharing queues revision 1, refuses a repeat and sends changed data as revision 2")
    func manualShareRevisions() async throws {
        let h = Harness()
        let sleep = try #require(await h.coordinator.overview().sleep)
        #expect(try await h.coordinator.share(sleep, to: Self.room) == .queued(revision: 1))
        #expect(try await h.coordinator.share(sleep, to: Self.room) == .alreadyShared)
        #expect(try await h.coordinator.share(sleep, to: Self.other) == .queued(revision: 1))
        h.health.set(sleep: [SleepSample(stage: .asleep, start: Self.at(2, 23), end: Self.at(3, 7, 30), source: "watch")])
        let changed = try #require(await h.coordinator.overview(refresh: true).sleep)
        #expect(try await h.coordinator.share(changed, to: Self.room) == .queued(revision: 2))
        let sent = Self.decodedSnapshots(h.sender)
        #expect(sent.map(\.revision) == [1, 1, 2])
        #expect(Set(sent.map(\.id)) == [sleep.id])
        #expect(h.store.records.allSatisfy { $0.state == .queued })
    }

    @Test("A chat that stopped a signal, or a signal turned off, sends nothing")
    func manualShareRespectsPolicy() async throws {
        var policy = LifeSharePolicy.default
        policy.setRule(RoomLifeRule(blocked: [.sleep]), for: Self.room)
        policy.sharedSignals.remove(.workout)
        let h = Harness(policy: policy)
        let overview = await h.coordinator.overview()
        #expect(try await h.coordinator.share(try #require(overview.sleep), to: Self.room) == .notAllowed(.blockedInChat))
        #expect(try await h.coordinator.share(try #require(overview.workouts.first), to: Self.room) == .notAllowed(.signalOff))
        #expect(h.sender.sent.isEmpty && h.store.records.isEmpty)
    }

    @Test("Leave-out settings apply to what is sent")
    func leaveOutApplied() async throws {
        var policy = LifeSharePolicy.default
        policy.includesHeartRate = false
        let h = Harness(policy: policy)
        let workout = try #require(await h.coordinator.overview().workouts.first)
        _ = try await h.coordinator.share(workout, to: Self.room)
        guard case .workout(let sent) = try #require(Self.decodedSnapshots(h.sender).first).payload else { Issue.record("workout"); return }
        #expect(sent.averageHeartRate == nil)
    }

    @Test("A failed send leaves nothing recorded, so the retry sends once")
    func offlineRetry() async throws {
        let h = Harness()
        let sleep = try #require(await h.coordinator.overview().sleep)
        h.sender.failNext(.network(retryable: true))
        await #expect(throws: HaloError.network(retryable: true)) { try await h.coordinator.share(sleep, to: Self.room) }
        #expect(h.store.records.isEmpty)
        #expect(try await h.coordinator.share(sleep, to: Self.room) == .queued(revision: 1))
        #expect(h.sender.sent.count == 1)
    }

    @Test("Two shares of the same snapshot at once send it once")
    func concurrentShares() async throws {
        let h = Harness()
        let sleep = try #require(await h.coordinator.overview().sleep)
        async let first = h.coordinator.share(sleep, to: Self.room)
        async let second = h.coordinator.share(sleep, to: Self.room)
        let outcomes = try await [first, second]
        #expect(outcomes.filter { $0 == .queued(revision: 1) }.count == 1)
        #expect(h.sender.sent.count == 1)
    }

    @Test("Locations go through Halo's existing location message")
    func location() async throws {
        let h = Harness()
        try await h.coordinator.shareLocation(OutgoingLocation(latitude: 1.29, longitude: 103.85, isOwnLocation: true), to: Self.room)
        #expect(h.sender.locationCount == 1)
        await #expect(throws: HaloError.self) {
            try await h.coordinator.shareLocation(OutgoingLocation(latitude: 200, longitude: 0, isOwnLocation: true), to: Self.room)
        }
    }

    // MARK: Automatic sharing

    static func automaticPolicy(_ signals: Set<LifeSignal>) -> LifeSharePolicy {
        var policy = LifeSharePolicy.default
        policy.setRule(RoomLifeRule(automatic: signals), for: room)
        return policy
    }

    @Test("Nothing is shared automatically without the master switch")
    func automaticOff() async {
        let h = Harness(policy: Self.automaticPolicy([.sleep, .workout]))
        let report = await h.coordinator.runAutomaticSharing()
        #expect(report.queued.isEmpty && h.sender.sent.isEmpty)
    }

    @Test("Automatic sharing sends what happened after opting in, once")
    func automaticOnce() async throws {
        let h = Harness(now: Self.at(2, 20), policy: Self.automaticPolicy([.sleep, .workout, .activity]))
        var policy = try await h.coordinator.policy()
        policy.automaticSharing = true
        try await h.coordinator.update(policy)
        #expect(try await h.coordinator.policy().automaticSince == Self.at(2, 20))

        h.clock.set(Self.at(3, 9))
        let morning = await h.coordinator.runAutomaticSharing()
        #expect(Set(morning.queued.map(\.rawValue)) == ["sleep:2026-12-03", "workout:2026-12-02T22:00:00Z"])  // activity waits for 21:00
        #expect(await h.coordinator.runAutomaticSharing().queued.isEmpty)
        #expect(h.sender.sent.count == 2)

        h.clock.set(Self.at(3, 21, 10))
        let evening = await h.coordinator.runAutomaticSharing()
        #expect(evening.queued.map(\.rawValue) == ["activity:2026-12-03"])
        #expect(h.store.records.allSatisfy { $0.origin == .automatic })
    }

    @Test("Automatic sharing never reaches back before it was turned on")
    func automaticNotRetroactive() async throws {
        let h = Harness(now: Self.at(3, 9), policy: Self.automaticPolicy([.sleep, .workout]))
        var policy = try await h.coordinator.policy()
        policy.automaticSharing = true
        try await h.coordinator.update(policy)
        #expect(await h.coordinator.runAutomaticSharing().queued.isEmpty)
    }

    @Test("A failed automatic send is reported and sent on the next run")
    func automaticRetry() async throws {
        let h = Harness(now: Self.at(2, 20), policy: Self.automaticPolicy([.sleep]))
        var policy = try await h.coordinator.policy()
        policy.automaticSharing = true
        try await h.coordinator.update(policy)
        h.clock.set(Self.at(3, 9))
        h.sender.failNext(.network(retryable: true))
        let failed = await h.coordinator.runAutomaticSharing()
        #expect(failed.failures.map(\.signal) == [.sleep] && failed.queued.isEmpty)
        #expect(await h.coordinator.lastAutomation == failed)
        let retried = await h.coordinator.runAutomaticSharing()
        #expect(retried.queued.map(\.rawValue) == ["sleep:2026-12-03"] && retried.failures.isEmpty)
    }

    @Test("A changed snapshot isn't re-sent automatically after a manual share")
    func automaticDoesNotRevise() async throws {
        let h = Harness(now: Self.at(2, 20), policy: Self.automaticPolicy([.sleep]))
        var policy = try await h.coordinator.policy()
        policy.automaticSharing = true
        try await h.coordinator.update(policy)
        h.clock.set(Self.at(3, 9))
        _ = await h.coordinator.runAutomaticSharing()
        h.health.set(sleep: [SleepSample(stage: .asleep, start: Self.at(2, 23), end: Self.at(3, 7, 30), source: "watch")])
        await h.coordinator.invalidate()
        #expect(await h.coordinator.runAutomaticSharing().queued.isEmpty)
        #expect(h.sender.sent.count == 1)
    }

    @Test("Yesterday's day summary is still sent the next morning if the evening run never came")
    func lateDaySummary() async throws {
        let h = Harness(now: Self.at(2, 8), policy: Self.automaticPolicy([.activity]))
        var policy = try await h.coordinator.policy()
        policy.automaticSharing = true
        try await h.coordinator.update(policy)
        h.health.set(activity: ActivitySummary(start: Self.at(2, 0), end: Self.at(3, 0), steps: 10_000))
        h.clock.set(Self.at(3, 7))
        let report = await h.coordinator.runAutomaticSharing()
        #expect(report.queued.map(\.rawValue) == ["activity:2026-12-02"])
    }

    @Test("Automatic sharing waits until Health is connected")
    func automaticNeedsHealth() async throws {
        let h = Harness(now: Self.at(2, 20), policy: Self.automaticPolicy([.sleep]))
        h.health.set(access: .notRequested)
        var policy = try await h.coordinator.policy()
        policy.automaticSharing = true
        try await h.coordinator.update(policy)
        h.clock.set(Self.at(3, 9))
        #expect(await h.coordinator.runAutomaticSharing().queued.isEmpty)
        try await h.coordinator.connectHealth()
        #expect(h.health.requestCount == 1)
        #expect(await h.coordinator.runAutomaticSharing().queued.count == 1)
    }
}
