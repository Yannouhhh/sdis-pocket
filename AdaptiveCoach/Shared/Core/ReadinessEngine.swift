import Foundation

// MARK: - Résultats

public enum RecoveryBand: String, Codable, Sendable {
    case excellent, good, moderate, low, veryLow

    public init(score: Int) {
        switch score {
        case 80...: self = .excellent
        case 65..<80: self = .good
        case 50..<65: self = .moderate
        case 35..<50: self = .low
        default: self = .veryLow
        }
    }

    public var label: String {
        switch self {
        case .excellent: return "Excellente récupération"
        case .good: return "Bonne récupération"
        case .moderate: return "Récupération correcte"
        case .low: return "Récupération limitée"
        case .veryLow: return "Récupération faible"
        }
    }

    public var advice: String {
        switch self {
        case .excellent: return "Bonne fenêtre pour une séance de qualité."
        case .good: return "Séance prévue possible."
        case .moderate: return "Séance prévue, volume ou intensité modérés."
        case .low: return "Privilégier l'endurance facile, la technique ou la mobilité."
        case .veryLow: return "Repos ou récupération active."
        }
    }
}

/// Une composante du score, affichée telle quelle à l'utilisateur (transparence).
public struct ScoreComponent: Codable, Equatable, Identifiable, Sendable {
    public var id: String { name }
    public var name: String
    public var valueText: String       // ex. « 48 ms (réf. 52 ± 6) »
    public var subscore: Double?       // 0–100, nil si indisponible
    public var weight: Double          // poids nominal
    public var explanation: String

    public var isAvailable: Bool { subscore != nil }
}

public struct SleepAssessment: Codable, Equatable, Sendable {
    public var score: Double?          // 0–100
    public var duration: Double?
    public var efficiency: Double?
    public var restorativeFraction: Double?
    public var debt3Nights: Double     // heures de dette sur 3 nuits
    public var explanation: String
}

public struct RecoveryAssessment: Codable, Equatable, Sendable {
    public var score: Int?
    public var band: RecoveryBand?
    public var components: [ScoreComponent]
    public var modifiers: [String]        // ajustements appliqués (maladie, garde…)
    public var confidenceScore: Double
    public var confidence: ConfidenceLevel
    public var illnessSignals: [String]
    public var sleep: SleepAssessment
    public var hrvTrendText: String?
    public var missingData: [String]
}

public struct EnergyAssessment: Codable, Equatable, Sendable {
    public var current: Int
    public var morning: Int
    public var drains: [String]
}

public struct FatigueAssessment: Codable, Equatable, Sendable {
    public var score: Int          // 0 (frais) – 100 (très fatigué)
    public var components: [ScoreComponent]
    public var label: String {
        switch score {
        case ..<30: return "Faible"
        case 30..<55: return "Modérée"
        case 55..<75: return "Élevée"
        default: return "Très élevée"
        }
    }
}

public struct ReadinessInput: Sendable {
    public var day: Date
    public var now: Date
    public var history: [DailyMetrics]     // inclut idéalement le jour évalué
    public var workouts: [WorkoutRecord]
    public var checkIn: CheckInData?
    public var shifts: [ShiftData]
    public var profile: ProfileData

    public init(day: Date, now: Date = Date(), history: [DailyMetrics], workouts: [WorkoutRecord], checkIn: CheckInData?,
                shifts: [ShiftData], profile: ProfileData) {
        self.day = day; self.now = now; self.history = history; self.workouts = workouts; self.checkIn = checkIn
        self.shifts = shifts; self.profile = profile
    }
}

public struct ReadinessReport: Codable, Equatable, Sendable {
    public var recovery: RecoveryAssessment
    public var energy: EnergyAssessment
    public var fatigue: FatigueAssessment
    public var load: LoadSummary
    public var baselines: BaselineSet
    public var today: DailyMetrics
    public var restingHRUsed: Double
    public var maxHRUsed: Double
}

// MARK: - Moteur

public enum ReadinessEngine {
    static func subscore(z: Double) -> Double { Stats.clamp(65 + 17 * z, 0, 100) }

