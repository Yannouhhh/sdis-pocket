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
    /// Entre minuit et 4 h : la nuit n'est pas finie, on garde le bilan et la séance de la veille.
    @Published private(set) var isNightCarryOver = false
    /// La signature de l'app ne contient pas le droit HealthKit (réinstallation sans xcross) : lecture Santé impossible.
    var healthEntitlementMissing: Bool {
        guard let ent = HealthDiagnostics.provisioningEntitlements() else { return false }
        return (ent["com.apple.developer.healthkit"] as? Bool) != true
    }
    @Published var activeSession: SessionPlan?        // séance en cours sur iPhone
    @Published var showPlanDetail = false
    @Published var errorMessage: String?
    @Published private(set) var adaptation: AdaptationState?
    @Published private(set) var historySummary: HistorySummary?
    @Published private(set) var isImportingHistory = false
    @Published private(set) var healthDiagnostic: HealthDiagnostic?
    /// Choix du jour (matériel, séance choisie) : valable jusqu'à minuit.
    @Published private(set) var dayOverride = DayOverride.load()
    private(set) var adaptationInput: AdaptationInput?

    private var refreshTask: Task<Void, Never>?
    /// Numéro du dernier calcul lancé : un calcul plus ancien (ex. démarré iPhone verrouillé) ne peut pas écraser un plus récent.
    private var refreshGeneration = 0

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
        ConnectivityService.shared.onSnapshotRequest = { [weak self] in self?.pushSnapshot(); self?.sendBundleToWatch() }
        ConnectivityService.shared.onCheckIn = { [weak self] c in self?.saveCheckIn(c) }
        ConnectivityService.shared.onWatchSnapshot = { [weak self] s in self?.adoptWatchSnapshot(s) }
        if let d = UserDefaults.standard.data(forKey: "historySummary") { historySummary = try? JSONDecoder().decode(HistorySummary.self, from: d) }
        // Données Santé de nouveau lisibles (iPhone déverrouillé) : recalcul immédiat, sans attendre un calcul en cours bloqué.
        NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                if !AppModel.shared.healthDataAccessible { await AppModel.shared.refresh(force: true) }
            }
        }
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

    func todayCheckIn(at date: Date = Date()) -> CheckInData? {
        let day = Calendar.current.startOfDay(for: date)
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

    /// Séances proposées les 3 jours précédents (lecture seule, sans créer d'entrée).
    func recentPlanKinds(before today: Date) -> [SessionKind] {
        (1...3).compactMap { i -> SessionKind? in
            guard let day = Calendar.current.date(byAdding: .day, value: -i, to: today) else { return nil }
            let d = FetchDescriptor<DailyReportEntity>(predicate: #Predicate { $0.day == day })
            return (try? context.fetch(d))?.first?.plan?.kind
        }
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
    /// Matériel disponible aujourd'hui (nil = habituel ; le matériel de garde s'applique alors automatiquement les jours de garde).
    func setEquipmentToday(_ equipment: [Equipment]?) {
        var o = dayOverride.current
        o.equipment = equipment
        dayOverride = o
        o.save()
        replanToday()
    }

    var equipmentTodayLabel: String {
        if let e = dayOverride.current.equipment {
            return Set(e).subtracting([.bodyweight]).isEmpty ? "Sans matériel" : "Personnalisé (\(Set(e).subtracting([.bodyweight]).count))"
        }
        let today0 = Calendar.current.startOfDay(for: Date())
        let onDuty = shifts.contains { Calendar.current.isDate($0.start, inSameDayAs: today0) }
        if onDuty && profile.dutyEquipment != nil { return "Matériel de garde" }
        return "Habituel"
    }

    /// Recalcule la séance du jour en gardant la séance choisie manuellement, s'il y en a une.
    private func replanToday() {
        guard let report else { return }
        reportEntity(for: Date()).planLocked = false
        var p = CoachEngine.recommend(coachContext(report: report, forced: dayOverride.current.forcedKind))
        if let current = plan, dayOverride.current.forcedKind != nil {
            p.alternativeKinds = current.alternativeKinds
        }
        apply(plan: p, lock: false)
        sendBundleToWatch()
    }

    func chooseAlternative(_ kind: SessionKind) {
        guard let report else { return }
        var o = dayOverride.current
        o.forcedKind = kind
        dayOverride = o
        o.save()
        let ctx = coachContext(report: report, forced: kind)
        var p = CoachEngine.recommend(ctx)
        p.alternativeKinds = plan?.alternativeKinds.filter { $0 != kind } ?? []
        // La séance quittée passe en fin de liste : « Autre séance » répété fait défiler toutes les options.
        if let current = plan?.kind, current != kind, !p.alternativeKinds.contains(current) { p.alternativeKinds.append(current) }
        apply(plan: p, lock: false)
    }

    /// Action choisie depuis la notification (iPhone ou montre), traitée en arrière-plan.
    func handleNotificationAction(_ id: String) async {
        let stale = lastRefresh.map { !Calendar.current.isDateInToday($0) } ?? true
        if report == nil || plan == nil || stale { await refresh(force: true, fromBackground: true) }
        let prefix: String
        switch id {
        case NotificationService.actionOther:
            guard let next = plan?.alternativeKinds.first(where: { $0 != .rest }) else { return }
            chooseAlternative(next)
            prefix = "Autre séance"
        case NotificationService.actionNoEquipment:
            setEquipmentToday(EquipmentPresets.none)
            prefix = "Sans matériel"
        case NotificationService.actionRest:
            chooseAlternative(.rest)
            prefix = "Repos noté"
        default:
            return
        }
        await NotificationService.postUpdate(snapshot, day: Calendar.current.startOfDay(for: Date()), prefix: prefix)
    }

    func lockTodayPlan() {
        reportEntity(for: Date()).planLocked = true
        try? context.save()
    }

    // MARK: Calcul

    func retryHealthAccess() { Task { await refresh(force: true) } }

    func refresh(force: Bool = false, fromBackground: Bool = false) async {
        if isRefreshing && !force { return }
        isRefreshing = true
        defer { isRefreshing = false; lastRefresh = Date() }
        let realNow = Date()
        let cal = Calendar.current
        let nightCarry = cal.component(.hour, from: realNow) < 4
        // Avant 4 h, la journée d'hier continue : pas de score « du jour » calculé sans la nuit.
        let now = nightCarry ? cal.startOfDay(for: realNow).addingTimeInterval(-60) : realNow
        isNightCarryOver = nightCarry
        let hk = HealthKitService.shared

        // iPhone verrouillé : Apple Santé est chiffré et illisible, inutile d'interroger (on passe directement au cache).
        let protectedOK = UIApplication.shared.isProtectedDataAvailable
        refreshGeneration += 1
        let generation = refreshGeneration
        var m: [DailyMetrics] = protectedOK ? await hk.dailyMetrics(days: 90, now: now) : []
        var w: [WorkoutRecord] = protectedOK ? await hk.workouts(days: 90, now: now) : []
        // Déverrouillé entre-temps : ce calcul basé sur le cache est abandonné au profit d'un calcul sur les vraies données.
        if !protectedOK && UIApplication.shared.isProtectedDataAvailable {
            Task { await self.refresh(force: true) }
            return
        }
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
        guard generation == refreshGeneration else { return }
        let appWorkouts = sessionLogs.filter { $0.start > now.addingTimeInterval(-90 * 86400) }.map(\.workoutRecord)
        let all = LoadEngine.deduplicate(w + appWorkouts)
        metrics = m
        workouts = all

        let input = ReadinessInput(day: now, now: now, history: m, workouts: all, checkIn: todayCheckIn(at: now), shifts: shifts, profile: profile)
        let r = ReadinessEngine.evaluate(input)
        report = r

        // Bilans hebdomadaire et mensuel → ajustements automatiques du programme.
        let scores = Dictionary(dailyReports.compactMap { e in e.recovery.map { (e.day, $0) } }, uniquingKeysWith: { a, _ in a })
        let adaptInput = AdaptationInput(now: now, profile: profile, workouts: all, sets: allSets, metrics: m, recoveryScores: scores,
                                         maxHR: r.maxHRUsed, restingHR: r.restingHRUsed,
                                         programStart: profileEntity.programStart)
        adaptationInput = adaptInput
        adaptation = AdaptationEngine.state(adaptInput)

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
        if (entity.planLocked || nightCarry), let locked = entity.plan {
            newPlan = locked
        } else {
            var p = CoachEngine.recommend(coachContext(report: r, forced: nightCarry ? nil : dayOverride.current.forcedKind, now: now))
            if let existing = entity.plan, existing.kind == p.kind { p.id = existing.id }   // identifiant stable dans la journée
            newPlan = p
        }
        try? context.save()
        apply(plan: newPlan, lock: false)
        sendBundleToWatch()
        await handleMorningNotification(report: r, now: now, fromBackground: fromBackground)
    }

    func coachContext(report r: ReadinessReport, forced: SessionKind?, now: Date = Date()) -> CoachContext {
        let monday = ProgramEngine.mondayOfWeek(now)
        let today = Calendar.current.startOfDay(for: now)
        // Les séances d'aujourd'hui comptent comme faites (la recommandation du jour reste alors visible mais « réalisée »).
        let done = workouts.filter { $0.start >= monday && $0.start < today }.compactMap(ProgramEngine.slot(for:))
        return CoachContext(now: now, report: r, profile: profile, programStart: profileEntity.programStart, checkIn: todayCheckIn(at: now),
                            shifts: shifts, workouts: workouts, setHistory: allSets, doneSlotsThisWeek: done, forcedKind: forced,
                            adaptation: adaptation, equipmentToday: dayOverride.current.equipment,
                            recentPlanKinds: recentPlanKinds(before: today))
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
        CoachSnapshot.make(report: report, plan: plan, shifts: upcomingShifts, adaptation: adaptation, now: Date(), onWatch: false)
    }

    // MARK: Apple Watch autonome

    /// Paquet de contexte : la montre calcule ensuite seule la séance du matin avec ses propres mesures de la nuit.
    func sendBundleToWatch() {
        let now = Date()
        let from = now.addingTimeInterval(-120 * 86400)
        let scores = Dictionary(dailyReports.filter { $0.day >= from }.compactMap { e in e.recovery.map { (e.day, $0) } },
                                uniquingKeysWith: { a, _ in a })
        let todayEntity = reportEntity(for: now)
        let bundle = CoachBundle(generatedAt: now, profile: profile, programStart: profileEntity.programStart, shifts: shifts,
                                 metrics: metrics, workouts: workouts, sets: allSets.filter { $0.date >= from },
                                 checkIns: todayCheckIn().map { [$0] } ?? [], recoveryScores: scores, adaptation: adaptation,
                                 lockedPlan: todayEntity.planLocked ? todayEntity.plan : nil)
        ConnectivityService.shared.send(bundle: bundle)
    }

    /// La montre a calculé et notifié la séance du matin : l'iPhone l'adopte (même séance partout) et ne notifie pas une seconde fois.
    func adoptWatchSnapshot(_ s: CoachSnapshot) {
        guard let p = s.plan, Calendar.current.isDateInToday(p.date) else { return }
        UserDefaults.standard.set(Date(), forKey: "morningPosted")
        NotificationService.cancelMorning(day: Calendar.current.startOfDay(for: Date()))
        let e = reportEntity(for: p.date)
        guard !e.planLocked else { return }
        e.plan = p
        try? context.save()
        plan = p
        SnapshotStore.save(snapshot)
    }

    // MARK: Import de l'historique Apple Santé

    /// Lit jusqu'à 365 jours d'historique pour personnaliser le profil dès la première utilisation.
    @discardableResult
    func importHistory(days: Int = 365) async -> HistorySummary {
        isImportingHistory = true
        defer { isImportingHistory = false }
        let now = Date()
        let hk = HealthKitService.shared
        let m = await hk.dailyMetrics(days: days, now: now)
        let w = await hk.workouts(days: days, now: now)
        let summary = HistoryInsights.analyze(metrics: m, workouts: w, profile: profile, now: now)
        historySummary = summary
        UserDefaults.standard.set(try? JSONEncoder().encode(summary), forKey: "historySummary")
        return summary
    }

    /// Demande l'autorisation Santé, importe l'historique et diagnostique un import vide.
    func authorizeAndImportHistory() async {
        var authError: Error?
        do { try await HealthKitService.shared.requestAuthorization() } catch { authError = error }
        await importHistory()
        await runHealthDiagnostic(authorizationError: authError)
        await refresh(force: true)
    }

    func runHealthDiagnostic(authorizationError: Error? = nil) async {
        healthDiagnostic = await HealthDiagnostics.run(authorizationError: authorizationError)
    }

    /// Applique les suggestions de l'import (niveau, sports cardio préférés) : modifiables ensuite.
    func applyHistorySuggestions(_ s: HistorySummary) {
        updateProfile { p in
            p.level = s.suggestedLevel
            let cardio = s.suggestedCardio.filter { [.running, .cycling, .rowing].contains($0) }
            if !cardio.isEmpty { p.preferredCardio = cardio }
        }
    }

    // MARK: Bilans

    func weeklyReviews(count: Int = 6) -> [WeeklyReview] {
        guard let input = adaptationInput else { return [] }
        let monday = ProgramEngine.mondayOfWeek(Date())
        return (0..<count).compactMap { k in
            Calendar.current.date(byAdding: .day, value: -7 * k, to: monday).map { AdaptationEngine.weeklyReview(weekStart: $0, input: input) }
        }
    }

    func monthlyReviews(count: Int = 3) -> [MonthlyReview] {
        guard let input = adaptationInput else { return [] }
        return (0..<count).compactMap { k in
            Calendar.current.date(byAdding: .month, value: -k, to: Date()).map { AdaptationEngine.monthlyReview(monthContaining: $0, input: input) }
        }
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
        // Mode « montre d'abord » (Apple Watch Ultra) : la montre calcule et notifie elle-même ; l'iPhone se tait
        // pour éviter les doublons (iOS relaie sinon ses notifications sur la montre).
        // Sans app montre installée (ex. installation par un identifiant Apple gratuit), c'est l'iPhone qui notifie :
        // iOS relaie la notification sur la montre quand l'iPhone est verrouillé et la montre au poignet.
        if profile.watchFirstMorning && ConnectivityService.shared.watchAppInstalled {
            if let tomorrow = cal.date(byAdding: .day, value: 1, to: today) {
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [NotificationService.morningID(for: tomorrow)])
            }
            BackgroundTasks.scheduleNextRefresh(profile: profile)
            return
        }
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
        let proj = ProgramEngine.projectWeek(containing: day, profile: profile, doneByDay: byDay, shifts: shifts, emphasis: adaptation?.emphasis)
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

/// Réglages valables uniquement pour la journée en cours (stockés localement).
struct DayOverride: Codable, Equatable {
    var day: Date = Calendar.current.startOfDay(for: Date())
    var equipment: [Equipment]?
    var forcedKind: SessionKind?

    /// Version valable aujourd'hui (remise à zéro automatique le lendemain).
    var current: DayOverride {
        Calendar.current.isDateInToday(day) ? self : DayOverride()
    }

    static func load() -> DayOverride {
        guard let d = UserDefaults.standard.data(forKey: "dayOverride"),
              let o = try? JSONDecoder().decode(DayOverride.self, from: d) else { return DayOverride() }
        return o.current
    }

    func save() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: "dayOverride") }
    }
}
