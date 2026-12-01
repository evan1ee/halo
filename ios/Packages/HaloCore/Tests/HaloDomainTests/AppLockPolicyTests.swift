import Foundation
import Testing
@testable import HaloDomain

@Suite("AppLockPolicy (M20-15, D147)")
struct AppLockPolicyTests {
    /// Wall and monotonic seconds, both moving together unless a test says otherwise.
    private func stamp(_ seconds: TimeInterval, wallOffset: TimeInterval = 0) -> AppLockStamp {
        AppLockStamp(wall: 1_700_000_000 + seconds + wallOffset, monotonic: 10_000 + seconds)
    }

    private func running(_ delay: AppLockDelay, enabled: Bool = true) -> AppLockPolicy {
        var policy = AppLockPolicy(isEnabled: enabled, delay: delay, backgroundedAt: stamp(0), now: stamp(0))
        policy.unlock()
        return policy
    }

    @Test("every delay: still open one second before it, locked at it", arguments: AppLockDelay.allCases)
    func eachDelay(delay: AppLockDelay) {
        var early = running(delay)
        early.didEnterBackground(at: stamp(100))
        early.didBecomeActive(at: stamp(100 + max(delay.seconds - 1, 0)))
        #expect(delay == .immediately ? early.isLocked : !early.isLocked)

        var due = running(delay)
        due.didEnterBackground(at: stamp(100))
        due.didBecomeActive(at: stamp(100 + delay.seconds))
        #expect(due.isLocked)
    }

    @Test("the delays are immediately, 1, 5, 15 minutes and 1 hour; the default is 1 minute")
    func delays() {
        #expect(AppLockDelay.allCases.map(\.seconds) == [0, 60, 300, 900, 3600])
        #expect(AppLockDelay.default == .oneMinute)
    }

    @Test("a pause that wasn't the background (Control Centre, the Face ID sheet) never locks")
    func inactiveIsNotBackground() {
        var policy = running(.immediately)
        policy.didBecomeActive(at: stamp(5_000))
        #expect(!policy.isLocked)
    }

    @Test("the delay is measured from the first time Halo went to the background")
    func firstBackgroundCounts() {
        var policy = running(.fiveMinutes)
        policy.didEnterBackground(at: stamp(10))
        policy.didEnterBackground(at: stamp(250))
        policy.didBecomeActive(at: stamp(310))
        #expect(policy.isLocked)
    }

    @Test("a short visit to the foreground starts the delay over")
    func comingBackResetsTheDelay() {
        var policy = running(.fiveMinutes)
        policy.didEnterBackground(at: stamp(0))
        policy.didBecomeActive(at: stamp(200))
        #expect(!policy.isLocked && policy.backgroundedAt == nil)
        policy.didEnterBackground(at: stamp(210))
        policy.didBecomeActive(at: stamp(210 + 299))
        #expect(!policy.isLocked)
    }

    @Test("setting the clock forward can only lock sooner")
    func clockForward() {
        var policy = running(.oneHour)
        policy.didEnterBackground(at: stamp(0))
        policy.didBecomeActive(at: stamp(30, wallOffset: 7_200))
        #expect(policy.isLocked)
    }

    @Test("setting the clock back can't keep Halo open: the monotonic clock still runs out")
    func clockBack() {
        var policy = running(.fifteenMinutes)
        policy.didEnterBackground(at: stamp(0))
        policy.didBecomeActive(at: stamp(901, wallOffset: -86_400))
        #expect(policy.isLocked)
    }

    @Test("with the clock set back and little time passed it stays open")
    func clockBackShortStay() {
        var policy = running(.fifteenMinutes)
        policy.didEnterBackground(at: stamp(0))
        policy.didBecomeActive(at: stamp(60, wallOffset: -86_400))
        #expect(!policy.isLocked)
    }

    @Test("a restart (the monotonic clock behind the stamp) locks, whatever the wall clock says")
    func restart() {
        let before = AppLockStamp(wall: 1_700_000_000, monotonic: 90_000)
        let after = AppLockStamp(wall: 1_700_000_005, monotonic: 20)
        var policy = AppLockPolicy(isEnabled: true, delay: .oneHour, backgroundedAt: before, now: before)
        #expect(!policy.isLocked)
        policy.didBecomeActive(at: after)
        #expect(policy.isLocked)
        #expect(AppLockPolicy(isEnabled: true, delay: .oneHour, backgroundedAt: before, now: after).isLocked)
    }

    @Test("a first launch with App Lock on is locked; with it off it never is")
    func firstLaunch() {
        #expect(AppLockPolicy(isEnabled: true, delay: .oneHour, backgroundedAt: nil, now: stamp(0)).isLocked)
        var off = AppLockPolicy(isEnabled: false, delay: .immediately, backgroundedAt: nil, now: stamp(0))
        #expect(!off.isLocked)
        off.didEnterBackground(at: stamp(1))
        off.didBecomeActive(at: stamp(10_000))
        #expect(!off.isLocked && off.backgroundedAt == nil)
    }

    @Test("a cold start inside the delay since the last background stays open; after it, locked")
    func coldStartHonoursTheDelay() {
        #expect(!AppLockPolicy(isEnabled: true, delay: .fifteenMinutes, backgroundedAt: stamp(0), now: stamp(600)).isLocked)
        #expect(AppLockPolicy(isEnabled: true, delay: .fifteenMinutes, backgroundedAt: stamp(0), now: stamp(900)).isLocked)
    }

    @Test("a process started early for a push is checked again when the person opens Halo")
    func coldStartThenLateOpen() {
        var policy = AppLockPolicy(isEnabled: true, delay: .fiveMinutes, backgroundedAt: stamp(0), now: stamp(10))
        #expect(!policy.isLocked)
        policy.didBecomeActive(at: stamp(4_000))
        #expect(policy.isLocked)
    }

    @Test("a locked Halo stays locked in the foreground and after going to the background again")
    func lockedStaysLocked() {
        var policy = AppLockPolicy(isEnabled: true, delay: .oneMinute, backgroundedAt: nil, now: stamp(0))
        policy.didBecomeActive(at: stamp(1))
        #expect(policy.isLocked)
        policy.didEnterBackground(at: stamp(2))
        #expect(policy.isLocked && policy.backgroundedAt == nil)
        policy.didBecomeActive(at: stamp(3))
        #expect(policy.isLocked)
    }

    @Test("unlocking opens it, and the next stay in the background starts a new delay")
    func unlock() {
        var policy = AppLockPolicy(isEnabled: true, delay: .oneMinute, backgroundedAt: nil, now: stamp(0))
        policy.unlock()
        #expect(!policy.isLocked)
        policy.didEnterBackground(at: stamp(10))
        policy.didBecomeActive(at: stamp(30))
        #expect(!policy.isLocked)
    }

    @Test("turning it on or off never locks at that moment and forgets the old stamp")
    func switching() {
        var policy = AppLockPolicy(isEnabled: false, delay: .oneMinute, backgroundedAt: nil, now: stamp(0))
        policy.setEnabled(true)
        #expect(policy.isEnabled && !policy.isLocked)
        policy.didEnterBackground(at: stamp(5))
        policy.setEnabled(false)
        #expect(!policy.isEnabled && !policy.isLocked && policy.backgroundedAt == nil)
    }

    @Test("a changed delay applies to the next stay in the background")
    func changingTheDelay() {
        var policy = running(.oneHour)
        policy.setDelay(.immediately)
        policy.didEnterBackground(at: stamp(0))
        policy.didBecomeActive(at: stamp(1))
        #expect(policy.isLocked)
    }
}
