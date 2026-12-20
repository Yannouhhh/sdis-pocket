import Foundation

// MARK: - Adaptation hebdomadaire et mensuelle
// Bilans calculés sur l'appareil à partir des séances réalisées, de la charge, de la récupération et des performances.
// Ils ajustent automatiquement le programme : volume, intensité maximale, semaine allégée anticipée,
// changement de variante d'exercice en cas de stagnation, accent du mois.

public enum AdaptationVerdict: String, Codable, CaseIterable, Sendable {
    case progress, maintain, consolidate, deload

    public var label: String {
        switch self {
        case .progress: return "Progression"
        case .maintain: return "Maintien"
        case .consolidate: return "Consolidation"
        case .deload: return "Allègement anticipé"
        }
    }

    public var symbol: String {
        switch self {
        case .progress: return "arrow.up.right.circle.fill"
        case .maintain: return "equal.circle.fill"
        case .consolidate: return "arrow.down.right.circle.fill"
        case .deload: return "bed.double.circle.fill"
        }
    }
}

public struct OvertrainingCheck: Codable, Equatable, Sendable {
    /// 0 = aucun signal, 1 = à surveiller, 2 = vigilance, 3 = alerte.
    public var level: Int
    public var signals: [String]

    public init(level: Int, signals: [String]) { self.level = level; self.signals = signals }

    public var label: String {
        switch level {
        case 0: return "Aucun signal de surmenage"
        case 1: return "Un signal à surveiller"
        case 2: return "Vigilance : fatigue accumulée"
        default: return "Alerte : risque de surmenage"
        }
    }
}

public struct WeeklyReview: Codable, Equatable, Identifiable, Sendable {
    public var id: Date { weekStart }
    public var weekStart: Date
    public var planned: Int
    public var completed: Int
    public var adherence: Double              // 0–1
    public var load: Double                   // UA (sRPE) de la semaine
    public var chronicWeekly: Double          // moyenne des 4 semaines précédentes
    public var loadChangePercent: Double?
    public var avgRecovery: Double?
    public var recoveryDelta: Double?         // vs les 3 semaines précédentes
    public var cardioMinutes: Double
    public var hardSetsByMuscle: [String: Int]
    public var strengthChangePercent: Double? // e1RM médian vs les 4 semaines précédentes
    public var verdict: AdaptationVerdict
    public var highlights: [String]
}

public struct MonthlyReview: Codable, Equatable, Identifiable, Sendable {
    public var id: Date { monthStart }
    public var monthStart: Date
    public var sessions: Int
    public var strengthSessions: Int
    public var cardioMinutes: Double
    public var totalLoad: Double
    public var adherence: Double?
    public var vo2maxChange: Double?          // ml/kg/min sur le mois
    public var restingHRChange: Double?       // bpm
    public var hrvChangePercent: Double?
    public var strengthChangePercent: Double?
    public var emphasis: Goal?
    public var highlights: [String]
}

/// Ajustements appliqués automatiquement aux prochaines séances.
public struct AdaptationState: Codable, Equatable, Sendable {
    public var computedAt: Date
    public var verdict: AdaptationVerdict
    public var volumeFactor: Double           // 0,6 – 1,1
    public var maxZoneCap: Int?               // zone cardio maximale autorisée cette semaine
    public var forceDeload: Bool              // semaine allégée anticipée
    public var emphasis: Goal?                // accent du mois
    public var stalledExerciseIDs: [String]
    public var overtraining: OvertrainingCheck
    public var reasons: [String]

    public init(computedAt: Date, verdict: AdaptationVerdict = .maintain, volumeFactor: Double = 1, maxZoneCap: Int? = nil,
                forceDeload: Bool = false, emphasis: Goal? = nil, stalledExerciseIDs: [String] = [],
                overtraining: OvertrainingCheck = OvertrainingCheck(level: 0, signals: []), reasons: [String] = []) {
        self.computedAt = computedAt; self.verdict = verdict; self.volumeFactor = volumeFactor; self.maxZoneCap = maxZoneCap
        self.forceDeload = forceDeload; self.emphasis = emphasis; self.stalledExerciseIDs = stalledExerciseIDs
        self.overtraining = overtraining; self.reasons = reasons
    }

