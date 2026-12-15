import SwiftUI
import WorkoutKit

/// Accueil montre, pensé pour le grand écran de l'Apple Watch Ultra : pages verticales (Couronne digitale),
/// fond noir, anneau de récupération à dégradé, accents orange.
struct WatchHomeView: View {
    @EnvironmentObject var model: WatchModel

    var body: some View {
        NavigationStack {
            TabView {
                TodayPage()
                    .containerBackground(LinearGradient(colors: [Theme.accent.opacity(0.28), .black], startPoint: .top, endPoint: .center), for: .tabView)
                SessionPage()
                    .containerBackground(Color.black, for: .tabView)
                MetricsPage()
                    .containerBackground(Color.black, for: .tabView)
            }
            .tabViewStyle(.verticalPage)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { model.showCheckIn = true } label: { Image(systemName: "checklist") }
                        .accessibilityLabel("Bilan du matin")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await model.computeNow() } } label: {
                        Image(systemName: model.isComputing ? "hourglass" : "arrow.clockwise")
                    }
                    .accessibilityLabel("Recalculer")
                }
            }
            .sheet(isPresented: $model.showCheckIn) { WatchCheckInView() }
            .navigationDestination(isPresented: $model.showDetail) {
                if let p = model.plan { WatchPlanDetail(plan: p) }
            }
            .fullScreenCover(item: $model.runningPlan) { p in
                if p.usesStrengthTracker && p.kind != .activeRecovery && p.kind != .mobility {
                    StrengthWorkoutView(plan: p)
                } else {
                    CardioWorkoutView(plan: p)
                }
            }
        }
    }
}

// MARK: - Page 1 : aujourd'hui

struct TodayPage: View {
    @EnvironmentObject var model: WatchModel

