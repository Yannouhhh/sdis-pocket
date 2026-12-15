import Foundation

/// Tout ce dont la montre a besoin pour calculer seule la séance du matin.
/// Envoyé par l'iPhone (WatchConnectivity, fichier JSON) à chaque actualisation : la montre peut ensuite
/// fonctionner sans l'iPhone (Apple Watch Ultra en autonomie) et compléter avec ses propres mesures de la nuit.
public struct CoachBundle: Codable, Sendable {
    public var generatedAt: Date
    public var profile: ProfileData
    public var programStart: Date
    public var shifts: [ShiftData]
    public var metrics: [DailyMetrics]
    public var workouts: [WorkoutRecord]
    public var sets: [SetLog]
    public var checkIns: [CheckInData]
    public var recoveryScores: [Date: Int]
    public var adaptation: AdaptationState?
    public var lockedPlan: SessionPlan?

    public init(generatedAt: Date, profile: ProfileData, programStart: Date, shifts: [ShiftData], metrics: [DailyMetrics],
                workouts: [WorkoutRecord], sets: [SetLog], checkIns: [CheckInData], recoveryScores: [Date: Int],
                adaptation: AdaptationState?, lockedPlan: SessionPlan?) {
        self.generatedAt = generatedAt; self.profile = profile; self.programStart = programStart; self.shifts = shifts
        self.metrics = metrics; self.workouts = workouts; self.sets = sets; self.checkIns = checkIns
        self.recoveryScores = recoveryScores; self.adaptation = adaptation; self.lockedPlan = lockedPlan
    }
}

public extension CompletedSessionData {
    /// Séance réalisée → entraînement (pour la charge, les créneaux et le repos musculaire).
    var workoutRecord: WorkoutRecord {
        let groups = Array(Set(sets.compactMap { ExerciseLibrary.byID[$0.exerciseID] }.flatMap(\.primaryMuscles)))
        return WorkoutRecord(id: id, start: start, end: end, sport: kind.sport, avgHR: avgHR, energy: energy, userRPE: sessionRPE,
                             sourceIsApp: true, sessionKind: kind, muscleGroups: groups)
    }
}

public enum CoachPipeline {

    private static let doubleFields: [WritableKeyPath<DailyMetrics, Double?>] = [
        \.sleepAsleep, \.sleepInBed, \.sleepDeep, \.sleepREM, \.sleepCore, \.sleepAwake, \.hrvSDNN, \.restingHR,
        \.respiratoryRate, \.wristTempDelta, \.spo2, \.vo2max, \.hrRecovery1min, \.walkingHR, \.activeEnergy, \.steps,
        \.exerciseMinutes, \.distanceWalkRun, \.bodyMass,
    ]

    /// Fusionne des mesures plus récentes (lues sur la montre) avec l'historique reçu de l'iPhone :
    /// une valeur fraîche remplace l'ancienne, une valeur absente ne l'efface jamais.
    public static func merge(_ base: [DailyMetrics], with fresh: [DailyMetrics], calendar: Calendar = .current) -> [DailyMetrics] {
        var byDay: [Date: DailyMetrics] = [:]
        for m in base { byDay[calendar.startOfDay(for: m.date)] = m }
        for f in fresh {
            let day = calendar.startOfDay(for: f.date)
            var m = byDay[day] ?? DailyMetrics(date: day)
            for k in doubleFields where f[keyPath: k] != nil { m[keyPath: k] = f[keyPath: k] }
            if f.sleepStart != nil { m.sleepStart = f.sleepStart }
            if f.sleepEnd != nil { m.sleepEnd = f.sleepEnd }
            byDay[day] = m
        }
        return byDay.values.sorted { $0.date < $1.date }
    }

    public struct Output: Sendable {
        public var report: ReadinessReport
        public var plan: SessionPlan
        public var snapshot: CoachSnapshot
    }

    /// Calcul complet : récupération → séance → instantané. Identique sur iPhone et sur la montre.
    public static func run(bundle: CoachBundle, freshMetrics: [DailyMetrics] = [], freshWorkouts: [WorkoutRecord] = [],
                           extraSessions: [CompletedSessionData] = [], checkIn: CheckInData? = nil, now: Date,
                           onWatch: Bool, calendar: Calendar = .current) -> Output {
        let today = calendar.startOfDay(for: now)
        let metrics = merge(bundle.metrics, with: freshMetrics, calendar: calendar)
        let workouts = LoadEngine.deduplicate(bundle.workouts + freshWorkouts + extraSessions.map(\.workoutRecord))
        let sets = bundle.sets + extraSessions.flatMap(\.sets).filter { s in !bundle.sets.contains { $0.id == s.id } }
        let ci = checkIn ?? bundle.checkIns.first { calendar.isDate($0.date, inSameDayAs: now) }
        let input = ReadinessInput(day: now, now: now, history: metrics, workouts: workouts, checkIn: ci,
                                   shifts: bundle.shifts, profile: bundle.profile)
        let report = ReadinessEngine.evaluate(input, calendar: calendar)

        let plan: SessionPlan
        if let locked = bundle.lockedPlan, calendar.isDate(locked.date, inSameDayAs: now) {
            plan = locked
        } else {
            let monday = ProgramEngine.mondayOfWeek(now, calendar: calendar)
            let done = workouts.filter { $0.start >= monday && $0.start < today }.compactMap(ProgramEngine.slot(for:))
            let ctx = CoachContext(now: now, report: report, profile: bundle.profile, programStart: bundle.programStart,
                                   checkIn: ci, shifts: bundle.shifts, workouts: workouts, setHistory: sets,
                                   doneSlotsThisWeek: done, adaptation: bundle.adaptation)
            plan = CoachEngine.recommend(ctx, calendar: calendar)
        }
        let snap = CoachSnapshot.make(report: report, plan: plan, shifts: bundle.shifts, adaptation: bundle.adaptation,
                                      now: now, onWatch: onWatch)
        return Output(report: report, plan: plan, snapshot: snap)
    }

    /// La nuit est-elle exploitable ? (sommeil terminé aujourd'hui, avant maintenant, d'au moins 3 h)
    public static func hasCompletedNight(_ metrics: [DailyMetrics], now: Date, calendar: Calendar = .current) -> Bool {
        guard let m = metrics.first(where: { calendar.isDate($0.date, inSameDayAs: now) }),
              let end = m.sleepEnd, let asleep = m.sleepAsleep else { return false }
        return calendar.isDate(end, inSameDayAs: now) && end <= now && asleep >= 3
    }
}
