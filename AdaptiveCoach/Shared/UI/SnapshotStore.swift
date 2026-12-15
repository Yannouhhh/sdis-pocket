import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Stockage partagé (App Group) de l'instantané du coach, lu par les widgets et complications.
/// Sur iPhone : app + widgets iOS. Sur la montre : app watchOS + complications (conteneur propre à la montre).
public enum SnapshotStore {
    public static let appGroup = "group.fr.yannouh.adaptivecoach"
    static let key = "coachSnapshot.v1"

    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }

    public static func save(_ snapshot: CoachSnapshot, reloadWidgets: Bool = true) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key)
        #if canImport(WidgetKit)
        if reloadWidgets { WidgetCenter.shared.reloadAllTimelines() }
        #endif
    }

    public static func load() -> CoachSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(CoachSnapshot.self, from: data)
    }
}
