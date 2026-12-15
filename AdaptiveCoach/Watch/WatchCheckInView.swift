import SwiftUI
import WatchKit

/// Bilan du matin en 20 secondes, directement au poignet : forme, courbatures, maladie, douleur.
/// Transmis à l'iPhone et pris en compte immédiatement par le calcul local.
struct WatchCheckInView: View {
    @EnvironmentObject var model: WatchModel
    @Environment(\.dismiss) private var dismiss

    @State private var feeling = 3
    @State private var soreness = 2
    @State private var sleepQuality = 3
    @State private var ill = false
    @State private var painRegion: BodyRegion?
    @State private var painLevel: Double = 4
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Forme") { scale($feeling, icons: ["😫", "😕", "😐", "🙂", "💪"]) }
                Section("Courbatures") { scale($soreness, icons: ["0", "1", "2", "3", "4"]) }
                Section("Sommeil ressenti") { scale($sleepQuality, icons: ["😴", "🥱", "😐", "🙂", "🌟"]) }
                Section {
                    Toggle("Malade / fiévreux", isOn: $ill)
                    Picker("Douleur", selection: $painRegion) {
                        Text("Aucune").tag(BodyRegion?.none)
                        ForEach(BodyRegion.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
                    }
                    if painRegion != nil {
                        Text("Intensité \(Int(painLevel))/10")
                            .focusable()
                            .digitalCrownRotation($painLevel, from: 1, through: 10, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                    }
                }
                Button(saving ? "Enregistrement…" : "Valider") { save() }
                    .tint(Theme.accent)
                    .disabled(saving)
            }
            .navigationTitle("Bilan")
        }
        .onAppear(perform: load)
    }

    func scale(_ value: Binding<Int>, icons: [String]) -> some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { i in
                Button { value.wrappedValue = i; WKInterfaceDevice.current().play(.click) } label: {
                    Text(icons[i - 1]).font(.system(size: 15)).frame(maxWidth: .infinity, minHeight: 28)
                        .background(value.wrappedValue == i ? Theme.accent.opacity(0.85) : Theme.card, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
    }

    func load() {
        guard let c = WatchCoach.shared.todayCheckIn else { return }
        feeling = c.feeling; soreness = c.soreness; sleepQuality = c.sleepQuality; ill = c.illness
        if let p = c.pains.first { painRegion = p.region; painLevel = Double(p.intensity) }
    }

    func save() {
        saving = true
        var c = CheckInData(date: Date(), feeling: feeling, soreness: soreness, sleepQuality: sleepQuality, illness: ill)
        if let r = painRegion { c.pains = [PainReport(region: r, intensity: Int(painLevel))] }
        Task {
            await WatchCoach.shared.saveCheckIn(c)
            WKInterfaceDevice.current().play(.success)
            saving = false
            dismiss()
        }
    }
}
