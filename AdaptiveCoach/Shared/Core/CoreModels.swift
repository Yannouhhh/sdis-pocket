import Foundation

// MARK: - Énumérations de base
// Ce dossier (Shared/Core) ne dépend que de Foundation : il est compilé dans l'app iPhone,
// l'app Apple Watch, les widgets, et testé seul avec `swift test` (Package.swift).

public enum SportKind: String, Codable, CaseIterable, Sendable {
    case running, cycling, rowing, walking, hiking, stairs, strength, functional, hiit, mobility, swimming, other

    public var label: String {
        switch self {
        case .running: return "Course à pied"
        case .cycling: return "Vélo"
        case .rowing: return "Rameur"
        case .walking: return "Marche"
        case .hiking: return "Randonnée"
        case .stairs: return "Escaliers"
        case .strength: return "Musculation"
        case .functional: return "Préparation fonctionnelle"
        case .hiit: return "HIIT"
        case .mobility: return "Mobilité"
        case .swimming: return "Natation"
        case .other: return "Autre"
        }
    }

    public var symbol: String {
        switch self {
        case .running: return "figure.run"
        case .cycling: return "figure.outdoor.cycle"
        case .rowing: return "figure.rower"
        case .walking: return "figure.walk"
        case .hiking: return "figure.hiking"
        case .stairs: return "figure.stairs"
        case .strength: return "dumbbell.fill"
        case .functional: return "figure.strengthtraining.functional"
        case .hiit: return "figure.highintensity.intervaltraining"
        case .mobility: return "figure.flexibility"
        case .swimming: return "figure.pool.swim"
        case .other: return "figure.mixed.cardio"
        }
    }

    /// Intensité par défaut (échelle RPE 0–10) quand aucune autre donnée n'est disponible.
    public var defaultRPE: Double {
        switch self {
        case .walking: return 2.5
        case .mobility: return 2
        case .hiking: return 4
        case .cycling, .rowing, .swimming, .running: return 5
        case .stairs, .functional, .strength: return 6
        case .hiit: return 7.5
        case .other: return 4
        }
    }

    public var isCardio: Bool {
        switch self {
        case .running, .cycling, .rowing, .walking, .hiking, .stairs, .swimming, .hiit: return true
        default: return false
        }
    }
}

public enum SessionKind: String, Codable, CaseIterable, Sendable {
    case enduranceRun        // Endurance fondamentale course
    case intervalRun         // Fractionné course
    case tempoRun            // Seuil
    case longRun             // Sortie longue
    case enduranceBike
    case intervalBike
    case enduranceRow
    case intervalRow
    case strengthFull
    case strengthUpper
    case strengthLower
    case firefighterCircuit  // Circuit opérationnel
    case stairsLoaded        // Escaliers lestés
    case gripCore            // Préhension & gainage
    case mobility
    case activeRecovery
    case rest

    public var label: String {
        switch self {
        case .enduranceRun: return "Endurance fondamentale"
        case .intervalRun: return "Fractionné course"
        case .tempoRun: return "Course au seuil"
        case .longRun: return "Sortie longue"
        case .enduranceBike: return "Vélo endurance"
        case .intervalBike: return "Vélo fractionné"
        case .enduranceRow: return "Rameur endurance"
        case .intervalRow: return "Rameur fractionné"
        case .strengthFull: return "Musculation full body"
        case .strengthUpper: return "Musculation haut du corps"
        case .strengthLower: return "Musculation bas du corps"
        case .firefighterCircuit: return "Circuit opérationnel"
        case .stairsLoaded: return "Escaliers lestés"
        case .gripCore: return "Préhension & gainage"
        case .mobility: return "Mobilité"
        case .activeRecovery: return "Récupération active"
        case .rest: return "Repos"
        }
    }

    public var sport: SportKind {
        switch self {
        case .enduranceRun, .intervalRun, .tempoRun, .longRun: return .running
        case .enduranceBike, .intervalBike: return .cycling
        case .enduranceRow, .intervalRow: return .rowing
        case .strengthFull, .strengthUpper, .strengthLower: return .strength
        case .firefighterCircuit, .gripCore: return .functional
        case .stairsLoaded: return .stairs
        case .mobility: return .mobility
        case .activeRecovery: return .walking
        case .rest: return .other
        }
    }

