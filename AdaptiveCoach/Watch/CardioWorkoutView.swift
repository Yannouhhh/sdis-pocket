import SwiftUI
import WatchKit

/// Cardio / mobilité guidés par étapes (alternative à l'app Exercice), avec FC en direct et alertes haptiques.
struct CardioWorkoutView: View {
    @EnvironmentObject var model: WatchModel
    @EnvironmentObject var workout: WorkoutManager
    let plan: SessionPlan

    @State private var steps: [CardioStep] = []
    @State private var index = 0
    @State private var stepEnd: Date?
    @State private var now = Date()
    @State private var finished = false
    @State private var rpe: Double = 5
    @State private var saving = false
    @State private var lastZoneAlert = Date.distantPast
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView {
            if finished { finishView } else { stepView }
            controlPage
        }
        .tabViewStyle(.verticalPage)
        .onAppear { setup() }
        .onReceive(ticker) { tick($0) }
    }

    var current: CardioStep? { steps.indices.contains(index) ? steps[index] : nil }

    var stepView: some View {
        VStack(spacing: 4) {
            if let s = current {
                Text("Étape \(index + 1)/\(steps.count)").font(.caption2).foregroundStyle(.secondary)
                Text(s.label).font(.headline).lineLimit(2).multilineTextAlignment(.center)
                if let end = stepEnd {
                    let left = max(0, Int(end.timeIntervalSince(now)))
                    Text(String(format: "%d:%02d", left / 60, left % 60)).font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                }
                HStack {
                    Image(systemName: "heart.fill")
                    Text("\(Int(workout.heartRate))").font(.title3.monospacedDigit())
                    if let lo = s.hrLow, let hi = s.hrHigh { Text("\(lo)–\(hi)").font(.caption2).foregroundStyle(.secondary) }
                }
                .foregroundStyle(zoneColor(s))
            } else if !plan.blocks.isEmpty {
                // Mobilité : liste des exercices à enchaîner
                ScrollView {
                    ForEach(plan.blocks) { b in
                        Text("\(b.name) · \(b.sets) × \(b.repsLabel)").font(.caption2).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Button("Terminé") { finished = true }.tint(Theme.accent)
                }
            }
        }
    }

    func zoneColor(_ s: CardioStep) -> Color {
        guard workout.heartRate > 0, let lo = s.hrLow, let hi = s.hrHigh else { return Theme.zoneColor(s.zone) }
        if workout.heartRate > Double(hi) + 3 { return Theme.accent }
        if workout.heartRate < Double(lo) - 5 { return Theme.energy }
        return Theme.recoveryHigh
    }

    var finishView: some View {
        VStack(spacing: 6) {
            Text("Séance terminée").font(.headline)
            Text("Effort ressenti : \(Int(rpe))/10").font(.body.monospacedDigit())
                .focusable()
                .digitalCrownRotation($rpe, from: 1, through: 10, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
            Button(saving ? "Enregistrement…" : "Enregistrer") { save() }.tint(Theme.accent).disabled(saving)
        }
    }

    var controlPage: some View {
        VStack(spacing: 8) {
            if let s = workout.startDate { Text(timerInterval: s...Date.distantFuture, countsDown: false).font(.title3.monospacedDigit()) }
            Button("Étape suivante") { advance() }
            Button("Terminer") { finished = true }.tint(Theme.accent)
            Button("Abandonner", role: .destructive) { workout.discard(); model.runningPlan = nil }
        }
        .buttonStyle(.bordered)
    }

    func setup() {
        steps = plan.cardio?.flattened ?? []
        if let s = steps.first { stepEnd = Date().addingTimeInterval(s.minutes * 60) }
        Task { await workout.start(kind: plan.kind) }
    }

    func advance() {
        index += 1
        if let s = current {
            stepEnd = Date().addingTimeInterval(s.minutes * 60)
            WKInterfaceDevice.current().play(s.kind == .work ? .start : .stop)
        } else {
            stepEnd = nil
            finished = true
            WKInterfaceDevice.current().play(.success)
        }
    }

    func tick(_ t: Date) {
        now = t
        if let end = stepEnd, end <= t { advance() }
        // Alerte douce si la FC sort nettement de la zone (au plus toutes les 60 s)
        if let s = current, s.kind == .work, let hi = s.hrHigh, workout.heartRate > Double(hi) + 5,
           t.timeIntervalSince(lastZoneAlert) > 60 {
            lastZoneAlert = t
            WKInterfaceDevice.current().play(.directionDown)
        }
    }

    func save() {
        saving = true
        Task {
            let started = workout.startDate ?? Date()
            let r = await workout.end()
            let s = CompletedSessionData(planID: plan.id, kind: plan.kind, start: started, end: Date(), sessionRPE: rpe,
                                         avgHR: r.avgHR, energy: r.energy)
            await MainActor.run { model.finish(s) }
        }
    }
}
