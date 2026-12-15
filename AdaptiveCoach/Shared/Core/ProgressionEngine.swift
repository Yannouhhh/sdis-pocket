import Foundation

public struct LoadRecommendation: Codable, Equatable, Sendable {
    public var load: Double?
    public var note: String
}

public struct PersonalRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: String { title }
    public var title: String
    public var value: String
    public var date: Date
}

public struct ExerciseTrend: Codable, Equatable, Identifiable, Sendable {
    public var id: String { exerciseID }
    public var exerciseID: String
    public var name: String
    public var points: [TrendPoint]
    public var changePercent: Double?
}

public struct TrendPoint: Codable, Equatable, Identifiable, Sendable {
    public var id: Date { date }
    public var date: Date
    public var value: Double
    public init(date: Date, value: Double) { self.date = date; self.value = value }
}

public struct CardioProgress: Codable, Equatable, Sendable {
    public var vo2maxPoints: [TrendPoint]
    public var vo2maxChangePerMonth: Double?
    public var restingHRPoints: [TrendPoint]
    public var restingHRChangePerMonth: Double?
    public var efficiencyPoints: [TrendPoint]      // m/min par battement au-dessus du repos
    public var efficiencyChangePercent: Double?
    public var summary: [String]
}

public enum ProgressionEngine {
    /// 1RM estimé : Epley corrigé par les répétitions en réserve.
    public static func e1RM(load: Double, reps: Int, rir: Int?) -> Double {
        guard load > 0, reps > 0 else { return 0 }
        let effectiveReps = Double(reps + (rir ?? 2))
        return load * (1 + effectiveReps / 30)
    }

    /// Charge permettant `reps` répétitions avec `rir` en réserve, à partir d'un 1RM estimé.
    public static func loadFor(e1rm: Double, reps: Int, rir: Int) -> Double {
        e1rm / (1 + Double(reps + rir) / 30)
    }

    public static func roundLoad(_ v: Double, increment: Double) -> Double {
        let inc = increment > 0 ? increment : 2.5
        return max(0, (v / inc).rounded() * inc)
    }

    /// Regroupe les séries par séance (jour).
    static func sessions(for exerciseID: String, in sets: [SetLog], calendar: Calendar) -> [(day: Date, sets: [SetLog])] {
        let relevant = sets.filter { $0.exerciseID == exerciseID && $0.completed }
        let grouped = Dictionary(grouping: relevant) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted().map { ($0, grouped[$0]!.sorted { $0.setIndex < $1.setIndex }) }
    }

    /// Double progression avec RIR :
    /// - toutes les séries au haut de la fourchette avec au moins le RIR cible → +1 incrément ;
    /// - une série sous le bas de la fourchette → −5 % ;
    /// - sinon charge conservée (on cherche à gagner des répétitions).
    public static func recommend(exercise: Exercise, repsMin: Int, repsMax: Int, targetRIR: Int, history: [SetLog],
                                 readinessFactor: Double, now: Date, calendar: Calendar = .current,
                                 knownE1RM: Double? = nil) -> LoadRecommendation {
        guard exercise.usesExternalLoad else {
            let last = sessions(for: exercise.id, in: history, calendar: calendar).last
            if let s = last, let best = s.sets.map(\.reps).max(), !exercise.isTimed {
                return LoadRecommendation(load: nil, note: "Poids du corps. Dernière fois : \(best) reps max. Visez \(min(best + 1, repsMax + 2)).")
            }
            return LoadRecommendation(load: nil, note: exercise.isTimed ? "Au temps, poids du corps." : "Poids du corps.")
        }
        let past = sessions(for: exercise.id, in: history, calendar: calendar)
        guard let last = past.last else {
            if let max = knownE1RM, max > 0 {
                // Amorçage par le questionnaire : 1RM déclaré minoré de 10 % (prudence), puis ajusté dès la première séance.
                let load = loadFor(e1rm: max * 0.9, reps: repsMax, rir: targetRIR) * min(1, readinessFactor)
                return LoadRecommendation(load: roundLoad(load, increment: exercise.loadIncrement),
                                          note: "Première séance : charge calculée depuis votre 1RM déclaré (\(Formatting.kg(max))), volontairement prudente. Ajustez si la dernière série est trop facile.")
            }
            return LoadRecommendation(load: nil, note: "Charge de découverte : choisissez une charge permettant \(repsMax) répétitions en gardant 3 en réserve. Notez-la, l'app ajustera ensuite.")
        }
        let work = last.sets.filter { $0.load > 0 }
        guard let lastLoad = work.map(\.load).max() else {
            return LoadRecommendation(load: nil, note: "Pas de charge enregistrée précédemment.")
        }
        let topSets = work.filter { $0.load == lastLoad }
        let allTop = topSets.allSatisfy { $0.reps >= repsMax && ($0.rir ?? targetRIR) >= targetRIR }
        let anyFail = topSets.contains { $0.reps < repsMin }
        var next = lastLoad
        var note: String
        if allTop {
            next = lastLoad + exercise.loadIncrement
            note = "Progression : toutes les séries réussies à \(Formatting.kg(lastLoad)) → +\(Formatting.kg(exercise.loadIncrement))."
        } else if anyFail {
            next = lastLoad * 0.95
            note = "Séries sous l'objectif la dernière fois : charge réduite de 5 %."
        } else {
            note = "Même charge que la dernière fois (\(Formatting.kg(lastLoad))) : cherchez +1 répétition."
        }
        let daysSince = calendar.dateComponents([.day], from: last.day, to: calendar.startOfDay(for: now)).day ?? 0
        if daysSince > 21 {
            next *= 0.9
            note += " Reprise après \(daysSince) jours : −10 %."
        }
        if readinessFactor < 0.999 {
            next *= readinessFactor
            note += " Ajustée à votre récupération du jour (−\(Int(((1 - readinessFactor) * 100).rounded())) %)."
        }
        return LoadRecommendation(load: roundLoad(next, increment: exercise.loadIncrement), note: note)
    }

