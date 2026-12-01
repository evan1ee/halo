import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// What the Share extension asks before it shows the chat list (M20-15, D147). With App Lock on, the device must authenticate
/// the person first, every time: the extension can't tell whether the app was unlocked a moment ago. Until it passes nothing is
/// read, staged or shown. With App Lock off it opens at once.
@MainActor @Observable
public final class ShareGateModel {
    public enum State: Equatable, Sendable {
        case checking
        case open
        /// Not opened: the check was dismissed (`message` is `nil`) or failed (`message` says why).
        case locked(message: String?)
    }

    public private(set) var state: State = .checking

    private let isLockEnabled: @Sendable () -> Bool
    private let authentication: any AuthenticationPort
    private var isChecking = false

    public init(isLockEnabled: @escaping @Sendable () -> Bool, authentication: any AuthenticationPort) {
        self.isLockEnabled = isLockEnabled
        self.authentication = authentication
    }

    /// Runs the check; call again from the lock screen's button. A second call while one runs does nothing.
    public func check() async {
        guard !isChecking, state != .open else { return }
        isChecking = true
        defer { isChecking = false }
        guard isLockEnabled() else {
            state = .open
            return
        }
        guard authentication.canAuthenticate() else {
            state = .locked(message: HaloErrorCopy.message(for: .unsupported("NO_PASSCODE"), during: .appLock))
            return
        }
        do {
            try await authentication.authenticate(reason: coreString("Share to Halo"))
            state = .open
        } catch {
            state = .locked(message: error == .cancelled ? nil : HaloErrorCopy.message(for: error, during: .appLock))
        }
    }
}
