import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

@MainActor
@Suite("ShareGateModel (M20-15, D147)")
struct ShareGateModelTests {
    @Test("with App Lock off the extension opens at once and asks nothing")
    func lockOff() async {
        let authentication = FakeAuthenticationPort()
        let gate = ShareGateModel(isLockEnabled: { false }, authentication: authentication)
        #expect(gate.state == .checking)
        await gate.check()
        #expect(gate.state == .open)
        #expect(authentication.prompts.isEmpty)
    }

    @Test("with App Lock on it opens only after the device authenticated the person")
    func lockOn() async {
        let authentication = FakeAuthenticationPort()
        let gate = ShareGateModel(isLockEnabled: { true }, authentication: authentication)
        await gate.check()
        #expect(gate.state == .open)
        #expect(authentication.prompts == ["Share to Halo"])
    }

    @Test("a dismissed prompt shows nothing and no message; a failed one says so; Try again can still open it")
    func cancelAndFailure() async {
        let authentication = FakeAuthenticationPort(answers: [.cancelled, .forbidden, nil])
        let gate = ShareGateModel(isLockEnabled: { true }, authentication: authentication)
        await gate.check()
        #expect(gate.state == .locked(message: nil))
        await gate.check()
        #expect(gate.state == .locked(message: "Couldn't confirm it's you. Try again."))
        await gate.check()
        #expect(gate.state == .open)
    }

    @Test("without a device passcode it stays closed and explains, with no prompt")
    func noPasscode() async {
        let authentication = FakeAuthenticationPort(hasPasscode: false)
        let gate = ShareGateModel(isLockEnabled: { true }, authentication: authentication)
        await gate.check()
        #expect(gate.state == .locked(message: "Set a passcode for this device in Settings first. App Lock uses it."))
        #expect(authentication.prompts.isEmpty)
    }

    @Test("once open it doesn't ask again")
    func opensOnce() async {
        let authentication = FakeAuthenticationPort()
        let gate = ShareGateModel(isLockEnabled: { true }, authentication: authentication)
        await gate.check()
        await gate.check()
        #expect(authentication.prompts.count == 1)
    }
}
