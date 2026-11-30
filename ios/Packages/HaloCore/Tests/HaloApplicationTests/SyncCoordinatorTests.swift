import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import HaloApplication

@Suite("SyncCoordinator")
struct SyncCoordinatorTests {
    private final class Sleeps: Sendable {
        let durations = Mutex<[Duration]>([])
        func record(_ duration: Duration) { durations.withLock { $0.append(duration) } }
    }

    /// A signed-in session and a coordinator over the fake port; sleeps are recorded, never waited.
    private func make() async throws -> (SyncCoordinator, FakeSyncPort, SessionCoordinator, Sleeps) {
        let sessionPort = FakeSessionPort()
        let url = try #require(URL(string: "https://example.org"))
        sessionPort.addServer("example.org", ServerDetails(homeserverURL: url, supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true))
        sessionPort.addAccount(.init(localpart: "alice", password: "pw"))
        let session = SessionCoordinator(port: sessionPort, keychain: InMemoryKeychain())
        await session.start()
        let port = FakeSyncPort()
        let sleeps = Sleeps()
        let coordinator = SyncCoordinator(port: port, session: session, sleep: { if $0 != ConnectionStateMachine.grace { sleeps.record($0) } })  // restart delays only; a grace period ends at once
        await coordinator.begin()
        return (coordinator, port, session, sleeps)
    }

    private func signIn(_ session: SessionCoordinator) async {
        await session.discover(server: "example.org")
        await session.loginPassword(username: "alice", password: "pw")
    }

    /// Yields until `condition` holds (bounded, no sleeping); robust against states that pass quickly.
    private func eventually(_ condition: @Sendable () async -> Bool) async -> Bool {
        for _ in 0..<200_000 {
            if await condition() { return true }
            await Task.yield()
        }
        return false
    }

    private func until(_ coordinator: SyncCoordinator, _ status: SyncStatus) async {
        for await value in await coordinator.statuses() where value == status { return }
    }

    @Test("sync runs only while signed in and in the foreground")
    func foregroundAndSession() async throws {
        let (coordinator, port, session, _) = try await make()
        await coordinator.setForeground(true)
        #expect(port.startCalls == 0)  // no session yet
        await signIn(session)
        await until(coordinator, .running)
        #expect(port.startCalls == 1)
        await coordinator.setForeground(false)
        #expect(port.stopCalls == 1)
        await coordinator.setForeground(true)
        await until(coordinator, .running)
        #expect(port.startCalls == 2)
    }

    @Test("signing out stops the loop")
    func logoutStops() async throws {
        let (coordinator, port, session, _) = try await make()
        await signIn(session)
        await coordinator.setForeground(true)
        await until(coordinator, .running)
        await session.logout()
        await until(coordinator, .stopped)
        #expect(port.stopCalls >= 1)
    }

    @Test("a failed loop restarts with doubling delays and the counter resets once it runs again")
    func backoff() async throws {
        let (coordinator, port, session, sleeps) = try await make()
        await signIn(session)
        await coordinator.setForeground(true)
        await until(coordinator, .running)
        port.report(.failed)
        #expect(await eventually { sleeps.durations.withLock { $0 }.count == 1 && port.status == .running })  // restarted
        #expect(sleeps.durations.withLock { $0 } == [.seconds(1)])
        port.report(.failed)
        #expect(await eventually { sleeps.durations.withLock { $0 }.count == 2 && port.status == .running })
        #expect(sleeps.durations.withLock { $0 } == [.seconds(1), .seconds(1)])  // counter reset after running
    }

    private func untilConnection(_ coordinator: SyncCoordinator, _ state: ConnectionState) async {
        for await value in await coordinator.connectionStates() where value == state { return }
    }

    /// Reports `status` as the loop and waits until the coordinator has taken it (reports are coalesced when sent back to back).
    private func report(_ status: SyncStatus, _ port: FakeSyncPort, _ coordinator: SyncCoordinator) async {
        port.report(status)
        _ = await eventually { await coordinator.status == status }
    }

    /// A coordinator whose grace period ends only when the test says so.
    private func makeWithHeldGrace() async throws -> (SyncCoordinator, FakeSyncPort, Sleeps, AsyncStream<Void>.Continuation) {
        let sessionPort = FakeSessionPort()
        let url = try #require(URL(string: "https://example.org"))
        sessionPort.addServer("example.org", ServerDetails(homeserverURL: url, supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true))
        sessionPort.addAccount(.init(localpart: "alice", password: "pw"))
        let session = SessionCoordinator(port: sessionPort, keychain: InMemoryKeychain())
        await session.start()
        await signIn(session)
        let port = FakeSyncPort()
        let sleeps = Sleeps()
        let (gate, release) = AsyncStream<Void>.makeStream()
        let coordinator = SyncCoordinator(port: port, session: session, sleep: { duration in
            sleeps.record(duration)
            if duration == ConnectionStateMachine.grace {
                for await _ in gate { return }
                throw CancellationError()
            }
        })
        await coordinator.begin()
        await coordinator.setForeground(true)
        await untilConnection(coordinator, .connected)
        return (coordinator, port, sleeps, release)
    }

