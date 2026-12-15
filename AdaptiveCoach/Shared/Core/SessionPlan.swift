import Foundation

public enum IntensityLevel: String, Codable, CaseIterable, Sendable {
    case rest, recovery, easy, moderate, hard

    public var label: String {
        switch self {
        case .rest: return "Repos"
        case .recovery: return "Très légère"
        case .easy: return "Légère"
        case .moderate: return "Modérée"
        case .hard: return "Soutenue"
        }
    }
}

public enum ConfidenceLevel: String, Codable, CaseIterable, Sendable {
    case low, medium, high

    public var label: String {
        switch self {
        case .low: return "Confiance faible"
        case .medium: return "Confiance moyenne"
        case .high: return "Confiance élevée"
        }
    }

    public init(score: Double) {
        switch score {
        case ..<0.45: self = .low
        case ..<0.75: self = .medium
        default: self = .high
        }
    }
}

/// Un exercice prescrit dans une séance de musculation / préparation physique.
public struct StrengthBlock: Codable, Equatable, Identifiable, Sendable {
    public var id: String { exerciseID + "-\(order)" }
    public var order: Int
    public var exerciseID: String
    public var name: String
    public var sets: Int
    public var repsMin: Int
    public var repsMax: Int
    public var targetRIR: Int
    public var load: Double?           // kg recommandés (nil = poids du corps ou à découvrir)
    public var loadNote: String        // explication de la charge
    public var restSeconds: Int
    public var durationSeconds: Int?   // exercice au temps
    public var alternatives: [String]  // noms d'alternatives
    public var cue: String

    public init(order: Int, exerciseID: String, name: String, sets: Int, repsMin: Int, repsMax: Int, targetRIR: Int,
                load: Double?, loadNote: String, restSeconds: Int, durationSeconds: Int? = nil, alternatives: [String] = [], cue: String = "") {
        self.order = order; self.exerciseID = exerciseID; self.name = name; self.sets = sets; self.repsMin = repsMin
        self.repsMax = repsMax; self.targetRIR = targetRIR; self.load = load; self.loadNote = loadNote
        self.restSeconds = restSeconds; self.durationSeconds = durationSeconds; self.alternatives = alternatives; self.cue = cue
    }

    public var targetRPE: Int { max(5, 10 - targetRIR) }

    public var repsLabel: String {
        if let d = durationSeconds { return "\(d) s" }
        return repsMin == repsMax ? "\(repsMin)" : "\(repsMin)–\(repsMax)"
    }

    public var loadLabel: String {
        guard let l = load, l > 0 else { return "PDC" }
        return Formatting.kg(l)
    }
}

public enum CardioStepKind: String, Codable, Sendable { case warmup, work, recovery, cooldown }

public struct CardioStep: Codable, Equatable, Identifiable, Sendable {
    public var id: Int { index }
    public var index: Int
    public var kind: CardioStepKind
    public var minutes: Double
    public var zone: Int          // 1–5
    public var hrLow: Int?
    public var hrHigh: Int?
    public var label: String

    public init(index: Int, kind: CardioStepKind, minutes: Double, zone: Int, hrLow: Int?, hrHigh: Int?, label: String) {
        self.index = index; self.kind = kind; self.minutes = minutes; self.zone = zone; self.hrLow = hrLow; self.hrHigh = hrHigh; self.label = label
    }
}

public struct CardioPlan: Codable, Equatable, Sendable {
    public var sport: SportKind
    public var warmup: CardioStep?
    public var intervals: [CardioStep]   // un cycle travail / récupération
    public var repeats: Int
    public var cooldown: CardioStep?

    public init(sport: SportKind, warmup: CardioStep?, intervals: [CardioStep], repeats: Int, cooldown: CardioStep?) {
        self.sport = sport; self.warmup = warmup; self.intervals = intervals; self.repeats = repeats; self.cooldown = cooldown
    }

    public var totalMinutes: Double {
        (warmup?.minutes ?? 0) + intervals.reduce(0) { $0 + $1.minutes } * Double(repeats) + (cooldown?.minutes ?? 0)
    }

    /// Liste « dépliée » des étapes, pour le guidage pas à pas.
    public var flattened: [CardioStep] {
        var out: [CardioStep] = []
        if let w = warmup { out.append(w) }
        for _ in 0..<max(1, repeats) { out.append(contentsOf: intervals) }
        if let c = cooldown { out.append(c) }
        return out
    }
}