    public static func neutral(_ date: Date) -> AdaptationState { AdaptationState(computedAt: date) }

    public var summary: String {
        var parts = ["Bilan hebdomadaire : \(verdict.label.lowercased())"]
        if abs(volumeFactor - 1) > 0.01 { parts.append("volume \(Formatting.signed((volumeFactor - 1) * 100)) %") }
        if let z = maxZoneCap { parts.append("intensité ≤ zone \(z)") }
        if let e = emphasis { parts.append("accent du mois : \(e.label.lowercased())") }
        return parts.joined(separator: " · ") + "."
    }
}

public struct AdaptationInput: Sendable {
    public var now: Date
    public var profile: ProfileData
    public var workouts: [WorkoutRecord]      // dédoublonnés
    public var sets: [SetLog]
    public var metrics: [DailyMetrics]
    public var recoveryScores: [Date: Int]    // début de journée → score
    public var maxHR: Double
    public var restingHR: Double
    /// Lundi de la semaine où le programme a commencé : l'assiduité n'est jugée qu'à partir de là
    /// (les semaines importées d'Apple Santé ne comptent pas comme des séances « manquées »).
    public var programStart: Date?

    public init(now: Date, profile: ProfileData, workouts: [WorkoutRecord], sets: [SetLog], metrics: [DailyMetrics],
                recoveryScores: [Date: Int], maxHR: Double, restingHR: Double, programStart: Date? = nil) {
        self.now = now; self.profile = profile; self.workouts = workouts; self.sets = sets; self.metrics = metrics
        self.recoveryScores = recoveryScores; self.maxHR = maxHR; self.restingHR = restingHR; self.programStart = programStart
    }
}

public enum AdaptationEngine {

    // MARK: Bilan hebdomadaire

