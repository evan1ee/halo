import Testing
@testable import FeatureSettings

@MainActor
@Suite("DeactivateAccountModel")
struct DeactivateAccountTests {
    final class Recorder: @unchecked Sendable {
        var outcome: DeactivateAccountActions.Outcome = .deactivated
        var calls: [(password: String, erase: Bool)] = []
    }

    @Test("requires acknowledgment, exact confirmation text, and password")
    func validation() {
        let model = DeactivateAccountModel(actions: .init(userID: "@alice:example.org", isAvailable: { true }, deactivate: { _, _ in .deactivated }))
        #expect(model.expectedConfirmation == "@alice:example.org")
        #expect(!model.canSubmit)

        model.acknowledgedPermanent = true
        model.confirmationText = "@wrong:example.org"
        model.password = "secret"
        #expect(!model.canSubmit)

        model.confirmationText = " @alice:example.org "
        #expect(model.canSubmit)
    }

    @Test("wrong password keeps state and shows error; success clears password and marks deactivated")
    func submitOutcomes() async {
        let recorder = Recorder()
        let model = DeactivateAccountModel(actions: .init(userID: "@alice:example.org", isAvailable: { true }, deactivate: { password, erase in
            recorder.calls.append((password: password, erase: erase))
            return recorder.outcome
        }))
        model.acknowledgedPermanent = true
        model.confirmationText = "@alice:example.org"
        model.password = "wrong"
        model.eraseData = true

        recorder.outcome = .wrongPassword
        await model.submit()
        #expect(!model.isDeactivated)
        #expect(model.error?.contains("password") == true)
        #expect(model.password == "wrong")

        recorder.outcome = .deactivated
        model.password = "right"
        await model.submit()
        #expect(model.isDeactivated)
        #expect(model.error == nil)
        #expect(model.password.isEmpty && model.confirmationText.isEmpty)
        #expect(recorder.calls.count == 2 && recorder.calls[1].erase == true)
    }
}
