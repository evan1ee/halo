import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing

@Suite("LiveLocationCoordinator")
struct LiveLocationCoordinatorTests {
    private final class ManualClock: Sendable {
        private let current: Mutex<Date>
        init(_ start: Date) { current = Mutex(start) }
        func now() -> Date { current.withLock { $0 } }
        func advance(by seconds: TimeInterval) { current.withLock { $0 = $0.addingTimeInterval(seconds) } }
    }

    @Test("starts share with initial fix, throttles intermediate fixes, marks transient delays, and stops on expiry")
    func lifecycleAndExpiry() async throws {
        let clock = ManualClock(Date(timeIntervalSince1970: 5_000))
        let room = try RoomID("!live:hs.example")
        let port = FakeTimelinePort()
        port.addRoom(room)
        let session = try await port.open(room: room)
        let coordinator = LiveLocationCoordinator { clock.now() }

        let origin = OutgoingLocation(latitude: 37.7749, longitude: -122.4194, accuracy: 10, isOwnLocation: true)
        let moved = OutgoingLocation(latitude: 37.7753, longitude: -122.4194, accuracy: 10, isOwnLocation: true)

        let started = try await coordinator.start(duration: .fifteenMinutes, initialLocation: origin, session: session)
        guard case .active(let share) = started else {
            Issue.record("Expected active state")
            return
        }
        #expect(share.updateCount == 1)
        #expect(!share.isDelayed)
        #expect(port.startedLiveLocations(in: room) == [.fifteenMinutes])
        #expect(port.sentLiveLocations(in: room).count == 1)

        // Too soon -> throttled.
        clock.advance(by: 5)
        _ = await coordinator.publishUpdate(moved, session: session)
        #expect(port.sentLiveLocations(in: room).count == 1)

        // Transient failure sets isDelayed without dropping active share.
        port.failLiveLocationUpdate(with: .network(retryable: true), in: room)
        clock.advance(by: 20)
        if case .active(let delayed) = await coordinator.publishUpdate(moved, session: session) {
            #expect(delayed.isDelayed)
        } else {
            Issue.record("Expected active delayed state")
        }

        // Next fix recovers cleanly.
        clock.advance(by: 20)
        if case .active(let recovered) = await coordinator.publishUpdate(moved, session: session) {
            #expect(!recovered.isDelayed)
            #expect(recovered.updateCount == 2)
        } else {
            Issue.record("Expected active recovered state")
        }

        // Pause updates cleanly.
        if case .active(let paused) = await coordinator.setPaused(true) {
            #expect(paused.isPaused)
        } else {
            Issue.record("Expected paused state")
        }

        // Expiry stops automatically.
        clock.advance(by: 900)
        let afterExpiry = await coordinator.checkExpiry(session: session)
        #expect(afterExpiry == .idle)
        #expect(port.stoppedLiveLocations(in: room) == 1)
    }

    @Test("stop failure keeps active delayed state honestly instead of claiming stopped")
    func stopFailureReverts() async throws {
        let clock = ManualClock(Date(timeIntervalSince1970: 1_000))
        let room = try RoomID("!live2:hs.example")
        let port = FakeTimelinePort()
        port.addRoom(room)
        let session = try await port.open(room: room)
        let coordinator = LiveLocationCoordinator { clock.now() }

        _ = try await coordinator.start(duration: .oneHour, initialLocation: nil, session: session)
        port.failLiveLocationStop(with: .network(retryable: true), in: room)

        await #expect(throws: HaloError.network(retryable: true)) {
            _ = try await coordinator.stop(session: session)
        }
        if case .active(let share) = await coordinator.currentState() {
            #expect(share.isDelayed)
        } else {
            Issue.record("Expected active state after stop failure")
        }

        // Succeeds on retry.
        port.failLiveLocationStop(with: nil, in: room)
        #expect(try await coordinator.stop(session: session) == .idle)
    }
}
