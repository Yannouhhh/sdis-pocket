import SwiftUI
import WorkoutKit

struct WatchHomeView: View {
    @EnvironmentObject var model: WatchModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        ScoreRing(value: model.snapshot?.recoveryScore, color: Theme.recoveryColor(model.snapshot?.recoveryScore), lineWidth: 7)
                            .frame(width: 64, height: 64)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.snapshot?.recoveryLabel ?? "En attente de l'iPhone").font(.footnote.weight(.semibold)).lineLimit(2)
                            if let e = model.snapshot?.energy { Text("Énergie \(e)").font(.caption2).foregroundStyle(Theme.energy) }
                            if let c = model.snapshot?.confidence { Text(c.label).font(.caption2).foregroundStyle(.secondary) }
                        }
                    }
                    if let p = model.plan {
                        planCard(p)
                    } else {
                        Text(model.isStale ? "Ouvrez Adaptive Coach sur l'iPhone pour calculer la séance du jour." : "Pas de séance aujourd'hui.")
                            .font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
                        Button("Actualiser") { model.refreshFromPhone() }
                    }
                    if let msg = model.lastSentMessage { Text(msg).font(.caption2).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Coach")
            .navigationDestination(isPresented: $model.showDetail) {
                if let p = model.plan { WatchPlanDetail(plan: p) }
            }
            .fullScreenCover(item: $model.runningPlan) { p in
                if p.usesStrengthTracker && p.kind != .activeRecovery {
                    StrengthWorkoutView(plan: p)
                } else {
                    CardioWorkoutView(plan: p)
                }
            }
        }
    }

    func planCard(_ p: SessionPlan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(p.title, systemImage: p.kind.sport.symbol).font(.headline).lineLimit(2)
            if !p.isRest {
                Text("\(Formatting.minutes(p.durationMinutes)) · \(p.intensity.label) · RPE \(p.targetRPE)").font(.caption)
            }
            Text(p.headline).font(.caption2).foregroundStyle(.secondary)
            if let why = p.reasons.dropFirst().first { Text(why).font(.caption2).foregroundStyle(.secondary).lineLimit(3) }
            if !p.isRest {
                Button { model.requestStart() } label: { Label("Démarrer", systemImage: "play.fill").frame(maxWidth: .infinity) }
                    .tint(Theme.accent)
            }
            NavigationLink("Détail") { WatchPlanDetail(plan: p) }
        }
        .padding(8)
        .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
    }
}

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
                            Text("\(b.sets) × \(b.repsLabel) · \(b.loadLabel) · RIR \(b.targetRIR)").font(.caption2)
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
