import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// What one QR attempt needs to be steered from outside while the SDK runs it. The SDK hands out its senders in progress callbacks
/// on its own threads.
final class QRSignInAttempt: Sendable {
    private struct State {
        var isCancelled = false
        /// Stops the SDK's task; set once it runs.
        var stop: (@Sendable () -> Void)?
        var digits: CheckCodeSender?
        var approval: ContinuationMessageSender?
    }

    private let state = Mutex(State())

    var isCancelled: Bool { state.withLock { $0.isCancelled } }

    /// Called with the SDK's task: one cancelled before it began stops at once.
    func started(stop: @escaping @Sendable () -> Void) {
        let isCancelled = state.withLock { state in
            state.stop = stop
            return state.isCancelled
        }
        if isCancelled { stop() }
    }

    func cancel() {
        let stop = state.withLock { state in
            state.isCancelled = true
            return state.stop
        }
        stop?()
    }

    func expectDigits(_ sender: CheckCodeSender) { state.withLock { $0.digits = sender } }
    func expectApproval(_ sender: ContinuationMessageSender) { state.withLock { $0.approval = sender } }

    func send(digits: UInt8) async throws(HaloError) {
        let sender = state.withLock { state in
            defer { state.digits = nil }
            return state.digits
        }
        guard let sender else { throw .invalidInput("QR_NOT_WAITING") }
        do { try await sender.send(code: digits) } catch { throw ErrorMapper.map(error) }
    }

    func approvalPageOpened() async throws(HaloError) {
        let sender = state.withLock { state in
            defer { state.approval = nil }
            return state.approval
        }
        guard let sender else { throw .invalidInput("QR_NOT_WAITING") }
        do { try await sender.confirm() } catch { throw ErrorMapper.map(error) }
    }

    /// The scanned bytes as a code of the kind this side can use.
    static func code(_ code: QRSignInCode, from expected: QrCodeIntent) throws(HaloError) -> QrCodeData {
        let data: QrCodeData
        do { data = try QrCodeData.fromBytes(bytes: code.bytes) } catch { throw .invalidInput("QR_CODE") }
        guard data.intent() == expected else {
            throw .invalidInput(expected == .reciprocate ? "QR_OTHER_SIGNED_OUT" : "QR_OTHER_SIGNED_IN")
        }
        return data
    }
}

/// New device, scanning.
final class ScannedSignInProgress: QrLoginProgressListener {
    private let onStep: @Sendable (QRSignInStep) -> Void
    init(onStep: @escaping @Sendable (QRSignInStep) -> Void) { self.onStep = onStep }

    func onUpdate(state: QrLoginProgress) {
        switch state {
        case .starting: onStep(.starting)
        case .establishingSecureChannel(_, let digits): onStep(.showingDigits(digits))
        case .waitingForToken(let userCode): onStep(.waitingForApproval(userCode: userCode))
        case .syncingSecrets: onStep(.syncingKeys)
        case .done: break  // the attempt's return says so, once its result is known
        }
    }
}

/// New device, showing the code.
final class ShownSignInProgress: GeneratedQrLoginProgressListener {
    private let attempt: QRSignInAttempt
    private let onStep: @Sendable (QRSignInStep) -> Void
    init(attempt: QRSignInAttempt, onStep: @escaping @Sendable (QRSignInStep) -> Void) {
        self.attempt = attempt
        self.onStep = onStep
    }

    func onUpdate(state: GeneratedQrLoginProgress) {
        switch state {
        case .starting: onStep(.starting)
        case .qrReady(let code): onStep(.showingCode(QRSignInCode(bytes: code.toBytes())))
        case .qrScanned(let sender):
            attempt.expectDigits(sender)
            onStep(.enteringDigits)
        case .waitingForToken(let userCode): onStep(.waitingForApproval(userCode: userCode))
        case .syncingSecrets: onStep(.syncingKeys)
        case .done: break
        }
    }
}

/// Signed-in device, scanning.
final class ScannedApprovalProgress: GrantQrLoginProgressListener {
    private let onStep: @Sendable (QRSignInStep) -> Void
    private let onApproval: @Sendable (String, ContinuationMessageSender) -> Void
    init(onStep: @escaping @Sendable (QRSignInStep) -> Void, onApproval: @escaping @Sendable (String, ContinuationMessageSender) -> Void) {
        self.onStep = onStep
        self.onApproval = onApproval
    }

    func onUpdate(state: GrantQrLoginProgress) {
        switch state {
        case .starting: onStep(.starting)
        case .establishingSecureChannel(_, let digits): onStep(.showingDigits(digits))
        case .waitingForAuth(let page, let sender): onApproval(page, sender)
        case .syncingSecrets: onStep(.syncingKeys)
        case .done: break
        }
    }
}

/// Signed-in device, showing the code.
final class ShownApprovalProgress: GrantGeneratedQrLoginProgressListener {
    private let attempt: QRSignInAttempt
    private let onStep: @Sendable (QRSignInStep) -> Void
    private let onApproval: @Sendable (String, ContinuationMessageSender) -> Void
    init(attempt: QRSignInAttempt, onStep: @escaping @Sendable (QRSignInStep) -> Void,
         onApproval: @escaping @Sendable (String, ContinuationMessageSender) -> Void) {
        self.attempt = attempt
        self.onStep = onStep
        self.onApproval = onApproval
    }

    func onUpdate(state: GrantGeneratedQrLoginProgress) {
        switch state {
        case .starting: onStep(.starting)
        case .qrReady(let code): onStep(.showingCode(QRSignInCode(bytes: code.toBytes())))
        case .qrScanned(let sender):
            attempt.expectDigits(sender)
            onStep(.enteringDigits)
        case .waitingForAuth(let page, let sender): onApproval(page, sender)
        case .syncingSecrets: onStep(.syncingKeys)
        case .done: break
        }
    }
}
