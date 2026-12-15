import SwiftUI
import WatchKit
import UserNotifications
import WidgetKit

@main
struct AdaptiveCoachWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) var delegate
    @StateObject private var model = WatchModel.shared

    var body: some Scene {
        WindowGroup {
            WatchHomeView()
                .environmentObject(model)
                .environmentObject(model.workout)
                .tint(Theme.accent)
        }
    }
}

final class WatchAppDelegate: NSObject, WKApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching() {
        UNUserNotificationCenter.current().delegate = self
        NotificationService.registerCategories()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let start = response.actionIdentifier == NotificationService.actionStart
        await MainActor.run {
            if start { WatchModel.shared.requestStart() } else { WatchModel.shared.showDetail = true }
        }
    }
}

@MainActor
final class WatchModel: ObservableObject {
    static let shared = WatchModel()

    @Published var snapshot: CoachSnapshot?
    @Published var runningPlan: SessionPlan?
    @Published var showDetail = false
    @Published var lastSentMessage: String?
    let workout = WorkoutManager()

    init() {
        snapshot = SnapshotStore.load()
        ConnectivityService.shared.onSnapshot = { [weak self] s in
            self?.snapshot = s
            SnapshotStore.save(s)   // recharge aussi les complications
        }
        ConnectivityService.shared.activate()
    }

    var plan: SessionPlan? {
        guard let s = snapshot, let p = s.plan, Calendar.current.isDateInToday(p.date) else { return nil }
        return p
    }

    var isStale: Bool {
        guard let s = snapshot else { return true }
        return !Calendar.current.isDateInToday(s.generatedAt)
    }

    func refreshFromPhone() { ConnectivityService.shared.requestSnapshot() }

    func requestStart() {
        guard let p = plan, !p.isRest else { showDetail = true; return }
        runningPlan = p
    }

    func finish(_ completed: CompletedSessionData) {
        ConnectivityService.shared.send(completed: completed)
        lastSentMessage = "Séance enregistrée. Elle sera transmise à l'iPhone dès qu'il sera à portée."
        runningPlan = nil
    }
}
