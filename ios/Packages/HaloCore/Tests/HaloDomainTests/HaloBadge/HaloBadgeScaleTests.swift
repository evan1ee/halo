import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// Scale gate (docs/badge/DESIGN.md §11, Phase 5): a busy room's history reduces fast enough to run on every refresh.
@Suite("HaloBadge scale")
struct HaloBadgeScaleTests {
    private typealias F = HaloBadgeFixture

    /// 40 badges, 2,000 awards to 2,000 members, every one answered: ~4,000 events and ~2,000 anchors.
    private static func busyRoom() throws -> HaloBadgeFixture {
        var fixture = HaloBadgeFixture()
        var definitions: [EventID] = []
        for badge in 0..<40 { definitions.append(fixture.define("badge_scale_\(badge)", name: "Badge \(badge)")) }
        for award in 0..<2_000 {
            let recipient = try UserID("@member\(award):x.org")
            let event = fixture.award("award_scale_\(award)", badge: "badge_scale_\(award % 40)", definition: definitions[award % 40],
                                      to: [recipient], message: nil)
            fixture.respond(award % 5 == 0 ? .decline : .accept, to: event, as: recipient, id: "response_\(award)")
        }
        return fixture
    }

    @Test func aBusyRoomReducesCorrectlyAndQuickly() throws {
        let fixture = try Self.busyRoom()
        let read = fixture.read
        let clock = ContinuousClock()
        var state: HaloBadgeRoomState?
        let elapsed = clock.measure { state = HaloBadgeReducer.reduce(read) }
        let reduced = try #require(state)
        #expect(reduced.badges.count == 40)
        #expect(reduced.grants.count == 2_000)
        #expect(reduced.grants.filter { $0.status == .accepted }.count == 1_600)
        #expect(reduced.problems.isEmpty)
        // Generous for debug builds on CI; a release build is far quicker. Catches accidental quadratic work.
        #expect(elapsed < .seconds(3), "reduce took \(elapsed)")
        print("HALO_BADGE_SCALE reduce", elapsed)
    }

    @Test func reducingIsIndependentOfArrivalOrder() throws {
        let fixture = try Self.busyRoom()
        var shuffled = fixture.read
        var generator = SystemRandomNumberGenerator()
        shuffled.events.shuffle(using: &generator)
        shuffled.anchors.shuffle(using: &generator)
        #expect(HaloBadgeReducer.reduce(shuffled) == HaloBadgeReducer.reduce(fixture.read))
    }
}
