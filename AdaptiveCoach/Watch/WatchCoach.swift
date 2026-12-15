import Foundation
import HealthKit
import WatchKit
import UserNotifications

/// Coach autonome sur la montre (Apple Watch Ultra) :
/// 1. reçoit de l'iPhone un paquet de contexte (profil, historique 90 j, séances, gardes, adaptation) ;
/// 2. le matin, lit SUR LA MONTRE les données de la nuit (sommeil, VFC, FC de repos, température, respiration) ;
/// 3. calcule récupération + séance avec exactement le même moteur que l'iPhone ;
/// 4. publie la notification du matin sur la montre — sans avoir besoin de l'iPhone.
///
/// Limites watchOS (documentées) : les réveils en arrière-plan sont soumis à un budget (≈ 4 par heure avec une
/// complication sur le cadran actif) et la livraison HealthKit en arrière-plan est au mieux horaire pour la plupart
/// des types. L'heure exacte de la notification n'est donc pas garantie ; une notification de secours est
/// programmée à l'heure choisie.
@MainActor
final class WatchCoach {
    static let shared = WatchCoach()

    private(set) var bundle: CoachBundle?
    private(set) var lastReport: ReadinessReport?
    private var observerStarted = false
    private let defaults = UserDefaults.standard
    private let store = HealthKitService.shared.store