    var body: some View {
        GeometryReader { geo in
            let ring = min(geo.size.width * 0.58, geo.size.height * 0.46)
            VStack(spacing: 6) {
                Text(Formatting.shortDay(Date()).uppercased())
                    .font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(Theme.accent)
                HStack(alignment: .center, spacing: 6) {
                    ArcGauge(fraction: Double(model.snapshot?.energy ?? 0) / 100, color: Theme.energy, lineWidth: 4,
                             value: model.snapshot?.energy.map(String.init) ?? "—", caption: "Énergie")
                        .frame(width: ring * 0.42, height: ring * 0.42)
                    ScoreRing(value: model.snapshot?.recoveryScore, color: Theme.recoveryColor(model.snapshot?.recoveryScore),
                              lineWidth: ring * 0.09, label: "Récup.")
                        .frame(width: ring, height: ring)
                    ArcGauge(fraction: Double(model.snapshot?.fatigue ?? 0) / 100, color: Theme.fatigue, lineWidth: 4,
                             value: model.snapshot?.fatigue.map(String.init) ?? "—", caption: "Fatigue")
                        .frame(width: ring * 0.42, height: ring * 0.42)
                }
                Text(model.snapshot?.recoveryLabel ?? "Analyse en attente")
                    .font(.system(size: 13, weight: .semibold, design: .rounded)).lineLimit(1)
                    .foregroundStyle(Theme.recoveryColor(model.snapshot?.recoveryScore))
                if let p = model.plan {
                    VStack(spacing: 2) {
                        Text(p.title).font(.system(.headline, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                        if !p.isRest {
                            Text("\(Formatting.minutes(p.durationMinutes)) · \(p.intensity.label)")
                                .font(.caption2.weight(.semibold)).foregroundStyle(Theme.accent)
                        }
                    }
                    if !p.isRest {
                        Button { model.requestStart() } label: {
                            Label("Démarrer", systemImage: "play.fill").font(.headline).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                    }
                } else {
                    Text(emptyMessage).font(.caption2).multilineTextAlignment(.center).foregroundStyle(Theme.textSecondary)
                }
                if let msg = model.lastSentMessage { Text(msg).font(.system(size: 10)).foregroundStyle(Theme.textSecondary).lineLimit(2) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    var emptyMessage: String {
        if !model.canComputeLocally { return "Ouvrez Adaptive Coach sur l'iPhone une première fois pour importer votre historique Santé." }
        return model.isStale ? "Touchez ↻ pour calculer la séance du jour." : "Pas de séance aujourd'hui."
    }
}

// MARK: - Page 2 : séance

struct SessionPage: View {
    @EnvironmentObject var model: WatchModel

    var body: some View {
        ScrollView {
            if let p = model.plan {
                VStack(alignment: .leading, spacing: 8) {
                    Label(p.title, systemImage: p.kind.sport.symbol).font(.system(.headline, design: .rounded)).foregroundStyle(Theme.accent)
                    Text(p.headline).font(.caption)
                    if let why = p.reasons.dropFirst().first { Text(why).font(.caption2).foregroundStyle(Theme.textSecondary) }
                    if let c = p.cautions.first {
                        Label(c, systemImage: "exclamationmark.triangle.fill").font(.caption2).foregroundStyle(Theme.recoveryLow)
                    }
                    ForEach(p.blocks.prefix(6)) { b in
                        HStack {
                            Text(b.name).font(.caption2.weight(.semibold)).lineLimit(1)
                            Spacer()
                            Text("\(b.sets)×\(b.repsLabel)").font(.caption2.monospacedDigit()).foregroundStyle(Theme.accent)
                        }
                    }
                    if let c = p.cardio {
                        ForEach(Array(c.flattened.prefix(6).enumerated()), id: \.offset) { _, s in
                            HStack {
                                Circle().fill(Theme.zoneColor(s.zone)).frame(width: 6, height: 6)
                                Text("\(Formatting.number(s.minutes)) min Z\(s.zone)").font(.caption2.monospacedDigit())
                                Spacer()
                                Text("\(s.hrLow ?? 0)–\(s.hrHigh ?? 0)").font(.caption2.monospacedDigit()).foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                    NavigationLink { WatchPlanDetail(plan: p) } label: { Label("Détail et alternatives", systemImage: "list.bullet") }
                }
            } else {
                Text("Aucune séance calculée pour aujourd'hui.").font(.footnote).foregroundStyle(Theme.textSecondary)
            }
        }
        .navigationTitle("Séance")
    }
}

// MARK: - Page 3 : indicateurs

struct MetricsPage: View {
    @EnvironmentObject var model: WatchModel

    var body: some View {
        ScrollView {
            let s = model.snapshot
            VStack(spacing: 6) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    tile("Sommeil", s?.sleepHours.map { Formatting.hours($0) } ?? "—", "bed.double.fill", Theme.sleep)
                    tile("VFC", s?.hrv.map { "\(Int($0)) ms" } ?? "—", "waveform.path.ecg", Theme.recoveryHigh,
                         sub: s?.hrvBaseline.map { "réf. \(Int($0))" })
                    tile("FC repos", s?.restingHR.map { "\(Int($0)) bpm" } ?? "—", "heart.fill", Theme.fire)
                    tile("Charge", s?.acwr.map { Formatting.number($0, decimals: 2) } ?? "—", "chart.bar.fill", Theme.accent, sub: "aigu/chronique")
                }
                if let a = s?.adaptationSummary {
                    Text(a).font(.caption2).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                }
                if let next = s?.nextShift, let label = s?.nextShiftLabel {
                    Label("\(label) · \(Formatting.dayLabel(next))", systemImage: "flame.fill").font(.caption2).foregroundStyle(Theme.fire)
                }
                HStack {
                    Text(s?.confidence.label ?? "Confiance faible")
                    Spacer()
                    if s?.computedOnWatch == true { Label("Calculé sur la montre", systemImage: "applewatch").labelStyle(.iconOnly) }
                }
                .font(.system(size: 10)).foregroundStyle(Theme.textSecondary)
                Text("Indicateurs de bien-être, pas un diagnostic médical.").font(.system(size: 9)).foregroundStyle(Theme.textSecondary)
            }
        }
        .navigationTitle("Indicateurs")
    }

    func tile(_ title: String, _ value: String, _ icon: String, _ color: Color, sub: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(title.uppercased(), systemImage: icon).font(.system(size: 9, weight: .bold)).foregroundStyle(color)
            Text(value).font(.system(.body, design: .rounded).weight(.bold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
            if let sub { Text(sub).font(.system(size: 9)).foregroundStyle(Theme.textSecondary) }
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Détail

struct WatchPlanDetail: View {
    @EnvironmentObject var model: WatchModel
    var plan: SessionPlan
    @State private var message: String?

    var body: some View {
        List {
            Section("Pourquoi") { ForEach(plan.reasons, id: \.self) { Text($0).font(.caption2) } }
            if !plan.cautions.isEmpty {
                Section("Prudence") { ForEach(plan.cautions, id: \.self) { Text($0).font(.caption2).foregroundStyle(Theme.recoveryLow) } }
            }
            if !plan.blocks.isEmpty {
                Section("Exercices") {
                    ForEach(plan.blocks) { b in
                        VStack(alignment: .leading) {
                            Text(b.name).font(.footnote.weight(.semibold))
                            Text("\(b.sets) × \(b.repsLabel) · \(b.loadLabel) · RIR \(b.targetRIR)").font(.caption2).foregroundStyle(Theme.accent)
                            if !b.alternatives.isEmpty { Text("Alt. : " + b.alternatives.joined(separator: ", ")).font(.system(size: 10)).foregroundStyle(Theme.textSecondary) }
                        }
                    }
                }
            }
            if let c = plan.cardio {
                Section("Déroulé") {
                    ForEach(Array(c.flattened.enumerated()), id: \.offset) { _, s in
                        Text("\(Formatting.number(s.minutes)) min · Z\(s.zone) · \(s.hrLow ?? 0)–\(s.hrHigh ?? 0)").font(.caption2)
                    }
                }
                if let wp = WorkoutPlanBuilder.workoutPlan(for: plan) {
                    Button("Ouvrir dans Exercice") {
                        Task {
                            do { try await wp.openInWorkoutApp() } catch { message = "Indisponible : \(error.localizedDescription)" }
                        }
                    }
                }
            }
            if !plan.isRest {
                Button("Démarrer avec Adaptive Coach") { model.requestStart() }.tint(Theme.accent)
            }
            if let message { Text(message).font(.caption2) }
        }
        .navigationTitle(plan.title)
    }
}