    public static func weeklyReview(weekStart: Date, input: AdaptationInput, calendar: Calendar = .current) -> WeeklyReview {
        let start = ProgramEngine.mondayOfWeek(weekStart, calendar: calendar)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start.addingTimeInterval(7 * 86400)
        let inWeek = input.workouts.filter { $0.start >= start && $0.start < end }
        let planned = ProgramEngine.weeklyTemplate(profile: input.profile).count
        let completed = inWeek.compactMap(ProgramEngine.slot(for:)).count
        let adherence = planned > 0 ? min(1, Double(completed) / Double(planned)) : 1
        let load = inWeek.reduce(0) { $0 + LoadEngine.load(of: $1, maxHR: input.maxHR, restingHR: input.restingHR).load }
        var previousLoads: [Double] = []
        for k in 1...4 {
            guard let s = calendar.date(byAdding: .day, value: -7 * k, to: start),
                  let e = calendar.date(byAdding: .day, value: 7, to: s) else { continue }
            let ws = input.workouts.filter { $0.start >= s && $0.start < e }
            previousLoads.append(ws.reduce(0) { $0 + LoadEngine.load(of: $1, maxHR: input.maxHR, restingHR: input.restingHR).load })
        }
        let chronic = Stats.mean(previousLoads) ?? 0
        let loadChange: Double? = chronic > 50 ? (load - chronic) / chronic * 100 : nil

        let weekScores = input.recoveryScores.filter { $0.key >= start && $0.key < end }.map { Double($0.value) }
        let priorStart = calendar.date(byAdding: .day, value: -21, to: start) ?? start
        let priorScores = input.recoveryScores.filter { $0.key >= priorStart && $0.key < start }.map { Double($0.value) }
        let avgRec = weekScores.count >= 3 ? Stats.mean(weekScores) : nil
        var recDelta: Double?
        if let a = avgRec, priorScores.count >= 5, let b = Stats.mean(priorScores) { recDelta = a - b }

        let cardio = inWeek.filter { $0.sport.isCardio }.reduce(0) { $0 + $1.durationMinutes }
        let weekSets = input.sets.filter { $0.date >= start && $0.date < end }
        var hard: [String: Int] = [:]
        for s in weekSets where s.completed && (s.rir ?? 2) <= 4 {
            guard let ex = ExerciseLibrary.byID[s.exerciseID], ex.pattern != .mobility else { continue }
            for g in ex.primaryMuscles { hard[g.rawValue, default: 0] += 1 }
        }
        let strength = strengthChange(sets: input.sets, windowStart: start, windowEnd: end,
                                      referenceStart: calendar.date(byAdding: .day, value: -28, to: start) ?? start, calendar: calendar)

        var highlights: [String] = []
        highlights.append("\(completed)/\(planned) séances du programme réalisées (\(Int((adherence * 100).rounded())) %).")
        if let c = loadChange { highlights.append("Charge \(Formatting.number(load)) UA, \(Formatting.signed(c)) % vs moyenne des 4 semaines précédentes.") }
        if let a = avgRec { highlights.append("Récupération moyenne \(Int(a.rounded()))/100" + (recDelta.map { " (\(Formatting.signed($0)) pts)." } ?? ".")) }
        if let s = strength { highlights.append("Force (1RM estimé médian) : \(Formatting.signed(s, decimals: 1)) %.") }
        if input.profile.hasGoal(.hypertrophy) {
            let low = MuscleGroup.allCases.filter { [.quads, .glutes, .hamstrings, .chest, .back, .shoulders].contains($0) && (hard[$0.rawValue] ?? 0) < 8 }
            if !low.isEmpty && !weekSets.isEmpty {
                highlights.append("Hypertrophie : moins de 8 séries dures pour " + low.map { $0.label.lowercased() }.joined(separator: ", ") + " (repère : 10–20 / semaine).")
            }
        }

        let verdict: AdaptationVerdict
        if adherence < 0.5 { verdict = .consolidate }
        else if adherence >= 0.85 && (recDelta ?? 0) >= -3 && (strength ?? 0) >= -1 { verdict = .progress }
        else if (recDelta ?? 0) < -8 { verdict = .consolidate }
        else { verdict = .maintain }

        return WeeklyReview(weekStart: start, planned: planned, completed: completed, adherence: adherence, load: load,
                            chronicWeekly: chronic, loadChangePercent: loadChange, avgRecovery: avgRec, recoveryDelta: recDelta,
                            cardioMinutes: cardio, hardSetsByMuscle: hard, strengthChangePercent: strength, verdict: verdict,
                            highlights: highlights)
    }

    /// Variation médiane du meilleur 1RM estimé par exercice entre une fenêtre et la période de référence qui la précède.
    static func strengthChange(sets: [SetLog], windowStart: Date, windowEnd: Date, referenceStart: Date, calendar: Calendar) -> Double? {
        func best(_ from: Date, _ to: Date) -> [String: Double] {
            var out: [String: Double] = [:]
            for s in sets where s.completed && s.load > 0 && s.date >= from && s.date < to {
                let v = ProgressionEngine.e1RM(load: s.load, reps: s.reps, rir: s.rir)
                out[s.exerciseID] = max(out[s.exerciseID] ?? 0, v)
            }
            return out
        }
        let now = best(windowStart, windowEnd)
        let ref = best(referenceStart, windowStart)
        let changes = now.compactMap { id, v -> Double? in
            guard let r = ref[id], r > 0 else { return nil }
            return (v - r) / r * 100
        }
        return Stats.median(changes)
    }

    // MARK: Stagnation

    /// Exercice chargé pratiqué ≥ 4 fois en 6 semaines dont le meilleur 1RM estimé des 3 dernières séances
    /// ne dépasse pas (de plus de 1 %) celui des séances précédentes.
    public static func stalledExercises(sets: [SetLog], now: Date, calendar: Calendar = .current) -> [String] {
        let from = now.addingTimeInterval(-42 * 86400)
        let recent = sets.filter { $0.completed && $0.load > 0 && $0.date >= from }
        var out: [String] = []
        for (id, list) in Dictionary(grouping: recent, by: \.exerciseID) {
            let byDay = Dictionary(grouping: list) { calendar.startOfDay(for: $0.date) }
            let days = byDay.keys.sorted()
            guard days.count >= 4 else { continue }
            let bests = days.map { d in byDay[d]!.map { ProgressionEngine.e1RM(load: $0.load, reps: $0.reps, rir: $0.rir) }.max() ?? 0 }
            let earlier = bests.dropLast(3).max() ?? 0
            let last3 = bests.suffix(3).max() ?? 0
            if earlier > 0 && last3 <= earlier * 1.01 { out.append(id) }
        }
        return out.sorted()
    }

