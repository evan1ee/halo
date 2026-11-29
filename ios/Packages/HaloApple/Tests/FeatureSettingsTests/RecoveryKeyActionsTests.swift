import HaloDomain
import Testing
@testable import FeatureSettings

/// The recovery-key buttons under Settings → Security follow the typed state, so a translated row can't hide them (M21-6).
@Suite("Settings → Security: recovery-key actions")
struct RecoveryKeyActionsTests {
    /// Rows as another language would show them: no English wording to recognise.
    private func rows(_ state: RecoveryState) -> [StorageSize] {
        [
            StorageSize(name: "Dieses Gerät", text: "Verifiziert"),
            StorageSize(name: "Wiederherstellungsschlüssel", text: "…", recoveryKey: state),
        ]
    }

    @Test("an account without a recovery key is offered one, and nothing to change")
    func notSetUp() {
        let actions = RecoveryKeyActions(rows(.disabled))
        #expect(actions.offersSetUp && !actions.offersChange && !actions.deviceHasKey)
    }

    @Test("a set-up key can be changed only by a device that holds it")
    func setUp() {
        let holder = RecoveryKeyActions(rows(.enabled))
        #expect(!holder.offersSetUp && holder.offersChange && holder.deviceHasKey)
        let other = RecoveryKeyActions(rows(.incomplete))
        #expect(!other.offersSetUp && other.offersChange && !other.deviceHasKey)
    }

    @Test("an unknown state offers nothing")
    func unknown() {
        let actions = RecoveryKeyActions(rows(.unknown))
        #expect(!actions.offersSetUp && !actions.offersChange && !actions.deviceHasKey)
    }
}