    // MARK: Records et tendances

    public static func personalRecords(sets: [SetLog], workouts: [WorkoutRecord], metrics: [DailyMetrics]) -> [PersonalRecord] {
        var prs: [PersonalRecord] = []
        let byExercise = Dictionary(grouping: sets.filter { $0.completed && $0.load > 0 }, by: \.exerciseID)
        for (id, s) in byExercise {
            guard let ex = ExerciseLibrary.byID[id] else { continue }
            if let best = s.max(by: { e1RM(load: $0.load, reps: $0.reps, rir: $0.rir) < e1RM(load: $1.load, reps: $1.reps, rir: $1.rir) }) {
                let v = e1RM(load: best.load, reps: best.reps, rir: best.rir)
                prs.append(PersonalRecord(title: "\(ex.name) — 1RM estimé", value: Formatting.kg(v) + " (\(best.reps) × \(Formatting.kg(best.load)))", date: best.date))
            }
        }
        let runs = workouts.filter { $0.sport == .running }
        if let longest = runs.filter({ $0.distance != nil }).max(by: { ($0.distance ?? 0) < ($1.distance ?? 0) }), let d = longest.distance {
            prs.append(PersonalRecord(title: "Course la plus longue", value: Formatting.number(d / 1000, decimals: 1) + " km", date: longest.start))
        }
        if let fastest = runs.filter({ ($0.distance ?? 0) >= 5000 }).compactMap({ w in w.paceSecondsPerKm.map { (w, $0) } }).min(by: { $0.1 < $1.1 }) {
            prs.append(PersonalRecord(title: "Meilleure allure (≥ 5 km)", value: Formatting.pace(fastest.1), date: fastest.0.start))
        }
        if let v = metrics.filter({ $0.vo2max != nil }).max(by: { ($0.vo2max ?? 0) < ($1.vo2max ?? 0) }), let value = v.vo2max {
            prs.append(PersonalRecord(title: "VO2 max (estimation Apple)", value: Formatting.number(value, decimals: 1) + " ml/kg/min", date: v.date))
        }
        if let lowest = metrics.filter({ $0.restingHR != nil }).min(by: { ($0.restingHR ?? 999) < ($1.restingHR ?? 999) }), let r = lowest.restingHR {
            prs.append(PersonalRecord(title: "FC de repos la plus basse", value: "\(Int(r)) bpm", date: lowest.date))
        }
        return prs.sorted { $0.date > $1.date }
    }

