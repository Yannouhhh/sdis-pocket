import SwiftUI
import WatchKit
import WatchConnectivity
import UserNotifications
import WidgetKit

@main
struct AdaptiveCoachWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) var delegate
    @StateObject private var model = WatchModel.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            WatchHomeView()
                .environmentObject(model)
                .environmentObject(model.workout)
                .tint(Theme.accent)
                .preferredColorScheme(.dark)
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { model.onBecameActive() }
        }
    }
}

final class WatchAppDelegate: NSObject, WKApplicationDelegate, UNUserNotificationCenterDelegate {
    private var connectivityTasks: [WKWatchConnectivityRefreshBackgroundTask] = []

    func applicationDidFinishLaunching() {
        UNUserNotificationCenter.current().delegate = self
        NotificationService.registerCategories()
        Task { @MainActor in
            _ = WatchModel.shared
            IntentRouter.openToday = { WatchModel.shared.requestStart() }
            WatchCoach.shared.startObservingSleep()
            WatchCoach.shared.scheduleNextRefresh()
        }
    }

    /// Réveils en arrière-plan : rafraîchissement programmé (matin) et réception de données de l'iPhone.
    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            switch task {
            case let refresh as WKApplicationRefreshBackgroundTask:
                Task { @MainActor in
                    WatchCoach.shared.startObservingSleep()
                    await WatchCoach.shared.morningCheck()
                    refresh.setTaskCompletedWithSnapshot(false)
                }
            case let wc as WKWatchConnectivityRefreshBackgroundTask:
                // La session doit être active pour recevoir le paquet ; la tâche est rendue quand plus rien n'est en attente.
                _ = WatchModel.shared
                connectivityTasks.append(wc)
                completeConnectivityTasksWhenIdle()
            case let snapshot as WKSnapshotRefreshBackgroundTask:
                snapshot.setTaskCompleted(restoredDefaultState: true, estimatedSnapshotExpiration: .distantFuture, userInfo: nil)
            default:
                task.setTaskCompletedWithSnapshot(false)
            }
        }
    }

    private func completeConnectivityTasksWhenIdle(attempt: Int = 0) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if WCSession.default.hasContentPending && attempt < 10 {
                self.completeConnectivityTasksWhenIdle(attempt: attempt + 1)
                return
            }
            self.connectivityTasks.forEach { $0.setTaskCompletedWithSnapshot(false) }
            self.connectivityTasks.removeAll()
        }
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
    @Published var showCheckIn = false
    @Published var lastSentMessage: String?
    @Published var isComputing = false
    @Published var didPostMorning = false
    let workout = WorkoutManager()

    init() {
        snapshot = SnapshotStore.load()
        let c = ConnectivityService.shared
        c.onSnapshot = { [weak self] s in self?.receiveFromPhone(s) }
        c.onBundle = { data in
            WatchCoach.shared.receive(bundleData: data)
            Task { @MainActor in
                // Sans calcul local aujourd'hui, on calcule tout de suite avec les données fraîches de la montre.
                if WatchModel.shared.snapshot?.computedOnWatch != true || WatchModel.shared.isStale {
                    await WatchCoach.shared.compute()
                }
            }
        }
        c.activate()
    }

    var plan: SessionPlan? {
        guard let s = snapshot, let p = s.plan, Calendar.current.isDateInToday(p.date) else { return nil }
        return p
    }

    var isStale: Bool {
        guard let s = snapshot else { return true }
        return !Calendar.current.isDateInToday(s.generatedAt)
    }

    var canComputeLocally: Bool { WatchCoach.shared.hasBundle }

    func apply(_ s: CoachSnapshot) {
        snapshot = s
        StartCoachWorkoutIntent.refreshSuggestions()
    }

    /// Le plus récent l'emporte ; une séance déjà démarrée n'est jamais remplacée.
    private func receiveFromPhone(_ s: CoachSnapshot) {
        guard runningPlan == nil else { return }
        if let current = snapshot, current.generatedAt > s.generatedAt { return }
        snapshot = s
        SnapshotStore.save(s)
    }

    func onBecameActive() {
        Task {
            WatchCoach.shared.startObservingSleep()
            if isStale || snapshot?.computedOnWatch != true {
                await computeNow()
            }
            await WatchCoach.shared.morningCheck()
        }
    }

    func computeNow() async {
        guard canComputeLocally else { refreshFromPhone(); return }
        isComputing = true
        await WatchCoach.shared.compute()
        isComputing = false
    }

    func refreshFromPhone() { ConnectivityService.shared.requestSnapshot() }

    func requestStart() {
        guard let p = plan, !p.isRest else { showDetail = true; return }
        WKInterfaceDevice.current().play(.start)
        WatchCoach.shared.lockToday(p)
        runningPlan = p
    }

    /// Course libre GPS (bouton Action, style « Course extérieure »).
    func startFreeRun() {
        var p = SessionPlan(date: Date(), kind: .enduranceRun, title: "Course libre", durationMinutes: 0, intensity: .moderate,
                            targetRPE: 5, headline: "Course libre avec GPS", reasons: [], cautions: [], confidence: .medium)
        p.cardio = nil
        runningPlan = p
    }

    func finish(_ completed: CompletedSessionData) {
        ConnectivityService.shared.send(completed: completed)
        WatchCoach.shared.recordCompleted(completed)
        lastSentMessage = "Séance enregistrée. Elle sera transmise à l'iPhone dès qu'il sera à portée."
        runningPlan = nil
        Task { await WatchCoach.shared.compute() }
    }
}