    private func graceCount(_ sleeps: Sleeps) -> Int { sleeps.durations.withLock { $0.filter { $0 == ConnectionStateMachine.grace }.count } }

    @Test("a dropped request that the next one replaces never tells the user anything (founder report on iPhone)")
    func briefOutageIsQuiet() async throws {
        let (coordinator, port, sleeps, release) = try await makeWithHeldGrace()
        await report(.unreachable, port, coordinator)
        #expect(await eventually { graceCount(sleeps) == 1 })
        #expect(await coordinator.connection == .connected)
        await report(.running, port, coordinator)
        for _ in 0..<1_000 { await Task.yield() }
        release.yield()  // the grace period that was running would end now
        for _ in 0..<1_000 { await Task.yield() }
        #expect(await coordinator.connection == .connected)
    }

    @Test("launch regression: one failed request with a slow retry in flight is reconnecting, never offline")
    func slowRetryIsNotOffline() async throws {
        let (coordinator, port, sleeps, release) = try await makeWithHeldGrace()
        let seen = Mutex<[ConnectionState]>([])
        let recorder = Task {
            for await state in await coordinator.connectionStates() { seen.withLock { $0.append(state) } }
        }
        defer { recorder.cancel() }
        await report(.unreachable, port, coordinator)
        await report(.connecting, port, coordinator)  // the retry is in flight and takes a while
        #expect(await eventually { graceCount(sleeps) == 1 })
        release.yield()
        await untilConnection(coordinator, .reconnecting)
        await report(.running, port, coordinator)
        await untilConnection(coordinator, .connected)
        #expect(!seen.withLock { $0 }.contains { if case .offline = $0 { true } else { false } })
    }

    @Test("an outage that outlasts the grace period is reported once, however often the loop reports it")
    func lastingOutageIsReported() async throws {
        let (coordinator, port, sleeps, release) = try await makeWithHeldGrace()
        await report(.offline, port, coordinator)
        #expect(await eventually { graceCount(sleeps) == 1 })
        port.report(.offline)
        for _ in 0..<1_000 { await Task.yield() }
        #expect(graceCount(sleeps) == 1)
        release.yield()
        await untilConnection(coordinator, .offline(.noNetwork))
        await report(.running, port, coordinator)
        await untilConnection(coordinator, .connected)
    }

    @Test("stopping during the grace period leaves no late notice")
    func stopCancelsTheNotice() async throws {
        let (coordinator, port, sleeps, release) = try await makeWithHeldGrace()
        await report(.offline, port, coordinator)
        #expect(await eventually { graceCount(sleeps) == 1 })
        await coordinator.setForeground(false)
        await until(coordinator, .stopped)
        release.yield()
        for _ in 0..<1_000 { await Task.yield() }
        #expect(await coordinator.status == .stopped)
        #expect(await coordinator.connection == .initializing)
    }

    @Test("a report that arrives while the app is in the background is ignored")
    func staleReportIsIgnored() async throws {
        let (coordinator, port, _, _) = try await makeWithHeldGrace()
        await coordinator.setForeground(false)
        await until(coordinator, .stopped)
        port.report(.unreachable)
        for _ in 0..<1_000 { await Task.yield() }
        #expect(await coordinator.status == .stopped)
        #expect(await coordinator.connection == .initializing)
    }

    @Test("signing out resets the connection state")
    func signOutResets() async throws {
        let (coordinator, port, session, _) = try await make()
        await signIn(session)
        await coordinator.setForeground(true)
        await until(coordinator, .running)
        await report(.offline, port, coordinator)  // `make` ends every grace period at once
        await untilConnection(coordinator, .offline(.noNetwork))
        await session.logout()
        await untilConnection(coordinator, .initializing)
    }

    @Test("the backoff doubles up to 60 s")
    func backoffSchedule() {
        let delays = (1...9).map { SyncCoordinator.backoff(afterFailures: $0) }
        #expect(delays == [1, 2, 4, 8, 16, 32, 60, 60, 60].map { Duration.seconds($0) })
    }

    @Test("a retryable start error is retried, a non-retryable one is not")
    func startErrors() async throws {
        let (coordinator, port, session, sleeps) = try await make()
        await signIn(session)
        port.failNextStart(with: .network(retryable: true))
        await coordinator.setForeground(true)
        await until(coordinator, .running)
        #expect(sleeps.durations.withLock { $0 }.count == 1)

        await coordinator.setForeground(false)
        port.failNextStart(with: .unauthorized(soft: false))
        let before = sleeps.durations.withLock { $0 }.count
        await coordinator.setForeground(true)
        #expect(sleeps.durations.withLock { $0 }.count == before)
    }

    @Test("syncOnceInBackground runs one bounded sync pass while backgrounded without starting the foreground loop")
    func backgroundSyncOnce() async throws {
        let (coordinator, port, session, _) = try await make()
        #expect(await coordinator.syncOnceInBackground() == false)
        #expect(port.syncOnceCalls == 0)

        await signIn(session)
        #expect(await eventually { await coordinator.syncOnceInBackground() })
        #expect(port.syncOnceCalls >= 1)
        #expect(port.startCalls == 0)
    }
}
