import SwiftUI
import SwiftData
import HealthKit
import BackgroundTasks
import UserNotifications

@main
struct AdaptiveCoachApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .tint(Theme.accent)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    // adaptivecoach://start — ouvert par l'App Intent « Démarrer la séance ».
                    if url.host == "start", let p = model.plan, !p.isRest { model.activeSession = p }
                }
        }
        .modelContainer(Persistence.container)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { InstallExpiry.scheduleReminders(); Task { await model.refresh(force: !model.healthDataAccessible) } }
        }
        .backgroundTask(.appRefresh(BackgroundTasks.refreshID)) {
            await BackgroundTasks.run()
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationService.registerCategories()
        InstallExpiry.scheduleReminders()
        // Les requêtes d'observation HealthKit doivent être (ré)installées à chaque lancement, y compris en arrière-plan.
        HealthObserver.shared.start()
        // Contrôle « Séance du jour » (Centre de contrôle) : ouvre le détail de la séance.
        IntentRouter.openToday = { AppModel.shared.showPlanDetail = true }
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let action = response.actionIdentifier
        if [NotificationService.actionOther, NotificationService.actionNoEquipment, NotificationService.actionRest].contains(action) {
            await AppModel.shared.handleNotificationAction(action)
            return
        }
        if response.notification.request.content.threadIdentifier == "install" { return }
        await MainActor.run {
            let model = AppModel.shared
            if action == NotificationService.actionStart, let p = model.plan, !p.isRest {
                model.activeSession = p
            } else {
                model.showPlanDetail = true
            }
        }
    }
}

/// Réveil de l'app quand de nouvelles données de sommeil / VFC arrivent dans Santé (livraison en arrière-plan).
/// iOS décide du moment exact : ce n'est pas garanti à la minute près, d'où la notification de secours.
final class HealthObserver {
    static let shared = HealthObserver()
    private var started = false

    func start() {
        guard !started, HKHealthStore.isHealthDataAvailable() else { return }
        started = true
        let store = HealthKitService.shared.store
        for type in [HKCategoryType(.sleepAnalysis), HKQuantityType(.heartRateVariabilitySDNN), HKQuantityType(.restingHeartRate)] as [HKSampleType] {
            let query = HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
                guard error == nil else { completion(); return }
                Task {
                    await AppModel.shared.refresh(fromBackground: true)
                    completion()
                }
            }
            store.execute(query)
            store.enableBackgroundDelivery(for: type, frequency: .immediate) { ok, err in
                if !ok { print("Livraison en arrière-plan indisponible pour \(type): \(err?.localizedDescription ?? "")") }
            }
        }
    }
}

enum BackgroundTasks {
    static let refreshID = "fr.yannouh.adaptivecoach.refresh"

    /// Demande à iOS une actualisation tôt le matin. iOS reste seul juge du moment réel d'exécution.
    static func scheduleNextRefresh(profile: ProfileData) {
        let cal = Calendar.current
        let now = Date()
        var target = cal.date(bySettingHour: max(4, profile.notificationHour - 1), minute: 30, second: 0, of: now) ?? now
        if target <= now { target = cal.date(byAdding: .day, value: 1, to: target) ?? target.addingTimeInterval(86400) }
        let req = BGAppRefreshTaskRequest(identifier: refreshID)
        req.earliestBeginDate = target
        try? BGTaskScheduler.shared.submit(req)
    }

    static func run() async {
        await AppModel.shared.refresh(fromBackground: true)
    }
}
