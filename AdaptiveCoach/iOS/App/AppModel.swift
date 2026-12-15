import Foundation
import SwiftData
import SwiftUI
import UIKit
import UserNotifications

/// Orchestrateur : lit Apple Santé, calcule les indicateurs, génère la séance, synchronise montre / widgets / notifications.
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    let context: ModelContext
    @Published private(set) var profileEntity: ProfileEntity
    @Published private(set) var report: ReadinessReport?
    @Published private(set) var plan: SessionPlan?
    @Published private(set) var metrics: [DailyMetrics] = []
    @Published private(set) var workouts: [WorkoutRecord] = []
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastRefresh: Date?
    @Published private(set) var healthDataAccessible = true
    @Published var activeSession: SessionPlan?        // séance en cours sur iPhone
    @Published var showPlanDetail = false
    @Published var errorMessage: String?

    private var refreshTask: Task<Void, Never>?

    init() {
        context = ModelContext(Persistence.container)
        context.autosaveEnabled = true
        if let p = try? context.fetch(FetchDescriptor<ProfileEntity>()).first {
            profileEntity = p
        } else {
            let p = ProfileEntity(profile: ProfileData(), programStart: ProgramEngine.mondayOfWeek(Date()))
            context.insert(p)
            try? context.save()
            profileEntity = p
        }
        ConnectivityService.shared.onCompletedSession = { [weak self] s in self?.recordCompleted(s) }
        ConnectivityService.shared.onSnapshotRequest = { [weak self] in self?.pushSnapshot() }
        ConnectivityService.shared.activate()
        if let cached = SnapshotStore.load(), Calendar.current.isDateInToday(cached.generatedAt) { plan = cached.plan }
    }

    var profile: ProfileData { profileEntity.profile }

    func updateProfile(_ change: (inout ProfileData) -> Void) {
        var p = profileEntity.profile
        change(&p)
        profileEntity.profile = p
        try? context.save()
        objectWillChange.send()
    }

    func completeOnboarding() {
        profileEntity.onboarded = true
        profileEntity.programStart = ProgramEngine.mondayOfWeek(Date())
        try? context.save()
        objectWillChange.send()
    }

    func restartProgram() {
        profileEntity.programStart = ProgramEngine.mondayOfWeek(Date())
        try? context.save()
        Task { await refresh(force: true) }
    }

    // MARK: Lectures SwiftData

    var shifts: [ShiftData] {
        let from = Date().addingTimeInterval(-14 * 86400)
        let d = FetchDescriptor<ShiftEntity>(predicate: #Predicate { $0.start >= from }, sortBy: [SortDescriptor(\.start)])
        return ((try? context.fetch(d)) ?? []).map(\.data)
    }

    var upcomingShifts: [ShiftData] {
        let now = Date()
        return shifts.filter { $0.end > now }
    }

    func todayCheckIn() -> CheckInData? {
        let day = Calendar.current.startOfDay(for: Date())
        let d = FetchDescriptor<CheckInEntity>(predicate: #Predicate { $0.day == day })
        return (try? context.fetch(d))?.first?.data
    }

    var sessionLogs: [SessionLogEntity] {
        let d = FetchDescriptor<SessionLogEntity>(sortBy: [SortDescriptor(\.start, order: .reverse)])
        return (try? context.fetch(d)) ?? []
    }

    var allSets: [SetLog] { sessionLogs.flatMap(\.sets) }

    var dailyReports: [DailyReportEntity] {
        let d = FetchDescriptor<DailyReportEntity>(sortBy: [SortDescriptor(\.day)])
        return (try? context.fetch(d)) ?? []
    }

    func reportEntity(for day: Date) -> DailyReportEntity {
        let day = Calendar.current.startOfDay(for: day)
        let d = FetchDescriptor<DailyReportEntity>(predicate: #Predicate { $0.day == day })
        if let e = (try? context.fetch(d))?.first { return e }
        let e = DailyReportEntity(day: day)
        context.insert(e)
        return e
    }

    // MARK: Écritures

    func saveCheckIn(_ c: CheckInData) {
        let day = Calendar.current.startOfDay(for: c.date)
        let d = FetchDescriptor<CheckInEntity>(predicate: #Predicate { $0.day == day })
        if let e = (try? context.fetch(d))?.first {
            e.json = (try? JSONEncoder().encode(c)) ?? e.json
        } else {
            context.insert(CheckInEntity(c, day: day))
        }
        try? context.save()
        // Un nouveau bilan peut changer la séance si elle n'a pas encore démarré.
        let e = reportEntity(for: day)
        if !e.planLocked { e.plan = nil }
        Task { await refresh(force: true) }
    }

    func saveShift(_ s: ShiftData) {
        let id = s.id
        let d = FetchDescriptor<ShiftEntity>(predicate: #Predicate { $0.id == id })
        if let e = (try? context.fetch(d))?.first {
            e.start = s.start; e.typeRaw = s.type.rawValue; e.nightInterventions = s.nightInterventions; e.sleptHours = s.sleptHours
        } else {
            context.insert(ShiftEntity(s))
        }
        try? context.save()
        objectWillChange.send()
        Task { await refresh(force: true) }
    }

    func deleteShift(id: String) {
        let d = FetchDescriptor<ShiftEntity>(predicate: #Predicate { $0.id == id })
        for e in (try? context.fetch(d)) ?? [] { context.delete(e) }
        try? context.save()
        objectWillChange.send()
        Task { await refresh(force: true) }
    }

    func allShifts() -> [ShiftData] {
        let d = FetchDescriptor<ShiftEntity>(sortBy: [SortDescriptor(\.start, order: .reverse)])
        return ((try? context.fetch(d)) ?? []).map(\.data)
    }

    func recordCompleted(_ s: CompletedSessionData) {
        let id = s.id
        let d = FetchDescriptor<SessionLogEntity>(predicate: #Predicate { $0.id == id })
        if (try? context.fetch(d))?.first == nil { context.insert(SessionLogEntity(s)) }
        let e = reportEntity(for: s.start)
        e.planLocked = true
        try? context.save()
        objectWillChange.send()
        Task { await refresh(force: true) }
    }

    func deleteSession(_ log: SessionLogEntity) {
        context.delete(log)
        try? context.save()
        objectWillChange.send()
    }

    /// L'utilisateur choisit une autre séance proposée.
    func chooseAlternative(_ kind: SessionKind) {
        guard let report else { return }
        let ctx = coachContext(report: report, forced: kind)
        var p = CoachEngine.recommend(ctx)
        p.alternativeKinds = plan?.alternativeKinds.filter { $0 != kind } ?? []
        if let current = plan?.kind, !p.alternativeKinds.contains(current) { p.alternativeKinds.insert(current, at: 0) }
        apply(plan: p, lock: false)
    }

    func lockTodayPlan() {
        reportEntity(for: Date()).planLocked = true
        try? context.save()
    }

    // MARK: Calcul

    func refresh(force: Bool = false, fromBackground: Bool = false) async {
        if isRefreshing && !force { return }
        isRefreshing = true
        defer { isRefreshing = false; lastRefresh = Date() }
        let now = Date()
        let hk = HealthKitService.shared

        var m = await hk.dailyMetrics(days: 90, now: now)
        var w = await hk.workouts(days: 90, now: now)
        let gotData = m.contains { $0.restingHR != nil || $0.sleepAsleep != nil || $0.activeEnergy != nil } || !w.isEmpty
        if gotData {
            healthDataAccessible = true
            saveCache(m, key: "metrics")
            saveCache(w, key: "workouts")
        } else if let cm: [DailyMetrics] = loadCache("metrics") {
            // HealthKit inaccessible (iPhone verrouillé) ou aucune donnée : on repart du cache.
            healthDataAccessible = false
            m = cm
            w = loadCache("workouts") ?? []
        }
        let appWorkouts = sessionLogs.filter { $0.start > now.addingTimeInterval(-90 * 86400) }.map(\.workoutRecord)
        let all = LoadEngine.deduplicate(w + appWorkouts)
        metrics = m
        workouts = all

        let input = ReadinessInput(day: now, now: now, history: m, workouts: all, checkIn: todayCheckIn(), shifts: shifts, profile: profile)
        let r = ReadinessEngine.evaluate(input)
        report = r

        let entity = reportEntity(for: now)
        entity.recovery = r.recovery.score
        entity.energy = r.energy.current
        entity.fatigue = r.fatigue.score
        entity.confidenceRaw = r.recovery.confidence.rawValue
        entity.sleepHours = r.today.sleepAsleep
        entity.hrv = r.today.hrvSDNN
        entity.restingHR = r.today.restingHR
        entity.load = r.load.dailyLoads.last ?? 0
        entity.acwr = r.load.acwr

        let newPlan: SessionPlan
        if entity.planLocked, let locked = entity.plan {
            newPlan = locked
        } else {
            var p = CoachEngine.recommend(coachContext(report: r, forced: nil))
            if let existing = entity.plan, existing.kind == p.kind { p.id = existing.id }   // identifiant stable dans la journée
            newPlan = p
        }
        try? context.save()
        apply(plan: newPlan, lock: false)
        await handleMorningNotification(report: r, now: now, fromBackground: fromBackground)
    }

    func coachContext(report r: ReadinessReport, forced: SessionKind?) -> CoachContext {
        let now = Date()
        let monday = ProgramEngine.mondayOfWeek(now)
        let today = Calendar.current.startOfDay(for: now)
        // Les séances d'aujourd'hui comptent comme faites (la recommandation du jour reste alors visible mais « réalisée »).
        let done = workouts.filter { $0.start >= monday && $0.start < today }.compactMap(ProgramEngine.slot(for:))
        return CoachContext(now: now, report: r, profile: profile, programStart: profileEntity.programStart, checkIn: todayCheckIn(),
                            shifts: shifts, workouts: workouts, setHistory: allSets, doneSlotsThisWeek: done, forcedKind: forced)
    }

    private func apply(plan p: SessionPlan, lock: Bool) {
        plan = p
        let e = reportEntity(for: p.date)
        e.plan = p
        if lock { e.planLocked = true }
        try? context.save()
        pushSnapshot()
        if profileEntity.autoScheduleWorkoutKit {
            Task { await WorkoutKitService.shared.syncToday(plan: p, preferredHour: profile.availability.preferredHour) }
        }
    }

    var snapshot: CoachSnapshot {
        let next = upcomingShifts.first
        return CoachSnapshot(generatedAt: Date(), recoveryScore: report?.recovery.score, recoveryLabel: report?.recovery.band?.label ?? "Analyse en attente",
                             energy: report?.energy.current, fatigue: report?.fatigue.score, confidence: report?.recovery.confidence ?? .low,
                             plan: plan, nextShift: next?.start, nextShiftLabel: next?.type.label)
    }

    func pushSnapshot() {
        let s = snapshot
        SnapshotStore.save(s)
        ConnectivityService.shared.send(snapshot: s)
    }

    // MARK: Notification du matin

    private func handleMorningNotification(report r: ReadinessReport, now: Date, fromBackground: Bool) async {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let key = "morningPosted"
        let posted = UserDefaults.standard.object(forKey: key) as? Date
        let alreadyPosted = posted.map { cal.isDate($0, inSameDayAs: now) } ?? false
        // Nuit enregistrée et réveil effectif : la montre a synchronisé un sommeil qui se termine aujourd'hui.
        let hasNight = r.today.sleepEnd.map { cal.isDate($0, inSameDayAs: now) && $0 <= now } ?? false
        let hour = cal.component(.hour, from: now)
        if !alreadyPosted && hasNight && hour >= 4 && hour < 12 {
            let appActive = UIApplication.shared.applicationState == .active
            if appActive && !fromBackground {
                // L'utilisateur voit déjà l'app : on annule simplement la notification de secours du jour.
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [NotificationService.morningID(for: today)])
            } else {
                await NotificationService.postMorning(snapshot, day: today)
            }
            UserDefaults.standard.set(now, forKey: key)
        }
        // Secours pour demain (et aujourd'hui si l'heure n'est pas passée et rien n'a été envoyé).
        let p = profile
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: today) {
            let label = projectedLabel(for: tomorrow)
            await NotificationService.scheduleFallback(for: tomorrow, hour: p.notificationHour, minute: p.notificationMinute, plannedLabel: label)
        }
        BackgroundTasks.scheduleNextRefresh(profile: p)
    }

    func projectedLabel(for day: Date) -> String? {
        let byDay = Dictionary(grouping: workouts.filter { $0.start >= ProgramEngine.mondayOfWeek(day) }) { Calendar.current.startOfDay(for: $0.start) }
            .mapValues { $0.compactMap(ProgramEngine.slot(for:)) }
        let proj = ProgramEngine.projectWeek(containing: day, profile: profile, doneByDay: byDay, shifts: shifts)
        guard let d = proj.first(where: { Calendar.current.isDate($0.date, inSameDayAs: day) }) else { return nil }
        if let s = d.shift { return s.label }
        return d.slot?.label
    }

    // MARK: Cache

    private func saveCache<T: Encodable>(_ value: T, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        let d = FetchDescriptor<CacheEntity>(predicate: #Predicate { $0.key == key })
        if let e = (try? context.fetch(d))?.first { e.data = data; e.updatedAt = Date() } else { context.insert(CacheEntity(key: key, data: data)) }
        try? context.save()
    }

    private func loadCache<T: Decodable>(_ key: String) -> T? {
        let d = FetchDescriptor<CacheEntity>(predicate: #Predicate { $0.key == key })
        guard let e = (try? context.fetch(d))?.first else { return nil }
        return try? JSONDecoder().decode(T.self, from: e.data)
    }

    // MARK: Export

    func exportJSON() -> URL? {
        struct Export: Encodable {
            var profile: ProfileData; var sessions: [CompletedSessionData]; var shifts: [ShiftData]
            var reports: [[String: String]]
        }
        let reports = dailyReports.map { r -> [String: String] in
            ["jour": ISO8601DateFormatter().string(from: r.day), "recuperation": r.recovery.map(String.init) ?? "",
             "energie": r.energy.map(String.init) ?? "", "fatigue": r.fatigue.map(String.init) ?? "", "charge": String(Int(r.load))]
        }
        let e = Export(profile: profile, sessions: sessionLogs.map(\.data), shifts: allShifts(), reports: reports)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        guard let data = try? enc.encode(e) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("adaptive-coach-export.json")
        try? data.write(to: url, options: .completeFileProtection)
        return url
    }
}
