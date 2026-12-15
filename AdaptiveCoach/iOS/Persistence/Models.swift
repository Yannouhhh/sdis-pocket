import Foundation
import SwiftData

// Persistance locale SwiftData. CloudKit explicitement désactivé : rien ne quitte l'iPhone.
// Les structures complexes sont stockées en JSON (Codable) pour rester simples et robustes aux évolutions.

@Model
final class ProfileEntity {
    var json: Data
    var programStart: Date
    var onboarded: Bool
    var autoScheduleWorkoutKit: Bool

    init(profile: ProfileData, programStart: Date, onboarded: Bool = false) {
        self.json = (try? JSONEncoder().encode(profile)) ?? Data()
        self.programStart = programStart
        self.onboarded = onboarded
        self.autoScheduleWorkoutKit = true
    }

    var profile: ProfileData {
        get { (try? JSONDecoder().decode(ProfileData.self, from: json)) ?? ProfileData() }
        set { json = (try? JSONEncoder().encode(newValue)) ?? json }
    }
}

@Model
final class ShiftEntity {
    @Attribute(.unique) var id: String
    var start: Date
    var typeRaw: String
    var nightInterventions: Int?
    var sleptHours: Double?

    init(_ s: ShiftData) {
        id = s.id; start = s.start; typeRaw = s.type.rawValue; nightInterventions = s.nightInterventions; sleptHours = s.sleptHours
    }

    var data: ShiftData {
        ShiftData(id: id, start: start, type: ShiftType(rawValue: typeRaw) ?? .full24, nightInterventions: nightInterventions, sleptHours: sleptHours)
    }
}

@Model
final class CheckInEntity {
    @Attribute(.unique) var day: Date
    var json: Data

    init(_ c: CheckInData, day: Date) {
        self.day = day
        self.json = (try? JSONEncoder().encode(c)) ?? Data()
    }

    var data: CheckInData? { try? JSONDecoder().decode(CheckInData.self, from: json) }
}

@Model
final class SessionLogEntity {
    @Attribute(.unique) var id: String
    var planID: String?
    var kindRaw: String
    var start: Date
    var end: Date
    var sessionRPE: Double?
    var notes: String
    var setsJSON: Data
    var avgHR: Double?
    var energy: Double?

    init(_ s: CompletedSessionData) {
        id = s.id; planID = s.planID; kindRaw = s.kind.rawValue; start = s.start; end = s.end; sessionRPE = s.sessionRPE
        notes = s.notes; setsJSON = (try? JSONEncoder().encode(s.sets)) ?? Data(); avgHR = s.avgHR; energy = s.energy
    }

    var kind: SessionKind { SessionKind(rawValue: kindRaw) ?? .strengthFull }
    var sets: [SetLog] { (try? JSONDecoder().decode([SetLog].self, from: setsJSON)) ?? [] }

    var data: CompletedSessionData {
        CompletedSessionData(id: id, planID: planID, kind: kind, start: start, end: end, sessionRPE: sessionRPE, sets: sets,
                             notes: notes, avgHR: avgHR, energy: energy)
    }

    /// Conversion en entraînement pour le calcul de charge.
    var workoutRecord: WorkoutRecord {
        let groups = Array(Set(sets.compactMap { ExerciseLibrary.byID[$0.exerciseID] }.flatMap(\.primaryMuscles)))
        return WorkoutRecord(id: id, start: start, end: end, sport: kind.sport, avgHR: avgHR, energy: energy, userRPE: sessionRPE,
                             sourceIsApp: true, sessionKind: kind, muscleGroups: groups)
    }
}

/// Résultat quotidien conservé pour l'historique et les tendances.
@Model
final class DailyReportEntity {
    @Attribute(.unique) var day: Date
    var recovery: Int?
    var energy: Int?
    var fatigue: Int?
    var confidenceRaw: String
    var sleepHours: Double?
    var hrv: Double?
    var restingHR: Double?
    var load: Double
    var acwr: Double?
    var planJSON: Data?
    var planLocked: Bool        // séance démarrée / acceptée : on ne la régénère plus

    init(day: Date) {
        self.day = day; confidenceRaw = ConfidenceLevel.low.rawValue; load = 0; planLocked = false
    }

    var plan: SessionPlan? {
        get { planJSON.flatMap { try? JSONDecoder().decode(SessionPlan.self, from: $0) } }
        set { planJSON = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }
}

/// Cache des données Santé : permet un calcul même quand HealthKit est inaccessible (iPhone verrouillé).
@Model
final class CacheEntity {
    @Attribute(.unique) var key: String
    var data: Data
    var updatedAt: Date

    init(key: String, data: Data) { self.key = key; self.data = data; self.updatedAt = Date() }
}

enum Persistence {
    static let schema = Schema([ProfileEntity.self, ShiftEntity.self, CheckInEntity.self, SessionLogEntity.self,
                                DailyReportEntity.self, CacheEntity.self])

    static let container: ModelContainer = {
        let config = ModelConfiguration("AdaptiveCoach", schema: schema, isStoredInMemoryOnly: false,
                                        allowsSave: true, groupContainer: .none, cloudKitDatabase: .none)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // Dernier recours : base en mémoire pour ne pas bloquer l'app (les données ne seront pas conservées).
            print("SwiftData : \(error)")
            return try! ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        }
    }()
}