    public static func evaluate(_ input: ReadinessInput, calendar: Calendar = .current) -> ReadinessReport {
        let day = calendar.startOfDay(for: input.day)
        let today = input.history.first { calendar.isDate($0.date, inSameDayAs: day) } ?? DailyMetrics(date: day)
        let baselines = BaselineEngine.compute(history: input.history, asOf: day, calendar: calendar)

        let rhrRef = input.profile.restingHROverride ?? baselines.reference(for: .restingHR)?.mean ?? today.restingHR ?? 60
        let maxHR = input.profile.maxHR(at: day)
        let deduped = LoadEngine.deduplicate(input.workouts)
        let historyStart = (input.history.map(\.date) + deduped.map(\.start)).min()
        let load = LoadEngine.summarize(workouts: deduped, asOf: day, maxHR: maxHR, restingHR: rhrRef,
                                        historyStart: historyStart, calendar: calendar)

        let sleep = assessSleep(today: today, history: input.history, day: day, need: input.profile.sleepNeedHours, calendar: calendar)
        let recovery = assessRecovery(today: today, history: input.history, day: day, baselines: baselines, sleep: sleep,
                                      load: load, checkIn: input.checkIn, shifts: input.shifts, calendar: calendar)
        let energy = assessEnergy(recovery: recovery, sleep: sleep, today: today, todayLoad: load.dailyLoads.last ?? 0,
                                  workouts: deduped, now: input.now, calendar: calendar)
        let fatigue = assessFatigue(load: load, sleep: sleep, today: today, history: input.history, baselines: baselines,
                                    checkIn: input.checkIn, day: day, calendar: calendar)
        return ReadinessReport(recovery: recovery, energy: energy, fatigue: fatigue, load: load, baselines: baselines,
                               today: today, restingHRUsed: rhrRef, maxHRUsed: maxHR)
    }

    // MARK: Sommeil

    public static func assessSleep(today: DailyMetrics, history: [DailyMetrics], day: Date, need: Double, calendar: Calendar) -> SleepAssessment {
        var debt = 0.0
        for offset in 0..<3 {
            guard let d = calendar.date(byAdding: .day, value: -offset, to: day),
                  let m = history.first(where: { calendar.isDate($0.date, inSameDayAs: d) }), let a = m.sleepAsleep else { continue }
            debt += max(0, need - a)
        }
        guard let asleep = today.sleepAsleep, asleep > 0.5 else {
            return SleepAssessment(score: nil, duration: nil, efficiency: nil, restorativeFraction: nil, debt3Nights: debt,
                                   explanation: "Aucun sommeil enregistré cette nuit (montre non portée ou suivi du sommeil désactivé).")
        }
        var parts: [(Double, Double)] = []
        let durationPart = Stats.clamp(asleep / need, 0, 1) * 100
        parts.append((durationPart, 0.6))
        let eff = today.sleepEfficiency
        if let e = eff { parts.append((Stats.clamp((e - 0.75) / 0.20, 0, 1) * 100, 0.2)) }
        let rest = today.restorativeFraction
        if let r = rest { parts.append((Stats.clamp((r - 0.20) / 0.20, 0, 1) * 100, 0.2)) }
        let totalW = parts.reduce(0) { $0 + $1.1 }
        var score = parts.reduce(0) { $0 + $1.0 * $1.1 } / totalW
        // Dette de sommeil cumulée : pénalité progressive au-delà de 2 h sur 3 nuits.
        if debt > 2 { score -= min(15, (debt - 2) * 5) }
        score = Stats.clamp(score, 0, 100)
        var text = "Sommeil \(Formatting.hours(asleep)) pour un besoin de \(Formatting.hours(need))"
        if let e = eff { text += ", efficacité \(Int(e * 100)) %" }
        if let r = rest { text += ", sommeil profond + paradoxal \(Int(r * 100)) %" }
        if debt > 1 { text += ". Dette sur 3 nuits : \(Formatting.hours(debt))" }
        return SleepAssessment(score: score, duration: asleep, efficiency: eff, restorativeFraction: rest, debt3Nights: debt, explanation: text + ".")
    }

    // MARK: Récupération

