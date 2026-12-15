import SwiftUI
import WatchKit

/// Cardio guidé par étapes (ou course libre GPS) : FC et zone en direct, allure, distance, puissance,
/// dynamique de course de l'Ultra, tours au kilomètre, alertes haptiques.
/// Écran toujours activé : poignet baissé, l'affichage passe en mode sobre (pas de secondes, couleurs atténuées).
struct CardioWorkoutView: View {
    @EnvironmentObject var model: WatchModel
    @EnvironmentObject var workout: WorkoutManager
    @Environment(\.isLuminanceReduced) private var dimmed
    let plan: SessionPlan

    @State private var steps: [CardioStep] = []
    @State private var index = 0
    @State private var stepEnd: Date?
    @State private var pausedRemaining: TimeInterval?
    @State private var now = Date()
    @State private var finished = false
    @State private var rpe: Double = 5
    @State private var saving = false
    @State private var lastZoneAlert = Date.distantPast
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var isFreeRun: Bool { plan.cardio == nil && plan.blocks.isEmpty }
    var isRunLike: Bool { [.running, .walking, .hiking].contains(plan.kind.sport) }

    var body: some View {
        TabView {
            if finished { finishView } else { mainView }
            if isRunLike || isFreeRun { runDynamicsPage }
            lapsPage
            controlPage
        }
        .tabViewStyle(.verticalPage)
        .onAppear { setup() }
        .onReceive(ticker) { tick($0) }
        .onChange(of: workout.isPaused) { _, paused in handlePause(paused) }
    }

    var current: CardioStep? { steps.indices.contains(index) ? steps[index] : nil }

    // MARK: Écran principal

    @ViewBuilder var mainView: some View {
        if !plan.blocks.isEmpty && plan.cardio == nil {
            mobilityList
        } else {
            VStack(spacing: 2) {
                header
                bigTimer
                heartRow
                HStack {
                    metric(workout.paceSecondsPerKm.map { Formatting.pace($0).replacingOccurrences(of: "/km", with: "") } ?? "—", "Allure")
                    Spacer()
                    metric(Formatting.number(workout.distance / 1000, decimals: 2), "km")
                }
                if workout.isPaused {
                    Text("EN PAUSE").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(Theme.accent)
                }
            }
            .padding(.horizontal, 4)
            .opacity(dimmed ? 0.75 : 1)
        }
    }

    var header: some View {
        HStack {
            if let s = current {
                Text("\(index + 1)/\(steps.count) · \(s.label)").lineLimit(1)
            } else {
                Text(isFreeRun ? "Course libre" : plan.title).lineLimit(1)
            }
            Spacer()
            if workout.usesGPS {
                Image(systemName: (workout.gpsAccuracy ?? 99) < 20 ? "location.fill" : "location")
                    .foregroundStyle((workout.gpsAccuracy ?? 99) < 20 ? Theme.recoveryHigh : Theme.textSecondary)
            }
        }
        .font(.system(size: 11, weight: .semibold, design: .rounded))
        .foregroundStyle(dimmed ? Theme.textSecondary : Theme.accent)
    }

    @ViewBuilder var bigTimer: some View {
        if let end = stepEnd, current != nil {
            let left = max(0, Int((pausedRemaining ?? end.timeIntervalSince(now))))
            Text(dimmed ? String(format: "%d min", (left + 59) / 60) : String(format: "%d:%02d", left / 60, left % 60))
                .font(.system(size: 44, weight: .heavy, design: .rounded).monospacedDigit())
                .minimumScaleFactor(0.6)
        } else if let s = workout.startDate {
            if dimmed {
                Text(s, style: .relative).font(.system(size: 30, weight: .heavy, design: .rounded))
            } else {
                Text(timerInterval: s...Date.distantFuture, countsDown: false)
                    .font(.system(size: 44, weight: .heavy, design: .rounded).monospacedDigit())
            }
        }
    }

