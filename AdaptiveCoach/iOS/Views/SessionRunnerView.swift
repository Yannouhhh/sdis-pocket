import SwiftUI
import UIKit

/// Suivi d'une séance sur iPhone (utile sans montre). Sur la montre, l'app watchOS offre la même chose au poignet.
struct SessionRunnerView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let plan: SessionPlan

    @State private var start = Date()
    @State private var blockIndex = 0
    @State private var setIndex = 0
    @State private var load: Double = 0
    @State private var reps: Int = 8
    @State private var rir: Int = 2
    @State private var logs: [SetLog] = []
    @State private var restEnd: Date?
    @State private var stepIndex = 0
    @State private var stepEnd: Date?
    @State private var finishing = false
    @State private var sessionRPE: Double = 6
    @State private var notes = ""
    @State private var now = Date()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var blocks: [StrengthBlock] { plan.blocks }
    var current: StrengthBlock? { blocks.indices.contains(blockIndex) ? blocks[blockIndex] : nil }
    var steps: [CardioStep] { plan.cardio?.flattened ?? [] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    elapsedHeader
                    if let c = plan.cardio, blocks.isEmpty || plan.kind == .activeRecovery { cardioSection(c) }
                    if let b = current { strengthSection(b) } else if !blocks.isEmpty { doneCard }
                    if !logs.isEmpty { logList }
                }
                .padding()
            }
            .navigationTitle(plan.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abandonner", role: .destructive) { LiveActivityService.shared.end(); model.activeSession = nil }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Terminer") { finishing = true } }
            }
            .sheet(isPresented: $finishing) { finishSheet }
            .onReceive(timer) { t in tick(t) }
            .onAppear { prepare(); keepScreenOn(true) }
            .onDisappear { keepScreenOn(false) }
            .onChange(of: scenePhase) { _, phase in keepScreenOn(phase == .active) }
        }
    }

    /// Empêche la mise en veille automatique pendant la séance (le bouton latéral verrouille toujours l'iPhone).
    /// Rétabli dès que la séance est fermée ou que l'app passe en arrière-plan.
    private func keepScreenOn(_ on: Bool) {
        UIApplication.shared.isIdleTimerDisabled = on
    }

    // MARK: En-tête

    var elapsedHeader: some View {
        HStack {
            Label(elapsedText, systemImage: "stopwatch").font(.title3.monospacedDigit())
            Spacer()
            if let end = restEnd, end > now {
                Label("Récup. \(Int(end.timeIntervalSince(now))) s", systemImage: "hourglass")
                    .font(.title3.monospacedDigit().bold()).foregroundStyle(Theme.energy)
            }
        }
    }

    var elapsedText: String {
        let s = Int(now.timeIntervalSince(start))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    // MARK: Musculation

    func strengthSection(_ b: StrengthBlock) -> some View {
        Card(title: "Exercice \(blockIndex + 1)/\(blocks.count) · série \(setIndex + 1)/\(b.sets)", systemImage: "dumbbell.fill") {
            Text(b.name).font(.title2.bold())
            Text("Objectif : \(b.repsLabel) · \(b.loadLabel)").font(.subheadline).foregroundStyle(.secondary)
            if b.durationSeconds == nil { HStack(spacing: 6) {
                Text("Arrêtez la série en pouvant encore en faire \(b.targetRIR) (RIR \(b.targetRIR))").font(.footnote).foregroundStyle(.secondary)
                EffortScaleLink(highlightRIR: b.targetRIR, compact: true)
            } }
            if !b.cue.isEmpty { Text(b.cue).font(.footnote).italic().foregroundStyle(.secondary) }
            ExerciseDemoButton(exerciseID: b.exerciseID, name: b.name)
            if b.durationSeconds == nil {
                Stepper(value: $load, in: 0...400, step: 0.5) {
                    Text("Charge : \(load == 0 ? "PDC" : Formatting.kg(load))").font(.headline.monospacedDigit())
                }
                Stepper(value: $reps, in: 0...50) { Text("Répétitions : \(reps)").font(.headline.monospacedDigit()) }
                VStack(alignment: .leading) {
                    Text("Combien en auriez-vous encore fait ? (RIR)").font(.subheadline)
                    Picker("RIR", selection: $rir) { ForEach(0...5, id: \.self) { Text($0 == 5 ? "5+" : "\($0)").tag($0) } }
                        .pickerStyle(.segmented)
                }
            } else if let d = b.durationSeconds {
                if let end = stepEnd, end > now {
                    Text("\(Int(end.timeIntervalSince(now))) s").font(.system(size: 56, weight: .bold, design: .rounded).monospacedDigit())
                } else {
                    Button { stepEnd = Date().addingTimeInterval(Double(d)) } label: {
                        Label("Lancer \(d) s", systemImage: "timer").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                if b.load != nil || load > 0 {
                    Stepper(value: $load, in: 0...200, step: 1) { Text("Charge : \(load == 0 ? "PDC" : Formatting.kg(load))") }
                }
            }
            Button { validateSet(b) } label: {
                Label("Valider la série", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            HStack {
                Button("Passer l'exercice") { nextBlock() }.font(.footnote)
                Spacer()
                if !b.alternatives.isEmpty {
                    Menu("Alternatives") { ForEach(b.alternatives, id: \.self) { Text($0) } }.font(.footnote)
                }
            }
        }
    }

    var doneCard: some View {
        Card {
            Label("Tous les exercices sont faits. Touchez « Terminer ».", systemImage: "checkmark.seal.fill")
                .foregroundStyle(Theme.recoveryHigh)
        }
    }

    var logList: some View {
        Card(title: "Séries enregistrées", systemImage: "list.number") {
            ForEach(Array(logs.reversed())) { l in
                HStack {
                    Text(ExerciseLibrary.byID[l.exerciseID]?.name ?? l.exerciseID).font(.subheadline)
                    Spacer()
                    Text(l.durationSeconds.map { "\($0) s" } ?? "\(l.reps) × \(l.load == 0 ? "PDC" : Formatting.kg(l.load))")
                        .font(.subheadline.monospacedDigit())
                    if let r = l.rir { Text("RIR \(r)").font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
    }

    func prepare() {
        start = Date()
        if let b = current { setDefaults(b) }
        if let s = steps.first { stepEnd = Date().addingTimeInterval(s.minutes * 60); stepIndex = 0 }
        LiveActivityService.shared.start(title: plan.title, state: liveState())
    }

    func setDefaults(_ b: StrengthBlock) {
        load = b.load ?? 0
        reps = b.repsMax
        rir = b.targetRIR
        stepEnd = nil
    }

    func validateSet(_ b: StrengthBlock) {
        logs.append(SetLog(exerciseID: b.exerciseID, date: Date(), setIndex: setIndex, load: load, reps: b.durationSeconds == nil ? reps : 1,
                           rir: b.durationSeconds == nil ? rir : nil, durationSeconds: b.durationSeconds))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if setIndex + 1 < b.sets {
            setIndex += 1
            restEnd = Date().addingTimeInterval(Double(b.restSeconds))
            stepEnd = nil
        } else {
            nextBlock()
            restEnd = Date().addingTimeInterval(Double(min(b.restSeconds, 120)))
        }
        LiveActivityService.shared.update(liveState())
    }

    func nextBlock() {
        blockIndex += 1
        setIndex = 0
        if let b = current { setDefaults(b) }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        LiveActivityService.shared.update(liveState())
    }

    func liveState() -> WorkoutActivityAttributes.ContentState {
        let totalSets = max(1, blocks.reduce(0) { $0 + $1.sets })
        if let b = current {
            return .init(exerciseName: b.name, setLabel: "Série \(setIndex + 1)/\(b.sets) · \(b.repsLabel) · \(load == 0 ? "PDC" : Formatting.kg(load))",
                         restEndsAt: restEnd, progress: Double(logs.count) / Double(totalSets))
        }
        if steps.indices.contains(stepIndex) {
            let s = steps[stepIndex]
            return .init(exerciseName: s.label, setLabel: "Étape \(stepIndex + 1)/\(steps.count) · zone \(s.zone)", restEndsAt: stepEnd,
                         progress: Double(stepIndex) / Double(max(1, steps.count)))
        }
        return .init(exerciseName: plan.title, setLabel: "Terminé", restEndsAt: nil, progress: 1)
    }

    // MARK: Cardio guidé

    func cardioSection(_ c: CardioPlan) -> some View {
        Card(title: "\(c.sport.label) guidé", systemImage: c.sport.symbol) {
            if steps.indices.contains(stepIndex) {
                let s = steps[stepIndex]
                Text("Étape \(stepIndex + 1)/\(steps.count)").font(.caption).foregroundStyle(.secondary)
                Text(s.label).font(.title2.bold())
                if let lo = s.hrLow, let hi = s.hrHigh {
                    Label("Zone \(s.zone) · \(lo)–\(hi) bpm", systemImage: "heart.fill").foregroundStyle(Theme.zoneColor(s.zone))
                }
                if let end = stepEnd {
                    let left = max(0, Int(end.timeIntervalSince(now)))
                    Text(String(format: "%02d:%02d", left / 60, left % 60))
                        .font(.system(size: 56, weight: .bold, design: .rounded).monospacedDigit())
                }
                Button("Étape suivante") { advanceStep() }.buttonStyle(.bordered)
            } else {
                Label("Déroulé terminé.", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.recoveryHigh)
            }
            Text("Astuce : pour la FC en direct et le GPS, envoyez la séance vers l'app Exercice de la montre.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    func advanceStep() {
        stepIndex += 1
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        if steps.indices.contains(stepIndex) { stepEnd = Date().addingTimeInterval(steps[stepIndex].minutes * 60) } else { stepEnd = nil }
        LiveActivityService.shared.update(liveState())
    }

    func tick(_ t: Date) {
        now = t
        if let end = restEnd, end <= t {
            restEnd = nil
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            LiveActivityService.shared.update(liveState())
        }
        if let end = stepEnd, end <= t {
            if current?.durationSeconds != nil && (plan.cardio == nil || !blocks.isEmpty) && plan.kind != .activeRecovery {
                stepEnd = nil
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else if !steps.isEmpty {
                advanceStep()
            }
        }
    }

    // MARK: Fin

    var finishSheet: some View {
        NavigationStack {
            Form {
                Section("Effort ressenti de la séance (RPE)") {
                    Slider(value: $sessionRPE, in: 1...10, step: 1)
                    Text("\(Int(sessionRPE))/10 — \(rpeLabel(Int(sessionRPE)))").font(.headline)
                }
                Section("Notes") { TextField("Sensations, douleurs…", text: $notes, axis: .vertical) }
                Section {
                    Text("Durée : \(elapsedText) · \(logs.count) série(s)").font(.subheadline)
                }
            }
            .navigationTitle("Fin de séance")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        let s = CompletedSessionData(planID: plan.id, kind: plan.kind, start: start, end: Date(), sessionRPE: sessionRPE,
                                                     sets: logs, notes: notes)
                        model.recordCompleted(s)
                        LiveActivityService.shared.end()
                        finishing = false
                        model.activeSession = nil
                    }
                }
                ToolbarItem(placement: .cancellationAction) { Button("Retour") { finishing = false } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

func rpeLabel(_ v: Int) -> String {
    switch v {
    case ...2: return "très facile"
    case 3...4: return "facile"
    case 5...6: return "modéré"
    case 7...8: return "difficile"
    default: return "maximal"
    }
}
