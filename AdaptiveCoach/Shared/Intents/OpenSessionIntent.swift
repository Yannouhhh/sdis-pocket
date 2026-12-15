import AppIntents

/// Ouvre l'app sur la séance du jour. Partagé entre les apps (iPhone, montre) et leurs extensions
/// pour servir de contrôle (Centre de contrôle, Smart Stack et bouton Action de l'Apple Watch Ultra sous watchOS 26).
struct OpenTodaySessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Séance du jour"
    static let description = IntentDescription("Ouvre Adaptive Coach sur la séance recommandée aujourd'hui.")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        IntentRouter.openToday?()
        return .result()
    }
}

/// Branché par chaque app au lancement (les extensions n'exécutent pas `perform` : l'app est ouverte).
enum IntentRouter {
    nonisolated(unsafe) static var openToday: (@MainActor () -> Void)?
}
