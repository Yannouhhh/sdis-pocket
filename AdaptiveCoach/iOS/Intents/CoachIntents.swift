import AppIntents
import Foundation

// Raccourcis Siri / app Raccourcis / bouton Action : tout est calculé localement.

struct RecoveryScoreIntent: AppIntent {
    static var title: LocalizedStringResource = "Score de récupération"
    static var description = IntentDescription("Donne votre score de récupération du jour.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let s = SnapshotStore.load() else {
            return .result(dialog: "Aucune analyse disponible. Ouvrez Adaptive Coach une première fois.")
        }
        let score = s.recoveryScore.map { "\($0) sur 100" } ?? "indisponible"
        return .result(dialog: "Récupération \(score) : \(s.recoveryLabel). \(s.confidence.label).")
    }
}

struct TodaySessionIntent: AppIntent {
    static var title: LocalizedStringResource = "Séance du jour"
    static var description = IntentDescription("Indique la séance recommandée aujourd'hui et pourquoi.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let p = SnapshotStore.load()?.plan else {
            return .result(dialog: "Pas encore de séance calculée aujourd'hui.")
        }
        if p.isRest { return .result(dialog: "Repos conseillé aujourd'hui. \(p.reasons.dropFirst().first ?? "")") }
        return .result(dialog: "\(p.title), \(p.durationMinutes) minutes, intensité \(p.intensity.label.lowercased()). \(p.headline).")
    }
}

struct StartTodaySessionIntent: AppIntent {
    static var title: LocalizedStringResource = "Démarrer la séance du jour"
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = AppModel.shared
        if model.plan == nil { await model.refresh() }
        if let p = model.plan, !p.isRest {
            model.lockTodayPlan()
            model.activeSession = p
        }
        return .result()
    }
}

enum ShiftKindAppEnum: String, AppEnum {
    case day12, night12, full24
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Type de garde"
    static var caseDisplayRepresentations: [ShiftKindAppEnum: DisplayRepresentation] = [
        .day12: "Garde 12 h jour", .night12: "Garde 12 h nuit", .full24: "Garde 24 h",
    ]
}

struct LogShiftIntent: AppIntent {
    static var title: LocalizedStringResource = "Enregistrer une garde"
    static var description = IntentDescription("Ajoute une garde pour adapter les entraînements.")

    @Parameter(title: "Type", default: .full24) var kind: ShiftKindAppEnum
    @Parameter(title: "Début") var start: Date

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let type = ShiftType(rawValue: kind.rawValue) ?? .full24
        AppModel.shared.saveShift(ShiftData(start: start, type: type))
        return .result(dialog: "\(type.label) enregistrée le \(Formatting.dayLabel(start)) à \(Formatting.time(start)).")
    }
}

struct CoachShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: RecoveryScoreIntent(), phrases: ["Ma récupération dans \(.applicationName)", "Score de récupération \(.applicationName)"],
                    shortTitle: "Récupération", systemImageName: "heart.text.square")
        AppShortcut(intent: TodaySessionIntent(), phrases: ["Ma séance du jour dans \(.applicationName)", "Quel entraînement aujourd'hui \(.applicationName)"],
                    shortTitle: "Séance du jour", systemImageName: "figure.run")
        AppShortcut(intent: StartTodaySessionIntent(), phrases: ["Démarrer ma séance \(.applicationName)"],
                    shortTitle: "Démarrer", systemImageName: "play.fill")
        AppShortcut(intent: LogShiftIntent(), phrases: ["Enregistrer une garde dans \(.applicationName)"],
                    shortTitle: "Garde", systemImageName: "flame")
    }
}