public struct SessionPlan: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var date: Date
    public var kind: SessionKind
    public var title: String
    public var durationMinutes: Int
    public var intensity: IntensityLevel
    public var targetRPE: Int
    public var headline: String          // phrase courte (notification, montre)
    public var reasons: [String]         // explications détaillées
    public var cautions: [String]        // avertissements de prudence
    public var confidence: ConfidenceLevel
    public var warmup: [String]
    public var blocks: [StrengthBlock]
    public var cardio: CardioPlan?
    public var cooldown: [String]
    public var programLabel: String      // ex. « Bloc Développement — semaine 2/4 »
    public var alternativeKinds: [SessionKind]

    public init(id: String = UUID().uuidString, date: Date, kind: SessionKind, title: String, durationMinutes: Int,
                intensity: IntensityLevel, targetRPE: Int, headline: String, reasons: [String], cautions: [String],
                confidence: ConfidenceLevel, warmup: [String] = [], blocks: [StrengthBlock] = [], cardio: CardioPlan? = nil,
                cooldown: [String] = [], programLabel: String = "", alternativeKinds: [SessionKind] = []) {
        self.id = id; self.date = date; self.kind = kind; self.title = title; self.durationMinutes = durationMinutes
        self.intensity = intensity; self.targetRPE = targetRPE; self.headline = headline; self.reasons = reasons
        self.cautions = cautions; self.confidence = confidence; self.warmup = warmup; self.blocks = blocks
        self.cardio = cardio; self.cooldown = cooldown; self.programLabel = programLabel; self.alternativeKinds = alternativeKinds
    }

    public var isRest: Bool { kind == .rest }
    public var usesStrengthTracker: Bool { !blocks.isEmpty }
}

/// Instantané partagé avec la montre, les widgets et les complications (petit, Codable).
public struct CoachSnapshot: Codable, Equatable, Sendable {
    public var generatedAt: Date
    public var recoveryScore: Int?
    public var recoveryLabel: String
    public var energy: Int?
    public var fatigue: Int?
    public var confidence: ConfidenceLevel
    public var plan: SessionPlan?
    public var nextShift: Date?
    public var nextShiftLabel: String?
    // Détails affichés sur la montre (facultatifs : compatibles avec les instantanés antérieurs)
    public var sleepHours: Double?
    public var hrv: Double?
    public var hrvBaseline: Double?
    public var restingHR: Double?
    public var acwr: Double?
    public var adaptationSummary: String?
    public var computedOnWatch: Bool?

    public init(generatedAt: Date, recoveryScore: Int?, recoveryLabel: String, energy: Int?, fatigue: Int?,
                confidence: ConfidenceLevel, plan: SessionPlan?, nextShift: Date? = nil, nextShiftLabel: String? = nil) {
        self.generatedAt = generatedAt; self.recoveryScore = recoveryScore; self.recoveryLabel = recoveryLabel
        self.energy = energy; self.fatigue = fatigue; self.confidence = confidence; self.plan = plan
        self.nextShift = nextShift; self.nextShiftLabel = nextShiftLabel
    }

    /// Construit l'instantané à partir d'un rapport et d'une séance (logique identique iPhone / montre).
    public static func make(report: ReadinessReport?, plan: SessionPlan?, shifts: [ShiftData], adaptation: AdaptationState?,
                            now: Date, onWatch: Bool) -> CoachSnapshot {
        let next = shifts.filter { $0.end > now }.sorted { $0.start < $1.start }.first
        var s = CoachSnapshot(generatedAt: now, recoveryScore: report?.recovery.score,
                              recoveryLabel: report?.recovery.band?.label ?? "Analyse en attente",
                              energy: report?.energy.current, fatigue: report?.fatigue.score,
                              confidence: report?.recovery.confidence ?? .low, plan: plan,
                              nextShift: next?.start, nextShiftLabel: next?.type.label)
        s.sleepHours = report?.today.sleepAsleep
        s.hrv = report?.today.hrvSDNN
        s.hrvBaseline = report?.baselines.reference(for: .lnHRV).map { exp($0.mean) }
        s.restingHR = report?.today.restingHR
        s.acwr = report?.load.acwr
        s.adaptationSummary = adaptation?.summary
        s.computedOnWatch = onWatch
        return s
    }

    public static let placeholder = CoachSnapshot(
        generatedAt: Date(), recoveryScore: 72, recoveryLabel: "Bonne récupération", energy: 68, fatigue: 35,
        confidence: .medium,
        plan: SessionPlan(date: Date(), kind: .strengthLower, title: "Musculation bas du corps", durationMinutes: 50,
                          intensity: .moderate, targetRPE: 7, headline: "Force jambes, RIR 2", reasons: [], cautions: [],
                          confidence: .medium))
}