    // MARK: Surentraînement

    public static func overtraining(_ input: AdaptationInput, calendar: Calendar = .current) -> OvertrainingCheck {
        let today = calendar.startOfDay(for: input.now)
        let d7 = today.addingTimeInterval(-7 * 86400)
        let d35 = today.addingTimeInterval(-35 * 86400)
        let last7 = input.metrics.filter { $0.date > d7 && $0.date <= today }
        let ref = input.metrics.filter { $0.date > d35 && $0.date <= d7 }
        var signals: [String] = []

        let hrv7 = last7.compactMap(\.hrvSDNN), hrvRef = ref.compactMap(\.hrvSDNN)
        if hrv7.count >= 4, hrvRef.count >= 10, let a = Stats.mean(hrv7), let b = Stats.mean(hrvRef), let sd = Stats.standardDeviation(hrvRef),
           a < b - max(0.75 * sd, 0.05 * b) {
            signals.append("VFC moyenne 7 j (\(Int(a)) ms) nettement sous votre référence (\(Int(b)) ms).")
        }
        let rhr7 = last7.compactMap(\.restingHR), rhrRef = ref.compactMap(\.restingHR)
        if rhr7.count >= 4, rhrRef.count >= 10, let a = Stats.mean(rhr7), let b = Stats.mean(rhrRef), a > b + max(3, 0.75 * (Stats.standardDeviation(rhrRef) ?? 0)) {
            signals.append("FC de repos 7 j en hausse de \(Formatting.number(a - b, decimals: 1)) bpm.")
        }
        let rec7 = input.recoveryScores.filter { $0.key > d7 && $0.key <= today }.map { Double($0.value) }
        if rec7.count >= 4, let a = Stats.mean(rec7), a < 45 {
            signals.append("Récupération moyenne basse sur 7 j (\(Int(a))/100).")
        }
        let sleep7 = last7.compactMap(\.sleepAsleep)
        if sleep7.count >= 4, let a = Stats.mean(sleep7), a < input.profile.sleepNeedHours - 1 {
            signals.append("Sommeil moyen \(Formatting.hours(a)) : déficit chronique (> 1 h par nuit).")
        }
        let load = LoadEngine.summarize(workouts: input.workouts, asOf: input.now, maxHR: input.maxHR, restingHR: input.restingHR,
                                       historyStart: input.metrics.map(\.date).min() ?? input.workouts.map(\.start).min(), calendar: calendar)
        if let r = load.acwr, r > 1.5 { signals.append("Pic de charge : ratio aigu/chronique \(Formatting.number(r, decimals: 2)).") }
        if let m = load.monotony, m > 2, load.acute7 > load.chronicWeekly { signals.append("Entraînement monotone et chargé (monotonie \(Formatting.number(m, decimals: 1))).") }

        let level = signals.isEmpty ? 0 : (signals.count == 1 ? 1 : (signals.count == 2 ? 2 : 3))
        return OvertrainingCheck(level: level, signals: signals)
    }

    // MARK: Bilan mensuel

    public static func monthlyReview(monthContaining date: Date, input: AdaptationInput, calendar: Calendar = .current) -> MonthlyReview {
        let start = calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .month, value: 1, to: start) ?? date
        let ws = input.workouts.filter { $0.start >= start && $0.start < end }
        let strengthSessions = ws.filter { $0.sport == .strength || $0.sessionKind?.isStrengthLike == true }.count
        let cardio = ws.filter { $0.sport.isCardio }.reduce(0) { $0 + $1.durationMinutes }
        let load = ws.reduce(0) { $0 + LoadEngine.load(of: $1, maxHR: input.maxHR, restingHR: input.restingHR).load }
        let ms = input.metrics.filter { $0.date >= start && $0.date < end }.sorted { $0.date < $1.date }

