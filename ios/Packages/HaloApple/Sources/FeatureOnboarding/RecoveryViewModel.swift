import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Why setting up a recovery key failed, in words for the user.
public struct RecoverySetupFailure: Error, Sendable, Equatable {
    public let text: String
    /// A key backup already exists on the server: the user may replace it (the old backup is lost).
    public let backupExists: Bool
}

/// Offers recovery-key entry while this device is unverified.
/// The key lives in `key` only until it is submitted, then the field is cleared; it is never stored.
@MainActor @Observable
public final class RecoveryViewModel {
    /// Show the "verify this device" banner.
    public private(set) var needsRecovery = false
    public private(set) var isWorking = false
    public private(set) var errorMessage: String?
    /// Set when recovery succeeded, so the sheet can close.
    public private(set) var isVerified = false
    /// Plain-language state for Settings → Security.
    public private(set) var deviceStatus = String(localized: "Checking…", bundle: .module)
    public private(set) var recoveryStatus = String(localized: "Checking…", bundle: .module)
    public private(set) var recoveryState = RecoveryState.unknown
    /// Whether message keys are backed up on the server, for Settings → Security.
    public private(set) var backupStatus = String(localized: "Checking…", bundle: .module)
    /// Current interactive SAS (emoji / decimal) device verification phase.
    public private(set) var verificationPhase: SessionVerificationPhase = .idle

    public var key = ""

    private let coordinator: EncryptionCoordinator
    private var observation: Task<Void, Never>?

    public init(coordinator: EncryptionCoordinator) { self.coordinator = coordinator }

    isolated deinit { observation?.cancel() }

    public func start() async {
        guard observation == nil else { return }
        await coordinator.begin()
        let snapshots = await coordinator.snapshots()
        observation = Task { [weak self] in
            for await snapshot in snapshots { self?.apply(snapshot) }
        }
    }

    /// Settings → Security: "Set up recovery key" is offered only while the account has none.
    public var canSetUpRecovery: Bool { recoveryState == .disabled }

    /// Creates the recovery key; `nil` (with `errorMessage` set) when it failed. The caller shows the key once and drops it.
    public func setUpRecovery() async -> Result<String, RecoverySetupFailure> {
        do {
            return .success(try await coordinator.enableRecovery())
        } catch {
            return .failure(RecoverySetupFailure(
                text: HaloErrorCopy.message(for: error, during: .setUpRecovery),
                backupExists: error.code.hasSuffix("RECOVERY_BACKUP_EXISTS")))
        }
    }

    /// Replaces the existing backup with a new recovery key; call only after the user confirmed.
    public func replaceRecovery() async -> Result<String, RecoverySetupFailure> {
        do {
            let key = try await coordinator.replaceRecovery()
            // A reset doesn't import the new secrets into this device: use the new key at once so the device ends up verified.
            await coordinator.recover(recoveryKey: key)
            return .success(key)
        } catch {
            return .failure(RecoverySetupFailure(text: HaloErrorCopy.message(for: error, during: .setUpRecovery), backupExists: false))
        }
    }

    /// Lost the recovery key and every other device: says what the person must give to reset the identity.
    public func prepareIdentityReset() async -> Result<IdentityResetRequirement, RecoverySetupFailure> {
        do { return .success(try await coordinator.prepareIdentityReset()) } catch {
            return .failure(RecoverySetupFailure(text: HaloErrorCopy.message(for: error, during: .resetIdentity), backupExists: false))
        }
    }

    /// Resets the identity and returns the new recovery key, to be shown once. Call only after the person confirmed what is lost.
    public func resetIdentity(password: String?) async -> Result<String, RecoverySetupFailure> {
        do { return .success(try await coordinator.resetIdentity(password: password)) } catch {
            return .failure(RecoverySetupFailure(text: HaloErrorCopy.message(for: error, during: .resetIdentity), backupExists: false))
        }
    }

    public func cancelIdentityReset() async { await coordinator.cancelIdentityReset() }

    public func submit() async {
        let entered = key
        await coordinator.recover(recoveryKey: entered)
    }

    /// Starts SAS (emoji / decimal) verification with another signed-in device.
    public func requestDeviceVerification() async {
        await coordinator.requestDeviceVerification()
    }

    /// Accepts an incoming SAS verification request from another session.
    public func acceptVerificationRequest() async {
        await coordinator.acceptVerificationRequest()
    }

    /// Confirms that the SAS emojis or decimal numbers match on both screens.
    public func approveVerification() async {
        await coordinator.approveVerification()
    }

    /// Rejects a mismatched SAS comparison.
    public func declineVerification() async {
        await coordinator.declineVerification()
    }

    /// This device is verified and isn't waiting for its recovery key.
    public var isUnlocked: Bool { isVerified && recoveryState != .incomplete }

    /// Leaves the result of an earlier emoji comparison; one that is under way, or asked for by another device, stays.
    public func clearFinishedVerification() async {
        switch verificationPhase {
        case .verified, .cancelled, .failed: await coordinator.cancelVerification()
        case .idle, .incomingRequest, .waitingForOtherDevice, .startingSAS, .comparingEmojis, .comparingDecimals, .waitingForPartnerConfirmation: break
        }
    }

    /// Cancels an active SAS verification flow and resets to `.idle`.
    public func cancelVerification() async {
        await coordinator.cancelVerification()
    }

    func apply(_ snapshot: EncryptionCoordinator.Snapshot) {
        let verified = snapshot.status.verification == .verified || snapshot.verificationPhase == .verified
        needsRecovery = snapshot.status.needsRecovery && !verified
        verificationPhase = snapshot.verificationPhase
        deviceStatus = switch snapshot.status.verification {
        case .verified: String(localized: "Verified", bundle: .module)
        case .unverified: verified ? String(localized: "Verified", bundle: .module) : String(localized: "Not verified", bundle: .module)
        case .unknown: String(localized: "Checking…", bundle: .module)
        }
        backupStatus = switch snapshot.status.backup {
        case .on: String(localized: "On", bundle: .module)
        case .off: String(localized: "Off", bundle: .module)
        case .working: String(localized: "Updating…", bundle: .module)
        case .unknown: String(localized: "Checking…", bundle: .module)
        }
        recoveryState = snapshot.status.recovery
        recoveryStatus = switch snapshot.status.recovery {
        case .enabled: String(localized: "On", bundle: .module)
        case .incomplete: String(localized: "On, this device needs the key", bundle: .module)
        case .disabled: String(localized: "Not set up", bundle: .module)
        case .unknown: String(localized: "Checking…", bundle: .module)
        }
        isVerified = verified
        if verified { key = "" }
        switch snapshot.recovery {
        case .idle:
            isWorking = false
            errorMessage = nil
        case .working:
            isWorking = true
            errorMessage = nil
        case .failed(let error):
            isWorking = false
            errorMessage = HaloErrorCopy.message(for: error, during: .verifyWithRecoveryKey)
        }
    }
}
