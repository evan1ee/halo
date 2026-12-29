import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

@MainActor
@Suite("AppLockCoordinator (M20-15, D147)")
struct AppLockCoordinatorTests {
    private struct Rig {
        let coordinator: AppLockCoordinator
        let preferences: PreferencesStore
        let authentication: FakeAuthenticationPort
        let clock: FakeAppLockClock
        let state: FakeAppLockStatePort
        let flag: FakeAppLockSharedFlag
    }

    private func make(
        enabled: Bool = false, delay: AppLockDelay = .oneMinute, hasPasscode: Bool = true, answers: [HaloError?] = [nil],
        stored: AppLockStamp? = nil, flag initialFlag: Bool? = nil
    ) -> Rig {
        let preferences = PreferencesStore(port: FakePreferencesPort(initial: PreferencesSnapshot(appLockEnabled: enabled, appLockDelay: delay)))
        let authentication = FakeAuthenticationPort(hasPasscode: hasPasscode, answers: answers)
        let clock = FakeAppLockClock()
        let state = FakeAppLockStatePort(stored)
        let flag = FakeAppLockSharedFlag(initialFlag ?? enabled)
        let coordinator = AppLockCoordinator(
            preferences: preferences, authentication: authentication, clock: clock, state: state, sharedFlag: flag)
        return Rig(coordinator: coordinator, preferences: preferences, authentication: authentication, clock: clock, state: state, flag: flag)
    }

    // MARK: Locking

    @Test("a first launch with App Lock on starts locked; with it off it never locks")
    func firstLaunch() {
        #expect(make(enabled: true).coordinator.isLocked)
        let off = make(enabled: false)
        off.coordinator.sceneDidEnterBackground()
        off.clock.advance(by: 86_400)
        off.coordinator.sceneDidBecomeActive()
        #expect(!off.coordinator.isLocked)
    }

    @Test("it locks once the chosen delay has passed in the background and not before")
    func locksAfterTheDelay() async {
        let rig = make(enabled: true, delay: .fiveMinutes)
        await rig.coordinator.unlock()
        #expect(!rig.coordinator.isLocked)
        rig.coordinator.sceneDidEnterBackground()
        rig.clock.advance(by: 299)
        rig.coordinator.sceneDidBecomeActive()
        #expect(!rig.coordinator.isLocked)
        rig.coordinator.sceneDidEnterBackground()
        rig.clock.advance(by: 300)
        rig.coordinator.sceneDidBecomeActive()
        #expect(rig.coordinator.isLocked)
    }

    @Test("changing the date can't keep it open; a restart locks")
    func clockChangeAndRestart() async {
        let rig = make(enabled: true, delay: .fifteenMinutes)
        await rig.coordinator.unlock()
        rig.coordinator.sceneDidEnterBackground()
        rig.clock.advance(by: 1_000)
        rig.clock.setWall(0)
        rig.coordinator.sceneDidBecomeActive()
        #expect(rig.coordinator.isLocked)

        await rig.coordinator.unlock()
        rig.coordinator.sceneDidEnterBackground()
        rig.clock.restart()
        rig.coordinator.sceneDidBecomeActive()
        #expect(rig.coordinator.isLocked)
    }

    @Test("the time it went to the background survives the process: a restart inside the delay opens, after it locks")
    func stampSurvivesTheProcess() async {
        let first = make(enabled: true, delay: .fifteenMinutes)
        await first.coordinator.unlock()
        first.coordinator.sceneDidEnterBackground()
        let stored = first.state.loadBackgroundedAt()
        #expect(stored != nil)

        let soon = make(enabled: true, delay: .fifteenMinutes, stored: first.clock.now())
        soon.clock.advance(by: 60)
        soon.coordinator.sceneDidBecomeActive()
        #expect(!soon.coordinator.isLocked)

        let late = make(enabled: true, delay: .fifteenMinutes, stored: first.clock.now())
        late.clock.advance(by: 1_000)
        late.coordinator.sceneDidBecomeActive()
        #expect(late.coordinator.isLocked)
        #expect(late.state.loadBackgroundedAt() == nil)
    }

    @Test("coming to the front clears the stored stamp, so a crash in the foreground locks the next launch")
    func foregroundClearsTheStamp() async {
        let rig = make(enabled: true)
        await rig.coordinator.unlock()
        rig.coordinator.sceneDidEnterBackground()
        #expect(rig.state.loadBackgroundedAt() != nil)
        rig.coordinator.sceneDidBecomeActive()
        #expect(rig.state.loadBackgroundedAt() == nil)
    }

    // MARK: Unlocking

    @Test("unlock opens it after the device authenticated, with the reason on the prompt")
    func unlockSucceeds() async {
        let rig = make(enabled: true)
        await rig.coordinator.unlock()
        #expect(!rig.coordinator.isLocked && rig.coordinator.message == nil)
        #expect(rig.authentication.prompts == ["Unlock Halo"])
    }

    @Test("a failed check stays locked and says so; a dismissed prompt stays locked quietly; a later success opens it")
    func failedAuthenticationStaysLocked() async {
        let rig = make(enabled: true, answers: [.forbidden, .cancelled, nil])
        await rig.coordinator.unlock()
        #expect(rig.coordinator.isLocked)
        #expect(rig.coordinator.message == "Couldn't confirm it's you. Try again.")
        await rig.coordinator.unlock()
        #expect(rig.coordinator.isLocked && rig.coordinator.message == nil)
        await rig.coordinator.unlock()
        #expect(!rig.coordinator.isLocked)
    }

