import Foundation
import HaloDomain
import HaloFoundation
import HealthKit
import Testing
@testable import HaloPlatform

@Suite("HealthKitDataSource")
struct HealthKitDataSourceTests {
    @Test("reads exactly the LifeShare types and shares none")
    func readSet() {
        #expect(HealthKitDataSource.readTypes.count == 11)
        let expected: Set<HKObjectType> = [
            HKCategoryType(.sleepAnalysis), HKQuantityType(.stepCount), HKQuantityType(.distanceWalkingRunning),
            HKQuantityType(.activeEnergyBurned), HKQuantityType(.appleExerciseTime), HKQuantityType(.heartRate),
            HKQuantityType(.distanceCycling), HKQuantityType(.distanceSwimming), HKQuantityType(.distanceDownhillSnowSports),
            HKObjectType.workoutType(), HKObjectType.activitySummaryType(),
        ]
        #expect(HealthKitDataSource.readTypes == expected)
        #expect(HealthKitDataSource.shareTypes.isEmpty)
    }

    @Test("sleep values map to stages; unknown values are skipped")
    func sleepStages() {
        #expect(HealthKitDataSource.stage(forSleepValue: HKCategoryValueSleepAnalysis.inBed.rawValue) == .inBed)
        #expect(HealthKitDataSource.stage(forSleepValue: HKCategoryValueSleepAnalysis.awake.rawValue) == .awake)
        #expect(HealthKitDataSource.stage(forSleepValue: HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue) == .asleep)
        #expect(HealthKitDataSource.stage(forSleepValue: HKCategoryValueSleepAnalysis.asleepCore.rawValue) == .core)
        #expect(HealthKitDataSource.stage(forSleepValue: HKCategoryValueSleepAnalysis.asleepDeep.rawValue) == .deep)
        #expect(HealthKitDataSource.stage(forSleepValue: HKCategoryValueSleepAnalysis.asleepREM.rawValue) == .rem)
        #expect(HealthKitDataSource.stage(forSleepValue: 999) == nil)
    }

    @Test("workout activity types map to kinds", arguments: [
        (HKWorkoutActivityType.running, WorkoutKind.running), (.walking, .walking), (.hiking, .hiking), (.cycling, .cycling),
        (.swimming, .swimming), (.rowing, .rowing), (.elliptical, .elliptical), (.stairClimbing, .stairs), (.stairs, .stairs),
        (.traditionalStrengthTraining, .strength), (.functionalStrengthTraining, .strength),
        (.highIntensityIntervalTraining, .hiit), (.yoga, .yoga), (.pilates, .pilates), (.cardioDance, .dance),
        (.socialDance, .dance), (.cooldown, .cooldown), (.mindAndBody, .mindfulness), (.soccer, .soccer),
        (.basketball, .basketball), (.tennis, .tennis), (.badminton, .badminton), (.golf, .golf),
        (.downhillSkiing, .skiing), (.crossCountrySkiing, .skiing), (.snowboarding, .snowboarding),
        (.climbing, .climbing), (.boxing, .boxing), (.martialArts, .martialArts), (.curling, .other),
    ])
    func workoutKinds(type: HKWorkoutActivityType, kind: WorkoutKind) {
        #expect(HealthKitDataSource.kind(for: type) == kind)
    }

    @Test("distance statistics fit the activity")
    func distanceTypes() {
        #expect(HealthKitDataSource.distanceType(for: .running) == .distanceWalkingRunning)
        #expect(HealthKitDataSource.distanceType(for: .cycling) == .distanceCycling)
        #expect(HealthKitDataSource.distanceType(for: .swimming) == .distanceSwimming)
        #expect(HealthKitDataSource.distanceType(for: .skiing) == .distanceDownhillSnowSports)
        #expect(HealthKitDataSource.distanceType(for: .yoga) == nil)
    }

    @Test("errors map to HaloError")
    func errors() {
        func health(_ code: HKError.Code) -> any Error { HKError(code) }
        #expect(HealthKitDataSource.map(health(.errorHealthDataUnavailable)) == .unsupported("HEALTH_UNAVAILABLE"))
        #expect(HealthKitDataSource.map(health(.errorHealthDataRestricted)) == .unsupported("HEALTH_UNAVAILABLE"))
        #expect(HealthKitDataSource.map(health(.errorDatabaseInaccessible)) == .storage(.unavailable))
        #expect(HealthKitDataSource.map(health(.errorAuthorizationDenied)) == .forbidden)
        #expect(HealthKitDataSource.map(health(.errorAuthorizationNotDetermined)) == .forbidden)
        #expect(HealthKitDataSource.map(CancellationError()) == .cancelled)
        #expect(HealthKitDataSource.map(health(.errorInvalidArgument)) == .internal(code: "HEALTHKIT"))
        #expect(HealthKitDataSource.map(URLError(.badURL)) == .internal(code: "HEALTHKIT"))
    }
}