    public static func strengthTrends(sets: [SetLog], calendar: Calendar = .current) -> [ExerciseTrend] {
        let ids = Set(sets.filter { $0.load > 0 }.map(\.exerciseID))
        var trends: [ExerciseTrend] = []
        for id in ids {
            guard let ex = ExerciseLibrary.byID[id] else { continue }
            let pts = sessions(for: id, in: sets, calendar: calendar).compactMap { s -> TrendPoint? in
                let best = s.sets.map { e1RM(load: $0.load, reps: $0.reps, rir: $0.rir) }.max() ?? 0
                return best > 0 ? TrendPoint(date: s.day, value: best) : nil
            }
            guard pts.count >= 1 else { continue }
            var change: Double?
            if pts.count >= 2, let first = pts.first?.value, let last = pts.last?.value, first > 0 { change = (last - first) / first * 100 }
            trends.append(ExerciseTrend(exerciseID: id, name: ex.name, points: pts, changePercent: change))
        }
        return trends.sorted { $0.points.count > $1.points.count }
    }

    /// Séries « dures » (RIR ≤ 4) par groupe musculaire sur les 7 derniers jours.
    public static func weeklyHardSets(sets: [SetLog], now: Date) -> [MuscleGroup: Int] {
        let from = now.addingTimeInterval(-7 * 86400)
        var out: [MuscleGroup: Int] = [:]
        for s in sets where s.completed && s.date >= from && (s.rir ?? 2) <= 4 {
            guard let ex = ExerciseLibrary.byID[s.exerciseID], ex.pattern != .mobility else { continue }
            for g in ex.primaryMuscles { out[g, default: 0] += 1 }
        }
        return out
    }

    public static func cardioProgress(metrics: [DailyMetrics], workouts: [WorkoutRecord], restingHR: Double, now: Date) -> CardioProgress {
        let from = now.addingTimeInterval(-90 * 86400)
        let recent = metrics.filter { $0.date >= from }.sorted { $0.date < $1.date }
        func monthlySlope(_ pts: [TrendPoint]) -> Double? {
            guard pts.count >= 5 else { return nil }
            let x = pts.map { $0.date.timeIntervalSince1970 / 86400 }
            return Stats.slope(x: x, y: pts.map(\.value)).map { $0 * 30 }
        }
        let vo2 = recent.compactMap { m in m.vo2max.map { TrendPoint(date: m.date, value: $0) } }
        let rhr = recent.compactMap { m in m.restingHR.map { TrendPoint(date: m.date, value: $0) } }
        let runs = workouts.filter { $0.sport == .running && $0.start >= from && ($0.distance ?? 0) > 1500 && ($0.avgHR ?? 0) > restingHR + 20 }
            .sorted { $0.start < $1.start }
        let eff = runs.map { w -> TrendPoint in
            let speed = (w.distance ?? 0) / max(1, w.durationMinutes)
            return TrendPoint(date: w.start, value: speed / ((w.avgHR ?? 0) - restingHR))
        }
        var effChange: Double?
        let cutoff = now.addingTimeInterval(-28 * 86400)
        let lastBlock = eff.filter { $0.date >= cutoff }.map(\.value)
        let prevBlock = eff.filter { $0.date < cutoff }.map(\.value)
        if let a = Stats.mean(lastBlock), let b = Stats.mean(prevBlock), lastBlock.count >= 2, prevBlock.count >= 2, b > 0 { effChange = (a - b) / b * 100 }

        var summary: [String] = []
        let vSlope = monthlySlope(vo2)
        if let s = vSlope { summary.append("VO2 max : \(Formatting.signed(s, decimals: 1)) ml/kg/min par mois sur 90 j.") }
        let rSlope = monthlySlope(rhr)
        if let s = rSlope { summary.append("FC de repos : \(Formatting.signed(s, decimals: 1)) bpm par mois (une baisse traduit en général une meilleure condition).") }
        if let e = effChange { summary.append("Efficacité en course (vitesse / FC) : \(Formatting.signed(e, decimals: 0)) % sur les 4 dernières semaines.") }
        if summary.isEmpty { summary.append("Pas encore assez de données pour dégager une tendance cardiovasculaire fiable.") }
        return CardioProgress(vo2maxPoints: vo2, vo2maxChangePerMonth: vSlope, restingHRPoints: rhr, restingHRChangePerMonth: rSlope,
                              efficiencyPoints: eff, efficiencyChangePercent: effChange, summary: summary)
    }
}
