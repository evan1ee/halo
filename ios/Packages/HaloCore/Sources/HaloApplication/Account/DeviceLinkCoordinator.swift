import HaloDomain
import HaloFoundation

/// Signs a new device in from this one, one attempt at a time.
public actor DeviceLinkCoordinator {
    /// `nil` while no attempt was started or after one was cancelled.
    public private(set) var step: QRSignInStep? {
        didSet { if step != oldValue { broadcaster.publish(step) } }
    }

    private let port: any DeviceLinkPort
    private let log: HaloLog?
    private var broadcaster = SnapshotBroadcaster<QRSignInStep?>()
    /// Counts attempts, so what an older one still reports is ignored.
    private var attempt = 0

    public init(port: any DeviceLinkPort, log: HaloLog? = nil) {
        self.port = port
        self.log = log
    }

    public func steps() -> AsyncStream<QRSignInStep?> { broadcaster.subscribe(current: step) }

    public func isSupported() async -> Bool { await port.isSupported() }

    /// Ignored while an attempt runs.
    public func link(_ method: QRSignInMethod) async {
        guard step?.isFinal ?? true else { return }
        attempt += 1
        let current = attempt
        step = .starting
        let (steps, continuation) = AsyncStream<QRSignInStep>.makeStream()
        let reports = Task { for await step in steps { self.report(step, attempt: current) } }
        let failure: HaloError?
        do {
            try await port.link(method) { continuation.yield($0) }
            failure = nil
        } catch { failure = error }
        continuation.finish()
        await reports.value
        guard current == attempt else { return }
        if let failure { fail(failure) } else { step = .done }
    }

    public func submitDigits(_ text: String) async {
        guard step == .enteringDigits, let digits = QRCheckDigits.value(text) else { return }
        let current = attempt
        step = .checkingDigits
        // The attempt itself reports wrong digits; a send that fails has none left to do so.
        do { try await port.submitDigits(digits) } catch { await abandon(error, attempt: current) }
    }

    /// The person goes to the approval page, for the first time or again. `false` when the attempt no longer waits for it.
    @discardableResult
    public func approvalPageOpened() async -> Bool {
        guard case .approving(let page, let opened) = step else { return false }
        if opened { return true }
        let current = attempt
        step = .approving(page: page, opened: true)
        do { try await port.approvalPageOpened() } catch { await abandon(error, attempt: current) }
        return current == attempt && step?.isFinal == false
    }

    /// Ends the attempt. A new device that isn't approved yet is refused.
    public func cancel() async {
        attempt += 1
        let wasRunning = step.map { !$0.isFinal } ?? false
        step = nil
        if wasRunning { await port.cancel() }
    }

    private func report(_ new: QRSignInStep, attempt: Int) {
        guard attempt == self.attempt, step?.isFinal == false, !new.isFinal else { return }
        step = new
    }

    private func abandon(_ error: HaloError, attempt: Int) async {
        guard attempt == self.attempt, step?.isFinal == false else { return }
        self.attempt += 1
        fail(error)
        await port.cancel()
    }

    private func fail(_ error: HaloError) {
        log?.warning("linking a device failed", error: error)
        step = .failed(error)
    }
}
