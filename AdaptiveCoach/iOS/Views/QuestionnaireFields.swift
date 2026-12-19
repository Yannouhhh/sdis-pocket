import SwiftUI

/// Questionnaire : expérience, repères de performance (servent à amorcer les charges et les allures), zones fragiles.
struct ExperienceFields: View {
    @EnvironmentObject var model: AppModel

    /// Exercices dont le 1RM peut être déclaré (identifiants de la bibliothèque).
    static let maxLifts: [(id: String, label: String)] = [
        ("back_squat", "Squat barre"), ("deadlift", "Soulevé de terre"), ("bench_press", "Développé couché"),
        ("ohp", "Développé militaire"), ("barbell_row", "Rowing barre"),
    ]

    var body: some View {
        Section {
            Stepper("Pratique régulière : \(yearsText)", value: Binding(
                get: { model.profile.trainingYears ?? 0 },
                set: { v in model.updateProfile { $0.trainingYears = v } }), in: 0...30, step: 0.5)
            optionalInt("Tractions max (strictes)", \.maxPullUps, range: 0...50)
            optionalInt("Pompes max", \.maxPushUps, range: 0...150)
            HStack {
                Text("Temps sur 5 km")
                Spacer()
                TextField("min", value: Binding(get: { model.profile.fiveKmMinutes }, set: { v in model.updateProfile { $0.fiveKmMinutes = v } }),
                          format: .number.precision(.fractionLength(0...1)))
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                Text("min").foregroundStyle(.secondary)
            }
        } header: { Text("Expérience et repères") } footer: {
            Text("Facultatif. Laissez vide si vous ne savez pas : l'app démarrera avec des charges de découverte prudentes.")
        }
        Section {
            ForEach(Self.maxLifts, id: \.id) { lift in
                HStack {
                    Text(lift.label)
                    Spacer()
                    TextField("kg", value: Binding(
                        get: { model.profile.knownMaxes[lift.id] },
                        set: { v in model.updateProfile { p in
                            if let v, v > 0 { p.knownMaxes[lift.id] = v } else { p.knownMaxes.removeValue(forKey: lift.id) }
                        } }), format: .number.precision(.fractionLength(0...1)))
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                    Text("kg").foregroundStyle(.secondary)
                }
            }
        } header: { Text("1RM connus (ou estimés)") } footer: {
            Text("La première charge proposée est calculée à 90 % de cette valeur, puis ajustée automatiquement séance après séance (double progression, RIR).")
        }
        Section {
            ForEach(BodyRegion.allCases, id: \.self) { r in
                let on = model.profile.injuryHistory.contains(r)
                Button {
                    model.updateProfile { p in if on { p.injuryHistory.removeAll { $0 == r } } else { p.injuryHistory.append(r) } }
                } label: {
                    HStack {
                        Text(r.label).foregroundStyle(.primary)
                        Spacer()
                        if on { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                    }
                }
            }
        } header: { Text("Zones fragiles (blessures passées)") } footer: {
            Text("Indiquez-les pour que l'app vous rappelle la prudence. Une douleur du jour se signale dans le bilan du matin.")
        }
    }

    var yearsText: String {
        let y = model.profile.trainingYears ?? 0
        return y == 0 ? "débutant" : "\(Formatting.number(y, decimals: y.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1)) an(s)"
    }

    func optionalInt(_ title: String, _ kp: WritableKeyPath<ProfileData, Int?>, range: ClosedRange<Int>) -> some View {
        Stepper("\(title) : \(model.profile[keyPath: kp].map(String.init) ?? "—")", value: Binding(
            get: { model.profile[keyPath: kp] ?? 0 },
            set: { v in model.updateProfile { $0[keyPath: kp] = v == 0 ? nil : v } }), in: range)
    }
}

/// Mode Apple Watch Ultra : la montre calcule et notifie seule la séance du matin.
struct WatchModeFields: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Section {
            Toggle("La montre calcule ma séance du matin", isOn: Binding(
                get: { model.profile.watchFirstMorning },
                set: { v in model.updateProfile { $0.watchFirstMorning = v }; model.sendBundleToWatch() }))
            DatePicker("Heure de secours", selection: Binding(get: {
                Calendar.current.date(bySettingHour: model.profile.notificationHour, minute: model.profile.notificationMinute, second: 0, of: Date()) ?? Date()
            }, set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                model.updateProfile { $0.notificationHour = c.hour ?? 7; $0.notificationMinute = c.minute ?? 0 }
                model.sendBundleToWatch()
            }), displayedComponents: .hourAndMinute)
        } header: { Text("Notification du matin") } footer: {
            Text(!ConnectivityService.shared.watchAppInstalled
                 ? "App Adaptive Coach absente de la montre : l'iPhone calcule la séance dès que la nuit est synchronisée et envoie la notification, relayée sur la montre (iPhone verrouillé, montre au poignet). Rappel à l'heure de secours si iOS n'a pas réveillé l'app à temps."
                 : model.profile.watchFirstMorning
                 ? "Recommandé avec une Apple Watch Ultra : dès que la nuit est enregistrée, la montre lit votre sommeil, votre VFC et votre FC de repos, calcule la récupération et vous propose la séance, même sans iPhone à proximité. watchOS limite les réveils en arrière-plan : l'heure exacte n'est pas garantie, d'où l'heure de secours."
                 : "L'iPhone calcule la séance quand la montre a synchronisé la nuit, puis la notification est relayée sur la montre. Rappel à l'heure de secours si iOS n'a pas réveillé l'app à temps.")
        }
    }
}

/// Résumé de l'import de l'historique Apple Santé.
struct HistorySummaryCard: View {
    @EnvironmentObject var model: AppModel
    let summary: HistorySummary
    @State private var applied = false

    var body: some View {
        Card(title: "Votre historique Apple Santé", systemImage: "heart.text.square.fill") {
            ForEach(summary.lines, id: \.self) { Text("• " + $0).font(.footnote) }
            Button(applied ? "Suggestions appliquées" : "Appliquer le niveau et les sports suggérés") {
                model.applyHistorySuggestions(summary)
                applied = true
            }
            .buttonStyle(.borderedProminent)
            .disabled(applied)
        }
    }
}

/// Explique pourquoi l'import Apple Santé est vide et quoi faire.
struct HealthDiagnosticCard: View {
    let diagnostic: HealthDiagnostic
    @State private var showDetails = false

    var body: some View {
        Card(title: diagnostic.title, systemImage: "exclamationmark.triangle.fill") {
            Text(diagnostic.advice).font(.footnote)
            if diagnostic.verdict == .readDenied || diagnostic.verdict == .notRequested,
               let url = URL(string: "x-apple-health://") {
                Link("Ouvrir l'app Santé", destination: url).font(.footnote.bold())
            }
            DisclosureGroup("Détails techniques", isExpanded: $showDetails) {
                ForEach(diagnostic.details, id: \.self) { Text($0).font(.caption2).foregroundStyle(.secondary) }
            }
            .font(.footnote)
            ShareLink("Copier le diagnostic", item: ([diagnostic.title] + diagnostic.details).joined(separator: "\n"))
                .font(.footnote)
        }
    }
}
