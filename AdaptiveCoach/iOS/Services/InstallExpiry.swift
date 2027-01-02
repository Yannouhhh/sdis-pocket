import Foundation
import UserNotifications

/// Date d'expiration de l'installation (profil de provisionnement embarqué).
/// Avec un identifiant Apple gratuit, l'app cesse de s'ouvrir au bout de 7 jours : rappels la veille et 3 h avant.
/// Tout est local : la date est lue dans le paquet de l'app, aucune requête réseau.
enum InstallExpiry {
    static let reminderIDs = ["expiry-24h", "expiry-3h"]

    static var date: Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any]
        else { return nil }
        return plist["ExpirationDate"] as? Date
    }

    /// Jours restants (arrondis à l'inférieur), nil si pas de profil embarqué (TestFlight / App Store : pas d'expiration à gérer).
    static func daysLeft(now: Date = Date()) -> Int? {
        guard let d = date else { return nil }
        return Int(floor(d.timeIntervalSince(now) / 86400))
    }

    static func label(now: Date = Date()) -> String? {
        guard let d = date else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "EEEE d MMMM 'à' HH'h'mm"
        if d <= now { return "Installation expirée : relancez xcross." }
        return "Installation valable jusqu'au \(f.string(from: d))."
    }

    static var isSoon: Bool { (daysLeft() ?? 99) < 2 }

    /// (Re)programme les rappels ; appelé à chaque lancement (la date change après chaque réinstallation).
    static func scheduleReminders(now: Date = Date()) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: reminderIDs)
        guard let exp = date else { return }
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "EEEE 'à' HH'h'mm"
        let when = f.string(from: exp)
        let reminders: [(String, TimeInterval, String)] = [
            (reminderIDs[0], 24 * 3600, "Adaptive Coach expire demain"),
            (reminderIDs[1], 3 * 3600, "Adaptive Coach expire dans 3 h"),
        ]
        for (id, before, title) in reminders {
            let fire = exp.addingTimeInterval(-before)
            guard fire > now.addingTimeInterval(60) else { continue }
            let c = UNMutableNotificationContent()
            c.title = title
            c.body = "Fin de validité \(when). Branchez l'iPhone au PC et relancez xcross install avec AdaptiveCoach-iphone.ipa : vos données et l'accès Santé sont conservés."
            c.sound = .default
            c.threadIdentifier = "install"
            c.interruptionLevel = .active
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            center.add(UNNotificationRequest(identifier: id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
    }
}
