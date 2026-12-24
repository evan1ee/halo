import Foundation
import HaloDomain
import Testing
@testable import HaloMatrixAdapter

@Suite("InteractiveEventExtractor pending cache", .serialized)
struct InteractiveEventExtractorTests {
    @Test("remembers pending roots by body, guards forgets by token, and clears on reset")
    func pendingEnvelopeLifecycle() throws {
        InteractiveEventExtractor.clearCache()
        defer { InteractiveEventExtractor.clearCache() }

        let body = "🎆 sent fireworks"
        let first = InteractiveEnvelope(
            role: .root,
            kind: .effect,
            version: 1,
            data: try JSONEncoder().encode(EffectModule.Root(effect: .fireworkBurst, seed: 1))
        )
        let second = InteractiveEnvelope(
            role: .root,
            kind: .effect,
            version: 1,
            data: try JSONEncoder().encode(EffectModule.Root(effect: .fireworkBurst, seed: 2))
        )

        let firstToken = InteractiveEventExtractor.rememberSent(body: body, envelope: first)
        #expect(InteractiveEventExtractor.pendingEnvelope(forBody: body) == first)

        let secondToken = InteractiveEventExtractor.rememberSent(body: body, envelope: second)
        #expect(InteractiveEventExtractor.pendingEnvelope(forBody: body) == second)

        // A stale failure from the earlier send must not evict the newer send sharing the same fallback text.
        InteractiveEventExtractor.forgetSent(body: body, token: firstToken)
        #expect(InteractiveEventExtractor.pendingEnvelope(forBody: body) == second)

        InteractiveEventExtractor.forgetSent(body: body, token: secondToken)
        #expect(InteractiveEventExtractor.pendingEnvelope(forBody: body) == nil)

        InteractiveEventExtractor.rememberSent(body: body, envelope: first)
        InteractiveEventExtractor.clearCache()
        #expect(InteractiveEventExtractor.pendingEnvelope(forBody: body) == nil)
    }
}
