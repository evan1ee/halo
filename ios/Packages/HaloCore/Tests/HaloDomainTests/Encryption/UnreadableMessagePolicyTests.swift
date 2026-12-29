import HaloDomain
import Testing

@Suite("UnreadableMessagePolicy")
struct UnreadableMessagePolicyTests {
    private static let statuses: [EncryptionStatus] = VerificationState.allCases.flatMap { verification in
        RecoveryState.allCases.flatMap { recovery in
            BackupState.allCases.map { EncryptionStatus(verification: verification, recovery: recovery, backup: $0) }
        }
    }

    private static func expected(_ reason: UTDReason, _ verification: VerificationState, _ recovery: RecoveryState) -> UnreadableMessage {
        switch (reason, verification, recovery) {
        case (.unknown, _, .incomplete), (.historyNeedsVerification, .verified, .incomplete):
            .init(kind: .mayNeedRecoveryKey, action: .enterRecoveryKey)
        case (.unknown, _, _), (.historyNeedsVerification, .verified, _): .init(kind: .waitingForKey)
        case (.historyNeedsVerification, _, _): .init(kind: .needsVerification, action: .verifyDevice)
        case (.withheldFromUnverifiedDevice, .unverified, _): .init(kind: .onlyForVerifiedDevices, action: .verifyDevice)
        case (.withheldFromUnverifiedDevice, _, _): .init(kind: .onlyForVerifiedDevices)
        case (.sentBeforeJoining, _, _): .init(kind: .sentBeforeJoining)
        case (.historyNotBackedUp, _, _): .init(kind: .notOnThisDevice)
        case (.withheldBySender, _, _): .init(kind: .keyNotShared)
        case (.senderIdentityChanged, _, _): .init(kind: .senderIdentityChanged)
        case (.senderDeviceUnconfirmed, _, _): .init(kind: .senderDeviceUnconfirmed)
        case (.malformed, _, _): .init(kind: .damaged)
        }
    }

    @Test("every reason with every verification, recovery and backup state", arguments: UTDReason.allCases)
    func everyCombination(reason: UTDReason) {
        #expect(Self.statuses.count == 3 * 4 * 4)
        for status in Self.statuses {
            #expect(UnreadableMessagePolicy.explain(reason, status: status) == Self.expected(reason, status.verification, status.recovery), "\(status)")
        }
    }

    @Test("a message refused for trust, or that no key can bring back, never offers a way around it",
          arguments: [UTDReason.senderIdentityChanged, .senderDeviceUnconfirmed, .withheldBySender, .historyNotBackedUp, .sentBeforeJoining, .malformed])
    func neverAnAction(reason: UTDReason) {
        #expect(Self.statuses.allSatisfy { UnreadableMessagePolicy.explain(reason, status: $0).action == nil })
    }

    @Test("a verified device with its keys is never asked to do anything", arguments: UTDReason.allCases)
    func nothingLeftToDo(reason: UTDReason) {
        let status = EncryptionStatus(verification: .verified, recovery: .enabled, backup: .on)
        #expect(UnreadableMessagePolicy.explain(reason, status: status).action == nil)
    }
}
