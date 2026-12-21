import SwiftUI
import WorkoutKit

struct PlanDetailView: View {
    @EnvironmentObject var model: AppModel
    var plan: SessionPlan
    @State private var showPreview = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(plan.programLabel).font(.caption).foregroundStyle(.secondary)
                    Text(plan.title).font(.title2.bold())
                    if !plan.isRest {
                        Text("\(Formatting.minutes(plan.durationMinutes)) · intensité \(plan.intensity.label.lowercased()) · RPE cible \(plan.targetRPE)")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    ConfidenceBadge(level: plan.confidence)
                }
            }
            Section("Pourquoi cette séance ?") {
                ForEach(plan.reasons, id: \.self) { Text($0).font(.subheadline) }
            }
            if !plan.cautions.isEmpty {
                Section("Prudence") {
                    ForEach(plan.cautions, id: \.self) { Label($0, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(Theme.recoveryLow) }
                }
            }
            if !plan.warmup.isEmpty {
                Section("Échauffement") { ForEach(plan.warmup, id: \.self) { Text("• " + $0) } }
            }
            if let c = plan.cardio {
                Section("Déroulé cardio — \(c.sport.label)") {
                    ForEach(Array(c.flattened.enumerated()), id: \.offset) { _, s in
                        HStack {
                            Circle().fill(Theme.zoneColor(s.zone)).frame(width: 10, height: 10)
                            VStack(alignment: .leading) {
                                Text(s.label).font(.subheadline)
                                if let lo = s.hrLow, let hi = s.hrHigh { Text("Zone \(s.zone) · \(lo)–\(hi) bpm").font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            Text("\(Formatting.number(s.minutes)) min").font(.subheadline.monospacedDigit())
                        }
                    }
                    if let wp = WorkoutKitService.shared.workoutPlan(for: plan) {
                        Button("Aperçu dans l'app Exercice") { showPreview = true }
                            .workoutPreview(wp, isPresented: $showPreview)
                    }
                }
            }
            if !plan.blocks.isEmpty {
                Section("Exercices") {
                    ForEach(plan.blocks) { b in ExerciseRow(block: b) }
                }
            }
            if !plan.cooldown.isEmpty {
                Section("Retour au calme") { ForEach(plan.cooldown, id: \.self) { Text("• " + $0) } }
            }
            if !plan.alternativeKinds.isEmpty {
                Section("Alternatives") {
                    ForEach(plan.alternativeKinds, id: \.self) { k in
                        Button(k.label) { model.chooseAlternative(k) }
                    }
                }
            }
            Section { DisclaimerFooter() }
        }
        .navigationTitle("Détail")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !plan.isRest {
                Button("Démarrer") { model.lockTodayPlan(); model.showPlanDetail = false; model.activeSession = plan }
            }
        }
    }
}

struct ExerciseRow: View {
    var block: StrengthBlock

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(block.name).font(.headline)
                Spacer()
                Text(block.loadLabel).font(.headline.monospacedDigit()).foregroundStyle(Theme.accent)
            }
            Text("\(block.sets) × \(block.repsLabel) · récup. \(block.restSeconds) s")
                .font(.subheadline)
            if block.durationSeconds == nil { HStack(spacing: 6) {
                Text("Intensité : \(EffortScale.shortLabel(rir: block.targetRIR)) (RIR \(block.targetRIR) · RPE \(block.targetRPE))")
                    .font(.caption)
                EffortScaleLink(highlightRIR: block.targetRIR, compact: true)
            } }
            Text(block.loadNote).font(.caption).foregroundStyle(.secondary)
            if !block.cue.isEmpty { Text(block.cue).font(.caption).italic().foregroundStyle(.secondary) }
            ExerciseDemoButton(exerciseID: block.exerciseID, name: block.name)
            if !block.alternatives.isEmpty {
                Text("Alternatives : " + block.alternatives.joined(separator: ", ")).font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
    }
}
