import Foundation
import HaloDomain
import HaloFoundation
import HealthKit

/// Reads the person's health data through HealthKit for LifeShare (LIFESHARE §3.5). Read-only: Halo requests no share types.
///
/// HealthKit hides whether *reading* was allowed, so `access()` only says whether the sheet has been answered; an empty
/// result is never read as a denial. Health values are never logged. `HKHealthStore` is `Sendable` in the SDK (thread-safe),
/// so this class needs no `@unchecked`.
public final class HealthKitDataSource: HealthDataPort, Sendable {
    private let store: HKHealthStore

    public init() {
        store = HKHealthStore()
    }

    /// Exactly what LifeShare reads (FR-H1): sleep, steps, walking/running distance, active energy, exercise minutes, heart
    /// rate (workout averages only), workouts and the Activity ring summary, plus the cycling, swimming and snow-sports
    /// distances that a workout of those kinds reports.
    static let readTypes: Set<HKObjectType> = [
        HKCategoryType(.sleepAnalysis),
        HKQuantityType(.stepCount),
        HKQuantityType(.distanceWalkingRunning),
        HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.appleExerciseTime),
        HKQuantityType(.heartRate),
        HKQuantityType(.distanceCycling),
        HKQuantityType(.distanceSwimming),
        HKQuantityType(.distanceDownhillSnowSports),
        HKObjectType.workoutType(),
        HKObjectType.activitySummaryType(),
    ]

    /// Halo never writes to Health.
    static let shareTypes: Set<HKSampleType> = []

    static let maximumWorkouts = 50

    // MARK: HealthDataPort

    public func access() async -> HealthAccess {
        guard HKHealthStore.isHealthDataAvailable() else { return .unavailable }
        do {
            switch try await store.statusForAuthorizationRequest(toShare: Self.shareTypes, read: Self.readTypes) {
            case .unnecessary: return .requested
            case .shouldRequest, .unknown: return .notRequested
            @unknown default: return .notRequested
            }
        } catch {
            return .notRequested
        }
    }

    public func requestAccess() async throws(HaloError) {
        guard HKHealthStore.isHealthDataAvailable() else { throw HaloError.unsupported("HEALTH_UNAVAILABLE") }
        try await Self.run { [store] in
            try await store.requestAuthorization(toShare: Self.shareTypes, read: Self.readTypes)
        }
    }

    public func sleepSamples(in interval: DateInterval) async throws(HaloError) -> [SleepSample] {
        let predicate = HKQuery.predicateForSamples(withStart: interval.start, end: interval.end, options: [])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)])
        let samples = try await Self.run { [store] in try await descriptor.result(for: store) }
        return samples.compactMap { sample in
            guard let stage = Self.stage(forSleepValue: sample.value) else { return nil }
            return SleepSample(stage: stage, start: sample.startDate, end: sample.endDate,
                               source: sample.sourceRevision.source.bundleIdentifier)
        }
    }

    public func activity(in interval: DateInterval, day: LocalDay, timeZone: TimeZone) async throws(HaloError) -> ActivitySummary? {
        let store = store
        let figures: (steps: Double?, distance: Double?, energy: Double?, exercise: Double?, ring: RingFigures)
        do {
            async let steps = Self.sum(.stepCount, unit: .count(), interval: interval, store: store)
            async let distance = Self.sum(.distanceWalkingRunning, unit: .meter(), interval: interval, store: store)
            async let energy = Self.sum(.activeEnergyBurned, unit: .kilocalorie(), interval: interval, store: store)
            async let exercise = Self.sum(.appleExerciseTime, unit: .minute(), interval: interval, store: store)
            async let ring = Self.ringFigures(day: day, timeZone: timeZone, store: store)
            figures = try await (steps, distance, energy, exercise, ring)
        } catch {
            throw Self.map(error)
        }
        return ActivityNormalizer.summary(
            start: interval.start, end: interval.end, steps: figures.steps, distanceMeters: figures.distance,
            activeKilocalories: figures.energy, exerciseMinutes: figures.exercise, standHours: figures.ring.standHours,
            moveGoal: figures.ring.moveGoal, exerciseGoal: figures.ring.exerciseGoal, standGoal: figures.ring.standGoal)
    }

    public func workouts(in interval: DateInterval) async throws(HaloError) -> [WorkoutSummary] {
        let predicate = HKQuery.predicateForSamples(withStart: interval.start, end: interval.end, options: .strictEndDate)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)], sortDescriptors: [SortDescriptor(\.startDate)], limit: Self.maximumWorkouts)
        let workouts = try await Self.run { [store] in try await descriptor.result(for: store) }
        return workouts.prefix(Self.maximumWorkouts).compactMap { workout in
            let kind = Self.kind(for: workout.workoutActivityType)
            let distance = Self.distanceType(for: kind).flatMap {
                workout.statistics(for: HKQuantityType($0))?.sumQuantity()?.doubleValue(for: .meter())
            }
            let energy = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())
            let heartRate = workout.statistics(for: HKQuantityType(.heartRate))?.averageQuantity()?
                .doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
            return WorkoutNormalizer.summary(
                kind: kind, start: workout.startDate, end: workout.endDate, duration: workout.duration,
                distanceMeters: distance, activeKilocalories: energy, averageHeartRate: heartRate)
        }
    }

    // MARK: Queries

    private struct RingFigures: Sendable {
        var standHours: Double?
        var moveGoal: Double?
        var exerciseGoal: Double?
        var standGoal: Double?
    }

    /// The cumulative sum of `identifier` in the predicate; HealthKit merges overlapping sources (iPhone and Watch), so
    /// nothing is counted twice. `nil` when nothing was recorded.
    private static func sum(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, interval: DateInterval,
                            store: HKHealthStore) async throws -> Double? {
        // `NSPredicate` isn't `Sendable`, so each concurrent query builds its own.
        let predicate = HKQuery.predicateForSamples(withStart: interval.start, end: interval.end, options: [])
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(identifier), predicate: predicate), options: .cumulativeSum)
        do {
            return try await descriptor.result(for: store)?.sumQuantity()?.doubleValue(for: unit)
        } catch let error as HKError where error.code == .errorNoData {
            return nil
        }
    }

    private static func ringFigures(day: LocalDay, timeZone: TimeZone, store: HKHealthStore) async throws -> RingFigures {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var components = DateComponents(calendar: calendar, year: day.year, month: day.month, day: day.day)
        components.era = 1
        let descriptor = HKActivitySummaryQueryDescriptor(predicate: HKQuery.predicateForActivitySummary(with: components))
        let summaries: [HKActivitySummary]
        do {
            summaries = try await descriptor.result(for: store)
        } catch let error as HKError where error.code == .errorNoData {
            return RingFigures()
        }
        guard let summary = summaries.first else { return RingFigures() }
        return RingFigures(
            standHours: summary.appleStandHours.doubleValue(for: .count()),
            moveGoal: summary.activeEnergyBurnedGoal.doubleValue(for: .kilocalorie()),
            exerciseGoal: summary.exerciseTimeGoal?.doubleValue(for: .minute()),
            standGoal: summary.standHoursGoal?.doubleValue(for: .count()))
    }

    /// Runs a HealthKit call and maps whatever it throws to `HaloError` (the one place errors cross into Halo).
    private static func run<T: Sendable>(_ body: () async throws -> T) async throws(HaloError) -> T {
        do {
            return try await body()
        } catch {
            throw map(error)
        }
    }

    // MARK: Pure mappings

    static func stage(forSleepValue value: Int) -> SleepStage? {
        switch HKCategoryValueSleepAnalysis(rawValue: value) {
        case .inBed: .inBed
        case .awake: .awake
        case .asleepUnspecified: .asleep
        case .asleepCore: .core
        case .asleepDeep: .deep
        case .asleepREM: .rem
        default: nil
        }
    }

    static func kind(for type: HKWorkoutActivityType) -> WorkoutKind {
        switch type {
        case .running: .running
        case .walking: .walking
        case .hiking: .hiking
        case .cycling: .cycling
        case .swimming: .swimming
        case .rowing: .rowing
        case .elliptical: .elliptical
        case .stairClimbing, .stairs: .stairs
        case .traditionalStrengthTraining, .functionalStrengthTraining: .strength
        case .highIntensityIntervalTraining: .hiit
        case .yoga: .yoga
        case .pilates: .pilates
        case .cardioDance, .socialDance: .dance
        case .cooldown: .cooldown
        case .mindAndBody: .mindfulness
        case .soccer: .soccer
        case .basketball: .basketball
        case .tennis: .tennis
        case .badminton: .badminton
        case .golf: .golf
        case .downhillSkiing, .crossCountrySkiing: .skiing
        case .snowboarding: .snowboarding
        case .climbing: .climbing
        case .boxing: .boxing
        case .martialArts: .martialArts
        default: .other
        }
    }

    /// The distance statistic that fits `kind`; none for kinds without a meaningful distance.
    static func distanceType(for kind: WorkoutKind) -> HKQuantityTypeIdentifier? {
        switch kind {
        case .running, .walking, .hiking: .distanceWalkingRunning
        case .cycling: .distanceCycling
        case .swimming: .distanceSwimming
        case .skiing: .distanceDownhillSnowSports
        default: nil
        }
    }

    static func map(_ error: any Error) -> HaloError {
        if error is CancellationError { return .cancelled }
        if let health = error as? HKError {
            switch health.code {
            case .errorHealthDataUnavailable, .errorHealthDataRestricted: return .unsupported("HEALTH_UNAVAILABLE")
            case .errorDatabaseInaccessible: return .storage(.unavailable)
            case .errorAuthorizationDenied, .errorAuthorizationNotDetermined: return .forbidden
            default: break
            }
        }
        return .internal(code: "HEALTHKIT")
    }
}
