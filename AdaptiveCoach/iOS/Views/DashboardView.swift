import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var model: AppModel
    @State private var showCheckIn = false
    @State private var showExplain = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    if model.isNightCarryOver {
                        Card {
                            Label("Nuit en cours : bilan et séance d'hier affichés. Le score du jour sera calculé après votre nuit.", systemImage: "moon.zzz.fill")
                                .font(.footnote)
                        }
                    }
                    if !model.healthDataAccessible {
                        Card {
                            if model.healthEntitlementMissing {
                                Label("Accès Apple Santé perdu à la réinstallation (droit HealthKit absent de la signature). Données affichées : dernier cache. Réinstallez avec xcross et AdaptiveCoach-iphone.ipa (guide B7) : vos données sont conservées.", systemImage: "heart.slash.fill")
                                    .font(.footnote).foregroundStyle(Theme.recoveryLow)
                            } else {
                                Label("Données Santé inaccessibles (iPhone verrouillé ?) : affichage des dernières données en cache.", systemImage: "lock.fill")
                                    .font(.footnote)
                            }
                            Button("Réessayer la lecture d'Apple Santé") { model.retryHealthAccess() }.font(.footnote.bold())
                            Text("Si ce message persiste iPhone déverrouillé : Profil › Diagnostic Apple Santé.").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    readinessCard
                    if model.todayCheckIn() == nil { checkInPrompt }
                    if InstallExpiry.isSoon, let expiry = InstallExpiry.label() {
                        Label(expiry + " Pensez à réinstaller avec xcross.", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.bold()).foregroundStyle(Theme.recoveryLow)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding().background(Theme.recoveryLow.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }
                    if let plan = model.plan { PlanCard(plan: plan) }
                    sleepCard
                    loadCard
                    shiftsCard
                    DisclaimerFooter()
                }
                .padding()
            }
            .navigationTitle("Aujourd'hui")
            .refreshable { await model.refresh(force: true) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showCheckIn = true } label: { Image(systemName: "face.smiling") }
                        .accessibilityLabel("Bilan du matin")
                }
            }
            .sheet(isPresented: $showCheckIn) { CheckInView() }
            .sheet(isPresented: $showExplain) { ExplainView() }
            .sheet(isPresented: $model.showPlanDetail) {
                if let p = model.plan { NavigationStack { PlanDetailView(plan: p) } }
            }
            .overlay(alignment: .top) {
                if model.isRefreshing { ProgressView().padding(8).background(.thinMaterial, in: Capsule()) }
            }
        }
    }

    var header: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(Formatting.dayLabel(Date())).font(.subheadline).foregroundStyle(.secondary)
                Text(model.profile.firstName.isEmpty ? "Bonjour" : "Bonjour \(model.profile.firstName)")
                    .font(.title2.bold())
            }
            Spacer()
            if let r = model.report { ConfidenceBadge(level: r.recovery.confidence) }
        }
    }

    var readinessCard: some View {
        Button { showExplain = true } label: {
            Card {
                HStack(spacing: 20) {
                    ScoreRing(value: model.report?.recovery.score, color: Theme.recoveryColor(model.report?.recovery.score),
                              lineWidth: 12, label: "Récupération")
                        .frame(width: 120, height: 120)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(model.report?.recovery.band?.label ?? "Analyse en attente")
                            .font(.headline)
                        Text(model.report?.recovery.band?.advice ?? "Autorisez l'accès à Santé et portez la montre la nuit.")
                            .font(.footnote).foregroundStyle(.secondary)
                        HStack {
                            MetricPill(title: "Énergie", value: model.report.map { "\($0.energy.current)" } ?? "—", color: Theme.energy)
                            MetricPill(title: "Fatigue", value: model.report.map { "\($0.fatigue.score)" } ?? "—", color: Theme.fatigue)
                        }
                    }
                }
                if let r = model.report, !r.recovery.illnessSignals.isEmpty {
                    Label(r.recovery.illnessSignals.joined(separator: " · "), systemImage: "thermometer.medium")
                        .font(.footnote).foregroundStyle(Theme.recoveryLow)
                }
                HStack {
                    Text("Comprendre le calcul").font(.footnote.weight(.medium))
                    Image(systemName: "chevron.right").font(.caption)
                }
                .foregroundStyle(Theme.accent)
            }
        }
        .buttonStyle(.plain)
    }

    var checkInPrompt: some View {
        Button { showCheckIn = true } label: {
            Card {
                HStack {
                    Image(systemName: "list.bullet.clipboard.fill").font(.title2).foregroundStyle(Theme.accent)
                    VStack(alignment: .leading) {
                        Text("Bilan du matin (20 s)").font(.headline)
                        Text("Ressenti, courbatures, douleurs, maladie, temps disponible : affine la séance.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    var sleepCard: some View {
        Card(title: "Sommeil", systemImage: "bed.double.fill") {
            if let s = model.report?.recovery.sleep, let d = s.duration {
                HStack(alignment: .firstTextBaseline) {
                    Text(Formatting.hours(d)).font(.title2.bold().monospacedDigit())
                    Spacer()
                    if let sc = s.score { Text("Score \(Int(sc))").font(.subheadline).foregroundStyle(Theme.sleep) }
                }
                if let t = model.report?.today, t.hasStages {
                    SleepStagesBar(deep: t.sleepDeep ?? 0, rem: t.sleepREM ?? 0, core: t.sleepCore ?? 0, awake: t.sleepAwake ?? 0)
                }
                Text(s.explanation).font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Aucun sommeil enregistré cette nuit. Activez le suivi du sommeil sur l'Apple Watch (app Sommeil).")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    var loadCard: some View {
        Card(title: "Charge d'entraînement", systemImage: "chart.bar.fill") {
            if let l = model.report?.load {
                HStack {
                    MetricPill(title: "7 jours", value: "\(Int(l.acute7)) UA", color: .primary)
                    MetricPill(title: "Moy. hebdo 28 j", value: "\(Int(l.chronicWeekly)) UA", color: .primary)
                    MetricPill(title: "Ratio A/C", value: l.acwr.map { Formatting.number($0, decimals: 2) } ?? "—", color: Theme.accent)
                }
                Text(l.acwrZone).font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("—")
            }
        }
    }

    var shiftsCard: some View {
        Card(title: "Prochaines gardes", systemImage: "flame.fill") {
            let next = Array(model.upcomingShifts.prefix(3))
            if next.isEmpty {
                Text("Aucune garde enregistrée. Ajoutez-les dans l'onglet Gardes pour adapter les séances.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                ForEach(next) { s in
                    HStack {
                        Text(s.type.label).font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(Formatting.shortDay(s.start)) \(Formatting.time(s.start))").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct SleepStagesBar: View {
    var deep: Double, rem: Double, core: Double, awake: Double

    var body: some View {
        let total = max(0.01, deep + rem + core + awake)
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    Rectangle().fill(Theme.sleep).frame(width: geo.size.width * deep / total)
                    Rectangle().fill(Theme.energy).frame(width: geo.size.width * rem / total)
                    Rectangle().fill(Theme.energy.opacity(0.45)).frame(width: geo.size.width * core / total)
                    Rectangle().fill(Theme.recoveryLow.opacity(0.6)).frame(width: geo.size.width * awake / total)
                }
                .clipShape(Capsule())
            }
            .frame(height: 10)
            HStack(spacing: 10) {
                legend("Profond", Theme.sleep, deep); legend("Paradoxal", Theme.energy, rem)
                legend("Léger", Theme.energy.opacity(0.45), core); legend("Éveil", Theme.recoveryLow.opacity(0.6), awake)
            }
            .font(.caption2)
        }
    }

    func legend(_ t: String, _ c: Color, _ h: Double) -> some View {
        HStack(spacing: 3) { Circle().fill(c).frame(width: 6, height: 6); Text("\(t) \(Formatting.hours(h))") }
    }
}

struct PlanCard: View {
    @EnvironmentObject var model: AppModel
    var plan: SessionPlan
    @State private var message: String?

    var body: some View {
        Card(title: "Séance du jour", systemImage: plan.kind.sport.symbol) {
            NavigationLink { PlanDetailView(plan: plan) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(plan.title).font(.title3.bold())
                    HStack(spacing: 12) {
                        if !plan.isRest {
                            Label(Formatting.minutes(plan.durationMinutes), systemImage: "clock")
                            Label("RPE \(plan.targetRPE)", systemImage: "gauge.medium")
                        }
                        Text(plan.intensity.label)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(Theme.intensityColor(plan.intensity).opacity(0.18), in: Capsule())
                            .foregroundStyle(Theme.intensityColor(plan.intensity))
                    }
                    .font(.subheadline)
                    Text(plan.headline).font(.subheadline).foregroundStyle(.secondary)
                    ForEach(plan.reasons.prefix(3), id: \.self) { r in
                        Label(r, systemImage: "info.circle").font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(plan.cautions, id: \.self) { c in
                        Label(c, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.recoveryLow)
                    }
                }
            }
            .buttonStyle(.plain)
            EquipmentTodayMenu()
            if !plan.isRest {
                HStack {
                    Button {
                        model.lockTodayPlan()
                        model.activeSession = plan
                    } label: {
                        Label("Démarrer sur iPhone", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    if plan.cardio != nil {
                        Button {
                            Task { message = await WorkoutKitService.shared.sendNow(plan: plan) }
                        } label: {
                            Label("Vers la montre", systemImage: "applewatch").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            if !plan.alternativeKinds.isEmpty {
                Menu {
                    ForEach(plan.alternativeKinds, id: \.self) { k in
                        Button(k.label) { model.chooseAlternative(k) }
                    }
                } label: {
                    Label(plan.isRest ? "M'entraîner quand même" : "Proposer une autre séance", systemImage: "arrow.triangle.2.circlepath").font(.footnote)
                }
            }
            if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
        }
    }
}

/// Choix rapide du matériel disponible aujourd'hui ; la séance est recalculée immédiatement.
struct EquipmentTodayMenu: View {
    @EnvironmentObject var model: AppModel
    @State private var showCustom = false

    var body: some View {
        Menu {
            Button { model.setEquipmentToday(nil) } label: { Label("Habituel (Profil)", systemImage: "house") }
            Button { model.setEquipmentToday(EquipmentPresets.none) } label: { Label("Sans matériel (poids du corps)", systemImage: "figure.cooldown") }
            if let duty = model.profile.dutyEquipment {
                Button { model.setEquipmentToday(duty) } label: { Label("Matériel de garde", systemImage: "flame") }
            }
            Button { showCustom = true } label: { Label("Personnaliser…", systemImage: "slider.horizontal.3") }
        } label: {
            Label("Matériel aujourd'hui : \(model.equipmentTodayLabel)", systemImage: "dumbbell").font(.footnote.bold())
        }
        .tint(Theme.accent)
        .sheet(isPresented: $showCustom) { NavigationStack { CustomEquipmentTodayView() } }
    }
}

struct CustomEquipmentTodayView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<Equipment> = []

    var body: some View {
        Form {
            Section {
                ForEach(Equipment.allCases.filter { $0 != .bodyweight }, id: \.self) { e in
                    Toggle(e.label, isOn: Binding(get: { selection.contains(e) }, set: { on in
                        if on { selection.insert(e) } else { selection.remove(e) }
                    }))
                }
            } footer: { Text("Valable aujourd'hui seulement. Le poids du corps est toujours inclus.") }
        }
        .navigationTitle("Matériel aujourd'hui")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Valider") { model.setEquipmentToday(Array(selection.union([.bodyweight]))); dismiss() }
            }
        }
        .onAppear {
            selection = Set(model.dayOverride.current.equipment ?? model.profile.equipment).subtracting([.bodyweight])
        }
    }
}
