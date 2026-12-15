import SwiftUI
import WatchKit

/// Musculation au poignet : séries, répétitions, charge (Couronne digitale), RIR, récupération avec alertes haptiques.
struct StrengthWorkoutView: View {
    @EnvironmentObject var model: WatchModel
    @EnvironmentObject var workout: WorkoutManager
    let plan: SessionPlan

    enum Phase { case work, rir, rest, done }

    @State private var blockIndex = 0
    @State private var setIndex = 0
    @State private var load: Double = 0
    @State private var reps: Int = 8
    @State private var phase: Phase = .work
    @State private var restEnd: Date?
    @State private var timedEnd: Date?
    @State private var warned = false
    @State private var logs: [SetLog] = []
    @State private var now = Date()
    @State private var rpe: Double = 6
    @State private var saving = false
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var block: StrengthBlock? { plan.blocks.indices.contains(blockIndex) ? plan.blocks[blockIndex] : nil }

    var body: some View {
        TabView {
            mainPage
            metricsPage
            controlPage
        }
        .tabViewStyle(.verticalPage)
        .onAppear { setup() }
        .onReceive(ticker) { tick($0) }
    }

    // MARK: Page principale

    @ViewBuilder var mainPage: some View {
        switch phase {
        case .work:
            if let b = block { workView(b) }
        case .rir:
            rirView
        case .rest:
            restView
        case .done:
            finishView
        }
    }

    func workView(_ b: StrengthBlock) -> some View {
        VStack(spacing: 4) {
            Text("\(blockIndex + 1)/\(plan.blocks.count) · Série \(setIndex + 1)/\(b.sets)").font(.caption2).foregroundStyle(.secondary)
            Text(b.name).font(.headline).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7)
            if let d = b.durationSeconds {
                if let end = timedEnd {
                    Text("\(max(0, Int(end.timeIntervalSince(now)))) s").font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                } else {
                    Button("Lancer \(d) s") { timedEnd = Date().addingTimeInterval(Double(d)); WKInterfaceDevice.current().play(.start) }
                }
            } else {
                HStack {
                    Button { load = max(0, load - 2.5) } label: { Image(systemName: "minus") }.frame(width: 36)
                    Text(load == 0 ? "PDC" : Formatting.kg(load))
                        .font(.title3.monospacedDigit().bold())
                        .frame(maxWidth: .infinity)
                        .focusable()
                        .digitalCrownRotation($load, from: 0, through: 400, by: 0.5, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
                    Button { load += 2.5 } label: { Image(systemName: "plus") }.frame(width: 36)
                }
                HStack {
                    Button { reps = max(0, reps - 1) } label: { Image(systemName: "minus") }.frame(width: 36)
                    Text("\(reps) reps").font(.body.monospacedDigit()).frame(maxWidth: .infinity)
                    Button { reps += 1 } label: { Image(systemName: "plus") }.frame(width: 36)
                }
                Text("Objectif \(b.repsLabel) · RIR \(b.targetRIR)").font(.caption2).foregroundStyle(.secondary)
            }
            Button {
                if b.durationSeconds != nil { record(b, rir: nil) } else { phase = .rir }
            } label: { Label("Série faite", systemImage: "checkmark") }
                .tint(Theme.recoveryHigh)
        }
        .buttonStyle(.bordered)
    }