    public var isStrengthLike: Bool {
        switch self {
        case .strengthFull, .strengthUpper, .strengthLower, .firefighterCircuit, .gripCore, .mobility: return true
        default: return false
        }
    }

    public var isHighIntensity: Bool {
        switch self {
        case .intervalRun, .tempoRun, .intervalBike, .intervalRow, .firefighterCircuit: return true
        default: return false
        }
    }

    /// Catégorie de créneau du programme hebdomadaire.
    public var slot: SlotCategory {
        switch self {
        case .enduranceRun, .enduranceBike, .enduranceRow, .longRun: return .endurance
        case .intervalRun, .tempoRun, .intervalBike, .intervalRow: return .intensity
        case .strengthFull: return .strengthFull
        case .strengthUpper: return .strengthUpper
        case .strengthLower: return .strengthLower
        case .firefighterCircuit, .stairsLoaded, .gripCore: return .operational
        case .mobility, .activeRecovery, .rest: return .recovery
        }
    }
}

public enum SlotCategory: String, Codable, CaseIterable, Sendable {
    case endurance, intensity, strengthFull, strengthUpper, strengthLower, operational, recovery

    public var label: String {
        switch self {
        case .endurance: return "Endurance"
        case .intensity: return "Intensité cardio"
        case .strengthFull: return "Force full body"
        case .strengthUpper: return "Force haut du corps"
        case .strengthLower: return "Force bas du corps"
        case .operational: return "Opérationnel"
        case .recovery: return "Récupération"
        }
    }
}

public enum MuscleGroup: String, Codable, CaseIterable, Sendable {
    case quads, hamstrings, glutes, calves, chest, back, shoulders, biceps, triceps, core, forearms, fullBody

    public var label: String {
        switch self {
        case .quads: return "Quadriceps"
        case .hamstrings: return "Ischio-jambiers"
        case .glutes: return "Fessiers"
        case .calves: return "Mollets"
        case .chest: return "Pectoraux"
        case .back: return "Dos"
        case .shoulders: return "Épaules"
        case .biceps: return "Biceps"
        case .triceps: return "Triceps"
        case .core: return "Gainage"
        case .forearms: return "Avant-bras / préhension"
        case .fullBody: return "Corps entier"
        }
    }

    public var isLower: Bool { [.quads, .hamstrings, .glutes, .calves].contains(self) }
}

public enum Equipment: String, Codable, CaseIterable, Sendable {
    case bodyweight, dumbbells, barbell, rack, bench, kettlebell, pullupBar, bands, cableMachine, sandbag, weightedVest, sled, rower, bike, treadmill, stairs, trx, medicineBall

    public var label: String {
        switch self {
        case .bodyweight: return "Poids du corps"
        case .dumbbells: return "Haltères"
        case .barbell: return "Barre olympique"
        case .rack: return "Rack / cage"
        case .bench: return "Banc"
        case .kettlebell: return "Kettlebell"
        case .pullupBar: return "Barre de traction"
        case .bands: return "Élastiques"
        case .cableMachine: return "Poulie"
        case .sandbag: return "Sac lesté / sandbag"
        case .weightedVest: return "Gilet lesté"
        case .sled: return "Traîneau"
        case .rower: return "Rameur"
        case .bike: return "Vélo / home-trainer"
        case .treadmill: return "Tapis de course"
        case .stairs: return "Escaliers / tour"
        case .trx: return "Sangles TRX"
        case .medicineBall: return "Médecine-ball"
        }
    }
}

public enum BodyRegion: String, Codable, CaseIterable, Sendable {
    case lowerBack, upperBack, neck, shoulder, elbow, wrist, hip, knee, ankle, foot

    public var label: String {
        switch self {
        case .lowerBack: return "Bas du dos"
        case .upperBack: return "Haut du dos"
        case .neck: return "Cervicales"
        case .shoulder: return "Épaule"
        case .elbow: return "Coude"
        case .wrist: return "Poignet / main"
        case .hip: return "Hanche"
        case .knee: return "Genou"
        case .ankle: return "Cheville"
        case .foot: return "Pied"
        }
    }
}

public enum Goal: String, Codable, CaseIterable, Sendable {
    case firefighterReadiness, generalFitness, endurance, strength, hypertrophy, vo2max, bodyComposition

