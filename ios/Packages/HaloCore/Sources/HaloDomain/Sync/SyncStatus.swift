/// The raw facts the sync loop reports (docs/matrix/SYNC_ENGINE.md §1). What the user is told is derived from them by
/// `ConnectionStateMachine`; no view reads this directly.
public enum SyncStatus: Sendable, Equatable {
    /// Not started.
    case idle
    /// A request is in flight and no response has arrived since the loop started or since the last failure.
    case connecting
    /// The last request was answered.
    case running
    /// The device has no network path; the loop waits for one.
    case offline
    /// A request failed with a retryable, network, timeout or generic SDK error; the loop retries with backoff.
    case unreachable
    /// The loop stopped on an error; `SyncCoordinator` restarts it with backoff.
    case failed
    /// Stopped for good (after `stop()`).
    case stopped
}