    var rirView: some View {
        VStack(spacing: 6) {
            Text("Répétitions en réserve ?").font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]) {
                ForEach(0...5, id: \.self) { r in
                    Button(r == 5 ? "5+" : "\(r)") { if let b = block { record(b, rir: r) } }
                        .tint(r <= 1 ? Theme.accent : (r <= 3 ? Theme.recoveryMid : Theme.recoveryHigh))
                }
            }
            Text("0 = échec, 2 = encore 2 reps possibles").font(.caption2).foregroundStyle(.secondary)
        }
    }

    var restView: some View {
        VStack(spacing: 6) {
            Text("Récupération").font(.headline)
            if let end = restEnd {
                Text("\(max(0, Int(end.timeIntervalSince(now))))").font(.system(size: 52, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.energy)
            }
            if let b = block {
                Text("Ensuite : \(b.name)").font(.caption2).lineLimit(2)
                Text("Série \(setIndex + 1)/\(b.sets) · \(b.repsLabel) · \(load == 0 ? "PDC" : Formatting.kg(load))").font(.caption2).foregroundStyle(.secondary)
            }
            HStack {
                Button("+30 s") { restEnd = (restEnd ?? Date()).addingTimeInterval(30); warned = false }
                Button("Go") { endRest() }.tint(Theme.accent)
            }
        }
        .buttonStyle(.bordered)
    }

    var finishView: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text("Séance terminée").font(.headline)
                Text("\(logs.count) séries").font(.caption)
                Text("Effort ressenti : \(Int(rpe))/10").font(.body.monospacedDigit())
                    .focusable()
                    .digitalCrownRotation($rpe, from: 1, through: 10, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                Text("Tournez la Couronne").font(.caption2).foregroundStyle(.secondary)
                Button(saving ? "Enregistrement…" : "Enregistrer") { save() }.tint(Theme.accent).disabled(saving)
            }
        }
    }

    // MARK: Autres pages

    var metricsPage: some View {
        VStack(spacing: 6) {
            if let s = workout.startDate {
                Text(timerInterval: s...Date.distantFuture, countsDown: false).font(.title2.monospacedDigit())
            }
            Label("\(Int(workout.heartRate)) bpm", systemImage: "heart.fill").foregroundStyle(Theme.accent).font(.title3.monospacedDigit())
            Text("\(Int(workout.activeEnergy)) kcal").font(.body.monospacedDigit())
            Text("\(logs.count) séries").font(.caption).foregroundStyle(.secondary)
        }
    }

    var controlPage: some View {
        VStack(spacing: 8) {
            Button("Exercice suivant") { nextBlock() }
            Button("Terminer la séance") { phase = .done }.tint(Theme.accent)
            Button("Abandonner", role: .destructive) { workout.discard(); model.runningPlan = nil }
        }
        .buttonStyle(.bordered)
    }

    // MARK: Logique

    func setup() {
        if let b = block { load = b.load ?? 0; reps = b.repsMax }
        Task { await workout.start(kind: plan.kind) }
    }

    func record(_ b: StrengthBlock, rir: Int?) {
        logs.append(SetLog(exerciseID: b.exerciseID, date: Date(), setIndex: setIndex, load: load,
                           reps: b.durationSeconds == nil ? reps : 1, rir: rir, durationSeconds: b.durationSeconds))
        timedEnd = nil
        if setIndex + 1 < b.sets {
            setIndex += 1
            startRest(b.restSeconds)
        } else {
            let rest = b.restSeconds
            nextBlock()
            if phase != .done { startRest(min(rest, 120)) }
        }
    }

    func startRest(_ seconds: Int) {
        restEnd = Date().addingTimeInterval(Double(seconds))
        warned = false
        phase = .rest
        WKInterfaceDevice.current().play(.success)
    }

    func endRest() {
        restEnd = nil
        phase = .work
        WKInterfaceDevice.current().play(.start)
    }

    func nextBlock() {
        blockIndex += 1
        setIndex = 0
        if let b = block {
            load = b.load ?? 0
            reps = b.repsMax
            phase = .work
            WKInterfaceDevice.current().play(.notification)   // changement d'exercice
        } else {
            phase = .done
        }
    }

    func tick(_ t: Date) {
        now = t
        if phase == .rest, let end = restEnd {
            let left = end.timeIntervalSince(t)
            if left <= 10 && !warned { warned = true; WKInterfaceDevice.current().play(.directionUp) }
            if left <= 0 { endRest() }
        }
        if let end = timedEnd, end <= t, let b = block {
            WKInterfaceDevice.current().play(.success)
            record(b, rir: nil)
        }
    }

    func save() {
        saving = true
        Task {
            let started = workout.startDate ?? Date().addingTimeInterval(-Double(plan.durationMinutes * 60))
            let result = await workout.end()
            let s = CompletedSessionData(planID: plan.id, kind: plan.kind, start: started, end: Date(), sessionRPE: rpe,
                                         sets: logs, avgHR: result.avgHR, energy: result.energy)
            await MainActor.run { model.finish(s) }
        }
    }
}