    public var label: String {
        switch self {
        case .firefighterReadiness: return "Condition opérationnelle sapeur-pompier"
        case .generalFitness: return "Forme générale"
        case .endurance: return "Endurance / cardio"
        case .strength: return "Force maximale"
        case .hypertrophy: return "Prise de muscle (hypertrophie)"
        case .vo2max: return "VO2 max / capacité aérobie"
        case .bodyComposition: return "Composition corporelle"
        }
    }

    public var symbol: String {
        switch self {
        case .firefighterReadiness: return "flame.fill"
        case .generalFitness: return "heart.fill"
        case .endurance: return "figure.run"
        case .strength: return "scalemass.fill"
        case .hypertrophy: return "dumbbell.fill"
        case .vo2max: return "lungs.fill"
        case .bodyComposition: return "figure.arms.open"
        }
    }
}

public enum FitnessLevel: String, Codable, CaseIterable, Sendable {
    case beginner, intermediate, advanced

    public var label: String {
        switch self {
        case .beginner: return "Débutant"
        case .intermediate: return "Intermédiaire"
        case .advanced: return "Confirmé"
        }
    }
}

// MARK: - Données quotidiennes issues d'Apple Santé

/// Agrégat d'une journée. `date` = début de journée (minuit local).
/// Les valeurs de sommeil concernent la nuit qui se TERMINE ce jour-là.
public struct DailyMetrics: Codable, Equatable, Sendable {
    public var date: Date
    // Sommeil (heures)
    public var sleepAsleep: Double?
    public var sleepInBed: Double?
    public var sleepDeep: Double?
    public var sleepREM: Double?
    public var sleepCore: Double?
    public var sleepAwake: Double?
    public var sleepStart: Date?
    public var sleepEnd: Date?
    // Cardio / autonomie
    public var hrvSDNN: Double?          // ms, moyenne nocturne (Apple mesure le SDNN, pas le RMSSD)
    public var restingHR: Double?        // bpm
    public var respiratoryRate: Double?  // respirations/min (nuit)
    public var wristTempDelta: Double?   // °C, écart à la référence Apple (nuit)
    public var spo2: Double?             // %
    public var vo2max: Double?           // ml/kg/min
    public var hrRecovery1min: Double?   // bpm
    public var walkingHR: Double?        // bpm
    // Activité
    public var activeEnergy: Double?     // kcal
    public var steps: Double?
    public var exerciseMinutes: Double?
    public var distanceWalkRun: Double?  // m
    public var bodyMass: Double?         // kg

    public init(date: Date) { self.date = date }

    public var sleepEfficiency: Double? {
        guard let asleep = sleepAsleep else { return nil }
        if let inBed = sleepInBed, inBed > 0 { return min(1, asleep / inBed) }
        if let awake = sleepAwake { let total = asleep + awake; return total > 0 ? asleep / total : nil }
        return nil
    }

    public var hasStages: Bool { (sleepDeep ?? 0) + (sleepREM ?? 0) + (sleepCore ?? 0) > 0 }

    public var restorativeFraction: Double? {
        guard hasStages, let asleep = sleepAsleep, asleep > 0 else { return nil }
        return ((sleepDeep ?? 0) + (sleepREM ?? 0)) / asleep
    }
}

/// Entraînement (issu d'Apple Santé ou enregistré par l'app).
public struct WorkoutRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var start: Date
    public var end: Date
    public var sport: SportKind
    public var avgHR: Double?
    public var maxHR: Double?
    public var distance: Double?          // m
    public var energy: Double?            // kcal
    public var appleEffort: Double?       // 1–10, score d'effort Apple (watchOS 11+)
    public var userRPE: Double?           // 0–10, ressenti saisi dans l'app
    public var sourceIsApp: Bool
    public var sessionKind: SessionKind?
    public var muscleGroups: [MuscleGroup]

    public init(id: String, start: Date, end: Date, sport: SportKind, avgHR: Double? = nil, maxHR: Double? = nil,
                distance: Double? = nil, energy: Double? = nil, appleEffort: Double? = nil, userRPE: Double? = nil,
                sourceIsApp: Bool = false, sessionKind: SessionKind? = nil, muscleGroups: [MuscleGroup] = []) {
        self.id = id; self.start = start; self.end = end; self.sport = sport; self.avgHR = avgHR; self.maxHR = maxHR
        self.distance = distance; self.energy = energy; self.appleEffort = appleEffort; self.userRPE = userRPE
        self.sourceIsApp = sourceIsApp; self.sessionKind = sessionKind; self.muscleGroups = muscleGroups
    }

    public var durationMinutes: Double { max(0, end.timeIntervalSince(start) / 60) }

    /// Allure en s/km pour la course et la marche.
    public var paceSecondsPerKm: Double? {
        guard let d = distance, d > 200 else { return nil }
        return end.timeIntervalSince(start) / (d / 1000)
    }
}

