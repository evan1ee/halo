import Testing
@testable import HaloDesignSystem

@Suite("Top fade")
struct TopFadeTests {
    @Test("content is nearly gone behind the clock and fully there at the bottom of the bar")
    func coversTheClock() {
        let stops = HaloTopFade.stops
        #expect(stops.filter { $0.location <= 0.42 }.allSatisfy { $0.opacity >= 0.9 })
        #expect(stops.last?.opacity == 0 && stops.last?.location == 1)
        #expect(zip(stops, stops.dropFirst()).allSatisfy { $0.opacity >= $1.opacity && $0.location < $1.location })
    }

    @Test("bottom fade starts strong behind the search pill and fades monotonically to clear")
    func bottomFadeCoversSearchArea() {
        let stops = HaloBottomFade.stops
        #expect(stops.first.map { $0.location == 0 && $0.opacity >= 0.9 } == true)
        #expect(stops.last.map { $0.location == 1 && $0.opacity == 0 } == true)
        #expect(zip(stops, stops.dropFirst()).allSatisfy { $0.opacity >= $1.opacity && $0.location < $1.location })
    }
}
