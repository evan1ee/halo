import HaloDomain
import Testing

@Suite("OfflineHint")
struct OfflineHintTests {
    // `#expect` can't call a mutating function itself.
    private func expect(_ hint: inout OfflineHint, offline: Bool, _ step: OfflineHint.Step, at location: SourceLocation = #_sourceLocation) {
        let next = hint.next(systemOffline: offline)
        #expect(next == step, sourceLocation: location)
    }

    private func expectAnswered(_ hint: inout OfflineHint, disproves: Bool, at location: SourceLocation = #_sourceLocation) {
        let result = hint.answered()
        #expect(result == disproves, sourceLocation: location)
    }

    @Test("With a network the loop polls, whatever fails")
    func online() {
        var hint = OfflineHint()
        expect(&hint, offline: false, .poll)
        expectAnswered(&hint, disproves: false)
        hint.failed()
        expect(&hint, offline: false, .poll)
    }

    @Test("Really offline: one try before each long rest, never two in a row")
    func reallyOffline() {
        var hint = OfflineHint()
        var steps: [OfflineHint.Step] = []
        for _ in 0..<6 {
            let step = hint.next(systemOffline: true)
            steps.append(step)
            if step == .probe { hint.failed() }
        }
        #expect(steps == [.probe, .rest, .probe, .rest, .probe, .rest])
    }

    @Test("An answer while the system says offline proves it wrong once; the loop then polls until a request fails")
    func stuck() {
        var hint = OfflineHint()
        expect(&hint, offline: true, .probe)
        expectAnswered(&hint, disproves: true)
        expect(&hint, offline: true, .poll)
        expectAnswered(&hint, disproves: false)  // reported once
        expect(&hint, offline: true, .poll)
        hint.failed()
        expect(&hint, offline: true, .probe)
        hint.failed()
        expect(&hint, offline: true, .rest)
    }

    @Test("An answer from before the network went away doesn't prove the system wrong")
    func laterLoss() {
        var hint = OfflineHint()
        expect(&hint, offline: false, .poll)
        expectAnswered(&hint, disproves: false)
        expect(&hint, offline: true, .probe)
        hint.failed()
        expect(&hint, offline: true, .rest)
    }

    @Test("When the network is back the doubt is forgotten")
    func back() {
        var hint = OfflineHint()
        _ = hint.next(systemOffline: true)
        _ = hint.answered()
        expect(&hint, offline: false, .poll)
        expect(&hint, offline: true, .probe)
    }
}