        func change(_ values: [(Date, Double)]) -> Double? {
            guard values.count >= 4 else { return nil }
            let x = values.map { $0.0.timeIntervalSince1970 / 86400 }
            return Stats.slope(x: x, y: values.map(\.1)).map { $0 * 30 }
        }
        let vo2 = change(ms.compactMap { m in m.vo2max.map { (m.date, $0) } })
        let rhr = change(ms.compactMap { m in m.restingHR.map { (m.date, $0) } })
        var hrvPct: Double?
        let hrv = ms.compactMap(\.hrvSDNN)
        if hrv.count >= 10, let first = Stats.mean(Array(hrv.prefix(7))), let last = Stats.mean(Array(hrv.suffix(7))), first > 0 {
            hrvPct = (last - first) / first * 100
        }
        let strength = strengthChange(sets: input.sets, windowStart: start, windowEnd: end,
                                      referenceStart: calendar.date(byAdding: .month, value: -1, to: start) ?? start, calendar: calendar)
        var adherences: [Double] = []
        var cursor = ProgramEngine.mondayOfWeek(start, calendar: calendar)
        while cursor < end && cursor < input.now {
            adherences.append(weeklyReview(weekStart: cursor, input: input, calendar: calendar).adherence)
            cursor = calendar.date(byAdding: .day, value: 7, to: cursor) ?? end
        }
        let adherence = Stats.mean(adherences)
        let emphasis = chooseEmphasis(profile: input.profile, vo2Change: vo2, strengthChange: strength,
                                      cardioMinutesPerWeek: cardio / max(1, Double(adherences.count)))

