import Foundation

/// How a Lucky Wheel turns (D176), as a pure function of time so it can be drawn by a `TimelineView` and tested: at rest, spinning
/// at a steady speed while the spin is on its way to the server, then easing out onto the result with no jump in speed.
/// Angles are degrees, clockwise; a point drawn at angle `a` (clockwise from the top) sits at `a + angle` after turning.
public struct LuckyWheelMotion: Sendable, Equatable {
    public enum Phase: Sendable, Equatable {
        case resting(angle: Double)
        case spinning(from: Double, start: Date)
        case landing(from: Double, start: Date, travel: Double, duration: Double)
    }

    /// Steady speed while waiting for the result, degrees per second.
    public static let speed = 720.0
    public static let landingDurations = 2.5...6.0

    public private(set) var phase: Phase

    public init(angle: Double = 0) { phase = .resting(angle: angle) }

    public func angle(at time: Date) -> Double {
        switch phase {
        case .resting(let angle):
            return angle
        case .spinning(let from, let start):
            return from + Self.speed * max(time.timeIntervalSince(start), 0)
        case .landing(let from, let start, let travel, let duration):
            let progress = min(max(time.timeIntervalSince(start) / duration, 0), 1)
            return from + travel * (1 - pow(1 - progress, 3))  // ease-out cubic: starts at `speed`, stops softly
        }
    }

    public var isMoving: Bool { if case .resting = phase { false } else { true } }

    /// When the landing ends, if landing.
    public var landingEnd: Date? {
        if case .landing(_, let start, _, let duration) = phase { start.addingTimeInterval(duration) } else { nil }
    }

    public mutating func spin(at time: Date) {
        phase = .spinning(from: angle(at: time).truncatingRemainder(dividingBy: 360), start: time)
    }

    /// Eases onto `pointerAngle`: the wheel angle (clockwise from the top) that must end under the pointer. From a standstill it
    /// still turns a few times. Returns the landing's duration.
    @discardableResult
    public mutating func land(on pointerAngle: Double, at time: Date) -> Double {
        let current = angle(at: time)
        let target = (360 - pointerAngle.truncatingRemainder(dividingBy: 360)).truncatingRemainder(dividingBy: 360)
        var travel = ((target - current).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        // An ease-out cubic starts at 3 × travel / duration; at least two more turns keeps it lively and the speed continuous.
        while travel < 720 { travel += 360 }
        let duration = min(max(3 * travel / Self.speed, Self.landingDurations.lowerBound), Self.landingDurations.upperBound)
        phase = .landing(from: current, start: time, travel: travel, duration: duration)
        return duration
    }

    /// Stops where `pointerAngle` is under the pointer, at once (Reduce Motion, or an older spin shown at rest).
    public mutating func rest(on pointerAngle: Double) {
        phase = .resting(angle: (360 - pointerAngle.truncatingRemainder(dividingBy: 360)).truncatingRemainder(dividingBy: 360))
    }

    /// Stops where it is (a failed send).
    public mutating func stop(at time: Date) { phase = .resting(angle: angle(at: time).truncatingRemainder(dividingBy: 360)) }

    /// Times, relative to the landing's start, at which a segment edge passes the pointer, for ticks. `edges` are the segment
    /// start angles (degrees, clockwise from the top).
    public func tickTimes(edges: [Double], limit: Int = 48) -> [Double] {
        guard case .landing(let from, _, let travel, let duration) = phase, !edges.isEmpty else { return [] }
        var times: [Double] = []
        // Pointer position on the wheel at angle θ is (360 − θ) mod 360; it crosses an edge e whenever θ passes 360k − e.
        var crossings: [Double] = []
        let first = Int(floor(from / 360)), last = Int(ceil((from + travel) / 360)) + 1
        for turn in first...last {
            for edge in edges {
                let theta = Double(turn) * 360 - edge
                if theta > from, theta <= from + travel { crossings.append(theta) }
            }
        }
        for theta in crossings.sorted() {
            // Invert θ = from + travel·(1 − (1 − p)³).
            let fraction = (theta - from) / travel
            let progress = 1 - pow(max(1 - fraction, 0), 1.0 / 3)
            times.append(progress * duration)
        }
        // Keep the last ones (the slow, audible clicks) when there are too many.
        return Array(times.suffix(limit))
    }
}
