import SwiftUI
import Charts

struct ProgressTabView: View {
    @EnvironmentObject var model: AppModel
    @State private var tab = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Vue", selection: $tab) {
                    Text("Tendances").tag(0)
                    Text("Bilans").tag(3)
                    Text("Records").tag(1)
                    Text("Historique").tag(2)
                }
                .pickerStyle(.segmented)
                .padding()
                switch tab {
                case 0: TrendsView()
                case 1: RecordsView()
                case 3: ReviewsView()
                default: HistoryView()
                }
            }
            .navigationTitle("Progrès")
        }
    }
}

struct TrendsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let reports = model.dailyReports.suffix(28)
        let metrics = model.metrics
        let cardio = ProgressionEngine.cardioProgress(metrics: metrics, workouts: model.workouts,
                                                      restingHR: model.report?.restingHRUsed ?? 60, now: Date())
        let strength = ProgressionEngine.strengthTrends(sets: model.allSets)
        let hardSets = ProgressionEngine.weeklyHardSets(sets: model.allSets, now: Date())
        ScrollView {
            VStack(spacing: 16) {
                Card(title: "Récupération (28 j)", systemImage: "heart.fill") {
                    if reports.isEmpty { emptyText } else {
                        Chart(Array(reports), id: \.day) { r in
                            if let v = r.recovery {
                                BarMark(x: .value("Jour", r.day, unit: .day), y: .value("Score", v))
                                    .foregroundStyle(Theme.recoveryColor(v))
                            }
                        }
                        .chartYScale(domain: 0...100)
                        .frame(height: 160)
                    }
                }
                Card(title: "VFC et FC de repos (90 j)", systemImage: "waveform.path.ecg") {
                    let hrv = metrics.compactMap { m in m.hrvSDNN.map { (m.date, $0) } }
                    if hrv.isEmpty { emptyText } else {
                        Chart {
                            ForEach(hrv, id: \.0) { d, v in
                                LineMark(x: .value("Jour", d, unit: .day), y: .value("VFC", v), series: .value("Série", "VFC (ms)"))
                                    .foregroundStyle(Theme.energy)
                                    .interpolationMethod(.catmullRom)
                            }
                            ForEach(metrics.compactMap { m in m.restingHR.map { (m.date, $0) } }, id: \.0) { d, v in
                                LineMark(x: .value("Jour", d, unit: .day), y: .value("FC repos", v), series: .value("Série", "FC repos (bpm)"))
                                    .foregroundStyle(Theme.accent)
                            }
                            if let b = model.report?.baselines.reference(for: .lnHRV) {
                                RuleMark(y: .value("Normale VFC", exp(b.mean)))
                                    .lineStyle(StrokeStyle(dash: [4]))
                                    .foregroundStyle(Theme.energy.opacity(0.6))
                            }
                        }
                        .frame(height: 180)
                        Text("Bleu : VFC (ms), pointillés = votre normale. Rouge : FC de repos (bpm).").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Card(title: "Sommeil (14 nuits)", systemImage: "bed.double.fill") {
                    let sleep = metrics.suffix(14).compactMap { m in m.sleepAsleep.map { (m.date, $0) } }
                    if sleep.isEmpty { emptyText } else {
                        Chart {
                            ForEach(sleep, id: \.0) { d, h in
                                BarMark(x: .value("Nuit", d, unit: .day), y: .value("Heures", h)).foregroundStyle(Theme.sleep)
                            }
                            RuleMark(y: .value("Besoin", model.profile.sleepNeedHours))
                                .lineStyle(StrokeStyle(dash: [4])).foregroundStyle(.secondary)
                        }
                        .frame(height: 150)
                    }
                }
                Card(title: "Charge d'entraînement (42 j)", systemImage: "chart.bar.fill") {
                    if let l = model.report?.load {
                        let days = Array(l.dailyLoads.suffix(42).enumerated())
                        Chart(days, id: \.offset) { i, v in
                            BarMark(x: .value("Jour", Calendar.current.date(byAdding: .day, value: i - 41, to: Calendar.current.startOfDay(for: Date()))!, unit: .day),
                                    y: .value("UA", v))
                                .foregroundStyle(Theme.accent.gradient)
                        }
                        .frame(height: 150)
                        Text("Ratio aigu/chronique : \(l.acwr.map { Formatting.number($0, decimals: 2) } ?? "—") · \(l.acwrZone)").font(.caption)
                    } else { emptyText }
                }
                Card(title: "Progression cardiovasculaire", systemImage: "lungs.fill") {
                    if !cardio.vo2maxPoints.isEmpty {
                        Chart(cardio.vo2maxPoints) { p in
                            LineMark(x: .value("Jour", p.date, unit: .day), y: .value("VO2 max", p.value)).foregroundStyle(Theme.recoveryHigh)
                            PointMark(x: .value("Jour", p.date, unit: .day), y: .value("VO2 max", p.value)).foregroundStyle(Theme.recoveryHigh)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .frame(height: 140)
                    }
                    ForEach(cardio.summary, id: \.self) { Text("• " + $0).font(.footnote) }
                }
                Card(title: "Progression musculaire (1RM estimé)", systemImage: "dumbbell.fill") {
                    if strength.isEmpty {
                        Text("Enregistrez vos séries (iPhone ou montre) pour suivre vos 1RM estimés.").font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Chart {
                            ForEach(strength.prefix(4)) { t in
                                ForEach(t.points) { p in
                                    LineMark(x: .value("Jour", p.date, unit: .day), y: .value("1RM", p.value), series: .value("Exercice", t.name))
                                        .foregroundStyle(by: .value("Exercice", t.name))
                                    PointMark(x: .value("Jour", p.date, unit: .day), y: .value("1RM", p.value))
                                        .foregroundStyle(by: .value("Exercice", t.name))
                                }
                            }
                        }
                        .frame(height: 180)
                        ForEach(strength.prefix(6)) { t in
                            HStack {
                                Text(t.name).font(.footnote)
                                Spacer()
                                Text(t.points.last.map { Formatting.kg($0.value) } ?? "").font(.footnote.monospacedDigit())
                                if let c = t.changePercent {
                                    Text(Formatting.signed(c) + " %").font(.footnote.monospacedDigit())
                                        .foregroundStyle(c >= 0 ? Theme.recoveryHigh : Theme.recoveryLow)
                                }
                            }
                        }
                    }
                }
                Card(title: "Volume hebdomadaire (séries difficiles, 7 j)", systemImage: "square.stack.3d.up.fill") {
                    if hardSets.isEmpty { emptyText } else {
                        Chart(hardSets.sorted { $0.value > $1.value }, id: \.key) { k, v in
                            BarMark(x: .value("Séries", v), y: .value("Groupe", k.label)).foregroundStyle(Theme.fatigue)
                        }
                        .frame(height: CGFloat(28 * hardSets.count + 20))
                        Text("Repère courant : 10 à 20 séries par groupe musculaire et par semaine pour l'hypertrophie.").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            .padding()
        }
    }

    var emptyText: some View {
        Text("Pas encore assez de données.").font(.footnote).foregroundStyle(.secondary)
    }
}

struct RecordsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let prs = ProgressionEngine.personalRecords(sets: model.allSets, workouts: model.workouts, metrics: model.metrics)
        List {
            if prs.isEmpty {
                Text("Vos records apparaîtront ici au fil des séances.").foregroundStyle(.secondary)
            }
            ForEach(prs) { p in
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title).font(.subheadline.weight(.semibold))
                    HStack {
                        Text(p.value).font(.headline.monospacedDigit()).foregroundStyle(Theme.accent)
                        Spacer()
                        Text(Formatting.shortDay(p.date)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

struct HistoryView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List {
            Section("Séances Adaptive Coach") {
                let logs = model.sessionLogs
                if logs.isEmpty { Text("Aucune séance enregistrée.").foregroundStyle(.secondary) }
                ForEach(logs) { l in
                    NavigationLink {
                        SessionLogDetail(log: l)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(l.kind.label).font(.subheadline.weight(.semibold))
                            Text("\(Formatting.shortDay(l.start)) · \(Int(l.end.timeIntervalSince(l.start) / 60)) min · RPE \(l.sessionRPE.map { String(Int($0)) } ?? "—") · \(l.sets.count) série(s)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { idx in idx.map { logs[$0] }.forEach(model.deleteSession) }
            }
            Section("Entraînements Apple Santé (90 j)") {
                ForEach(Array(model.workouts.filter { !$0.sourceIsApp }.reversed())) { w in
                    HStack {
                        Image(systemName: w.sport.symbol).foregroundStyle(Theme.accent).frame(width: 28)
                        VStack(alignment: .leading) {
                            Text(w.sport.label).font(.subheadline.weight(.semibold))
                            Text(detail(w)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    func detail(_ w: WorkoutRecord) -> String {
        var parts = [Formatting.shortDay(w.start), "\(Int(w.durationMinutes)) min"]
        if let d = w.distance, d > 100 { parts.append(Formatting.number(d / 1000, decimals: 1) + " km") }
        if let p = w.paceSecondsPerKm, w.sport == .running { parts.append(Formatting.pace(p)) }
        if let hr = w.avgHR { parts.append("\(Int(hr)) bpm") }
        if let e = w.appleEffort { parts.append("effort \(Int(e))/10") }
        let l = LoadEngine.load(of: w, maxHR: model.report?.maxHRUsed ?? 185, restingHR: model.report?.restingHRUsed ?? 60)
        parts.append("\(Int(l.load)) UA")
        return parts.joined(separator: " · ")
    }
}

struct SessionLogDetail: View {
    var log: SessionLogEntity

    var body: some View {
        List {
            Section {
                LabeledContent("Date", value: Formatting.dayLabel(log.start))
                LabeledContent("Durée", value: "\(Int(log.end.timeIntervalSince(log.start) / 60)) min")
                LabeledContent("RPE séance", value: log.sessionRPE.map { "\(Int($0))/10" } ?? "—")
                if !log.notes.isEmpty { Text(log.notes) }
            }
            let grouped = Dictionary(grouping: log.sets, by: \.exerciseID)
            ForEach(grouped.keys.sorted(), id: \.self) { id in
                Section(ExerciseLibrary.byID[id]?.name ?? id) {
                    ForEach(grouped[id]!.sorted { $0.setIndex < $1.setIndex }) { s in
                        HStack {
                            Text("Série \(s.setIndex + 1)")
                            Spacer()
                            Text(s.durationSeconds.map { "\($0) s" } ?? "\(s.reps) × \(s.load == 0 ? "PDC" : Formatting.kg(s.load))").monospacedDigit()
                            if let r = s.rir { Text("RIR \(r)").foregroundStyle(.secondary) }
                        }
                    }
                }
            }
        }
        .navigationTitle(log.kind.label)
    }
}