    static func assessRecovery(today: DailyMetrics, history: [DailyMetrics], day: Date, baselines: BaselineSet, sleep: SleepAssessment,
                               load: LoadSummary, checkIn: CheckInData?, shifts: [ShiftData], calendar: Calendar) -> RecoveryAssessment {
        var components: [ScoreComponent] = []
        var missing: [String] = []
        var illness: [String] = []
        var modifiers: [String] = []

        // 1. VFC (ln SDNN) — référence individuelle
        let hrvRef = baselines.reference(for: .lnHRV)
        var hrvTrendText: String?
        if let hrv = today.hrvSDNN, hrv > 0, let ref = hrvRef {
            let z = ref.z(log(hrv))
            let refMs = exp(ref.mean)
            components.append(ScoreComponent(
                name: "Variabilité cardiaque", valueText: "\(Int(hrv.rounded())) ms (réf. \(Int(refMs.rounded())) ms)",
                subscore: subscore(z: z), weight: 0.30,
                explanation: z >= 0.5 ? "VFC au-dessus de votre normale : système nerveux bien récupéré."
                    : z <= -1 ? "VFC nettement sous votre normale : signe de stress ou de fatigue."
                    : "VFC dans votre zone habituelle."))
        } else if let r3 = BaselineEngine.rollingMean(.lnHRV, history: history, endingOn: day, days: 3, calendar: calendar), let ref = hrvRef {
            let z = ref.z(r3.value)
            components.append(ScoreComponent(name: "Variabilité cardiaque", valueText: "Moyenne 3 j : \(Int(exp(r3.value).rounded())) ms",
                                             subscore: subscore(z: z), weight: 0.15,
                                             explanation: "Pas de mesure cette nuit : moyenne des 3 derniers jours utilisée (poids réduit)."))
        } else {
            components.append(ScoreComponent(name: "Variabilité cardiaque", valueText: "Indisponible", subscore: nil, weight: 0.30,
                                             explanation: hrvRef == nil ? "Référence en construction (au moins 3 nuits nécessaires)." : "Aucune mesure récente."))
            missing.append("VFC")
        }
        if let r7 = BaselineEngine.rollingMean(.lnHRV, history: history, endingOn: day, days: 7, calendar: calendar),
           let long = baselines.long[.lnHRV] ?? baselines.medium[.lnHRV], r7.count >= 4 {
            let z7 = long.z(r7.value)
            hrvTrendText = z7 < -0.5 ? "Tendance VFC 7 j en baisse vs votre référence."
                : z7 > 0.5 ? "Tendance VFC 7 j au-dessus de votre référence." : "Tendance VFC 7 j stable."
        }

        // 2. FC de repos — une hausse est défavorable
        if let rhr = today.restingHR, let ref = baselines.reference(for: .restingHR) {
            let z = ref.z(rhr)
            components.append(ScoreComponent(
                name: "FC de repos", valueText: "\(Int(rhr.rounded())) bpm (réf. \(Int(ref.mean.rounded())) bpm)",
                subscore: subscore(z: -z), weight: 0.20,
                explanation: z >= 1.5 ? "FC de repos élevée : fatigue, stress, déshydratation ou début d'infection possibles."
                    : z <= -0.5 ? "FC de repos basse : bon signe de récupération." : "FC de repos habituelle."))
            if z >= 2 { illness.append("FC de repos très au-dessus de la normale") }
        } else {
            components.append(ScoreComponent(name: "FC de repos", valueText: "Indisponible", subscore: nil, weight: 0.20,
                                             explanation: "Pas de FC de repos aujourd'hui ou référence insuffisante."))
            missing.append("FC de repos")
        }

        // 3. Sommeil
        components.append(ScoreComponent(name: "Sommeil", valueText: sleep.duration.map { Formatting.hours($0) } ?? "Indisponible",
                                         subscore: sleep.score, weight: 0.30, explanation: sleep.explanation))
        if sleep.score == nil { missing.append("Sommeil") }

        // 4. Charge récente
        let loadSub = loadSubscore(load)
        components.append(ScoreComponent(name: "Charge récente", valueText: load.acwr.map { "Ratio aigu/chronique \(Formatting.number($0, decimals: 2))" } ?? "Charge 7 j : \(Int(load.acute7)) UA",
                                         subscore: loadSub.score, weight: 0.20, explanation: loadSub.text))

        // Agrégation : renormalisation des poids sur les composantes disponibles
        let available = components.filter(\.isAvailable)
        let wSum = available.reduce(0) { $0 + $1.weight }
        let nominal = components.reduce(0) { $0 + $1.weight }
        var objective: Double? = wSum > 0 ? available.reduce(0) { $0 + ($1.subscore ?? 0) * $1.weight } / wSum : nil

        // Signaux de maladie (fréquence respiratoire, température poignet)
        if let rr = today.respiratoryRate, let ref = baselines.reference(for: .respiratoryRate), ref.z(rr) >= 2 {
            illness.append("Fréquence respiratoire nocturne inhabituellement élevée (\(Formatting.number(rr, decimals: 1))/min)")
        }
        if let t = today.wristTempDelta {
            let ref = baselines.reference(for: .wristTemp)
            if t >= 0.6 || (ref.map { $0.z(t) >= 2.5 } ?? false) {
                illness.append("Température poignet nocturne élevée (\(Formatting.signed(t, decimals: 1)) °C)")
            }
        }
        if var o = objective, !illness.isEmpty {
            let penalty = Double(min(illness.count, 2)) * 8
            o -= penalty
            modifiers.append("−\(Int(penalty)) : signaux physiologiques inhabituels")
            objective = o
        }

        var score = objective
        // Ressenti du matin
        if let c = checkIn {
            if let o = score {
                score = 0.8 * o + 0.2 * c.subjectiveScore
                modifiers.append("Ressenti du matin pris en compte (20 %)")
            } else {
                score = c.subjectiveScore
                modifiers.append("Score basé uniquement sur votre ressenti (aucune donnée physiologique)")
            }
            if c.illness {
                score = min(score ?? 25, 25)
                illness.append("Vous avez signalé être malade")
                modifiers.append("Plafonné à 25 : maladie déclarée")
            }
            if c.maxPain >= 7 {
                score = min(score ?? 40, 40)
                modifiers.append("Plafonné à 40 : douleur importante déclarée")
            }
        }
        // Garde de nuit récente
        let dayEnd = calendar.date(byAdding: .hour, value: 12, to: day) ?? day
        if let s = shifts.first(where: { $0.type.includesNight && $0.end <= dayEnd && $0.end > day.addingTimeInterval(-6 * 3600) }) {
            let interventions = s.nightInterventions ?? 0
            let cap = interventions >= 3 ? 45.0 : (interventions >= 1 ? 55.0 : 65.0)
            if let sc = score, sc > cap {
                score = cap
                modifiers.append("Plafonné à \(Int(cap)) : sortie de garde de nuit\(interventions > 0 ? " (\(interventions) intervention(s))" : "")")
            }
        }

        // Confiance
        let coverage = nominal > 0 ? wSum / nominal : 0
        let reliability = [baselines.reference(for: .lnHRV), baselines.reference(for: .restingHR)].compactMap { $0?.reliability }
        let rel = reliability.isEmpty ? 0.3 : reliability.reduce(0, +) / Double(reliability.count)
        let confidenceScore = Stats.clamp(0.6 * coverage + 0.3 * rel + (checkIn != nil ? 0.1 : 0), 0, 1)

        let finalScore = score.map { Int(Stats.clamp($0, 1, 100).rounded()) }
        return RecoveryAssessment(score: finalScore, band: finalScore.map { RecoveryBand(score: $0) }, components: components,
                                  modifiers: modifiers, confidenceScore: confidenceScore, confidence: ConfidenceLevel(score: confidenceScore),
                                  illnessSignals: illness, sleep: sleep, hrvTrendText: hrvTrendText, missingData: missing)
    }

