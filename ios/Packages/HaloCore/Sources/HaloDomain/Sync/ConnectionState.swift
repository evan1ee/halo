/// What Halo tells the user about its connection, derived from the sync loop's raw `SyncStatus` facts.
public enum ConnectionState: Sendable, Equatable {
    /// No sync running: launch, session restore, background, signed out.
    case initializing
    /// First contact in this run, including the initial catch-up. Shows no banner.
    case connecting
    case connected
    /// Trouble lasted past the grace period and a retry is pending or in flight.
    case reconnecting
    /// Confirmed offline.
    case offline(OfflineCause)
}

public enum OfflineCause: Sendable, Equatable {
    case noNetwork
    case serverUnreachable
}

/// Turns the loop's raw reports into a presentable `ConnectionState`. Pure: the owner runs the grace timer the effects ask for.
///
/// Guarantees: initializing/connecting never present offline; a single failure whose retry is in flight never becomes
/// offline (at most reconnecting, and only after the grace); success dismisses at once; a stale grace is ignored.
public struct ConnectionStateMachine: Sendable, Equatable {
    /// How long trouble may last before Halo says so. One dropped request that the next replaces isn't news.
    public static let grace: Duration = .seconds(4)

    public enum Input: Sendable, Equatable {
        case loop(SyncStatus)
        case graceElapsed(epoch: UInt64)
        case reset
    }

    public enum Effect: Sendable, Equatable {
        case none
        case startGrace(epoch: UInt64)
        case cancelGrace
    }

    private enum Trouble: Sendable, Equatable { case noNetwork, serverUnreachable, serverError }

    public private(set) var state: ConnectionState = .initializing
    private var epoch: UInt64 = 0
    private var graceRunning = false
    private var sustained = false
    private var trouble: Trouble?
    private var failures = 0

    public init() {}

    @discardableResult
    public mutating func apply(_ input: Input) -> Effect {
        switch input {
        case .reset, .loop(.idle), .loop(.stopped):
            state = .initializing
            return clear()
        case .loop(.running):
            state = .connected
            return clear()
        case .loop(.connecting):
            if state == .initializing {
                state = .connecting
            } else if sustained {
                switch state {
                case .offline(.serverUnreachable): break  // no flicker between backoff attempts
                default: state = .reconnecting
                }
            }
            return .none
        case .loop(.offline):
            trouble = .noNetwork
            return troubled()
        case .loop(.unreachable):
            failures += 1
            trouble = .serverUnreachable
            return troubled()
        case .loop(.failed):
            failures += 1
            trouble = .serverError
            return troubled()
        case .graceElapsed(let elapsed):
            guard elapsed == epoch, trouble != nil else { return .none }
            graceRunning = false
            sustained = true
            present()
            return .none
        }
    }

    /// Success or stop: forget the trouble; a pending grace is stale from now on.
    private mutating func clear() -> Effect {
        let wasRunning = graceRunning
        trouble = nil
        failures = 0
        sustained = false
        graceRunning = false
        epoch &+= 1
        return wasRunning ? .cancelGrace : .none
    }

    private mutating func troubled() -> Effect {
        if state == .initializing { state = .connecting }
        if sustained {
            present()
            return .none
        }
        guard !graceRunning else { return .none }
        graceRunning = true
        return .startGrace(epoch: epoch)
    }

    private mutating func present() {
        switch trouble {
        case .noNetwork: state = .offline(.noNetwork)
        case .serverUnreachable: state = failures >= 2 ? .offline(.serverUnreachable) : .reconnecting
        case .serverError: state = .reconnecting
        case nil: break
        }
    }
}
