import Foundation
import HealthKit
import WorkoutKit

/// Conversion des séances cardio en entraînements personnalisés WorkoutKit, synchronisés dans l'app Exercice
/// (section « Programmées ») de l'Apple Watch. Seules les activités acceptées par `CustomWorkout.supportsActivity`
/// sont envoyées ; la musculation détaillée est suivie dans l'app Adaptive Coach de la montre.
@MainActor
final class WorkoutKitService {
    static let shared = WorkoutKitService()

    private let scheduledKey = "workoutKitScheduled"

    var isSupported: Bool { WorkoutScheduler.isSupported }

    func requestAuthorization() async -> Bool {
        guard isSupported else { return false }
        let state = await WorkoutScheduler.shared.requestAuthorization()
        return state == .authorized
    }

    func workoutPlan(for plan: SessionPlan) -> WorkoutPlan? { WorkoutPlanBuilder.workoutPlan(for: plan) }

    /// Programme la séance du jour dans l'app Exercice et retire la précédente si la recommandation a changé.
    func syncToday(plan: SessionPlan, preferredHour: Int) async {
        guard isSupported, await WorkoutScheduler.shared.authorizationState == .authorized else { return }
        let lastID = UserDefaults.standard.string(forKey: scheduledKey)
        if lastID == plan.id { return }
        let scheduled = await WorkoutScheduler.shared.scheduledWorkouts
        for s in scheduled where s.plan.id.uuidString == lastID {
            await WorkoutScheduler.shared.remove(s.plan, at: s.date)
        }
        UserDefaults.standard.removeObject(forKey: scheduledKey)
        guard let wp = workoutPlan(for: plan) else { return }
        let cal = Calendar.current
        let now = Date()
        var date = cal.date(bySettingHour: preferredHour, minute: 0, second: 0, of: now) ?? now
        if date < now { date = now.addingTimeInterval(15 * 60) }
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        await WorkoutScheduler.shared.schedule(wp, at: comps)
        UserDefaults.standard.set(plan.id, forKey: scheduledKey)
    }

    /// Envoi manuel (bouton « Envoyer vers l'app Exercice »).
    func sendNow(plan: SessionPlan) async -> String {
        guard isSupported else { return "WorkoutKit n'est pas disponible sur cet appareil." }
        if await WorkoutScheduler.shared.authorizationState != .authorized {
            guard await requestAuthorization() else { return "Autorisation refusée : Réglages › Confidentialité › Santé." }
        }
        UserDefaults.standard.removeObject(forKey: scheduledKey)
        guard workoutPlan(for: plan) != nil else { return "Ce type de séance ne peut pas être envoyé à l'app Exercice ; utilisez l'app Adaptive Coach sur la montre." }
        await syncToday(plan: plan, preferredHour: Calendar.current.component(.hour, from: Date()))
        return "Séance envoyée : elle apparaît dans l'app Exercice de la montre (Programmées)."
    }
}
