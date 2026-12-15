import Foundation
import HealthKit

/// Accès à Apple Santé. Toutes les lectures restent sur l'appareil.
/// Remarque : HealthKit ne dit jamais si une lecture a été refusée (confidentialité) ; une donnée refusée apparaît simplement absente.
final class HealthKitService {
    static let shared = HealthKitService()
    let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    static let quantityReadIDs: [HKQuantityTypeIdentifier] = [
        .heartRate, .heartRateVariabilitySDNN, .restingHeartRate, .walkingHeartRateAverage, .heartRateRecoveryOneMinute,
        .respiratoryRate, .oxygenSaturation, .appleSleepingWristTemperature, .vo2Max,
        .activeEnergyBurned, .basalEnergyBurned, .stepCount, .appleExerciseTime, .distanceWalkingRunning, .distanceCycling,
        .distanceRowing, .flightsClimbed, .bodyMass, .runningSpeed, .runningPower, .runningStrideLength,
        .runningGroundContactTime, .runningVerticalOscillation, .cyclingPower,
        .workoutEffortScore, .estimatedWorkoutEffortScore,
    ]

    var readTypes: Set<HKObjectType> {
        var s = Set<HKObjectType>(Self.quantityReadIDs.map { HKQuantityType($0) })
        s.insert(HKCategoryType(.sleepAnalysis))
        s.insert(HKObjectType.workoutType())
        s.insert(HKSeriesType.workoutRoute())
        s.insert(HKObjectType.activitySummaryType())
        return s
    }

