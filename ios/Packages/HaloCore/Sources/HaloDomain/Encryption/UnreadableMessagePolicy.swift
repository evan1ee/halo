/// What to tell the reader about a message this device can't decrypt, and what they can do about it (ADR-0049).
public struct UnreadableMessage: Sendable, Equatable {
    public enum Kind: Sendable, Equatable, CaseIterable {
        /// The key may still arrive by itself.
        case waitingForKey
        case sentBeforeJoining
        /// Verifying this device gives it the backup that holds the key.
        case needsVerification
        /// The recovery key may unlock it; nobody can know before trying.
        case mayNeedRecoveryKey
        case notOnThisDevice
        case onlyForVerifiedDevices
        case keyNotShared
        case senderIdentityChanged
        case senderDeviceUnconfirmed
        case damaged
    }

    public enum Action: Sendable, Equatable, CaseIterable { case verifyDevice, enterRecoveryKey }

    public let kind: Kind
    /// Set only where it can help; a trust failure never has one.
    public let action: Action?

    public init(kind: Kind, action: Action? = nil) {
        self.kind = kind
        self.action = action
    }
}

public enum UnreadableMessagePolicy {
    public static func explain(_ reason: UTDReason, status: EncryptionStatus) -> UnreadableMessage {
        switch reason {
        case .unknown:
            return missingKey(status)
        case .historyNeedsVerification:
            // The SDK gives the cause when it tries to decrypt, so it can be older than `status`: a device verified since
            // then isn't asked to verify again while the backup is still being read.
            return status.verification == .verified ? missingKey(status) : .init(kind: .needsVerification, action: .verifyDevice)
        case .withheldFromUnverifiedDevice:
            return .init(kind: .onlyForVerifiedDevices, action: status.verification == .unverified ? .verifyDevice : nil)
        case .sentBeforeJoining: return .init(kind: .sentBeforeJoining)
        case .historyNotBackedUp: return .init(kind: .notOnThisDevice)
        case .withheldBySender: return .init(kind: .keyNotShared)
        case .senderIdentityChanged: return .init(kind: .senderIdentityChanged)
        case .senderDeviceUnconfirmed: return .init(kind: .senderDeviceUnconfirmed)
        case .malformed: return .init(kind: .damaged)
        }
    }

    private static func missingKey(_ status: EncryptionStatus) -> UnreadableMessage {
        status.recovery == .incomplete ? .init(kind: .mayNeedRecoveryKey, action: .enterRecoveryKey) : .init(kind: .waitingForKey)
    }
}
