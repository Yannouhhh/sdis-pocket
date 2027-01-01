import Foundation
import UserNotifications

/// Notifications locales (aucun serveur push). Sur iPhone, iOS les relaie automatiquement à l'Apple Watch
/// lorsque l'iPhone est verrouillé et la montre portée ; l'app montre déclare la même catégorie
/// pour que le bouton « Démarrer » ouvre directement la séance sur la montre.
enum NotificationService {
    static let categoryDaily = "DAILY_PLAN"
    static let categoryRest = "REST_TIMER"
    static let actionStart = "START_SESSION"
    static let actionDetails = "VIEW_DETAILS"
    // Actions traitées en arrière-plan par l'iPhone : utilisables directement depuis la notification relayée sur la montre.
    static let actionOther = "OTHER_SESSION"
    static let actionNoEquipment = "NO_EQUIPMENT"
    static let actionRest = "REST_TODAY"

    static func registerCategories() {
        let start = UNNotificationAction(identifier: actionStart, title: "Démarrer la séance", options: [.foreground])
        let details = UNNotificationAction(identifier: actionDetails, title: "Voir le détail", options: [.foreground])
        #if os(iOS)
        let other = UNNotificationAction(identifier: actionOther, title: "Autre séance", options: [],
                                         icon: UNNotificationActionIcon(systemImageName: "arrow.triangle.2.circlepath"))
        let noEq = UNNotificationAction(identifier: actionNoEquipment, title: "Sans matériel", options: [],
                                        icon: UNNotificationActionIcon(systemImageName: "figure.cooldown"))
        let restAction = UNNotificationAction(identifier: actionRest, title: "Repos aujourd'hui", options: [],
                                              icon: UNNotificationActionIcon(systemImageName: "bed.double"))
        let daily = UNNotificationCategory(identifier: categoryDaily, actions: [other, noEq, restAction, start], intentIdentifiers: [],
                                           hiddenPreviewsBodyPlaceholder: "Votre séance du jour", options: [])
        #else
        let daily = UNNotificationCategory(identifier: categoryDaily, actions: [start, details], intentIdentifiers: [], options: [])
        #endif
        let rest = UNNotificationCategory(identifier: categoryRest, actions: [], intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([daily, rest])
    }

    @discardableResult
    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func morningID(for day: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        return "morning-" + f.string(from: day)
    }

    // MARK: Contenu personnalisé

    static func content(for snapshot: CoachSnapshot) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        let score = snapshot.recoveryScore.map { "\($0)/100" } ?? "—"
        if let plan = snapshot.plan {
            if plan.isRest {
                c.title = "Récupération \(score) · Repos conseillé"
            } else {
                c.title = "Récupération \(score) · \(plan.title)"
            }
            var body = plan.isRest ? "" : "\(Formatting.minutes(plan.durationMinutes)) · intensité \(plan.intensity.label.lowercased()) (RPE \(plan.targetRPE)). "
            body += plan.reasons.first(where: { !$0.hasPrefix("Récupération") }) ?? plan.headline
            if !plan.cautions.isEmpty { body += " ⚠︎ " + plan.cautions[0] }
            c.body = body
            c.userInfo = ["planID": plan.id, "kind": plan.kind.rawValue]
        } else {
            c.title = "Récupération \(score)"
            c.body = snapshot.recoveryLabel
        }
        c.subtitle = snapshot.confidence.label
        c.sound = .default
        c.categoryIdentifier = categoryDaily
        c.threadIdentifier = "daily"
        c.interruptionLevel = .active
        c.relevanceScore = 1
        return c
    }

    /// Publie immédiatement la notification du matin (remplace la notification de secours du jour, même identifiant).
    static func postMorning(_ snapshot: CoachSnapshot, day: Date) async {
        let req = UNNotificationRequest(identifier: morningID(for: day), content: content(for: snapshot),
                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false))
        try? await UNUserNotificationCenter.current().add(req)
    }

    /// Notification de secours programmée à l'heure choisie, au cas où iOS n'aurait pas réveillé l'app
    /// après la synchronisation du sommeil (le système ne garantit pas l'exécution en arrière-plan).
    static func scheduleFallback(for day: Date, hour: Int, minute: Int, plannedLabel: String?) async {
        let c = UNMutableNotificationContent()
        c.title = "Votre bilan du matin est prêt"
        c.body = (plannedLabel.map { "Prévu : \($0). " } ?? "") + "Touchez pour calculer votre récupération et ajuster la séance du jour."
        c.sound = .default
        c.categoryIdentifier = categoryDaily
        c.threadIdentifier = "daily"
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: day)
        comps.hour = hour
        comps.minute = minute
        let req = UNNotificationRequest(identifier: morningID(for: day), content: c,
                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
        try? await UNUserNotificationCenter.current().add(req)
    }

    /// Nouvelle proposition après une action (remplace la notification du jour ; relayée sur la montre si l'iPhone est verrouillé).
    static func postUpdate(_ snapshot: CoachSnapshot, day: Date, prefix: String) async {
        let c = content(for: snapshot)
        c.title = prefix + " · " + c.title
        c.sound = nil
        let req = UNNotificationRequest(identifier: morningID(for: day), content: c,
                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))
        try? await UNUserNotificationCenter.current().add(req)
    }

    static func wasDelivered(day: Date) async -> Bool {
        let id = morningID(for: day)
        let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
        return delivered.contains { $0.request.identifier == id && $0.request.content.userInfo["planID"] != nil }
    }

    static func cancelMorning(day: Date) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [morningID(for: day)])
    }
}
