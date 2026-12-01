import Foundation
import HaloDomain
import HaloFoundation
import LocalAuthentication
import Testing
@testable import HaloPlatform

@Suite("App Lock platform pieces (M20-15, D147)")
struct AppLockPlatformTests {
    private func defaults() throws -> (UserDefaults, String) {
        let name = "one.mbm.halo.tests.applock.\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: name)), name)
    }

    @Test("LocalAuthentication errors map to Halo's: dismissed, no passcode, not recognised, anything else")
    func errorMapping() {
        func laError(_ code: LAError.Code) -> NSError { NSError(domain: LAError.errorDomain, code: code.rawValue) }
        #expect(LocalAuthenticationPort.mapped(laError(.userCancel)) == .cancelled)
        #expect(LocalAuthenticationPort.mapped(laError(.systemCancel)) == .cancelled)
        #expect(LocalAuthenticationPort.mapped(laError(.appCancel)) == .cancelled)
        #expect(LocalAuthenticationPort.mapped(laError(.passcodeNotSet)) == .unsupported("NO_PASSCODE"))
        #expect(LocalAuthenticationPort.mapped(laError(.authenticationFailed)) == .forbidden)
        #expect(LocalAuthenticationPort.mapped(laError(.biometryLockout)) == .forbidden)
        #expect(LocalAuthenticationPort.mapped(laError(.notInteractive)) == .internal(code: "LA_\(LAError.Code.notInteractive.rawValue)"))
        #expect(LocalAuthenticationPort.mapped(NSError(domain: "other", code: 1)) == .internal(code: "LA_UNKNOWN"))
        #expect(LocalAuthenticationPort.mapped(nil) == .internal(code: "LA_UNKNOWN"))
    }

    @Test("the system clock's monotonic reading only goes forward, next to a plausible wall clock")
    func clock() {
        let clock = SystemAppLockClock()
        let first = clock.now()
        let second = clock.now()
        #expect(second.monotonic >= first.monotonic)
        #expect(first.monotonic > 0)
        #expect(abs(first.wall - Date().timeIntervalSince1970) < 5)
    }

    @Test("the stamp of the last background survives a new store over the same defaults, and clears")
    func stampStore() throws {
        let (suite, name) = try defaults()
        defer { suite.removePersistentDomain(forName: name) }
        #expect(UserDefaultsAppLockStateStore(defaults: suite).loadBackgroundedAt() == nil)
        let stamp = AppLockStamp(wall: 1_700_000_000.5, monotonic: 1234.25)
        UserDefaultsAppLockStateStore(defaults: suite).saveBackgroundedAt(stamp)
        #expect(UserDefaultsAppLockStateStore(defaults: suite).loadBackgroundedAt() == stamp)
        UserDefaultsAppLockStateStore(defaults: suite).saveBackgroundedAt(nil)
        #expect(UserDefaultsAppLockStateStore(defaults: suite).loadBackgroundedAt() == nil)
    }

    @Test("the App Group flag is off until the app turns it on, and the extensions read the same value")
    func sharedFlag() throws {
        let name = "one.mbm.halo.tests.applockflag.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        let app = AppLockSharedFlag(suiteName: name)
        let extensionSide = AppLockSharedFlag(suiteName: name)
        #expect(!extensionSide.isEnabled)
        app.setEnabled(true)
        #expect(extensionSide.isEnabled)
        app.setEnabled(false)
        #expect(!extensionSide.isEnabled)
    }

    #if DEBUG
    @Test("the scripted check plays its answers in order and repeats the last (UI-test hook)")
    func scriptedAnswers() async throws {
        let (suite, name) = try defaults()
        defer { suite.removePersistentDomain(forName: name) }
        #expect(ScriptedAuthenticationPort(defaults: suite) == nil)
        suite.set("fail,cancel,success", forKey: ScriptedAuthenticationPort.argumentKey)
        let port = try #require(ScriptedAuthenticationPort(defaults: suite))
        #expect(port.canAuthenticate())
        await #expect(throws: HaloError.forbidden) { try await port.authenticate(reason: "x") }
        await #expect(throws: HaloError.cancelled) { try await port.authenticate(reason: "x") }
        try await port.authenticate(reason: "x")
        try await port.authenticate(reason: "x")
        suite.set("nopasscode", forKey: ScriptedAuthenticationPort.argumentKey)
        #expect(try #require(ScriptedAuthenticationPort(defaults: suite)).canAuthenticate() == false)
    }

    @Test("the reset hook forgets App Lock's stored switch, delay and stamp only when asked")
    func resetHook() throws {
        let (suite, name) = try defaults()
        defer { suite.removePersistentDomain(forName: name) }
        let flag = AppLockSharedFlag(suiteName: name + ".group")
        defer { UserDefaults(suiteName: name + ".group")?.removePersistentDomain(forName: name + ".group") }
        UserDefaultsPreferencesStore(defaults: suite).save(PreferencesSnapshot(appLockEnabled: true, appLockDelay: .oneHour))
        UserDefaultsAppLockStateStore(defaults: suite).saveBackgroundedAt(AppLockStamp(wall: 1, monotonic: 1))
        flag.setEnabled(true)

        ScriptedAuthenticationPort.resetIfRequested(defaults: suite, sharedFlag: flag)
        #expect(UserDefaultsPreferencesStore(defaults: suite).load().appLockEnabled)

        suite.set(true, forKey: ScriptedAuthenticationPort.resetKey)
        ScriptedAuthenticationPort.resetIfRequested(defaults: suite, sharedFlag: flag)
        let loaded = UserDefaultsPreferencesStore(defaults: suite).load()
        #expect(!loaded.appLockEnabled && loaded.appLockDelay == .oneMinute)
        #expect(UserDefaultsAppLockStateStore(defaults: suite).loadBackgroundedAt() == nil)
        #expect(!flag.isEnabled)
    }
    #endif
}
