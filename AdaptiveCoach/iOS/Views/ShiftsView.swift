import SwiftUI

struct ShiftsView: View {
    @EnvironmentObject var model: AppModel
    @State private var editing: ShiftData?

    var body: some View {
        NavigationStack {
            List {
                let all = model.allShifts()
                let now = Date()
                Section {
                    Button { editing = ShiftData(start: defaultStart(), type: .full24) } label: {
                        Label("Ajouter une garde", systemImage: "plus.circle.fill")
                    }
                    Button { addRecurring() } label: {
                        Label("Répéter la dernière garde (même rythme, 4 semaines)", systemImage: "repeat")
                    }
                    .disabled(all.count < 2)
                } footer: {
                    Text("Veille de garde : séance modérée. Jour de garde : séance courte et interruptible. Lendemain de nuit : récupération, adaptée au nombre d'interventions.")
                }
                Section("À venir") {
                    let upcoming = all.filter { $0.end > now }.sorted { $0.start < $1.start }
                    if upcoming.isEmpty { Text("Aucune garde à venir.").foregroundStyle(.secondary) }
                    ForEach(upcoming) { s in row(s) }
                }
                Section("Passées") {
                    ForEach(all.filter { $0.end <= now }.prefix(20)) { s in row(s) }
                }
            }
            .navigationTitle("Gardes")
            .sheet(item: $editing) { s in ShiftEditor(shift: s) }
        }
    }

    func row(_ s: ShiftData) -> some View {
        Button { editing = s } label: {
            HStack {
                Image(systemName: s.type.includesNight ? "moon.stars.fill" : "sun.max.fill")
                    .foregroundStyle(Theme.accent).frame(width: 28)
                VStack(alignment: .leading) {
                    Text(s.type.label).font(.subheadline.weight(.semibold))
                    Text("\(Formatting.dayLabel(s.start)) · \(Formatting.time(s.start)) → \(Formatting.time(s.end))")
                        .font(.caption).foregroundStyle(.secondary)
                    if let n = s.nightInterventions { Text("\(n) intervention(s) de nuit").font(.caption2).foregroundStyle(.secondary) }
                }
            }
        }
        .buttonStyle(.plain)
        .swipeActions { Button("Supprimer", role: .destructive) { model.deleteShift(id: s.id) } }
    }

    func defaultStart() -> Date {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        return cal.date(bySettingHour: 8, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    /// Reproduit l'écart entre les deux dernières gardes (ex. 1 garde tous les 3 jours) sur 4 semaines.
    func addRecurring() {
        let sorted = model.allShifts().sorted { $0.start < $1.start }
        guard sorted.count >= 2 else { return }
        let last = sorted[sorted.count - 1]
        let gap = last.start.timeIntervalSince(sorted[sorted.count - 2].start)
        guard gap >= 86400 else { return }
        var next = last.start.addingTimeInterval(gap)
        let limit = Date().addingTimeInterval(28 * 86400)
        while next < limit {
            model.saveShift(ShiftData(start: next, type: last.type))
            next = next.addingTimeInterval(gap)
        }
    }
}

struct ShiftEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var shift: ShiftData
    @State private var hasInterventions = false

    var body: some View {
        NavigationStack {
            Form {
                Picker("Type", selection: $shift.type) {
                    ForEach(ShiftType.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                DatePicker("Début", selection: $shift.start)
                LabeledContent("Fin", value: "\(Formatting.dayLabel(shift.end)) \(Formatting.time(shift.end))")
                if shift.type.includesNight && shift.start < Date() {
                    Section("Après la garde") {
                        Toggle("Renseigner les interventions de nuit", isOn: $hasInterventions)
                        if hasInterventions {
                            Stepper("Interventions de nuit : \(shift.nightInterventions ?? 0)",
                                    value: Binding(get: { shift.nightInterventions ?? 0 }, set: { shift.nightInterventions = $0 }), in: 0...15)
                            Stepper("Sommeil estimé : \(Formatting.hours(shift.sleptHours ?? 0))",
                                    value: Binding(get: { shift.sleptHours ?? 0 }, set: { shift.sleptHours = $0 }), in: 0...10, step: 0.5)
                        }
                    }
                }
            }
            .navigationTitle("Garde")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        if !hasInterventions { shift.nightInterventions = nil; shift.sleptHours = nil }
                        model.saveShift(shift)
                        dismiss()
                    }
                }
            }
            .onAppear { hasInterventions = shift.nightInterventions != nil }
        }
    }
}
