import Foundation
import HaloDomain
import HaloFoundation

/// Owns the foreground-only live location sharing state machine for one room.
/// Uses an injected clock so throttling, expiry, and failure recovery stay deterministic in tests.
public actor LiveLocationCoordinator {
    public struct ActiveShare: Sendable, Equatable {
        public let beaconEventID: EventID
        public let duration: LiveLocationDuration
        public let startedAt: Date
        public let expiresAt: Date
        public let lastSentAt: Date?
        public let lastCoordinate: LiveLocationCoordinate?
        public let updateCount: Int
        public let isDelayed: Bool
        public let isPaused: Bool

        public init(
            beaconEventID: EventID,
            duration: LiveLocationDuration,
            startedAt: Date,
            expiresAt: Date,
            lastSentAt: Date? = nil,
            lastCoordinate: LiveLocationCoordinate? = nil,
            updateCount: Int = 0,
            isDelayed: Bool = false,
            isPaused: Bool = false
        ) {
            self.beaconEventID = beaconEventID
            self.duration = duration
            self.startedAt = startedAt
            self.expiresAt = expiresAt
            self.lastSentAt = lastSentAt
            self.lastCoordinate = lastCoordinate
            self.updateCount = updateCount
            self.isDelayed = isDelayed
            self.isPaused = isPaused
        }

        func with(
            lastSentAt: Date? = nil,
            lastCoordinate: LiveLocationCoordinate? = nil,
            updateCount: Int? = nil,
            isDelayed: Bool? = nil,
            isPaused: Bool? = nil
        ) -> ActiveShare {
            ActiveShare(
                beaconEventID: beaconEventID,
                duration: duration,
                startedAt: startedAt,
                expiresAt: expiresAt,
                lastSentAt: lastSentAt ?? self.lastSentAt,
                lastCoordinate: lastCoordinate ?? self.lastCoordinate,
                updateCount: updateCount ?? self.updateCount,
                isDelayed: isDelayed ?? self.isDelayed,
                isPaused: isPaused ?? self.isPaused
            )
        }
    }

    public enum State: Sendable, Equatable {
        case idle
        case starting(LiveLocationDuration)
        case active(ActiveShare)
        case stopping(ActiveShare)
    }

    private let now: @Sendable () -> Date
    private var state: State = .idle

    public init(now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
    }

    public func currentState() -> State { state }

    public func start(
        duration: LiveLocationDuration,
        initialLocation: OutgoingLocation?,
        session: any TimelineSession
    ) async throws(HaloError) -> State {
        if case .starting = state { return state }
        if case .active = state { return state }
        if case .stopping = state { return state }

        state = .starting(duration)
        let eventID: EventID
        do throws(HaloError) {
            eventID = try await session.startLiveLocation(duration: duration)
        } catch {
            state = .idle
            throw error
        }

        let startedAt = now()
        var share = ActiveShare(
            beaconEventID: eventID,
            duration: duration,
            startedAt: startedAt,
            expiresAt: startedAt.addingTimeInterval(duration.durationSeconds)
        )

        if let initialLocation {
            do throws(HaloError) {
                try await session.sendLiveLocation(initialLocation)
                share = share.with(
                    lastSentAt: startedAt,
                    lastCoordinate: LiveLocationCoordinate(latitude: initialLocation.latitude, longitude: initialLocation.longitude),
                    updateCount: 1,
                    isDelayed: false
                )
            } catch {
                // Beacon is already live on the server; mark update delayed instead of hiding the active share.
                share = share.with(isDelayed: true)
            }
        }

        state = .active(share)
        return state
    }

    public func publishUpdate(_ location: OutgoingLocation, session: any TimelineSession) async -> State {
        guard case .active(let share) = state else { return state }
        let timestamp = now()
        if timestamp >= share.expiresAt {
            _ = try? await stop(session: session)  // best-effort: expiry stop keeps active+delayed if server refuses
            return state
        }

        let nextCoord = LiveLocationCoordinate(latitude: location.latitude, longitude: location.longitude)
        guard LiveLocationSharePolicy.shouldPublishUpdate(
            lastSentAt: share.lastSentAt,
            lastCoordinate: share.lastCoordinate,
            nextCoordinate: nextCoord,
            now: timestamp
        ) else {
            return state
        }

        do throws(HaloError) {
            try await session.sendLiveLocation(location)
            if case .active(let current) = state {
                state = .active(current.with(
                    lastSentAt: timestamp,
                    lastCoordinate: nextCoord,
                    updateCount: current.updateCount + 1,
                    isDelayed: false,
                    isPaused: false
                ))
            }
        } catch {
            if case .active(let current) = state {
                state = .active(current.with(isDelayed: true))
            }
        }
        return state
    }

    public func setPaused(_ paused: Bool) -> State {
        guard case .active(let share) = state else { return state }
        state = .active(share.with(isPaused: paused))
        return state
    }

    public func checkExpiry(session: any TimelineSession) async -> State {
        guard case .active(let share) = state, now() >= share.expiresAt else { return state }
        _ = try? await stop(session: session)  // best-effort: keeps active+delayed if stop fails offline
        return state
    }

    public func stop(session: any TimelineSession) async throws(HaloError) -> State {
        guard case .active(let share) = state else { return state }
        state = .stopping(share)
        do throws(HaloError) {
            try await session.stopLiveLocation()
            state = .idle
            return state
        } catch {
            state = .active(share.with(isDelayed: true))
            throw error
        }
    }
}