    @Test("arriving locked asks once by itself; a dismissed check doesn't ask again until Halo was in the background")
    func asksOnArrival() async {
        let rig = make(enabled: true, delay: .immediately, answers: [.cancelled, nil])
        rig.coordinator.sceneDidBecomeActive()
        await rig.coordinator.unlockOnArrival()
        #expect(rig.coordinator.isLocked)
        #expect(rig.authentication.prompts.count == 1)
        rig.coordinator.sceneDidBecomeActive()  // the prompt's own inactive/active round trip
        await rig.coordinator.unlockOnArrival()
        #expect(rig.authentication.prompts.count == 1)

        rig.coordinator.sceneDidEnterBackground()
        rig.coordinator.sceneDidBecomeActive()
        await rig.coordinator.unlockOnArrival()
        #expect(!rig.coordinator.isLocked)
        #expect(rig.authentication.prompts.count == 2)

        let open = make(enabled: false)
        await open.coordinator.unlockOnArrival()
        #expect(open.authentication.prompts.isEmpty)
    }

    @Test("Unlock is offered only after the check on arrival ended without opening Halo, never before or during it")
    func offersUnlockOnlyAfterTheArrivalCheck() async {
        let rig = make(enabled: true, delay: .immediately, answers: [.cancelled, nil])
        rig.coordinator.sceneDidBecomeActive()
        #expect(rig.coordinator.isLocked && !rig.coordinator.offersUnlock, "arriving: the device is about to check")
        await rig.coordinator.unlockOnArrival()
        #expect(rig.coordinator.offersUnlock, "a dismissed check leaves the button")
        rig.coordinator.sceneDidEnterBackground()
        #expect(!rig.coordinator.offersUnlock, "leaving: the app switcher's picture has no button")
        rig.coordinator.sceneDidBecomeActive()
        await rig.coordinator.unlockOnArrival()
        #expect(!rig.coordinator.isLocked && !rig.coordinator.offersUnlock)
    }

    @Test("unlock does nothing while it isn't locked")
    func unlockWhenOpen() async {
        let rig = make(enabled: false)
        await rig.coordinator.unlock()
        #expect(rig.authentication.prompts.isEmpty)
    }

    // MARK: Switching

    @Test("turning it on needs a successful check, then the preference, the shared flag and the open state follow")
    func turnOn() async {
        let rig = make(enabled: false)
        let changed = await rig.coordinator.setEnabled(true)
        #expect(changed && rig.coordinator.isEnabled && !rig.coordinator.isLocked)
        #expect(rig.coordinator.timesTurnedOn == 1)
        #expect(rig.preferences.appLockEnabled && rig.flag.isEnabled)
        #expect(rig.authentication.prompts == ["Turn on App Lock"])
    }

    @Test("a failed or dismissed check leaves it off, and the extensions' flag too")
    func turnOnRefused() async {
        let failed = make(enabled: false, answers: [.forbidden])
        #expect(await failed.coordinator.setEnabled(true) == false)
        #expect(!failed.coordinator.isEnabled && !failed.preferences.appLockEnabled && !failed.flag.isEnabled)
        #expect(failed.coordinator.message != nil && failed.coordinator.timesTurnedOn == 0)

        let dismissed = make(enabled: false, answers: [.cancelled])
        #expect(await dismissed.coordinator.setEnabled(true) == false)
        #expect(!dismissed.coordinator.isEnabled && dismissed.coordinator.message == nil)
    }

    @Test("a device without a passcode keeps it off and explains, without showing a prompt")
    func noPasscode() async {
        let rig = make(enabled: false, hasPasscode: false)
        #expect(await rig.coordinator.setEnabled(true) == false)
        #expect(!rig.coordinator.isEnabled && !rig.flag.isEnabled)
        #expect(rig.coordinator.message == "Set a passcode for this device in Settings first. App Lock uses it.")
        #expect(rig.authentication.prompts.isEmpty)
    }

    @Test("turning it off needs a successful check too; refused, it stays on")
    func turnOff() async {
        let rig = make(enabled: true)
        await rig.coordinator.unlock()
        #expect(!rig.coordinator.isLocked)
        rig.authentication.setAnswers([.forbidden, nil])
        #expect(await rig.coordinator.setEnabled(false) == false)
        #expect(rig.coordinator.isEnabled && rig.preferences.appLockEnabled && rig.flag.isEnabled)
        #expect(rig.authentication.prompts.last == "Turn off App Lock")

        #expect(await rig.coordinator.setEnabled(false))
        #expect(!rig.coordinator.isEnabled && !rig.preferences.appLockEnabled && !rig.flag.isEnabled)
        #expect(rig.state.loadBackgroundedAt() == nil)
    }

    @Test("turning it on while already on asks for nothing")
    func alreadyOn() async {
        let rig = make(enabled: true)
        #expect(await rig.coordinator.setEnabled(true) == false)
        #expect(rig.authentication.prompts.isEmpty)
    }

    @Test("the delay is stored with the preferences and applies at once")
    func delayChoice() async {
        let rig = make(enabled: true, delay: .oneHour)
        await rig.coordinator.unlock()
        rig.coordinator.setDelay(.immediately)
        #expect(rig.preferences.appLockDelay == .immediately && rig.coordinator.delay == .immediately)
        rig.coordinator.sceneDidEnterBackground()
        rig.coordinator.sceneDidBecomeActive()
        #expect(rig.coordinator.isLocked)
    }

    @Test("the shared flag follows the stored preference at launch")
    func flagFollowsPreference() {
        #expect(make(enabled: true, flag: false).flag.isEnabled)
        #expect(!make(enabled: false, flag: true).flag.isEnabled)
    }
}
