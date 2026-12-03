import Foundation
import HaloDomain
import Testing

/// Halo's sleep score (D164, docs/lifeshare/PROTOCOL.md §4).
@Suite("Sleep score")
struct SleepScoreTests {
    typealias T = LifeShareTests
    static let zone = LifeShareTests.singapore

    static func sleep(_ snapshot: LifeSnapshot = T.sleepSnapshot()) -> SleepSummary {
        guard case .sleep(let sleep) = snapshot.payload else { preconditionFailure("not sleep") }
        return sleep
    }

    /// Bedtimes on the evenings before 2 Dec at the given local times.
    static func earlier(_ times: [(hour: Int, minute: Int)]) -> [Date] {
        times.enumerated().map { index, time in
            T.sg(1 - index + (time.hour < 12 ? 1 : 0), time.hour, time.minute)  // Calendar rolls day 0 back into November
        }
    }

    @Test("A full, regular night: 50 + 30 + 18 (one 20-minute wake-up costs only the minutes beyond ten)")
    func fullNight() throws {
        let score = try #require(SleepScoreCalculator.score(night: Self.sleep(), earlierBedtimes: Self.earlier([(23, 0), (23, 30), (23, 15)]),
                                                            timeZone: Self.zone))
        #expect(score.source == .halo)
        #expect(score.durationPoints == 50 && score.bedtimePoints == 30 && score.interruptionPoints == 18)
        #expect(score.value == 98)
    }

    @Test("Usual bedtime averages around the clock: 23:40, 00:20 and 00:00 mean midnight, so 23:15 is 45 minutes off")
    func bedtimeAcrossMidnight() throws {
        let score = try #require(SleepScoreCalculator.score(night: Self.sleep(), earlierBedtimes: Self.earlier([(23, 40), (0, 20), (0, 0)]),
                                                            timeZone: Self.zone))
        #expect(score.bedtimePoints == 26)  // 30 × (150 − 45) / 120, rounded
    }

    @Test("Short nights earn proportionally less; many wake-ups cost points; nothing goes below zero")
    func shortAndBroken() throws {
        let start = T.sg(2, 23, 0)
        var segments: [SleepSegment] = []
        var cursor = start
        for _ in 0..<5 {  // five 30-minute stretches of sleep, each followed by six minutes awake
            let asleepEnd = cursor.addingTimeInterval(30 * 60)
            segments.append(SleepSegment(stage: .core, start: cursor, end: asleepEnd))
            cursor = asleepEnd.addingTimeInterval(6 * 60)
            segments.append(SleepSegment(stage: .awake, start: asleepEnd, end: cursor))
        }
        let last = cursor.addingTimeInterval(60 * 60)
        segments.append(SleepSegment(stage: .core, start: cursor, end: last))
        let night = SleepSummary(start: start, end: last, asleepMinutes: 210, awakeMinutes: 30, segments: segments)
        let score = try #require(SleepScoreCalculator.score(night: night, earlierBedtimes: Self.earlier([(23, 0), (23, 0), (23, 0)]),
                                                            timeZone: Self.zone))
        #expect(score.durationPoints == 25)  // 210 of 420 minutes
        #expect(score.interruptionPoints == 10)  // 20 − 2 × (5 − 2) − (30 − 10) / 5
        let far = try #require(SleepScoreCalculator.score(night: night, earlierBedtimes: Self.earlier([(19, 0), (19, 0), (19, 0)]),
                                                          timeZone: Self.zone))
        #expect(far.bedtimePoints == 0)
    }

    @Test("No score without enough earlier nights or without recorded awake periods — never an estimate")
    func noScoreWithoutData() {
        #expect(SleepScoreCalculator.score(night: Self.sleep(), earlierBedtimes: Self.earlier([(23, 0), (23, 0)]), timeZone: Self.zone) == nil)
        let noAwake = SleepSummary(start: T.sg(2, 23), end: T.sg(3, 7), asleepMinutes: 420)
        #expect(SleepScoreCalculator.score(night: noAwake, earlierBedtimes: Self.earlier([(23, 0), (23, 0), (23, 0)]), timeZone: Self.zone) == nil)
        let flat = Self.sleep(T.sleepSnapshot(stages: false))
        #expect(SleepScoreCalculator.score(night: flat, earlierBedtimes: Self.earlier([(23, 0), (23, 0), (23, 0)]), timeZone: Self.zone) == nil)
    }

    @Test("Scores are validated: parts within their ranges, Apple's within 0…100")
    func validation() {
        #expect(SleepScore(durationPoints: 51, bedtimePoints: 0, interruptionPoints: 0) == nil)
        #expect(SleepScore(durationPoints: 0, bedtimePoints: 31, interruptionPoints: 0) == nil)
        #expect(SleepScore(durationPoints: 0, bedtimePoints: 0, interruptionPoints: -1) == nil)
        #expect(SleepScore(appleHealth: 101) == nil && SleepScore(appleHealth: -1) == nil)
        #expect(SleepScore(appleHealth: 84)?.source == .appleHealth && SleepScore(appleHealth: 84)?.durationPoints == nil)
    }

    static func scored(_ score: SleepScore?) -> LifeSnapshot {
        let snapshot = T.sleepSnapshot()
        return LifeSnapshot(id: snapshot.id, createdAt: snapshot.createdAt, timeZoneID: snapshot.timeZoneID, day: snapshot.day,
                            payload: .sleep(Self.sleep(snapshot).with(score: score)))
    }

    @Test("The score crosses the wire with its source and parts, and the body says whose it is")
    func wire() throws {
        for score in [SleepScore(durationPoints: 50, bedtimePoints: 30, interruptionPoints: 18), SleepScore(appleHealth: 84)] {
            let snapshot = Self.scored(score)
            guard case .snapshot(let decoded) = T.decode(try T.content(snapshot)) else { Issue.record("not decoded"); return }
            #expect(decoded == snapshot)
        }
        #expect(LifeFallbackText.body(for: Self.scored(SleepScore(appleHealth: 84))).contains(" · sleep score 84 (Apple Health)"))
        #expect(LifeFallbackText.body(for: Self.scored(SleepScore(durationPoints: 50, bedtimePoints: 30, interruptionPoints: 18)))
            .contains(" · sleep score 98 (Halo)"))
        let object = try #require((try T.content(Self.scored(nil)))[LifeShareCodec.contentKey] as? [String: Any])
        #expect((object["sleep"] as? [String: Any])?["score"] == nil)  // optional: absent when there is none
    }

    @Test("A score that doesn't add up, or Apple's with parts, makes the payload invalid")
    func invalidOnTheWire() throws {
        let valid = try T.content(Self.scored(SleepScore(durationPoints: 50, bedtimePoints: 30, interruptionPoints: 18)))
        func withScore(_ score: [String: Any]) -> [String: Any] {
            var content = valid
            var object = content[LifeShareCodec.contentKey] as! [String: Any]  // swiftlint:disable:this force_cast
            var sleep = object["sleep"] as! [String: Any]  // swiftlint:disable:this force_cast
            sleep["score"] = score
            object["sleep"] = sleep
            content[LifeShareCodec.contentKey] = object
            return content
        }
        #expect(T.decode(withScore(["value": 99, "source": "halo", "duration_pts": 50, "bedtime_pts": 30, "interruptions_pts": 18])) == .invalid)
        #expect(T.decode(withScore(["value": 84, "source": "apple_health", "duration_pts": 50])) == .invalid)
        #expect(T.decode(withScore(["value": 140, "source": "apple_health"])) == .invalid)
        #expect(T.decode(withScore(["value": 84, "source": "oura"])) == .invalid)
    }
}
