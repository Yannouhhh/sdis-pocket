import SwiftUI

struct CheckInView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var c = CheckInData(date: Date())
    @State private var overrideTime = false
    @State private var minutes = 60

    var body: some View {
        NavigationStack {
            Form {
                Section("Comment vous sentez-vous ?") {
                    ScaleRow(title: "Forme générale", value: $c.feeling, low: "Très mauvaise", high: "Excellente")
                    ScaleRow(title: "Qualité du sommeil", value: $c.sleepQuality, low: "Très mauvaise", high: "Excellente")
                    ScaleRow(title: "Courbatures", value: $c.soreness, low: "Aucune", high: "Très fortes")
                    ScaleRow(title: "Stress", value: $c.stress, low: "Calme", high: "Très stressé")
                    ScaleRow(title: "Motivation", value: $c.motivation, low: "Faible", high: "Très forte")
                }
                Section {
                    Toggle("Je suis malade (fièvre, symptômes)", isOn: $c.illness)
                } footer: {
                    Text("Une maladie déclarée bloque toute séance intense.")
                }
                Section("Douleurs") {
                    ForEach(BodyRegion.allCases, id: \.self) { region in
                        let value = c.pains.first { $0.region == region }?.intensity ?? 0
                        Stepper(value: Binding(get: { value }, set: { setPain(region, $0) }), in: 0...10) {
                            HStack {
                                Text(region.label)
                                Spacer()
                                Text(value == 0 ? "—" : "\(value)/10").foregroundStyle(value >= 7 ? Theme.recoveryVeryLow : (value >= 4 ? Theme.recoveryLow : .secondary))
                            }
                        }
                    }
                }
                Section("Temps disponible aujourd'hui") {
                    Toggle("Différent de d'habitude", isOn: $overrideTime)
                    if overrideTime {
                        Stepper("\(minutes) min", value: $minutes, in: 0...180, step: 5)
                    }
                }
            }
            .navigationTitle("Bilan du matin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        c.date = Date()
                        c.availableMinutes = overrideTime ? minutes : nil
                        model.saveCheckIn(c)
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let existing = model.todayCheckIn() {
                    c = existing
                    if let m = existing.availableMinutes { overrideTime = true; minutes = m }
                } else {
                    minutes = model.profile.availability.minutes(for: Calendar.current.component(.weekday, from: Date()))
                }
            }
        }
    }

    func setPain(_ region: BodyRegion, _ v: Int) {
        c.pains.removeAll { $0.region == region }
        if v > 0 { c.pains.append(PainReport(region: region, intensity: v)) }
    }
}

struct ScaleRow: View {
    var title: String
    @Binding var value: Int
    var low: String
    var high: String

    var body: some View {
        VStack(alignment: .leading) {
            Text(title)
            Picker(title, selection: $value) {
                ForEach(1...5, id: \.self) { Text("\($0)").tag($0) }
            }
            .pickerStyle(.segmented)
            HStack { Text(low); Spacer(); Text(high) }.font(.caption2).foregroundStyle(.secondary)
        }
    }
}