        var h: [String] = ["\(ws.count) séances, \(strengthSessions) de musculation, \(Int(cardio)) min de cardio."]
        if let a = adherence { h.append("Assiduité moyenne : \(Int((a * 100).rounded())) %.") }
        if let v = vo2 { h.append("VO2 max : \(Formatting.signed(v, decimals: 1)) ml/kg/min sur le mois (estimation Apple, à interpréter sur plusieurs mois).") }
        if let r = rhr { h.append("FC de repos : \(Formatting.signed(r, decimals: 1)) bpm.") }
        if let p = hrvPct { h.append("VFC : \(Formatting.signed(p)) % entre le début et la fin du mois.") }
        if let s = strength { h.append("Force : \(Formatting.signed(s, decimals: 1)) % (1RM estimé médian vs mois précédent).") }
        if let e = emphasis { h.append("Accent proposé pour le mois suivant : \(e.label.lowercased()).") }
        return MonthlyReview(monthStart: start, sessions: ws.count, strengthSessions: strengthSessions, cardioMinutes: cardio,
                             totalLoad: load, adherence: adherence, vo2maxChange: vo2, restingHRChange: rhr, hrvChangePercent: hrvPct,
                             strengthChangePercent: strength, emphasis: emphasis, highlights: h)
    }

    /// L'accent ne sort jamais des objectifs choisis par l'utilisateur.
    static func chooseEmphasis(profile: ProfileData, vo2Change: Double?, strengthChange: Double?, cardioMinutesPerWeek: Double) -> Goal? {
        if (profile.hasGoal(.firefighterReadiness) || profile.firefighterMode) && cardioMinutesPerWeek < 60 && profile.hasGoal(.endurance) {
            return .endurance
        }
        if profile.hasGoal(.vo2max), let v = vo2Change, v <= 0 { return .vo2max }
        if let s = strengthChange, s < 1 {
            if profile.hasGoal(.hypertrophy) { return .hypertrophy }
            if profile.hasGoal(.strength) { return .strength }
        }
        if profile.hasGoal(.vo2max) && vo2Change == nil && profile.primaryGoal != .vo2max { return .vo2max }
        return nil
    }

    // MARK: Synthèse : ajustements automatiques

    public static func state(_ input: AdaptationInput, calendar: Calendar = .current) -> AdaptationState {
        let thisMonday = ProgramEngine.mondayOfWeek(input.now, calendar: calendar)
        guard let lastMonday = calendar.date(byAdding: .day, value: -7, to: thisMonday),
              let prevMonday = calendar.date(byAdding: .day, value: -14, to: thisMonday) else { return .neutral(input.now) }
        let hasHistory = input.workouts.contains { $0.start < thisMonday }
        let ot = overtraining(input, calendar: calendar)
        let stalled = stalledExercises(sets: input.sets, now: input.now, calendar: calendar)
        // Accent : bilan du mois écoulé (stable pendant tout le mois en cours).
        let lastMonth = calendar.date(byAdding: .month, value: -1, to: input.now) ?? input.now
        let emphasis = hasHistory ? monthlyReview(monthContaining: lastMonth, input: input, calendar: calendar).emphasis : nil

        var s = AdaptationState(computedAt: input.now, emphasis: emphasis, stalledExerciseIDs: stalled, overtraining: ot)
        if !stalled.isEmpty {
            let names = stalled.compactMap { ExerciseLibrary.byID[$0]?.name }.prefix(3).joined(separator: ", ")
            s.reasons.append("Stagnation détectée (\(names)) : une variante est proposée pour relancer la progression.")
        }
        if ot.level >= 3 {
            s.verdict = .deload; s.forceDeload = true; s.volumeFactor = 0.6; s.maxZoneCap = 2
            s.reasons.insert("Plusieurs signaux de surmenage (\(ot.signals.count)) : semaine allégée anticipée.", at: 0)
            return s
        }
        if ot.level == 2 {
            s.verdict = .consolidate; s.volumeFactor = 0.85; s.maxZoneCap = 3
            s.reasons.insert("Deux signaux de fatigue accumulée : volume −15 % et intensité plafonnée en zone 3.", at: 0)
            return s
        }
        guard hasHistory else {
            s.reasons.append("Premières semaines : le programme s'adaptera à partir de vos résultats.")
            return s
        }
        // Le programme doit couvrir la semaine passée pour la juger (sinon : rien à comparer).
        if let ps = input.programStart.map({ ProgramEngine.mondayOfWeek($0, calendar: calendar) }), ps > lastMonday {
            s.reasons.append("Premières semaines : le programme s'adaptera à partir de vos résultats.")
            if ot.level == 1, let sig = ot.signals.first { s.reasons.append("À surveiller : " + sig) }
            return s
        }
        let programCoversPrev = input.programStart.map { ProgramEngine.mondayOfWeek($0, calendar: calendar) <= prevMonday } ?? true
        let last = weeklyReview(weekStart: lastMonday, input: input, calendar: calendar)
        let prev = weeklyReview(weekStart: prevMonday, input: input, calendar: calendar)
        if programCoversPrev && last.adherence < 0.6 && prev.adherence < 0.6 {
            s.verdict = .consolidate; s.volumeFactor = 0.9
            s.reasons.insert("Deux semaines sous 60 % du programme : séances raccourcies (−10 %) pour coller à votre disponibilité réelle.", at: 0)
        } else if last.verdict == .progress && ot.level == 0 {
            s.verdict = .progress
            s.volumeFactor = (last.avgRecovery ?? 0) >= 70 && prev.verdict == .progress ? 1.1 : 1.05
            s.reasons.insert("Semaine précédente réussie (\(last.completed)/\(last.planned), récupération stable) : volume \(Formatting.signed((s.volumeFactor - 1) * 100)) %.", at: 0)
        } else if last.verdict == .consolidate {
            s.verdict = .consolidate; s.volumeFactor = 0.9
            s.reasons.insert("Récupération en baisse la semaine passée : volume −10 %.", at: 0)
        } else {
            s.verdict = .maintain
            s.reasons.insert("Semaine précédente : \(last.completed)/\(last.planned) séances. Programme maintenu.", at: 0)
        }
        if ot.level == 1, let sig = ot.signals.first { s.reasons.append("À surveiller : " + sig) }
        return s
    }
}
