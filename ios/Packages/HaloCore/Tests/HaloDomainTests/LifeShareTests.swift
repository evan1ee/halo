import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// LifeShare domain (docs/features/LIFESHARE.md, docs/lifeshare/PROTOCOL.md, ADR-0029).
@Suite("LifeShare domain")
struct LifeShareTests {
    static let singapore = TimeZone(identifier: "Asia/Singapore")!  // swiftlint:disable:this force_unwrapping
    static let newYork = TimeZone(identifier: "America/New_York")!  // swiftlint:disable:this force_unwrapping
    static let room = try! RoomID("!room:example.org")  // swiftlint:disable:this force_try
    static let other = try! RoomID("!other:example.org")  // swiftlint:disable:this force_try

    /// `2026-12-03T07:05:00+08:00`-style local times in Singapore.
    static func sg(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 12) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = singapore
        return calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!  // swiftlint:disable:this force_unwrapping
    }

    static let day = LocalDay(year: 2026, month: 12, day: 3)!  // swiftlint:disable:this force_unwrapping

    static func sleepSnapshot(stages: Bool = true) -> LifeSnapshot {
        let start = sg(2, 23, 15), end = sg(3, 7, 5)
        let segments = stages ? [
            SleepSegment(stage: .core, start: start, end: sg(3, 0, 30)),
            SleepSegment(stage: .deep, start: sg(3, 0, 30), end: sg(3, 2, 5)),
            SleepSegment(stage: .rem, start: sg(3, 2, 5), end: sg(3, 3, 53)),
            SleepSegment(stage: .awake, start: sg(3, 3, 53), end: sg(3, 4, 13)),
            SleepSegment(stage: .core, start: sg(3, 4, 13), end: end),
        ] : []
        let sleep = SleepSummary(start: start, end: end, asleepMinutes: 450, awakeMinutes: 20, deepMinutes: 95, remMinutes: 108,
                                 coreMinutes: 247, segments: segments)
        return LifeSnapshot(id: .day(.sleep, day), createdAt: sg(3, 8), timeZoneID: "Asia/Singapore", day: day, payload: .sleep(sleep))
    }

    static func content(_ snapshot: LifeSnapshot) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: LifeShareCodec.encodeContent(snapshot)) as? [String: Any])
    }

    static func decode(_ content: [String: Any]) -> LifeShareCodec.Decoded? {
        let event: [String: Any] = ["type": "m.room.message", "event_id": "$e", "content": content]
        return LifeShareCodec.decode(event: try! JSONSerialization.data(withJSONObject: event))  // swiftlint:disable:this force_try
    }

    // MARK: Protocol

    @Test("Every signal survives a round trip through the wire format")
    func roundTrip() throws {
        let workout = WorkoutSummary(kind: .running, start: Self.sg(3, 6, 30), end: Self.sg(3, 7, 15), durationSeconds: 2_520,
                                     distanceMeters: 7_100, activeKilocalories: 512, averageHeartRate: 152)
        let activity = ActivitySummary(start: Self.sg(3, 0), end: Self.sg(3, 21), steps: 8_432, distanceMeters: 6_200,
                                       activeKilocalories: 420, exerciseMinutes: 35, standHours: 9,
                                       goals: ActivityGoals(activeKilocalories: 500, exerciseMinutes: 30, standHours: 12))
        let snapshots = [
            Self.sleepSnapshot(),
            LifeSnapshot(id: .day(.activity, Self.day), createdAt: Self.sg(3, 21), timeZoneID: "Asia/Singapore", day: Self.day, payload: .activity(activity)),
            LifeSnapshot(id: .workout(startingAt: workout.start), revision: 2, createdAt: Self.sg(3, 8), timeZoneID: "Asia/Singapore", day: Self.day, payload: .workout(workout)),
            LifeSnapshot(id: .day(.recap, Self.day), createdAt: Self.sg(3, 21), timeZoneID: "Asia/Singapore", day: Self.day,
                         payload: .recap(DailyRecap(sleep: { if case .sleep(let s) = Self.sleepSnapshot().payload { s } else { nil } }(),
                                                    activity: activity, workouts: [workout], place: "Singapore"))),
        ]
        for snapshot in snapshots {
            let content = try Self.content(snapshot)
            #expect(content["msgtype"] as? String == "one.mbm.halo.life.\(snapshot.signal.rawValue)")
            #expect((content["m.mentions"] as? [String: Any])?.isEmpty == true)
            guard case .snapshot(let decoded) = Self.decode(content) else { Issue.record("not decoded: \(snapshot.signal)"); continue }
            #expect(decoded == snapshot)
        }
    }

    @Test("The body is a complete English line in the sender's time zone")
    func fallbackBodies() throws {
        #expect(LifeFallbackText.body(for: Self.sleepSnapshot()) == "😴 Slept 7h 30m · 23:15–07:05 (deep 1h 35m, REM 1h 48m, core 4h 7m)")
        let activity = ActivitySummary(start: Self.sg(3, 0), end: Self.sg(3, 21), steps: 12_345, distanceMeters: 6_249)
        let snapshot = LifeSnapshot(id: .day(.activity, Self.day), createdAt: Self.sg(3, 21), timeZoneID: "Asia/Singapore", day: Self.day,
                                    payload: .activity(activity))
        #expect(LifeFallbackText.body(for: snapshot) == "🏃 Activity on Thu 3 Dec · 12,345 steps · 6.2 km")
        let workout = WorkoutSummary(kind: .yoga, start: Self.sg(3, 6), end: Self.sg(3, 7), durationSeconds: 3_600)
        #expect(LifeFallbackText.workoutLine(workout) == "Yoga · 1h")
    }

    @Test("Missing figures are absent on the wire, never zero")
    func missingFieldsStayAbsent() throws {
        let sleep = SleepSummary(start: Self.sg(2, 23), end: Self.sg(3, 7), asleepMinutes: 420)
        let snapshot = LifeSnapshot(id: .day(.sleep, Self.day), createdAt: Self.sg(3, 8), timeZoneID: "Asia/Singapore", day: Self.day, payload: .sleep(sleep))
        let object = try #require((try Self.content(snapshot))[LifeShareCodec.contentKey] as? [String: Any])
        let body = try #require(object["sleep"] as? [String: Any])
        #expect(Set(body.keys) == ["start", "end", "asleep_min"])
        guard case .snapshot(let decoded) = Self.decode(try Self.content(snapshot)), case .sleep(let read) = decoded.payload else {
            Issue.record("not decoded"); return
        }
        #expect(read.deepMinutes == nil && read.remMinutes == nil && !read.hasStages && read.segments.isEmpty)
    }

    @Test("Invalid payloads fall back to the body; newer versions ask for a newer Halo")
    func validation() throws {
        let valid = try Self.content(Self.sleepSnapshot())
        func mutate(_ change: (inout [String: Any]) -> Void) -> [String: Any] {
            var content = valid
            var object = content[LifeShareCodec.contentKey] as! [String: Any]  // swiftlint:disable:this force_cast
            change(&object)
            content[LifeShareCodec.contentKey] = object
            return content
        }
        func mutateSleep(_ change: @escaping (inout [String: Any]) -> Void) -> [String: Any] {
            mutate { object in
                var sleep = object["sleep"] as! [String: Any]  // swiftlint:disable:this force_cast
                change(&sleep)
                object["sleep"] = sleep
            }
        }
        #expect(Self.decode(mutate { $0["v"] = 2 }) == .newerVersion)
        #expect(Self.decode(mutate { $0["v"] = 0 }) == .invalid)
        #expect(Self.decode(mutate { $0["snapshot_id"] = "activity:2026-12-03" }) == .invalid)  // signal mismatch
        #expect(Self.decode(mutate { $0["revision"] = 0 }) == .invalid)
        #expect(Self.decode(mutate { $0["created_at"] = "yesterday" }) == .invalid)
        #expect(Self.decode(mutate { $0["day"] = "2026-13-01" }) == .invalid)
        #expect(Self.decode(mutate { $0.removeValue(forKey: "sleep") }) == .invalid)
        #expect(Self.decode(mutateSleep { $0["asleep_min"] = -5 }) == .invalid)
        #expect(Self.decode(mutateSleep { $0["deep_min"] = 400 }) == .invalid)  // stages exceed time asleep
        #expect(Self.decode(mutateSleep { $0["deep_min"] = "95" }) == .invalid)
        #expect(Self.decode(mutateSleep { $0["end"] = $0["start"] }) == .invalid)
        #expect(Self.decode(mutateSleep { $0["stages"] = [["stage": "deep", "offset_min": 10, "duration_min": 20], ["stage": "rem", "offset_min": 5, "duration_min": 5]] }) == .invalid)
        // Unknown fields are ignored (forward compatibility, PROTOCOL §5).
        guard case .snapshot = Self.decode(mutate { $0["future"] = ["x": 1] }) else { Issue.record("unknown field rejected"); return }
        guard case .snapshot = Self.decode(mutateSleep { $0["future_min"] = 3 }) else { Issue.record("unknown field rejected"); return }
    }

    @Test("Unknown msgtypes and other events are not LifeShare messages")
    func unknownTypes() throws {
        var content = try Self.content(Self.sleepSnapshot())
        content["msgtype"] = "one.mbm.halo.life.mood"
        #expect(Self.decode(content) == .invalid)
        content["msgtype"] = "m.text"
        #expect(Self.decode(content) == nil)
        let notMessage = try JSONSerialization.data(withJSONObject: ["type": "m.reaction", "content": [:] as [String: Any]])
        #expect(LifeShareCodec.decode(event: notMessage) == nil)
        #expect(LifeShareCodec.decode(event: Data("not json".utf8)) == nil)
    }

    @Test("An edit is never a snapshot, even one carrying a valid snapshot object (snapshots are immutable, PROTOCOL §6)")
    func editsAreNotSnapshots() throws {
        var content = try Self.content(Self.sleepSnapshot())
        guard case .snapshot = Self.decode(content) else { Issue.record("the original must decode"); return }
        content["m.relates_to"] = ["rel_type": "m.replace", "event_id": "$original"]
        content["m.new_content"] = try Self.content(Self.sleepSnapshot())
        #expect(Self.decode(content) == .invalid)
        content["m.relates_to"] = ["rel_type": "m.reference", "event_id": "$other"]
        guard case .snapshot = Self.decode(content) else { Issue.record("other relations still decode"); return }
    }

    @Test("An unknown workout type reads as a generic workout")
    func unknownWorkoutType() throws {
        let workout = WorkoutSummary(kind: .cycling, start: Self.sg(3, 6), end: Self.sg(3, 7), durationSeconds: 3_000, distanceMeters: 20_000)
        let snapshot = LifeSnapshot(id: .workout(startingAt: workout.start), createdAt: Self.sg(3, 8), timeZoneID: "Asia/Singapore", day: Self.day, payload: .workout(workout))
        var content = try Self.content(snapshot)
        var object = try #require(content[LifeShareCodec.contentKey] as? [String: Any])
        var body = try #require(object["workout"] as? [String: Any])
        body["type"] = "underwater_hockey"
        object["workout"] = body
        content[LifeShareCodec.contentKey] = object
        guard case .snapshot(let decoded) = Self.decode(content), case .workout(let read) = decoded.payload else { Issue.record("not decoded"); return }
        #expect(read.kind == .other)
    }

    @Test("Oversized content is refused when sending")
    func sizeLimit() throws {
        let recap = DailyRecap(sleep: nil, activity: nil, workouts: [], place: String(repeating: "x", count: 500))
        #expect(recap.place?.count == LifeShareCodec.maximumPlaceLength)
        #expect(recap.isEmpty)
    }

    @Test("Fingerprints ignore when and which revision, and change with the data")
    func fingerprints() {
        let snapshot = Self.sleepSnapshot()
        #expect(LifeShareCodec.fingerprint(of: snapshot.payload) == LifeShareCodec.fingerprint(of: snapshot.with(revision: 3, createdAt: Self.sg(4, 1)).payload))
        #expect(LifeShareCodec.fingerprint(of: snapshot.payload) != LifeShareCodec.fingerprint(of: Self.sleepSnapshot(stages: false).payload))
        #expect(LifeShareCodec.fingerprint(of: snapshot.payload).count == 16)
    }

    // MARK: Days and IDs

    @Test("Local days follow the sender's time zone, across midnight and daylight saving")
    func localDays() {
        let instant = Self.sg(3, 7)  // 2026-12-02T23:00Z
        #expect(LocalDay(instant, in: Self.singapore).description == "2026-12-03")
        #expect(LocalDay(instant, in: Self.newYork).description == "2026-12-02")
        #expect(LocalDay(string: "2026-02-30") != nil)  // shape only; calendar maths normalises
        #expect(LocalDay(string: "26-12-03") == nil)
        // The night before a spring-forward Sunday is an hour shorter: the window is still 18:00 → 18:00 local.
        let dst = LocalDay(year: 2026, month: 3, day: 8)!  // swiftlint:disable:this force_unwrapping
        #expect(SleepNormalizer.window(endingOn: dst, in: Self.newYork).duration == 23 * 3_600)
        #expect(LocalDay(year: 2026, month: 12, day: 31)!.adding(days: 1).description == "2027-01-01")  // swiftlint:disable:this force_unwrapping
    }

    @Test("Snapshot IDs are deterministic and validated")
    func snapshotIDs() {
        #expect(LifeSnapshotID.day(.sleep, Self.day).rawValue == "sleep:2026-12-03")
        #expect(LifeSnapshotID.workout(startingAt: Self.sg(3, 6, 30)).rawValue == "workout:2026-12-02T22:30:00Z")
        #expect(LifeSnapshotID(rawValue: "mood:2026-12-03") == nil)
        #expect(LifeSnapshotID(rawValue: "sleep:has space") == nil)
        #expect(LifeSnapshotID(rawValue: "sleep:2026-12-03")?.signal == .sleep)
    }

    // MARK: Normalising

    static func sample(_ stage: SleepStage, _ from: Date, _ to: Date, _ source: String = "watch") -> SleepSample {
        SleepSample(stage: stage, start: from, end: to, source: source)
    }

    @Test("Two sources recording the same night are not added up")
    func sleepSourcesNotDoubleCounted() throws {
        let window = SleepNormalizer.window(endingOn: Self.day, in: Self.singapore)
        let samples = [
            Self.sample(.core, Self.sg(2, 23), Self.sg(3, 1)), Self.sample(.deep, Self.sg(3, 1), Self.sg(3, 2)),
            Self.sample(.rem, Self.sg(3, 2), Self.sg(3, 3)), Self.sample(.core, Self.sg(3, 3), Self.sg(3, 7)),
            Self.sample(.inBed, Self.sg(2, 22, 30), Self.sg(3, 7, 30), "phone"),
            Self.sample(.asleep, Self.sg(2, 23, 10), Self.sg(3, 6, 50), "phone"),
        ]
        let night = try #require(SleepNormalizer.summarize(samples, in: window))
        #expect(night.asleepMinutes == 8 * 60)
        #expect(night.deepMinutes == 60 && night.remMinutes == 60 && night.coreMinutes == 360)
        #expect(night.start == Self.sg(2, 23) && night.end == Self.sg(3, 7))
        #expect(night.inBedMinutes == nil)  // the watch didn't record in-bed time; the phone's isn't borrowed
        #expect(night.segments.map(\.stage) == [.core, .deep, .rem, .core])
    }

    @Test("Overlapping samples of one source follow stage precedence")
    func sleepOverlapPrecedence() throws {
        let window = SleepNormalizer.window(endingOn: Self.day, in: Self.singapore)
        let samples = [
            Self.sample(.inBed, Self.sg(2, 22), Self.sg(3, 7)),
            Self.sample(.asleep, Self.sg(2, 23), Self.sg(3, 6)),
            Self.sample(.awake, Self.sg(3, 2), Self.sg(3, 2, 30)),
        ]
        let night = try #require(SleepNormalizer.summarize(samples, in: window))
        #expect(night.asleepMinutes == 6 * 60 + 30)
        #expect(night.awakeMinutes == 30)
        #expect(night.unspecifiedMinutes == 6 * 60 + 30)
        #expect(!night.hasStages && night.deepMinutes == nil)
        #expect(night.start == Self.sg(2, 22) && night.end == Self.sg(3, 6))  // trailing in-bed time trimmed
        #expect(night.inBedMinutes == 8 * 60)
    }

    @Test("A nap and stray samples don't join the night; in-bed alone isn't sleep")
    func sleepSessions() throws {
        let window = SleepNormalizer.window(endingOn: Self.day, in: Self.singapore)
        let samples = [
            Self.sample(.asleep, Self.sg(2, 18, 30), Self.sg(2, 19)),  // evening nap
            Self.sample(.asleep, Self.sg(2, 23, 30), Self.sg(3, 6, 30)),
            Self.sample(.asleep, Self.sg(3, 14), Self.sg(3, 14, 20)),  // afternoon nap
        ]
        let night = try #require(SleepNormalizer.summarize(samples, in: window))
        #expect(night.asleepMinutes == 7 * 60)
        #expect(SleepNormalizer.summarize([Self.sample(.inBed, Self.sg(2, 23), Self.sg(3, 7))], in: window) == nil)
        #expect(SleepNormalizer.summarize([], in: window) == nil)
    }

    @Test("Samples are clipped to the night's window")
    func sleepWindowClipping() throws {
        let window = SleepNormalizer.window(endingOn: Self.day, in: Self.singapore)
        let night = try #require(SleepNormalizer.summarize([Self.sample(.asleep, Self.sg(2, 17), Self.sg(2, 19))], in: window))
        #expect(night.start == Self.sg(2, 18) && night.asleepMinutes == 60)
    }

    @Test("Implausible activity figures are dropped, not clamped")
    func activityNormalising() throws {
        let summary = try #require(ActivityNormalizer.summary(
            start: Self.sg(3, 0), end: Self.sg(3, 12), steps: 8_431.6, distanceMeters: 6_200.4, activeKilocalories: -3,
            exerciseMinutes: .nan, standHours: 30, moveGoal: 0, exerciseGoal: 30, standGoal: nil))
        #expect(summary.steps == 8_432 && summary.distanceMeters == 6_200)
        #expect(summary.activeKilocalories == nil && summary.exerciseMinutes == nil && summary.standHours == nil)
        #expect(summary.goals == ActivityGoals(exerciseMinutes: 30))
        #expect(summary.moveProgress == nil)
        #expect(ActivityNormalizer.summary(start: Self.sg(3, 0), end: Self.sg(3, 1), steps: nil, distanceMeters: nil,
                                          activeKilocalories: nil, exerciseMinutes: nil, standHours: nil) == nil)
    }

    @Test("Workouts keep pause-free duration within their span")
    func workoutNormalising() throws {
        let workout = try #require(WorkoutNormalizer.summary(kind: .running, start: Self.sg(3, 6), end: Self.sg(3, 7), duration: 5_000,
                                                            distanceMeters: 0, activeKilocalories: 400.4, averageHeartRate: 300))
        #expect(workout.durationSeconds == 3_600 && workout.distanceMeters == nil && workout.activeKilocalories == 400 && workout.averageHeartRate == nil)
        #expect(WorkoutNormalizer.summary(kind: .yoga, start: Self.sg(3, 7), end: Self.sg(3, 6), duration: 10, distanceMeters: nil,
                                          activeKilocalories: nil, averageHeartRate: nil) == nil)
    }

    // MARK: Policy and ledger

    @Test("Sharing needs the signal on and the chat not stopped; automatic needs every opt-in")
    func policyDecisions() {
        var policy = LifeSharePolicy.default
        #expect(policy.manualDecision(.sleep, in: Self.room) == .allowed)
        #expect(policy.automaticRooms(for: .sleep).isEmpty)
        var rule = RoomLifeRule(automatic: [.sleep, .workout])
        policy.setRule(rule, for: Self.room)
        #expect(policy.automaticRooms(for: .sleep).isEmpty)  // master switch still off
        policy.automaticSharing = true
        #expect(policy.automaticRooms(for: .sleep) == [Self.room])
        #expect(policy.automaticRooms(for: .activity).isEmpty)
        rule.block(.sleep)
        policy.setRule(rule, for: Self.room)
        #expect(policy.manualDecision(.sleep, in: Self.room) == .blockedInChat)
        #expect(policy.automaticRooms(for: .sleep).isEmpty)
        #expect(policy.manualDecision(.sleep, in: Self.other) == .allowed)
        policy.sharedSignals.remove(.workout)
        #expect(policy.manualDecision(.workout, in: Self.other) == .signalOff)
        #expect(policy.automaticRooms(for: .workout).isEmpty)
        policy.setRule(RoomLifeRule(), for: Self.room)
        #expect(policy.configuredRooms.isEmpty)
    }

    @Test("The policy leaves out stages and heart rate when asked")
    func policyLeavesOut() {
        var policy = LifeSharePolicy.default
        policy.includesSleepStages = false
        policy.includesHeartRate = false
        guard case .sleep(let sleep) = policy.applied(to: Self.sleepSnapshot().payload) else { Issue.record("payload"); return }
        #expect(sleep.segments.isEmpty && sleep.deepMinutes == 95)
        let workout = WorkoutSummary(kind: .running, start: Self.sg(3, 6), end: Self.sg(3, 7), durationSeconds: 3_000, averageHeartRate: 150)
        guard case .workout(let read) = policy.applied(to: .workout(workout)) else { Issue.record("payload"); return }
        #expect(read.averageHeartRate == nil)
    }

    @Test("Policy survives encoding")
    func policyCoding() throws {
        var policy = LifeSharePolicy(automaticSharing: true)
        policy.automaticSince = Date(timeIntervalSince1970: 1_000)
        policy.setRule(RoomLifeRule(blocked: [.recap], automatic: [.sleep]), for: Self.room)
        let decoded = try JSONDecoder().decode(LifeSharePolicy.self, from: JSONEncoder().encode(policy))
        #expect(decoded == policy)
    }

    @Test("The ledger sends once, revises manual changes and never auto-revises")
    func ledgerPlans() {
        #expect(LifeShareLedger.plan(fingerprint: "a", latest: nil, origin: .automatic) == .send(revision: 1))
        let record = LifeShareRecord(room: Self.room, snapshotID: .day(.sleep, Self.day), revision: 2, fingerprint: "a",
                                     sentAt: Self.sg(3, 8), origin: .manual)
        #expect(LifeShareLedger.plan(fingerprint: "a", latest: record, origin: .manual) == .alreadyShared(record))
        #expect(LifeShareLedger.plan(fingerprint: "b", latest: record, origin: .manual) == .send(revision: 3))
        #expect(LifeShareLedger.plan(fingerprint: "b", latest: record, origin: .automatic) == .changedSinceAutomaticShare(record))
    }

    @Test("Receivers find the newest revision per sender and snapshot")
    func revisionIndex() {
        let first = Self.sleepSnapshot(), second = first.with(revision: 2)
        let latest = LifeRevisionIndex.latest([("@a:x", first), ("@a:x", second), ("@b:x", first)])
        #expect(latest[.init(sender: "@a:x", snapshotID: first.id)] == 2)
        #expect(latest[.init(sender: "@b:x", snapshotID: first.id)] == 1)
    }
}
