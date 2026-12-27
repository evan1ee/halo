import Foundation
import HaloDomain
import Testing

@Suite("Live location domain models and throttling policy")
struct LiveLocationTests {
    @Test("duration values convert accurately to milliseconds and seconds")
    func durations() {
        #expect(LiveLocationDuration.fifteenMinutes.durationMillis == 900_000)
        #expect(LiveLocationDuration.oneHour.durationMillis == 3_600_000)
        #expect(LiveLocationDuration.eightHours.durationMillis == 28_800_000)
        #expect(LiveLocationDuration.oneHour.durationSeconds == 3_600)
    }

    @Test("isActive respects both isLive flag and timeout expiry")
    func activeState() {
        let start = Date(timeIntervalSince1970: 1_000)
        let details = LiveLocationDetails(isLive: true, startedAt: start, timeoutMillis: 900_000)
        #expect(details.isActive(at: start))
        #expect(details.isActive(at: start.addingTimeInterval(899)))
        #expect(!details.isActive(at: start.addingTimeInterval(900)))
        #expect(!details.isActive(at: start.addingTimeInterval(1_200)))

        let ended = LiveLocationDetails(isLive: false, startedAt: start, timeoutMillis: 900_000)
        #expect(!ended.isActive(at: start.addingTimeInterval(10)))
    }

    @Test("distance and throttling publish on first fix, meaningful movement, or stationary heartbeat")
    func throttlingPolicy() {
        let origin = LiveLocationCoordinate(latitude: 37.7749, longitude: -122.4194)
        let nearby = LiveLocationCoordinate(latitude: 37.77492, longitude: -122.4194) // ~2 m
        let moved = LiveLocationCoordinate(latitude: 37.7752, longitude: -122.4194) // ~33 m
        let t0 = Date(timeIntervalSince1970: 10_000)

        #expect(LiveLocationSharePolicy.distanceMeters(from: origin, to: nearby) < 5)
        #expect(LiveLocationSharePolicy.distanceMeters(from: origin, to: moved) > 25)

        // First fix always publishes.
        #expect(LiveLocationSharePolicy.shouldPublishUpdate(lastSentAt: nil, lastCoordinate: nil, nextCoordinate: origin, now: t0))
        // Too soon even if moved.
        #expect(!LiveLocationSharePolicy.shouldPublishUpdate(lastSentAt: t0, lastCoordinate: origin, nextCoordinate: moved, now: t0.addingTimeInterval(10)))
        // Enough time elapsed, insufficient movement.
        #expect(!LiveLocationSharePolicy.shouldPublishUpdate(lastSentAt: t0, lastCoordinate: origin, nextCoordinate: nearby, now: t0.addingTimeInterval(20)))
        // Enough time elapsed and meaningful movement.
        #expect(LiveLocationSharePolicy.shouldPublishUpdate(lastSentAt: t0, lastCoordinate: origin, nextCoordinate: moved, now: t0.addingTimeInterval(20)))
        // Stationary heartbeat after 60s.
        #expect(LiveLocationSharePolicy.shouldPublishUpdate(lastSentAt: t0, lastCoordinate: origin, nextCoordinate: nearby, now: t0.addingTimeInterval(60)))
    }

    @Test("remainingMinutes rounds up and never goes negative")
    func remainingMinutes() {
        let now = Date(timeIntervalSince1970: 1_000)
        #expect(LiveLocationSharePolicy.remainingMinutes(until: now.addingTimeInterval(61), from: now) == 2)
        #expect(LiveLocationSharePolicy.remainingMinutes(until: now.addingTimeInterval(1), from: now) == 1)
        #expect(LiveLocationSharePolicy.remainingMinutes(until: now.addingTimeInterval(-30), from: now) == 0)
    }
}