    var heartRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "heart.fill")
            Text("\(Int(workout.heartRate))").font(.system(.title2, design: .rounded).weight(.bold)).monospacedDigit()
            if let s = current, let lo = s.hrLow, let hi = s.hrHigh {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Z\(s.zone)").font(.system(size: 11, weight: .heavy))
                    Text("\(lo)–\(hi)").font(.system(size: 10)).foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
        }
        .foregroundStyle(dimmed ? Theme.textSecondary : zoneColor)
    }

    func metric(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
            Text(caption.uppercased()).font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.textSecondary)
        }
    }

    var zoneColor: Color {
        guard let s = current, workout.heartRate > 0, let lo = s.hrLow, let hi = s.hrHigh else { return Theme.recoveryHigh }
        if workout.heartRate > Double(hi) + 3 { return Theme.fire }
        if workout.heartRate < Double(lo) - 5 { return Theme.energy }
        return Theme.recoveryHigh
    }

    var mobilityList: some View {
        ScrollView {
            ForEach(plan.blocks) { b in
                HStack {
                    Text(b.name).font(.caption2.weight(.semibold))
                    Spacer()
                    Text("\(b.sets)×\(b.repsLabel)").font(.caption2).foregroundStyle(Theme.accent)
                }
            }
            Button("Terminé") { finished = true }.tint(Theme.accent)
        }
    }

    // MARK: Dynamique de course (capteurs Ultra)

    var runDynamicsPage: some View {
        VStack(spacing: 6) {
            Text("DYNAMIQUE DE COURSE").font(.system(size: 10, weight: .heavy)).foregroundStyle(Theme.accent)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                dyn(workout.power.map { "\(Int($0)) W" }, "Puissance")
                dyn(workout.cadence.map { "\(Int($0))" }, "Cadence pas/min")
                dyn(workout.strideLength.map { Formatting.number($0, decimals: 2) + " m" }, "Foulée")
                dyn(workout.groundContact.map { "\(Int($0)) ms" }, "Contact sol")
                dyn(workout.verticalOscillation.map { Formatting.number($0, decimals: 1) + " cm" }, "Oscillation")
                dyn(workout.activeEnergy > 0 ? "\(Int(workout.activeEnergy))" : nil, "kcal actives")
            }
        }
        .opacity(dimmed ? 0.7 : 1)
    }

    func dyn(_ v: String?, _ caption: String) -> some View {
        VStack(spacing: 0) {
            Text(v ?? "—").font(.system(.body, design: .rounded).weight(.bold)).monospacedDigit()
            Text(caption).font(.system(size: 9)).foregroundStyle(Theme.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    // MARK: Tours

    var lapsPage: some View {
        List {
            Button { workout.markLap() } label: { Label("Tour manuel", systemImage: "flag.checkered") }.tint(Theme.accent)
            ForEach(workout.laps.reversed()) { lap in
                HStack {
                    Text("Tour \(lap.id)").font(.caption2)
                    Spacer()
                    Text(lap.meters > 100 ? Formatting.pace(lap.paceSecondsPerKm) : Formatting.minutes(Int(lap.seconds / 60)))
                        .font(.caption2.monospacedDigit()).foregroundStyle(Theme.accent)
                }
            }
        }
    }

    // MARK: Fin

    var finishView: some View {
        VStack(spacing: 6) {
            Text("Séance terminée").font(.headline)
            if workout.distance > 100 {
                Text("\(Formatting.number(workout.distance / 1000, decimals: 2)) km").font(.title3.monospacedDigit()).foregroundStyle(Theme.accent)
            }
            Text("Effort ressenti : \(Int(rpe))/10").font(.body.monospacedDigit())
                .focusable()
                .digitalCrownRotation($rpe, from: 1, through: 10, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
            Button(saving ? "Enregistrement…" : "Enregistrer") { save() }.tint(Theme.accent).disabled(saving)
        }
    }

    var controlPage: some View {
        VStack(spacing: 8) {
            if let s = workout.startDate { Text(timerInterval: s...Date.distantFuture, countsDown: false).font(.title3.monospacedDigit()) }
            Button(workout.isPaused ? "Reprendre" : "Pause") { workout.togglePause() }
            if current != nil { Button("Étape suivante") { advance() } }
            Button("Terminer") { finished = true }.tint(Theme.accent)
            Button("Abandonner", role: .destructive) { workout.discard(); model.runningPlan = nil }
        }
        .buttonStyle(.bordered)
    }

    // MARK: Logique

    func setup() {
        steps = plan.cardio?.flattened ?? []
        if let s = steps.first { stepEnd = Date().addingTimeInterval(s.minutes * 60) }
        Task { await workout.start(kind: plan.kind) }
    }

    func handlePause(_ paused: Bool) {
        if paused, let end = stepEnd {
            pausedRemaining = max(0, end.timeIntervalSince(Date()))
        } else if !paused, let left = pausedRemaining {
            stepEnd = Date().addingTimeInterval(left)
            pausedRemaining = nil
        }
    }

    func advance() {
        index += 1
        pausedRemaining = nil
        if let s = current {
            stepEnd = Date().addingTimeInterval(s.minutes * 60)
            WKInterfaceDevice.current().play(s.kind == .work ? .start : .stop)
        } else {
            stepEnd = nil
            if !steps.isEmpty {
                finished = true
                WKInterfaceDevice.current().play(.success)
            }
        }
    }

    func tick(_ t: Date) {
        now = t
        guard !workout.isPaused else { return }
        if let end = stepEnd, end <= t { advance() }
        // 10 s avant un changement d'étape : préavis haptique
        if let end = stepEnd, Int(end.timeIntervalSince(t)) == 10 { WKInterfaceDevice.current().play(.directionUp) }
        // FC nettement hors zone (au plus toutes les 60 s)
        if let s = current, s.kind == .work, let hi = s.hrHigh, let lo = s.hrLow, t.timeIntervalSince(lastZoneAlert) > 60 {
            if workout.heartRate > Double(hi) + 5 { lastZoneAlert = t; WKInterfaceDevice.current().play(.directionDown) }
            else if workout.heartRate > 0 && workout.heartRate < Double(lo) - 8 && t.timeIntervalSince(stepEnd?.addingTimeInterval(-s.minutes * 60) ?? t) > 90 {
                lastZoneAlert = t; WKInterfaceDevice.current().play(.directionUp)
            }
        }
    }

    func save() {
        saving = true
        Task {
            let started = workout.startDate ?? Date()
            let r = await workout.end()
            let s = CompletedSessionData(planID: plan.id, kind: plan.kind, start: started, end: Date(), sessionRPE: rpe,
                                         notes: workout.distance > 100 ? "Distance \(Formatting.number(workout.distance / 1000, decimals: 2)) km" : "",
                                         avgHR: r.avgHR, energy: r.energy)
            await MainActor.run { model.finish(s) }
        }
    }
}
