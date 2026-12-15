import AppIntents

/// Styles proposés dans Réglages > Bouton Action > Exercice > Adaptive Coach (Apple Watch Ultra).
enum CoachWorkoutStyle: String, AppEnum {
    case today, outdoorRun

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Séance"
    static let caseDisplayRepresentations: [CoachWorkoutStyle: DisplayRepresentation] = [
        .today: DisplayRepresentation(title: "Séance du jour", subtitle: "Recommandée selon votre récupération",
                                      image: .init(systemName: "bolt.heart.fill")),
        .outdoorRun: DisplayRepresentation(title: "Course extérieure", subtitle: "GPS, allure, tours au km",
                                           image: .init(systemName: "figure.run")),
    ]
}

/// Premier appui sur le bouton Action : démarre la séance (API StartWorkoutIntent, réservée au bouton Action
/// de l'Apple Watch Ultra ; requiert le mode d'arrière-plan « workout-processing »).
struct StartCoachWorkoutIntent: StartWorkoutIntent {
    static let title: LocalizedStringResource = "Démarrer avec Adaptive Coach"

    static var suggestedWorkouts: [StartCoachWorkoutIntent] {
        [StartCoachWorkoutIntent(style: .today), StartCoachWorkoutIntent(style: .outdoorRun)]
    }

    @Parameter(title: "Séance")
    var workoutStyle: CoachWorkoutStyle

    var displayRepresentation: DisplayRepresentation {
        CoachWorkoutStyle.caseDisplayRepresentations[workoutStyle] ?? DisplayRepresentation(title: "Séance")
    }

    init() {}

    init(style: CoachWorkoutStyle) {
        workoutStyle = style
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        switch workoutStyle {
        case .today: WatchModel.shared.requestStart()
        case .outdoorRun: WatchModel.shared.startFreeRun()
        }
        return .result()
    }

    /// Signale au système que la liste proposée dans Réglages a changé.
    static func refreshSuggestions() {
        invalidateSuggestedWorkouts()
    }
}

/// Bouton Action + bouton latéral pendant une séance : pause.
struct PauseCoachWorkoutIntent: PauseWorkoutIntent {
    static let title: LocalizedStringResource = "Mettre la séance en pause"

    @MainActor
    func perform() async throws -> some IntentResult {
        WatchModel.shared.workout.pause()
        return .result()
    }
}

struct ResumeCoachWorkoutIntent: ResumeWorkoutIntent {
    static let title: LocalizedStringResource = "Reprendre la séance"

    @MainActor
    func perform() async throws -> some IntentResult {
        WatchModel.shared.workout.resume()
        return .result()
    }
}