    private var bundleURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("coach-bundle.json")
    }

    init() {
        if let d = try? Data(contentsOf: bundleURL) { bundle = try? JSONDecoder().decode(CoachBundle.self, from: d) }
    }

    var hasBundle: Bool { bundle != nil }
    var profile: ProfileData? { bundle?.profile }

    // MARK: Réception du paquet iPhone

    func receive(bundleData data: Data) {
        guard let b = try? JSONDecoder().decode(CoachBundle.self, from: data) else { return }
        try? FileManager.default.createDirectory(at: bundleURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: bundleURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        bundle = b
        // Les séances faites sur la montre et désormais connues de l'iPhone ne sont plus à ajouter.
        pendingSessions = pendingSessions.filter { s in !b.workouts.contains { $0.id == s.id } && s.start > b.generatedAt.addingTimeInterval(-2 * 86400) }
        Task {
            await scheduleFallback()
            scheduleNextRefresh()
        }
    }

    // MARK: Données propres à la montre

    /// Séances terminées sur la montre, pas encore intégrées au paquet de l'iPhone.
    var pendingSessions: [CompletedSessionData] {
        get { (defaults.data(forKey: "pendingSessions")).flatMap { try? JSONDecoder().decode([CompletedSessionData].self, from: $0) } ?? [] }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "pendingSessions") }
    }

    var todayCheckIn: CheckInData? {
        get {
            guard let d = defaults.data(forKey: "watchCheckIn"), let c = try? JSONDecoder().decode(CheckInData.self, from: d),
                  Calendar.current.isDateInToday(c.date) else { return nil }
            return c
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "watchCheckIn") }
    }

    private var postedDay: Date? {
        get { defaults.object(forKey: "watchMorningPosted") as? Date }
        set { defaults.set(newValue, forKey: "watchMorningPosted") }
    }

    /// Séance démarrée : elle n'est plus recalculée de la journée (cohérence avec la notification et l'iPhone).
    func lockToday(_ plan: SessionPlan) {
        defaults.set(try? JSONEncoder().encode(plan), forKey: "watchLockedPlan")
    }

    private var lockedPlanToday: SessionPlan? {
        guard let d = defaults.data(forKey: "watchLockedPlan"), let p = try? JSONDecoder().decode(SessionPlan.self, from: d),
              Calendar.current.isDateInToday(p.date) else { return nil }
        return p
    }

    func recordCompleted(_ s: CompletedSessionData) {
        var p = pendingSessions
        p.append(s)
        pendingSessions = p
    }

    func saveCheckIn(_ c: CheckInData) async {
        todayCheckIn = c
        ConnectivityService.shared.send(checkIn: c)
        // Le bilan peut changer la séance tant qu'elle n'a pas commencé.
        _ = await compute()
    }

    // MARK: Calcul

    /// Calcule l'état du jour sur la montre. Renvoie nil sans paquet iPhone (premier lancement).
    @discardableResult
    func compute(now: Date = Date()) async -> CoachSnapshot? {
        guard var b = bundle else { return nil }
        if let locked = lockedPlanToday { b.lockedPlan = locked }
        let hk = HealthKitService.shared
        // La montre ne conserve qu'un historique court : on ne lit que les derniers jours, l'iPhone fournit le reste.
        let fresh = await hk.dailyMetrics(days: 3, now: now)
        let freshWorkouts = await hk.workouts(days: 3, now: now)
        let out = CoachPipeline.run(bundle: b, freshMetrics: fresh, freshWorkouts: freshWorkouts, extraSessions: pendingSessions,
                                    checkIn: todayCheckIn, now: now, onWatch: true)
        lastReport = out.report
        SnapshotStore.save(out.snapshot)
        WatchModel.shared.apply(out.snapshot)
        return out.snapshot
    }

    /// Vérification du matin, appelée par la livraison HealthKit (sommeil), le rafraîchissement en arrière-plan
    /// et l'ouverture de l'app. Publie au plus une notification par jour.
    func morningCheck(now: Date = Date()) async {
        defer { scheduleNextRefresh(now: now) }
        guard let b = bundle, b.profile.watchFirstMorning else { return }
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let hour = cal.component(.hour, from: now)
        if let p = postedDay, cal.isDate(p, inSameDayAs: today) { return }
        guard hour >= 4 && hour < 12 else { return }

        let fresh = await HealthKitService.shared.dailyMetrics(days: 2, now: now)
        let nightReady = CoachPipeline.hasCompletedNight(CoachPipeline.merge(b.metrics, with: fresh), now: now)
        let fallback = cal.date(bySettingHour: b.profile.notificationHour, minute: b.profile.notificationMinute, second: 0, of: now) ?? now
        // Sans nuit enregistrée (montre non portée), on attend l'heure de secours choisie.
        guard nightReady || now >= fallback else { return }
        guard let snap = await compute(now: now) else { return }
        await NotificationService.postMorning(snap, day: today)
        postedDay = now
        ConnectivityService.shared.send(watchSnapshot: snap)
        WatchModel.shared.didPostMorning = true
    }

    // MARK: Arrière-plan

    /// Observe l'arrivée des données de sommeil (watchOS : fréquence au mieux horaire, budget partagé).
    func startObservingSleep() {
        guard !observerStarted, HealthKitService.shared.isAvailable else { return }
        observerStarted = true
        let type = HKCategoryType(.sleepAnalysis)
        let query = HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
            guard error == nil else { completion(); return }
            Task { @MainActor in
                await WatchCoach.shared.morningCheck()
                completion()
            }
        }
        store.execute(query)
        store.enableBackgroundDelivery(for: type, frequency: .hourly) { _, error in
            if let error { print("Livraison en arrière-plan indisponible : \(error.localizedDescription)") }
        }
    }

    /// Prochain réveil : toutes les ~20 min pendant la fenêtre du matin tant que la notification n'est pas partie,
    /// sinon le lendemain à 4 h 30.
    func scheduleNextRefresh(now: Date = Date()) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let hour = cal.component(.hour, from: now)
        let posted = postedDay.map { cal.isDate($0, inSameDayAs: today) } ?? false
        let next: Date
        if !posted && hour < 12 {
            if hour < 4 { next = cal.date(bySettingHour: 4, minute: 30, second: 0, of: now) ?? now.addingTimeInterval(3600) }
            else { next = now.addingTimeInterval(20 * 60) }
        } else {
            let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? now.addingTimeInterval(86400)
            next = cal.date(bySettingHour: 4, minute: 30, second: 0, of: tomorrow) ?? tomorrow
        }
        WKApplication.shared().scheduleBackgroundRefresh(withPreferredDate: next, userInfo: nil) { error in
            if let error { print("Rafraîchissement non programmé : \(error.localizedDescription)") }
        }
    }

    /// Notification de secours (demain et, si l'heure n'est pas passée, aujourd'hui) : remplacée par la notification
    /// personnalisée dès que la montre a pu calculer la séance (même identifiant).
    func scheduleFallback() async {
        guard let p = bundle?.profile, p.watchFirstMorning else { return }
        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)
        var days: [Date] = []
        let postedToday = postedDay.map { cal.isDate($0, inSameDayAs: today) } ?? false
        if let t = cal.date(bySettingHour: p.notificationHour, minute: p.notificationMinute, second: 0, of: now), t > now, !postedToday { days.append(today) }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: today) { days.append(tomorrow) }
        for d in days {
            await NotificationService.scheduleFallback(for: d, hour: p.notificationHour, minute: p.notificationMinute, plannedLabel: nil)
        }
    }
}
