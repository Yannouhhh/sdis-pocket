import Foundation

/// Charge d'entraînement en unités arbitraires (UA) selon la méthode sRPE de Foster :
/// charge = durée (min) × intensité (RPE 0–10).
/// L'intensité est prise, par ordre de priorité : RPE saisi > score d'effort Apple > FC moyenne (% FC de réserve) > valeur par défaut du sport.
public struct WorkoutLoad: Codable, Equatable, Sendable {
    public enum Source: String, Codable, Sendable { case userRPE, appleEffort, heartRate, sportDefault }
    public var load: Double
    public var intensity: Double
    public var source: Source

    public var sourceLabel: String {
        switch source {
        case .userRPE: return "RPE saisi"
        case .appleEffort: return "score d'effort Apple"
        case .heartRate: return "fréquence cardiaque"
        case .sportDefault: return "estimation par type de sport"
        }
    }
}

public struct LoadSummary: Codable, Equatable, Sendable {
    public var dailyLoads: [Double]       // 90 derniers jours, le dernier élément = jour évalué (jusqu'à maintenant)
    public var acute7: Double             // somme 7 jours
    public var chronicWeekly: Double      // moyenne hebdomadaire sur 28 jours
    public var atl: Double                // fatigue aiguë (EWMA 7 j, UA/jour)
    public var ctl: Double                // forme de fond (EWMA 42 j, UA/jour)
    public var acwr: Double?              // ratio aigu:chronique (EWMA 7/28)
    public var yesterdayLoad: Double
    public var monotony: Double?          // Foster : moyenne / écart-type sur 7 j
    public var daysOfHistory: Int

    public var form: Double { ctl - atl }   // « TSB » : positif = frais, négatif = fatigué

    public var acwrZone: String {
        guard let r = acwr else { return "Historique insuffisant" }
        switch r {
        case ..<0.8: return "Sous-charge"
        case 0.8...1.3: return "Zone de progression"
        case 1.3...1.5: return "Charge élevée"
        default: return "Pic de charge"
        }
    }
}

public enum LoadEngine {
    /// Conversion du % de FC de réserve en RPE approximatif (zones de Karvonen).
    public static func rpeFromHRR(_ hrr: Double) -> Double {
        Stats.clamp((hrr * 100 - 30) / 7, 1, 10)
    }

    public static func load(of w: WorkoutRecord, maxHR: Double, restingHR: Double) -> WorkoutLoad {
        let minutes = w.durationMinutes
        if let rpe = w.userRPE {
            return WorkoutLoad(load: minutes * rpe, intensity: rpe, source: .userRPE)
        }
        if let effort = w.appleEffort, effort > 0 {
            return WorkoutLoad(load: minutes * effort, intensity: effort, source: .appleEffort)
        }
        if let hr = w.avgHR, maxHR > restingHR + 20 {
            let hrr = Stats.clamp((hr - restingHR) / (maxHR - restingHR), 0, 1)
            var rpe = rpeFromHRR(hrr)
            // En musculation, la FC sous-estime l'effort réel : plancher à la valeur par défaut.
            if w.sport == .strength || w.sport == .functional { rpe = max(rpe, w.sport.defaultRPE - 1) }
            return WorkoutLoad(load: minutes * rpe, intensity: rpe, source: .heartRate)
        }
        let rpe = w.sport.defaultRPE
        return WorkoutLoad(load: minutes * rpe, intensity: rpe, source: .sportDefault)
    }

    /// Dédoublonne les séances de l'app et celles d'Apple Santé qui se chevauchent (la montre écrit aussi dans Santé).
    public static func deduplicate(_ workouts: [WorkoutRecord]) -> [WorkoutRecord] {
        let sorted = workouts.sorted { $0.start < $1.start }
        var result: [WorkoutRecord] = []
        for w in sorted {
            if let idx = result.lastIndex(where: { overlaps($0, w) }) {
                // On garde la fusion : données FC de Santé + RPE / détail de l'app.
                var merged = result[idx].sourceIsApp ? result[idx] : w
                let other = result[idx].sourceIsApp ? w : result[idx]
                merged.avgHR = merged.avgHR ?? other.avgHR
                merged.maxHR = merged.maxHR ?? other.maxHR
                merged.energy = merged.energy ?? other.energy
                merged.distance = merged.distance ?? other.distance
                merged.appleEffort = merged.appleEffort ?? other.appleEffort
                merged.userRPE = merged.userRPE ?? other.userRPE
                if merged.muscleGroups.isEmpty { merged.muscleGroups = other.muscleGroups }
                result[idx] = merged
            } else {
                result.append(w)
            }
        }
        return result
    }

