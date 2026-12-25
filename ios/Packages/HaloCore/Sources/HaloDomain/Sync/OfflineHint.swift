/// How far the sync loop believes the system when it says there is no network.
///
/// It is a hint, not a fact: the system's monitor can stay at "no network" although there is one (seen after the machine
/// hibernated), and a loop that only waits for it never comes back. So the loop still asks the server once before each long rest,
/// and once an answer proves the monitor wrong it is ignored until a request fails.
public struct OfflineHint: Sendable, Equatable {
    public enum Step: Sendable, Equatable {
        /// Sync as usual.
        case poll
        /// Probably offline: show it, and try one request all the same.
        case probe
        /// Offline: show it, and wait for `Schedule.maximumBackoff` or a change of conditions.
        case rest
    }

    private var systemOffline = false
    private var probeDue = true
    private var disproved = false

    public init() {}

    public mutating func next(systemOffline: Bool) -> Step {
        self.systemOffline = systemOffline
        guard systemOffline else {
            disproved = false
            probeDue = true
            return .poll
        }
        if disproved { return .poll }
        defer { probeDue.toggle() }
        return probeDue ? .probe : .rest
    }

    /// The server answered. Returns true when that has just proved the system wrong.
    public mutating func answered() -> Bool {
        guard systemOffline, !disproved else { return false }
        disproved = true
        return true
    }

    /// A request failed: the system may be right after all. One more try comes at once if it had been proved wrong before.
    public mutating func failed() {
        if disproved { probeDue = true }
        disproved = false
    }
}
