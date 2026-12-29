import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Drives one of the two screens of a QR sign-in: the new device's, or the one of the signed-in device that approves it.
@MainActor @Observable
public final class QRLinkViewModel {
    public enum Side: Sendable, Equatable {
        /// `canShowCode`: a server that hosts the exchange was chosen. Without one only scanning works.
        case newDevice(canShowCode: Bool)
        case signedInDevice
    }

    public enum Phase: Equatable {
        case intro
        case scanning
        case step(QRSignInStep)
    }

    public enum CameraProblem: Equatable { case denied(canOpenSettings: Bool), unavailable }

    /// What the screen needs from the coordinator behind it.
    struct Actions: Sendable {
        /// The attempt's step, `nil` while there is none, then its changes.
        var steps: @Sendable () async -> AsyncStream<QRSignInStep?>
        var start: @Sendable (QRSignInMethod) async -> Void
        var submitDigits: @Sendable (String) async -> Void
        /// Whether the attempt still waits for the approval.
        var approvalPageOpened: @Sendable () async -> Bool = { true }
        var cancel: @Sendable () async -> Void
    }

    public let side: Side
    public private(set) var phase: Phase = .intro
    public private(set) var cameraProblem: CameraProblem?
    /// The camera sees a QR code, but of something else. It keeps looking.
    public private(set) var sawOtherCode = false
    /// What the person typed: digits only, two at most.
    public var digits = "" {
        didSet {
            let allowed = String(digits.filter { $0.isASCII && $0.isNumber }.prefix(QRCheckDigits.count))
            if allowed != digits { digits = allowed }
        }
    }

    public var canSubmitDigits: Bool { QRCheckDigits.value(digits) != nil }
    public var canShowCode: Bool { side == .signedInDevice || side == .newDevice(canShowCode: true) }
    public var isRunning: Bool { if case .step(let step) = phase { !step.isFinal } else { false } }

    /// While the camera looks for a code or an attempt runs.
    var needsScreenOn: Bool { phase == .scanning || isRunning }

    var errorMessage: String? {
        guard case .step(.failed(let error)) = phase else { return nil }
        return HaloErrorCopy.message(for: error, during: side == .signedInDevice ? .linkDevice : .signInWithQR)
    }

    private let actions: Actions
    private let camera: any CameraAuthorizing
    private let openPage: @MainActor (URL) async -> Void
    private var isAskingForCamera = false

    init(side: Side, actions: Actions, camera: any CameraAuthorizing, openPage: @escaping @MainActor (URL) async -> Void = { _ in }) {
        self.side = side
        self.actions = actions
        self.camera = camera
        self.openPage = openPage
    }

    /// The signed-in device's side. `openPage` shows the server's approval page and returns when the person closed it.
    public convenience init(linking coordinator: DeviceLinkCoordinator, camera: any CameraAuthorizing, openPage: @escaping @MainActor (URL) async -> Void) {
        self.init(
            side: .signedInDevice,
            actions: Actions(
                steps: { await coordinator.steps() },
                start: { await coordinator.link($0) },
                submitDigits: { await coordinator.submitDigits($0) },
                approvalPageOpened: { await coordinator.approvalPageOpened() },
                cancel: { await coordinator.cancel() }),
            camera: camera, openPage: openPage)
    }

    /// The new device's side.
    public convenience init(signingIn coordinator: SessionCoordinator, canShowCode: Bool, camera: any CameraAuthorizing) {
        self.init(
            side: .newDevice(canShowCode: canShowCode),
            actions: Actions(
                steps: {
                    let states = await coordinator.states()
                    let (steps, continuation) = AsyncStream<QRSignInStep?>.makeStream()
                    let task = Task {
                        for await state in states { continuation.yield(Self.step(of: state)) }
                        continuation.finish()
                    }
                    continuation.onTermination = { _ in task.cancel() }
                    return steps
                },
                start: { await coordinator.signInWithQR($0) },
                submitDigits: { await coordinator.submitQRDigits($0) },
                cancel: { await coordinator.cancelQRSignIn() }),
            camera: camera)
    }

    nonisolated static func step(of state: SessionCoordinator.State) -> QRSignInStep? {
        switch state {
        case .linking(let step, _): step
        case .ready: .done
        default: nil
        }
    }

    /// Follows the attempt for as long as the screen shows.
    public func observe() async {
        for await step in await actions.steps() { apply(step) }
    }

    func apply(_ step: QRSignInStep?) {
        if let step {
            if step != .enteringDigits, step != .checkingDigits { digits = "" }
            phase = .step(step)
        } else if case .step = phase {
            phase = .intro
        }
    }

    // MARK: What the person does

    public func showCode() async {
        guard canShowCode, !isRunning else { return }
        await start(.show)
    }

    /// Opens the scanner, asking for the camera the first time.
    public func scanCode() async {
        guard !isRunning, !isAskingForCamera else { return }
        isAskingForCamera = true
        defer { isAskingForCamera = false }
        cameraProblem = nil
        sawOtherCode = false
        switch CameraAccessPolicy.decide(isCameraAvailable: camera.isCameraAvailable, status: camera.authorizationStatus()) {
        case .openCamera: phase = .scanning
        case .requestPermission:
            if await camera.requestAccess() { phase = .scanning } else { fail(.denied(canOpenSettings: true)) }
        case .showDenied(let canOpenSettings): fail(.denied(canOpenSettings: canOpenSettings))
        case .showUnavailable: fail(.unavailable)
        }
    }

    /// The camera read a QR code. It reports the same one many times a second; only the first sign-in code counts.
    func scanned(_ code: QRSignInCode) async {
        guard phase == .scanning else { return }
        guard code.isSignInCode else {
            sawOtherCode = true
            return
        }
        await start(.scan(code))
    }

    func scannerFailed() { fail(.unavailable) }

    public func submitDigits() async {
        guard canSubmitDigits else { return }
        await actions.submitDigits(digits)
    }

    /// Goes to the server's page, where the person approves the new device; also again, after closing it too early.
    public func openApprovalPage() async {
        guard case .step(.approving(let page, _)) = phase else { return }
        // An attempt that ended in the meantime must not be approved: the new device couldn't finish.
        guard await actions.approvalPageOpened() else { return }
        await openPage(page)
    }

    /// Back to choosing how, after a failure or from the scanner.
    public func startOver() async {
        phase = .intro
        await actions.cancel()
    }

    /// The screen went away: an attempt nobody watches must not go on.
    public func close() async { await actions.cancel() }

    private func start(_ method: QRSignInMethod) async {
        cameraProblem = nil
        phase = .step(.starting)
        await actions.start(method)
    }

    private func fail(_ problem: CameraProblem) {
        cameraProblem = problem
        phase = .intro
    }
}
