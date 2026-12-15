import Foundation
import ActivityKit

/// Activité en direct pendant une séance suivie sur l'iPhone (série en cours, compte à rebours de récupération).
@MainActor
final class LiveActivityService {
    static let shared = LiveActivityService()
    private var activity: Activity<WorkoutActivityAttributes>?

    var isEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    func start(title: String, state: WorkoutActivityAttributes.ContentState) {
        guard isEnabled, activity == nil else { update(state); return }
        let attributes = WorkoutActivityAttributes(sessionTitle: title, startedAt: Date())
        activity = try? Activity.request(attributes: attributes, content: ActivityContent(state: state, staleDate: nil), pushType: nil)
    }

    func update(_ state: WorkoutActivityAttributes.ContentState) {
        guard let activity else { return }
        Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}