// MARK: - Ressenti, gardes, disponibilités, profil

public struct PainReport: Codable, Equatable, Hashable, Sendable {
    public var region: BodyRegion
    public var intensity: Int   // 0–10
    public init(region: BodyRegion, intensity: Int) { self.region = region; self.intensity = intensity }
}

public struct CheckInData: Codable, Equatable, Sendable {
    public var date: Date
    public var feeling: Int        // 1 (très mauvais) – 5 (excellent)
    public var soreness: Int       // 1 (aucune) – 5 (très fortes)
    public var stress: Int         // 1 (calme) – 5 (très stressé)
    public var motivation: Int     // 1 – 5
    public var sleepQuality: Int   // 1 – 5 (ressenti)
    public var illness: Bool
    public var pains: [PainReport]
    public var availableMinutes: Int?  // disponibilité déclarée pour aujourd'hui (remplace le réglage)

    public init(date: Date, feeling: Int = 3, soreness: Int = 2, stress: Int = 2, motivation: Int = 3,
                sleepQuality: Int = 3, illness: Bool = false, pains: [PainReport] = [], availableMinutes: Int? = nil) {
        self.date = date; self.feeling = feeling; self.soreness = soreness; self.stress = stress
        self.motivation = motivation; self.sleepQuality = sleepQuality; self.illness = illness
        self.pains = pains; self.availableMinutes = availableMinutes
    }

    public var maxPain: Int { pains.map(\.intensity).max() ?? 0 }

    /// Score subjectif 0–100 (100 = excellent).
    public var subjectiveScore: Double {
        let f = Double(feeling - 1) / 4
        let s = 1 - Double(soreness - 1) / 4
        let st = 1 - Double(stress - 1) / 4
        let m = Double(motivation - 1) / 4
        let sq = Double(sleepQuality - 1) / 4
        return (0.30 * f + 0.25 * s + 0.15 * st + 0.10 * m + 0.20 * sq) * 100
    }
}

public enum ShiftType: String, Codable, CaseIterable, Sendable {
    case day12, night12, full24

    public var label: String {
        switch self {
        case .day12: return "Garde 12 h jour"
        case .night12: return "Garde 12 h nuit"
        case .full24: return "Garde 24 h"
        }
    }

    public var hours: Double { self == .full24 ? 24 : 12 }
    public var includesNight: Bool { self != .day12 }
}

public struct ShiftData: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var start: Date
    public var type: ShiftType
    public var nightInterventions: Int?   // saisi après la garde
    public var sleptHours: Double?        // sommeil estimé pendant la garde

    public init(id: String = UUID().uuidString, start: Date, type: ShiftType, nightInterventions: Int? = nil, sleptHours: Double? = nil) {
        self.id = id; self.start = start; self.type = type; self.nightInterventions = nightInterventions; self.sleptHours = sleptHours
    }

    public var end: Date { start.addingTimeInterval(type.hours * 3600) }
}

/// Disponibilité habituelle par jour de semaine (1 = dimanche … 7 = samedi, convention Calendar).
public struct WeeklyAvailability: Codable, Equatable, Sendable {
    public var minutesByWeekday: [Int: Int]
    public var preferredHour: Int

    public init(minutesByWeekday: [Int: Int] = [2: 60, 3: 45, 4: 60, 5: 45, 6: 60, 7: 75, 1: 0], preferredHour: Int = 18) {
        self.minutesByWeekday = minutesByWeekday; self.preferredHour = preferredHour
    }

    public func minutes(for weekday: Int) -> Int { minutesByWeekday[weekday] ?? 0 }
    public var trainingDaysPerWeek: Int { minutesByWeekday.values.filter { $0 >= 20 }.count }
}

