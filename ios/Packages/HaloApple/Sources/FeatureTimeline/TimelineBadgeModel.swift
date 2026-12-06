import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Halo Badge notices in the open room (ADR-0033). A notice is only a hint that anyone in the room could send: this model asks
/// the room's reduced badge records whether the award it names is real, and again on each change. It never writes.
@MainActor @Observable
public final class TimelineBadgeModel {
    public enum Status: Equatable, Sendable {
        case checking
        /// The award is anchored in this room by someone allowed to award.
        case verified
        /// No anchored award by that event: a forged, failed or unreadable notice.
        case unverified
    }

    /// The signed-in user: their own notices read "awarded you".
    @ObservationIgnored public var me: UserID?
    /// Whether the room has an anchored award with this event ID; nil when it can't be told yet. `nil` closure: no Badge service.
    @ObservationIgnored public var verify: (@Sendable (EventID) async -> Bool?)?
    /// Opens the room's Badges page; nil hides the action.
    @ObservationIgnored public var open: (@MainActor () -> Void)?
    /// A new stream per call; yields when the room's badges may have changed.
    @ObservationIgnored public var changes: (@MainActor () -> AsyncStream<Void>)?

    public private(set) var statuses: [EventID: Status] = [:]
    @ObservationIgnored private var following: Task<Void, Never>?

    public init() {}

    public func status(of award: EventID) -> Status { statuses[award] ?? .checking }

    public func check(_ award: EventID) async {
        if statuses[award] == nil { statuses[award] = .checking }
        guard let verify else { return }
        switch await verify(award) {
        case true?: statuses[award] = .verified
        case false?: statuses[award] = .unverified
        case nil: break
        }
    }

    /// Checks every shown notice again on each change, for as long as this model lives.
    public func follow() {
        following?.cancel()
        guard let changes else { return }
        let stream = changes()
        following = Task { [weak self] in
            for await _ in stream {
                guard let self, !Task.isCancelled else { return }
                for award in self.statuses.keys where self.statuses[award] != .verified { await self.check(award) }
            }
        }
    }

    isolated deinit { following?.cancel() }
}
