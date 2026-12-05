import Foundation
import Testing
@testable import HaloDesignSystem

/// Lucky Wheel motion (D197): the wheel lands exactly on the drawn spot, its speed doesn't jump when it starts landing, and the
/// slices are sized by weight.
@Suite("Lucky Wheel motion (D197)")
struct LuckyWheelMotionTests {
    static let segments = [
        LuckyWheelSegment(id: "a", label: "100 Coins", weight: 10),
        LuckyWheelSegment(id: "b", label: "50 Coins", weight: 20),
        LuckyWheelSegment(id: "c", label: "20 Coins", weight: 30),
        LuckyWheelSegment(id: "d", label: "Better luck", weight: 40, isLose: true),
    ]

    /// Which slice is under the pointer at wheel angle `angle`.
    static func slice(at angle: Double) -> Int? {
        let pointer = (360 - angle.truncatingRemainder(dividingBy: 360)).truncatingRemainder(dividingBy: 360)
        return LuckyWheelGeometry.spans(segments).firstIndex { pointer >= $0.start && pointer < $0.end }
    }

    @Test("slices are sized by weight and cover the circle")
    func spans() {
        let spans = LuckyWheelGeometry.spans(Self.segments)
        #expect(spans.map { $0.end - $0.start }.map { ($0 * 10).rounded() / 10 } == [36, 72, 108, 144])
        #expect(spans.first?.start == 0 && abs((spans.last?.end ?? 0) - 360) < 1e-9)
    }

    @Test("from any speed and position, the landing stops on the drawn slice and spot")
    func lands() {
        let start = Date(timeIntervalSince1970: 1_000)
        for index in Self.segments.indices {
            for offset in [0.15, 0.5, 0.85] {
                for wait in [0.0, 0.37, 2.9] {
                    var motion = LuckyWheelMotion(angle: 123)
                    motion.spin(at: start)
                    let landing = start.addingTimeInterval(wait)
                    let target = LuckyWheelGeometry.pointerAngle(index: index, offset: offset, in: Self.segments)
                    let duration = motion.land(on: target, at: landing)
                    #expect(LuckyWheelMotion.landingDurations.contains(duration))
                    let end = motion.angle(at: landing.addingTimeInterval(duration + 1))
                    #expect(Self.slice(at: end) == index)
                    let pointer = (360 - end.truncatingRemainder(dividingBy: 360)).truncatingRemainder(dividingBy: 360)
                    #expect(abs(pointer - target) < 1e-6)
                }
            }
        }
    }

    @Test("no jump when landing starts, and it always turns forwards")
    func continuous() {
        let start = Date(timeIntervalSince1970: 0)
        var motion = LuckyWheelMotion()
        motion.spin(at: start)
        let landing = start.addingTimeInterval(1.234)
        let before = motion.angle(at: landing)
        motion.land(on: 200, at: landing)
        #expect(abs(motion.angle(at: landing) - before) < 1e-9)
        // Initial landing speed close to the steady speed (no visible lurch).
        let speed = (motion.angle(at: landing.addingTimeInterval(0.01)) - motion.angle(at: landing)) / 0.01
        #expect(abs(speed - LuckyWheelMotion.speed) / LuckyWheelMotion.speed < 0.25)
        var previous = before
        for step in 1...200 {
            let angle = motion.angle(at: landing.addingTimeInterval(Double(step) * 0.03))
            #expect(angle >= previous)
            previous = angle
        }
    }

    @Test("ticks: one per slice edge passed, in time order, within the landing")
    func ticks() throws {
        var motion = LuckyWheelMotion()
        let duration = motion.land(on: 90, at: Date(timeIntervalSince1970: 0))
        let ticks = motion.tickTimes(edges: LuckyWheelGeometry.spans(Self.segments).map(\.start), limit: 1_000)
        #expect(ticks == ticks.sorted())
        #expect(try #require(ticks.last) <= duration && ticks.allSatisfy { $0 >= 0 })
        // At least two full turns past four edges.
        #expect(ticks.count >= 8)
        #expect(motion.tickTimes(edges: [0], limit: 3).count <= 3)
    }
}
