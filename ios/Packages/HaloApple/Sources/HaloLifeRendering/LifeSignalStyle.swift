import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Icon, title and accent colour of a life signal, shared by the cards and the LifeShare dashboard.
public struct LifeSignalStyle: Equatable, Sendable {
    public let signal: LifeSignal
    /// SF Symbol name.
    public let iconName: String
    public let title: String
    public let accent: Color

    public init(_ signal: LifeSignal) {
        self.signal = signal
        switch signal {
        case .sleep:
            iconName = "bed.double.fill"
            title = String(localized: "Sleep", bundle: .module)
            accent = HaloColor.accent
        case .activity:
            iconName = "flame.fill"
            title = String(localized: "Activity", bundle: .module)
            accent = HaloColor.success
        case .workout:
            iconName = "figure.run"
            title = String(localized: "Workout", bundle: .module)
            accent = HaloColor.attention
        case .recap:
            iconName = "calendar"
            title = String(localized: "Daily Recap", bundle: .module)
            accent = HaloColor.mention
        }
    }
}

/// Name and SF Symbol of a workout type.
public enum LifeWorkoutStyle {
    public static func symbolName(for kind: WorkoutKind) -> String {
        switch kind {
        case .running: "figure.run"
        case .walking: "figure.walk"
        case .hiking: "figure.hiking"
        case .cycling: "figure.outdoor.cycle"
        case .swimming: "figure.pool.swim"
        case .rowing: "figure.rower"
        case .elliptical: "figure.elliptical"
        case .stairs: "figure.stair.stepper"
        case .strength: "figure.strengthtraining.traditional"
        case .hiit: "figure.highintensity.intervaltraining"
        case .yoga: "figure.yoga"
        case .pilates: "figure.pilates"
        case .dance: "figure.dance"
        case .cooldown: "figure.cooldown"
        case .mindfulness: "figure.mind.and.body"
        case .soccer: "figure.soccer"
        case .basketball: "figure.basketball"
        case .tennis: "figure.tennis"
        case .badminton: "figure.badminton"
        case .golf: "figure.golf"
        case .skiing: "figure.skiing.downhill"
        case .snowboarding: "figure.snowboarding"
        case .climbing: "figure.climbing"
        case .boxing: "figure.boxing"
        case .martialArts: "figure.martial.arts"
        case .other: "figure.mixed.cardio"
        }
    }

    public static func name(for kind: WorkoutKind) -> String {
        switch kind {
        case .running: String(localized: "Running", bundle: .module)
        case .walking: String(localized: "Walking", bundle: .module)
        case .hiking: String(localized: "Hiking", bundle: .module)
        case .cycling: String(localized: "Cycling", bundle: .module)
        case .swimming: String(localized: "Swimming", bundle: .module)
        case .rowing: String(localized: "Rowing", bundle: .module)
        case .elliptical: String(localized: "Elliptical", bundle: .module)
        case .stairs: String(localized: "Stair Stepper", bundle: .module)
        case .strength: String(localized: "Strength Training", bundle: .module)
        case .hiit: String(localized: "HIIT", bundle: .module)
        case .yoga: String(localized: "Yoga", bundle: .module)
        case .pilates: String(localized: "Pilates", bundle: .module)
        case .dance: String(localized: "Dance", bundle: .module)
        case .cooldown: String(localized: "Cooldown", bundle: .module)
        case .mindfulness: String(localized: "Mind and Body", bundle: .module)
        case .soccer: String(localized: "Soccer", bundle: .module)
        case .basketball: String(localized: "Basketball", bundle: .module)
        case .tennis: String(localized: "Tennis", bundle: .module)
        case .badminton: String(localized: "Badminton", bundle: .module)
        case .golf: String(localized: "Golf", bundle: .module)
        case .skiing: String(localized: "Skiing", bundle: .module)
        case .snowboarding: String(localized: "Snowboarding", bundle: .module)
        case .climbing: String(localized: "Climbing", bundle: .module)
        case .boxing: String(localized: "Boxing", bundle: .module)
        case .martialArts: String(localized: "Martial Arts", bundle: .module)
        case .other: String(localized: "Workout", bundle: .module)
        }
    }
}