    private static func overlaps(_ a: WorkoutRecord, _ b: WorkoutRecord) -> Bool {
        let inter = min(a.end, b.end).timeIntervalSince(max(a.start, b.start))
        let shortest = min(a.end.timeIntervalSince(a.start), b.end.timeIntervalSince(b.start))
        return shortest > 0 && inter / shortest > 0.6
    }

    public static func summarize(workouts: [WorkoutRecord], asOf day: Date, maxHR: Double, restingHR: Double,
                                 historyStart: Date?, calendar: Calendar = .current) -> LoadSummary {
        let today = calendar.startOfDay(for: day)
        let days = 90
        var loads = Array(repeating: 0.0, count: days)
        for w in workouts {
            let d = calendar.startOfDay(for: w.start)
            guard let offset = calendar.dateComponents([.day], from: d, to: today).day, offset >= 0, offset < days else { continue }
            loads[days - 1 - offset] += load(of: w, maxHR: maxHR, restingHR: restingHR).load
        }
        let historyDays: Int = {
            guard let s = historyStart else { return 0 }
            return min(days, max(0, (calendar.dateComponents([.day], from: calendar.startOfDay(for: s), to: today).day ?? 0) + 1))
        }()
        // On calcule la charge « jusqu'à hier » pour l'état du matin, et on garde aujourd'hui dans la série.
        let past = Array(loads.dropLast())
        let acute7 = past.suffix(7).reduce(0, +)
        let chronic = past.suffix(28).reduce(0, +) / 4
        let atlSeries = Stats.ewma(past, span: 7, seed: 0)
        let ctlSeries = Stats.ewma(past, span: 42, seed: 0)
        let acuteE = Stats.ewma(past, span: 7, seed: 0).last ?? 0
        let chronicE = Stats.ewma(past, span: 28, seed: 0).last ?? 0
        let acwr: Double? = (historyDays >= 21 && chronicE > 5) ? acuteE / chronicE : nil
        let last7 = Array(past.suffix(7))
        var monotony: Double? = nil
        if let m = Stats.mean(last7), let sd = Stats.standardDeviation(last7), sd > 0, m > 0 { monotony = m / sd }
        return LoadSummary(dailyLoads: loads, acute7: acute7, chronicWeekly: chronic,
                           atl: atlSeries.last ?? 0, ctl: ctlSeries.last ?? 0, acwr: acwr,
                           yesterdayLoad: past.last ?? 0, monotony: monotony, daysOfHistory: historyDays)
    }

    /// Dernière sollicitation importante de chaque groupe musculaire (pour éviter de les réutiliser trop tôt).
    public static func lastHardUse(workouts: [WorkoutRecord], sets: [SetLog], library: [String: Exercise]) -> [MuscleGroup: Date] {
        var map: [MuscleGroup: Date] = [:]
        func mark(_ g: MuscleGroup, _ d: Date) {
            if let cur = map[g], cur >= d { return }
            map[g] = d
        }
        for w in workouts {
            for g in w.muscleGroups { mark(g, w.end) }
            // Le cardio facile ne « bloque » pas les groupes musculaires ; seul le cardio long ou intense compte.
            let hardCardio = w.durationMinutes >= 60 || (w.userRPE ?? w.appleEffort ?? 0) >= 7 || (w.sessionKind?.isHighIntensity ?? false)
            guard hardCardio else { continue }
            switch w.sport {
            case .running, .hiking, .stairs: [MuscleGroup.quads, .calves, .hamstrings].forEach { mark($0, w.end) }
            case .cycling: mark(.quads, w.end)
            case .rowing: [MuscleGroup.back, .quads].forEach { mark($0, w.end) }
            default: break
            }
        }
        for s in sets where s.completed {
            guard let ex = library[s.exerciseID] else { continue }
            for g in ex.primaryMuscles { mark(g, s.date) }
        }
        return map
    }
}