public struct ProfileData: Codable, Equatable, Sendable {
    public var firstName: String
    public var birthYear: Int
    public var isMale: Bool
    public var bodyMassKg: Double
    public var heightCm: Double
    public var level: FitnessLevel
    public var goals: [Goal]
    public var equipment: [Equipment]
    public var sleepNeedHours: Double
    public var maxHROverride: Double?
    public var restingHROverride: Double?
    public var firefighterMode: Bool
    public var preferredCardio: [SportKind]   // course, vélo, rameur…
    public var availability: WeeklyAvailability
    public var notificationHour: Int
    public var notificationMinute: Int
    // Questionnaire initial (tous facultatifs)
    public var knownMaxes: [String: Double]     // 1RM connu ou estimé par exercice (kg), sert à amorcer les charges
    public var trainingYears: Double?           // ancienneté de pratique régulière
    public var injuryHistory: [BodyRegion]      // zones fragiles (blessures passées) : prudence accrue
    public var fiveKmMinutes: Double?           // temps sur 5 km (repère cardio)
    public var maxPullUps: Int?
    public var maxPushUps: Int?
    /// La montre calcule et notifie la séance du matin elle-même (Apple Watch Ultra : sans iPhone).
    public var watchFirstMorning: Bool
    /// Matériel disponible à la caserne : appliqué automatiquement les jours de garde (nil = matériel habituel).
    public var dutyEquipment: [Equipment]?

    public init(firstName: String = "", birthYear: Int = 1990, isMale: Bool = true, bodyMassKg: Double = 75, heightCm: Double = 178,
                level: FitnessLevel = .intermediate, goals: [Goal] = [.firefighterReadiness, .generalFitness],
                equipment: [Equipment] = [.bodyweight, .dumbbells, .pullupBar, .kettlebell],
                sleepNeedHours: Double = 7.5, maxHROverride: Double? = nil, restingHROverride: Double? = nil,
                firefighterMode: Bool = true, preferredCardio: [SportKind] = [.running, .cycling, .rowing],
                availability: WeeklyAvailability = WeeklyAvailability(), notificationHour: Int = 7, notificationMinute: Int = 0,
                knownMaxes: [String: Double] = [:], trainingYears: Double? = nil, injuryHistory: [BodyRegion] = [],
                fiveKmMinutes: Double? = nil, maxPullUps: Int? = nil, maxPushUps: Int? = nil, watchFirstMorning: Bool = true,
                dutyEquipment: [Equipment]? = nil) {
        self.firstName = firstName; self.birthYear = birthYear; self.isMale = isMale; self.bodyMassKg = bodyMassKg
        self.heightCm = heightCm; self.level = level; self.goals = goals; self.equipment = equipment
        self.sleepNeedHours = sleepNeedHours; self.maxHROverride = maxHROverride; self.restingHROverride = restingHROverride
        self.firefighterMode = firefighterMode; self.preferredCardio = preferredCardio; self.availability = availability
        self.notificationHour = notificationHour; self.notificationMinute = notificationMinute
        self.knownMaxes = knownMaxes; self.trainingYears = trainingYears; self.injuryHistory = injuryHistory
        self.fiveKmMinutes = fiveKmMinutes; self.maxPullUps = maxPullUps; self.maxPushUps = maxPushUps
        self.watchFirstMorning = watchFirstMorning
        self.dutyEquipment = dutyEquipment
    }

