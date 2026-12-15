import SwiftUI
import WidgetKit

/// Complications et Smart Stack de l'Apple Watch : score de récupération et séance du jour,
/// plus le contrôle « Séance du jour » (Centre de contrôle, Smart Stack, bouton Action — watchOS 26).
@main
struct AdaptiveCoachComplications: WidgetBundle {
    var body: some Widget {
        CoachWidget()
        StartSessionControl()
    }
}
