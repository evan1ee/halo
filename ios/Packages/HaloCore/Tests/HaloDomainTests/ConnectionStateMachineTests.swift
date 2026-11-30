import Testing
@testable import HaloDomain

@Suite("ConnectionStateMachine")
struct ConnectionStateMachineTests {
    private final class Harness {
        var machine = ConnectionStateMachine()
        var epoch: UInt64 = 0

        /// Applies a loop report and remembers the epoch of any grace period it starts.
        @discardableResult
        func loop(_ status: SyncStatus) -> ConnectionStateMachine.Effect {
            let effect = machine.apply(.loop(status))
            if case .startGrace(let started) = effect { epoch = started }
            return effect
        }

        func graceElapses() { machine.apply(.graceElapsed(epoch: epoch)) }
    }

    @Test("launch never says offline: initializing, connecting, then connected")
    func launch() {
        let h = Harness()
        #expect(h.machine.state == .initializing)
        h.loop(.connecting)
        #expect(h.machine.state == .connecting)
        h.loop(.running)
        #expect(h.machine.state == .connected)
    }

    @Test("a slow initial catch-up shows no banner state")
    func slowCatchUp() {
        let h = Harness()
        h.loop(.connecting)
        h.graceElapses()  // no trouble: nothing to present
        #expect(h.machine.state == .connecting)
    }

    @Test("one failed request with its retry in flight past the grace is reconnecting, never offline (launch regression)")
    func singleFailureIsNotOffline() {
        let h = Harness()
        h.loop(.connecting)
        #expect(h.loop(.unreachable) == .startGrace(epoch: h.epoch))
        #expect(h.machine.state == .connecting)
        h.loop(.connecting)
        h.graceElapses()
        #expect(h.machine.state == .reconnecting)
        h.loop(.connecting)
        #expect(h.machine.state == .reconnecting)
        h.loop(.running)
        #expect(h.machine.state == .connected)
    }

    @Test("two server failures past the grace are offline: server unreachable")
    func twoFailures() {
        let h = Harness()
        h.loop(.running)
        h.loop(.unreachable)
        h.loop(.connecting)
        h.graceElapses()
        #expect(h.machine.state == .reconnecting)
        h.loop(.unreachable)
        #expect(h.machine.state == .offline(.serverUnreachable))
    }

    @Test("two failures inside the grace become offline when the grace ends")
    func twoFailuresBeforeGrace() {
        let h = Harness()
        h.loop(.running)
        h.loop(.unreachable)
        h.loop(.unreachable)
        #expect(h.machine.state == .connected)
        h.graceElapses()
        #expect(h.machine.state == .offline(.serverUnreachable))
    }

    @Test("no network past the grace is offline: no network; the path coming back is reconnecting, then connected")
    func noNetwork() {
        let h = Harness()
        h.loop(.running)
        h.loop(.offline)
        #expect(h.machine.state == .connected)
        h.graceElapses()
        #expect(h.machine.state == .offline(.noNetwork))
        h.loop(.connecting)
        #expect(h.machine.state == .reconnecting)
        h.loop(.running)
        #expect(h.machine.state == .connected)
    }

    @Test("a transient failure resolved within the grace never leaves connected")
    func transient() {
        let h = Harness()
        h.loop(.running)
        var seen: [ConnectionState] = [h.machine.state]
        for status in [SyncStatus.unreachable, .connecting, .running] {
            h.loop(status)
            seen.append(h.machine.state)
        }
        #expect(seen.allSatisfy { $0 == .connected })
    }

    @Test("a grace from before a success is ignored")
    func staleGrace() {
        let h = Harness()
        h.loop(.running)
        h.loop(.unreachable)
        let stale = h.epoch
        h.loop(.running)
        h.loop(.unreachable)  // a new trouble, a new grace
        h.machine.apply(.graceElapsed(epoch: stale))
        #expect(h.machine.state == .connected)
    }

    @Test("success cancels a running grace; reset clears everything")
    func resetAndCancel() {
        let h = Harness()
        h.loop(.running)
        h.loop(.offline)
        #expect(h.loop(.running) == .cancelGrace)
        h.loop(.offline)
        h.graceElapses()
        #expect(h.machine.state == .offline(.noNetwork))
        #expect(h.machine.apply(.reset) == .none)
        #expect(h.machine.state == .initializing)
        h.loop(.connecting)
        #expect(h.machine.state == .connecting)  // the old trouble does not leak into the next account
        h.graceElapses()
        #expect(h.machine.state == .connecting)
    }

    @Test("a stop clears the state and cancels the grace")
    func stopped() {
        let h = Harness()
        h.loop(.running)
        h.loop(.unreachable)
        #expect(h.loop(.stopped) == .cancelGrace)
        #expect(h.machine.state == .initializing)
    }

    @Test("offline: server unreachable does not flicker while the loop retries")
    func noFlicker() {
        let h = Harness()
        h.loop(.running)
        h.loop(.unreachable)
        h.loop(.unreachable)
        h.graceElapses()
        #expect(h.machine.state == .offline(.serverUnreachable))
        for _ in 0..<3 {
            h.loop(.connecting)
            #expect(h.machine.state == .offline(.serverUnreachable))
            h.loop(.unreachable)
            #expect(h.machine.state == .offline(.serverUnreachable))
        }
    }

    @Test("a failed loop is reconnecting, never offline")
    func failedLoop() {
        let h = Harness()
        h.loop(.running)
        h.loop(.failed)
        h.graceElapses()
        #expect(h.machine.state == .reconnecting)
        h.loop(.failed)
        #expect(h.machine.state == .reconnecting)
    }
}