    var shareTypes: Set<HKSampleType> {
        [HKObjectType.workoutType(), HKSeriesType.workoutRoute(), HKQuantityType(.activeEnergyBurned), HKQuantityType(.heartRate),
         HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling), HKQuantityType(.workoutEffortScore)]
    }

    func requestAuthorization() async throws {
        guard isAvailable else { return }
        try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
    }

    // MARK: Unités

    static let ms = HKUnit.secondUnit(with: .milli)
    static let bpm = HKUnit.count().unitDivided(by: .minute())
    static let vo2 = HKUnit(from: "ml/kg*min")

    // MARK: Lecture des métriques quotidiennes

    /// Construit l'historique quotidien sur `days` jours (aujourd'hui inclus).
    func dailyMetrics(days: Int = 90, now: Date = Date(), calendar: Calendar = .current) async -> [DailyMetrics] {
        guard isAvailable else { return [] }
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: today),
              let end = calendar.date(byAdding: .day, value: 1, to: today) else { return [] }
        var map: [Date: DailyMetrics] = [:]
        var d = start
        while d < end {
            map[d] = DailyMetrics(date: d)
            d = calendar.date(byAdding: .day, value: 1, to: d) ?? end
        }

        struct Spec { let id: HKQuantityTypeIdentifier; let options: HKStatisticsOptions; let unit: HKUnit; let scale: Double; let path: WritableKeyPath<DailyMetrics, Double?> }
        let specs: [Spec] = [
            Spec(id: .restingHeartRate, options: .discreteAverage, unit: Self.bpm, scale: 1, path: \.restingHR),
            Spec(id: .respiratoryRate, options: .discreteAverage, unit: Self.bpm, scale: 1, path: \.respiratoryRate),
            Spec(id: .oxygenSaturation, options: .discreteAverage, unit: .percent(), scale: 100, path: \.spo2),
            Spec(id: .vo2Max, options: .discreteAverage, unit: Self.vo2, scale: 1, path: \.vo2max),
            Spec(id: .heartRateRecoveryOneMinute, options: .discreteAverage, unit: Self.bpm, scale: 1, path: \.hrRecovery1min),
            Spec(id: .walkingHeartRateAverage, options: .discreteAverage, unit: Self.bpm, scale: 1, path: \.walkingHR),
            Spec(id: .activeEnergyBurned, options: .cumulativeSum, unit: .kilocalorie(), scale: 1, path: \.activeEnergy),
            Spec(id: .stepCount, options: .cumulativeSum, unit: .count(), scale: 1, path: \.steps),
            Spec(id: .appleExerciseTime, options: .cumulativeSum, unit: .minute(), scale: 1, path: \.exerciseMinutes),
            Spec(id: .distanceWalkingRunning, options: .cumulativeSum, unit: .meter(), scale: 1, path: \.distanceWalkRun),
            Spec(id: .bodyMass, options: .discreteAverage, unit: .gramUnit(with: .kilo), scale: 1, path: \.bodyMass),
        ]
        for spec in specs {
            let values = await dailyStatistics(spec.id, options: spec.options, unit: spec.unit, from: start, to: end, calendar: calendar)
            for (day, v) in values where map[day] != nil { map[day]![keyPath: spec.path] = v * spec.scale }
        }

        // Sommeil (attribué au jour du réveil)
        let nights = await sleepByNight(from: start.addingTimeInterval(-86400), to: end, calendar: calendar)
        for (day, n) in nights where map[day] != nil {
            map[day]!.sleepAsleep = n.asleep
            map[day]!.sleepInBed = n.inBed
            map[day]!.sleepDeep = n.deep
            map[day]!.sleepREM = n.rem
            map[day]!.sleepCore = n.core
            map[day]!.sleepAwake = n.awake
            map[day]!.sleepStart = n.start
            map[day]!.sleepEnd = n.end
        }

        // VFC : moyenne des mesures pendant le sommeil (plus stable), sinon du matin, sinon de la journée.
        let hrv = await quantitySamples(.heartRateVariabilitySDNN, unit: Self.ms, from: start.addingTimeInterval(-86400), to: end)
        let temps = await quantitySamples(.appleSleepingWristTemperature, unit: .degreeCelsius(), from: start.addingTimeInterval(-86400), to: end)
        for day in map.keys {
            let n = nights[day]
            let windowStart = n?.start.map { $0.addingTimeInterval(-1800) } ?? day.addingTimeInterval(-4 * 3600)
            let windowEnd = n?.end.map { $0.addingTimeInterval(1800) } ?? day.addingTimeInterval(10 * 3600)
            var vals = hrv.filter { $0.date >= windowStart && $0.date <= windowEnd }.map(\.value)
            if vals.isEmpty { vals = hrv.filter { calendar.isDate($0.date, inSameDayAs: day) }.map(\.value) }
            if let m = Stats.mean(vals) { map[day]!.hrvSDNN = m }
            // Température poignet : HealthKit fournit une valeur absolue ; on la convertit en écart à la médiane 60 j.
            if let t = temps.last(where: { $0.date >= windowStart && $0.date <= windowEnd }) {
                map[day]!.wristTempDelta = t.value
            }
        }
        if let med = Stats.median(temps.map(\.value)) {
            for day in map.keys { if let v = map[day]!.wristTempDelta { map[day]!.wristTempDelta = v - med } }
        }
        return map.values.sorted { $0.date < $1.date }
    }

    struct TimedValue { var date: Date; var value: Double }

    func quantitySamples(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async -> [TimedValue] {
        let pred = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(id), predicate: pred)],
                                                 sortDescriptors: [SortDescriptor(\.startDate)])
        guard let samples = try? await descriptor.result(for: store) else { return [] }
        return samples.map { TimedValue(date: $0.startDate, value: $0.quantity.doubleValue(for: unit)) }
    }

    func dailyStatistics(_ id: HKQuantityTypeIdentifier, options: HKStatisticsOptions, unit: HKUnit, from: Date, to: Date,
                         calendar: Calendar) async -> [Date: Double] {
        let pred = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(id), predicate: pred), options: options,
            anchorDate: calendar.startOfDay(for: from), intervalComponents: DateComponents(day: 1))
        guard let collection = try? await descriptor.result(for: store) else { return [:] }
        var out: [Date: Double] = [:]
        collection.enumerateStatistics(from: from, to: to) { stats, _ in
            let q = options.contains(.cumulativeSum) ? stats.sumQuantity() : stats.averageQuantity()
            if let q { out[calendar.startOfDay(for: stats.startDate)] = q.doubleValue(for: unit) }
        }
        return out
    }

    struct Night {
        var asleep: Double?; var inBed: Double?; var deep: Double?; var rem: Double?; var core: Double?; var awake: Double?
        var start: Date?; var end: Date?
    }

    /// Regroupe les échantillons de sommeil par nuit. Si plusieurs sources (montre, iPhone, autre app) existent,
    /// on retient la source qui totalise le plus de sommeil afin d'éviter les doublons.
    func sleepByNight(from: Date, to: Date, calendar: Calendar) async -> [Date: Night] {
        let pred = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: pred)],
                                                 sortDescriptors: [SortDescriptor(\.startDate)])
        guard let samples = try? await descriptor.result(for: store) else { return [:] }
        // Clé de nuit : jour du réveil (un segment qui se termine après 18 h appartient à la nuit suivante).
        func nightKey(_ s: HKCategorySample) -> Date { calendar.startOfDay(for: s.endDate.addingTimeInterval(6 * 3600)) }
        let byNight = Dictionary(grouping: samples, by: nightKey)
        var out: [Date: Night] = [:]
        for (day, list) in byNight {
            let bySource = Dictionary(grouping: list) { $0.sourceRevision.source.bundleIdentifier }
            func hours(_ l: [HKCategorySample], _ values: Set<Int>) -> Double {
                l.filter { values.contains($0.value) }.reduce(0) { $0 + $1.endDate.timeIntervalSince($1.startDate) } / 3600
            }
            let asleepValues: Set<Int> = [HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue, HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                                          HKCategoryValueSleepAnalysis.asleepDeep.rawValue, HKCategoryValueSleepAnalysis.asleepREM.rawValue]
            guard let best = bySource.values.max(by: { hours($0, asleepValues) < hours($1, asleepValues) }) else { continue }
            let asleep = hours(best, asleepValues)
            guard asleep > 0 else { continue }
            let inBedAll = list.filter { $0.value == HKCategoryValueSleepAnalysis.inBed.rawValue }
            let asleepSamples = best.filter { asleepValues.contains($0.value) }
            var n = Night()
            n.asleep = asleep
            let inBed = hours(inBedAll, [HKCategoryValueSleepAnalysis.inBed.rawValue])
            n.inBed = inBed > 0 ? max(inBed, asleep) : nil
            n.deep = hours(best, [HKCategoryValueSleepAnalysis.asleepDeep.rawValue])
            n.rem = hours(best, [HKCategoryValueSleepAnalysis.asleepREM.rawValue])
            n.core = hours(best, [HKCategoryValueSleepAnalysis.asleepCore.rawValue])
            n.awake = hours(best, [HKCategoryValueSleepAnalysis.awake.rawValue])
            n.start = asleepSamples.map(\.startDate).min()
            n.end = asleepSamples.map(\.endDate).max()
            out[day] = n
        }
        return out
    }

    // MARK: Entraînements

    func workouts(days: Int = 90, now: Date = Date()) async -> [WorkoutRecord] {
        guard isAvailable else { return [] }
        let from = now.addingTimeInterval(-Double(days) * 86400)
        let pred = HKQuery.predicateForSamples(withStart: from, end: now)
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(pred)], sortDescriptors: [SortDescriptor(\.startDate)])
        guard let list = try? await descriptor.result(for: store) else { return [] }
        let efforts = await quantitySamples(.workoutEffortScore, unit: .appleEffortScore(), from: from, to: now)
        let estimated = await quantitySamples(.estimatedWorkoutEffortScore, unit: .appleEffortScore(), from: from, to: now)
        let ownBundle = Bundle.main.bundleIdentifier ?? ""
        return list.map { w in
            let hr = w.statistics(for: HKQuantityType(.heartRate))
            let energy = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())
            let distance = [HKQuantityTypeIdentifier.distanceWalkingRunning, .distanceCycling, .distanceRowing]
                .compactMap { w.statistics(for: HKQuantityType($0))?.sumQuantity()?.doubleValue(for: .meter()) }.max()
            func match(_ list: [TimedValue]) -> Double? {
                list.first { abs($0.date.timeIntervalSince(w.startDate)) < 900 || ($0.date >= w.startDate && $0.date <= w.endDate) }?.value
            }
            let effort = match(efforts) ?? match(estimated)
            let src = w.sourceRevision.source.bundleIdentifier
            return WorkoutRecord(id: w.uuid.uuidString, start: w.startDate, end: w.endDate, sport: Self.sport(for: w.workoutActivityType),
                                 avgHR: hr?.averageQuantity()?.doubleValue(for: Self.bpm),
                                 maxHR: hr?.maximumQuantity()?.doubleValue(for: Self.bpm),
                                 distance: distance, energy: energy, appleEffort: effort,
                                 sourceIsApp: src.hasPrefix(ownBundle) && !ownBundle.isEmpty)
        }
    }

    static func sport(for t: HKWorkoutActivityType) -> SportKind {
        switch t {
        case .running: return .running
        case .cycling, .handCycling: return .cycling
        case .rowing: return .rowing
        case .walking: return .walking
        case .hiking: return .hiking
        case .stairClimbing, .stairs, .stepTraining: return .stairs
        case .traditionalStrengthTraining: return .strength
        case .functionalStrengthTraining, .crossTraining, .coreTraining: return .functional
        case .highIntensityIntervalTraining, .mixedCardio, .jumpRope, .kickboxing, .boxing: return .hiit
        case .flexibility, .yoga, .pilates, .mindAndBody, .cooldown, .preparationAndRecovery: return .mobility
        case .swimming: return .swimming
        default: return .other
        }
    }

    static func activityType(for kind: SessionKind) -> HKWorkoutActivityType {
        switch kind.sport {
        case .running: return .running
        case .cycling: return .cycling
        case .rowing: return .rowing
        case .walking: return .walking
        case .stairs: return .stairClimbing
        case .strength: return .traditionalStrengthTraining
        case .functional: return .functionalStrengthTraining
        case .mobility: return .flexibility
        case .hiit: return .highIntensityIntervalTraining
        default: return .mixedCardio
        }
    }
}