    static func loadSubscore(_ load: LoadSummary) -> (score: Double, text: String) {
        var score = 85.0
        var text: String
        if let r = load.acwr {
            if r <= 1.0 { score = 90 } else { score = Stats.clamp(90 - (r - 1.0) * 100, 25, 90) }
            text = "Ratio charge aiguë/chronique \(Formatting.number(r, decimals: 2)) : \(load.acwrZone.lowercased())."
        } else {
            text = "Historique de charge court : estimation prudente."
        }
        let chronicDaily = load.chronicWeekly / 7
        if chronicDaily > 0, load.yesterdayLoad > 2 * chronicDaily, load.yesterdayLoad > 300 {
            score -= 15
            text += " Séance d'hier exigeante (\(Int(load.yesterdayLoad)) UA)."
        } else if chronicDaily == 0, load.yesterdayLoad > 400 {
            score -= 10
            text += " Séance d'hier exigeante."
        }
        return (Stats.clamp(score, 0, 100), text)
    }

    // MARK: Énergie disponible (estimation simplifiée, type « réservoir »)

    static func assessEnergy(recovery: RecoveryAssessment, sleep: SleepAssessment, today: DailyMetrics, todayLoad: Double,
                             workouts: [WorkoutRecord], now: Date, calendar: Calendar) -> EnergyAssessment {
        let rec = Double(recovery.score ?? 55)
        let morning = Stats.clamp(sleep.score.map { 0.6 * rec + 0.4 * $0 } ?? rec, 5, 100)
        let wake = today.sleepEnd ?? calendar.date(bySettingHour: 7, minute: 0, second: 0, of: calendar.startOfDay(for: now)) ?? now
        let awakeHours = max(0, now.timeIntervalSince(wake) / 3600)
        var drains: [String] = []
        let awakeDrain = awakeHours * 2.2
        if awakeDrain > 1 { drains.append("Éveil : −\(Int(awakeDrain))") }
        let loadDrain = todayLoad / 12
        if loadDrain > 1 { drains.append("Entraînement : −\(Int(loadDrain))") }
        let workoutEnergy = workouts.filter { calendar.isDate($0.start, inSameDayAs: now) }.compactMap(\.energy).reduce(0, +)
        let dailyActivity = max(0, (today.activeEnergy ?? 0) - workoutEnergy)
        let activityDrain = dailyActivity / 50
        if activityDrain > 1 { drains.append("Activité quotidienne : −\(Int(activityDrain))") }
        let current = Stats.clamp(morning - awakeDrain - loadDrain - activityDrain, 5, 100)
        return EnergyAssessment(current: Int(current.rounded()), morning: Int(morning.rounded()), drains: drains)
    }

