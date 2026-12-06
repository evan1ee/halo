#if canImport(CoreMotion)
import CoreMotion
import Foundation
import Observation

/// The device's tilt, for the light on a medal (`HaloBadgeLiveMedal`). One motion stream for every medal on screen, running only
/// while at least one asks for it and stopped as soon as the last one goes. Values are −1 … 1, 0 when the phone is held flat
/// toward the face; nothing is ever stored or sent.
@MainActor @Observable
public final class HaloBadgeTilt {
    public static let shared = HaloBadgeTilt()

    /// Left (−) to right (+).
    public private(set) var roll: Double = 0
    /// Toward (−) and away from (+) the person.
    public private(set) var pitch: Double = 0

    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private var users = 0
    /// The pitch the phone was held at when the stream started: "flat" is how the person holds it, not the table.
    @ObservationIgnored private var restingPitch: Double?

    private init() {}

    public func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        restingPitch = nil
        manager.deviceMotionUpdateInterval = 1.0 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            let roll = motion.attitude.roll, pitch = motion.attitude.pitch
            MainActor.assumeIsolated { self?.update(roll: roll, pitch: pitch) }
        }
    }

    public func stop() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        manager.stopDeviceMotionUpdates()
        roll = 0
        pitch = 0
    }

    private func update(roll: Double, pitch: Double) {
        let rest = restingPitch ?? pitch
        restingPitch = rest
        // About 35° of tilt reaches the edge; a dead zone keeps the light still in a steady hand.
        func scaled(_ value: Double) -> Double {
            let clamped = max(-1, min(1, value / 0.6))
            return abs(clamped) < 0.03 ? 0 : clamped
        }
        let newRoll = scaled(roll), newPitch = scaled(pitch - rest)
        if abs(newRoll - self.roll) > 0.01 { self.roll = newRoll }
        if abs(newPitch - self.pitch) > 0.01 { self.pitch = newPitch }
    }
}
#endif