    /// Décodage tolérant : un profil enregistré par une version antérieure (champs absents) reste lisible.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ProfileData()
        firstName = try c.decodeIfPresent(String.self, forKey: .firstName) ?? d.firstName
        birthYear = try c.decodeIfPresent(Int.self, forKey: .birthYear) ?? d.birthYear
        isMale = try c.decodeIfPresent(Bool.self, forKey: .isMale) ?? d.isMale
        bodyMassKg = try c.decodeIfPresent(Double.self, forKey: .bodyMassKg) ?? d.bodyMassKg
        heightCm = try c.decodeIfPresent(Double.self, forKey: .heightCm) ?? d.heightCm
        level = try c.decodeIfPresent(FitnessLevel.self, forKey: .level) ?? d.level
        goals = try c.decodeIfPresent([Goal].self, forKey: .goals) ?? d.goals
        equipment = try c.decodeIfPresent([Equipment].self, forKey: .equipment) ?? d.equipment
        sleepNeedHours = try c.decodeIfPresent(Double.self, forKey: .sleepNeedHours) ?? d.sleepNeedHours
        maxHROverride = try c.decodeIfPresent(Double.self, forKey: .maxHROverride)
        restingHROverride = try c.decodeIfPresent(Double.self, forKey: .restingHROverride)
        firefighterMode = try c.decodeIfPresent(Bool.self, forKey: .firefighterMode) ?? d.firefighterMode
        preferredCardio = try c.decodeIfPresent([SportKind].self, forKey: .preferredCardio) ?? d.preferredCardio
        availability = try c.decodeIfPresent(WeeklyAvailability.self, forKey: .availability) ?? d.availability
        notificationHour = try c.decodeIfPresent(Int.self, forKey: .notificationHour) ?? d.notificationHour
        notificationMinute = try c.decodeIfPresent(Int.self, forKey: .notificationMinute) ?? d.notificationMinute
        knownMaxes = try c.decodeIfPresent([String: Double].self, forKey: .knownMaxes) ?? [:]
        trainingYears = try c.decodeIfPresent(Double.self, forKey: .trainingYears)
        injuryHistory = try c.decodeIfPresent([BodyRegion].self, forKey: .injuryHistory) ?? []
        fiveKmMinutes = try c.decodeIfPresent(Double.self, forKey: .fiveKmMinutes)
        maxPullUps = try c.decodeIfPresent(Int.self, forKey: .maxPullUps)
        maxPushUps = try c.decodeIfPresent(Int.self, forKey: .maxPushUps)
        watchFirstMorning = try c.decodeIfPresent(Bool.self, forKey: .watchFirstMorning) ?? true
        dutyEquipment = try c.decodeIfPresent([Equipment].self, forKey: .dutyEquipment)
    }

    public var primaryGoal: Goal { goals.first ?? .generalFitness }
    public func hasGoal(_ g: Goal) -> Bool { goals.contains(g) }

    public func age(at date: Date = Date()) -> Int {
        Calendar.current.component(.year, from: date) - birthYear
    }

    /// FC max : valeur saisie, sinon formule de Tanaka (208 − 0,7 × âge), plus précise que 220 − âge.
    public func maxHR(at date: Date = Date()) -> Double {
        maxHROverride ?? (208 - 0.7 * Double(age(at: date)))
    }
}

// MARK: - Journal de musculation

public struct SetLog: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var exerciseID: String
    public var date: Date
    public var setIndex: Int
    public var load: Double      // kg (0 = poids du corps)
    public var reps: Int
    public var rir: Int?         // répétitions en réserve
    public var durationSeconds: Int?   // pour les exercices au temps (gainage, suspension, portés)
    public var completed: Bool

    public init(id: String = UUID().uuidString, exerciseID: String, date: Date, setIndex: Int, load: Double, reps: Int,
                rir: Int? = nil, durationSeconds: Int? = nil, completed: Bool = true) {
        self.id = id; self.exerciseID = exerciseID; self.date = date; self.setIndex = setIndex; self.load = load
        self.reps = reps; self.rir = rir; self.durationSeconds = durationSeconds; self.completed = completed
    }

    public var rpe: Double? { rir.map { Double(max(0, 10 - $0)) } }
}

/// Séance réalisée (envoyée par la montre ou saisie sur iPhone).
public struct CompletedSessionData: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var planID: String?
    public var kind: SessionKind
    public var start: Date
    public var end: Date
    public var sessionRPE: Double?
    public var sets: [SetLog]
    public var notes: String
    public var avgHR: Double?
    public var energy: Double?

    public init(id: String = UUID().uuidString, planID: String?, kind: SessionKind, start: Date, end: Date,
                sessionRPE: Double? = nil, sets: [SetLog] = [], notes: String = "", avgHR: Double? = nil, energy: Double? = nil) {
        self.id = id; self.planID = planID; self.kind = kind; self.start = start; self.end = end
        self.sessionRPE = sessionRPE; self.sets = sets; self.notes = notes; self.avgHR = avgHR; self.energy = energy
    }

    public var durationMinutes: Double { max(0, end.timeIntervalSince(start) / 60) }
}
