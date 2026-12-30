import SwiftUI

struct ProgramView: View {
    @EnvironmentObject var model: AppModel

    var position: ProgramPosition { ProgramEngine.position(start: model.profileEntity.programStart, on: Date()) }

    var projection: [ProgramEngine.DayProjection] {
        let monday = ProgramEngine.mondayOfWeek(Date())
        let byDay = Dictionary(grouping: model.workouts.filter { $0.start >= monday }) { Calendar.current.startOfDay(for: $0.start) }
            .mapValues { $0.compactMap(ProgramEngine.slot(for:)) }
        return ProgramEngine.projectWeek(containing: Date(), profile: model.profile, doneByDay: byDay, shifts: model.shifts,
                                         emphasis: model.adaptation?.emphasis)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(position.label).font(.headline)
                        Text(position.block.focus).font(.subheadline).foregroundStyle(.secondary)
                        BlockTimeline(position: position)
                    }
                    .padding(.vertical, 4)
                } header: { Text("Cycle de 12 semaines") }

                if let a = model.adaptation {
                    Section {
                        Label(a.verdict.label, systemImage: a.verdict.symbol).font(.headline).foregroundStyle(Theme.accent)
                        ForEach(a.reasons, id: \.self) { Text($0).font(.footnote) }
                        if a.overtraining.level > 0 {
                            Label(a.overtraining.label, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.recoveryLow)
                        }
                    } header: { Text("Adaptation automatique") } footer: {
                        Text("Recalculée chaque jour à partir de la semaine écoulée (assiduité, charge, récupération, force) et du mois écoulé (VO2 max, FC de repos, VFC, 1RM estimés).")
                    }
                }

                Section {
                    ForEach(projection) { d in
                        HStack(spacing: 12) {
                            VStack {
                                Text(Formatting.shortDay(d.date)).font(.caption.weight(.semibold))
                                    .foregroundStyle(Calendar.current.isDateInToday(d.date) ? Theme.accent : .primary)
                            }
                            .frame(width: 56, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                if let s = d.shift {
                                    Label(s.label, systemImage: "flame.fill").foregroundStyle(Theme.accent)
                                }
                                if !d.done.isEmpty {
                                    Label(d.done.map(\.label).joined(separator: " + "), systemImage: "checkmark.circle.fill")
                                        .foregroundStyle(Theme.recoveryHigh)
                                }
                                if let slot = d.slot {
                                    Label(slot.label, systemImage: "circle.dashed")
                                } else if d.shift == nil && d.done.isEmpty {
                                    Text(d.availableMinutes < 20 ? "Repos" : "Libre / récupération").foregroundStyle(.secondary)
                                }
                            }
                            .font(.subheadline)
                        }
                    }
                } header: {
                    Text("Semaine en cours")
                } footer: {
                    Text("Projection indicative. Chaque matin, la séance est recalculée selon votre récupération, vos gardes, vos douleurs et les muscles sollicités récemment.")
                }

                Section("Modèle hebdomadaire") {
                    ForEach(Array(ProgramEngine.weeklyTemplate(profile: model.profile, emphasis: model.adaptation?.emphasis).enumerated()), id: \.offset) { i, s in
                        LabeledContent("Priorité \(i + 1)", value: s.label)
                    }
                    Text("Basé sur \(model.profile.availability.trainingDaysPerWeek) jour(s) disponible(s) par semaine (Profil › Disponibilités).")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("Principes") {
                    Text("• Semaines 1 à 3 : charge progressive (moins de répétitions en réserve, +1 série en semaine 3).\n• Semaine 4 : allégée (−40 % de volume) pour assimiler.\n• Exercice principal en alternance A/B d'une semaine à l'autre ; exercices accessoires, circuits et formats cardio différents à chaque séance.\n• Charges ajustées par double progression : objectif atteint avec le RIR cible → charge augmentée.")
                        .font(.footnote)
                    Button("Redémarrer le programme cette semaine", role: .destructive) { model.restartProgram() }
                }
            }
            .navigationTitle("Programme")
        }
    }
}

struct BlockTimeline: View {
    var position: ProgramPosition

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<12, id: \.self) { w in
                let current = w == position.block.rawValue * 4 + position.weekInBlock - 1
                let past = w < position.block.rawValue * 4 + position.weekInBlock - 1
                RoundedRectangle(cornerRadius: 3)
                    .fill(current ? Theme.accent : (past ? Theme.accent.opacity(0.4) : Color.secondary.opacity(0.2)))
                    .frame(height: w % 4 == 3 ? 10 : 16)
            }
        }
        .frame(height: 16)
        .accessibilityLabel(position.label)
    }
}