    // MARK: Fatigue

    static func assessFatigue(load: LoadSummary, sleep: SleepAssessment, today: DailyMetrics, history: [DailyMetrics],
                              baselines: BaselineSet, checkIn: CheckInData?, day: Date, calendar: Calendar) -> FatigueAssessment {
        var comps: [ScoreComponent] = []
        let ratio = load.ctl > 1 ? load.atl / load.ctl : (load.atl > 20 ? 1.6 : 0.8)
        comps.append(ScoreComponent(name: "Charge aiguë vs forme de fond",
                                    valueText: "Fatigue \(Int(load.atl)) / forme \(Int(load.ctl)) UA/j",
                                    subscore: Stats.clamp((ratio - 0.8) / 0.8, 0, 1) * 100, weight: 0.4,
                                    explanation: "Compare la charge des 7 derniers jours (EWMA) à votre charge habituelle sur 6 semaines."))
        comps.append(ScoreComponent(name: "Dette de sommeil", valueText: Formatting.hours(sleep.debt3Nights) + " sur 3 nuits",
                                    subscore: Stats.clamp(sleep.debt3Nights / 6, 0, 1) * 100, weight: 0.25,
                                    explanation: "Heures manquantes par rapport à votre besoin déclaré."))
        if let r7 = BaselineEngine.rollingMean(.lnHRV, history: history, endingOn: day, days: 7, calendar: calendar),
           let ref = baselines.long[.lnHRV] ?? baselines.medium[.lnHRV] {
            let z = ref.z(r7.value)
            comps.append(ScoreComponent(name: "Tendance VFC 7 j", valueText: Formatting.signed(z, decimals: 1) + " écart-type",
                                        subscore: Stats.clamp(-z / 2, 0, 1) * 100, weight: 0.2,
                                        explanation: "Une baisse durable de la VFC est un marqueur classique de fatigue accumulée."))
        } else {
            comps.append(ScoreComponent(name: "Tendance VFC 7 j", valueText: "Indisponible", subscore: nil, weight: 0.2, explanation: "Historique insuffisant."))
        }
        if let c = checkIn {
            comps.append(ScoreComponent(name: "Courbatures déclarées", valueText: "\(c.soreness)/5",
                                        subscore: Double(c.soreness - 1) / 4 * 100, weight: 0.15, explanation: "Votre ressenti du matin."))
        } else {
            comps.append(ScoreComponent(name: "Courbatures déclarées", valueText: "Non renseigné", subscore: nil, weight: 0.15, explanation: "Remplissez le bilan du matin."))
        }
        let avail = comps.filter(\.isAvailable)
        let w = avail.reduce(0) { $0 + $1.weight }
        let score = w > 0 ? avail.reduce(0) { $0 + ($1.subscore ?? 0) * $1.weight } / w : 40
        return FatigueAssessment(score: Int(score.rounded()), components: comps)
    }
}
