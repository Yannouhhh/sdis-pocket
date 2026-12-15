import Foundation
import ActivityKit

/// Activité en direct pendant une séance suivie sur iPhone (écran verrouillé, Dynamic Island,
/// et Smart Stack de l'Apple Watch à partir de watchOS 11).
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var exerciseName: String
        var setLabel: String          // ex. « Série 2/4 · 8 reps · 60 kg »
        var restEndsAt: Date?         // fin du temps de récupération (compte à rebours)
        var progress: Double          // 0–1
    }

    var sessionTitle: String
    var startedAt: Date
}
