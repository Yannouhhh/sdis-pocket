import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var exportURL: URL?
    @State private var status: String?

    var body: some View {
        NavigationStack {
            Form {
                if let expiry = InstallExpiry.label() {
                    Section {
                        Label(expiry, systemImage: InstallExpiry.isSoon ? "exclamationmark.triangle.fill" : "checkmark.seal")
                            .foregroundStyle(InstallExpiry.isSoon ? Theme.recoveryLow : .secondary)
                    } header: { Text("Installation") } footer: {
                        Text("Rappel automatique la veille et 3 h avant. Réinstallez avec xcross (AdaptiveCoach-iphone.ipa) : données et accès Santé conservés.")
                    }
                }
                ProfileFields()
                GoalsFields()
                EquipmentFields()
                DutyEquipmentFields()
                AvailabilityFields()
                ExperienceFields()
                WatchModeFields()
                Section("Apple Watch") {
                    Toggle("Programmer le cardio dans l'app Exercice", isOn: Binding(
                        get: { model.profileEntity.autoScheduleWorkoutKit },
                        set: { model.profileEntity.autoScheduleWorkoutKit = $0; try? model.context.save() }))
                    Text("Les séances de course, vélo, rameur et escaliers sont envoyées via WorkoutKit avec leurs zones cardiaques. La musculation se suit dans l'app Adaptive Coach de la montre.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Historique Apple Santé") {
                    Button(model.isImportingHistory ? "Import en cours…" : "Réimporter 12 mois d'historique") {
                        Task { await model.authorizeAndImportHistory() }
                    }
                    .disabled(model.isImportingHistory)
                    Button("Diagnostic Apple Santé") { Task { await model.runHealthDiagnostic() } }
                    if let d = model.healthDiagnostic {
                        Text(d.title).font(.subheadline.bold()).foregroundStyle(d.verdict == .ok ? .green : .orange)
                        if !d.advice.isEmpty { Text(d.advice).font(.caption) }
                        ForEach(d.details, id: \.self) { Text($0).font(.caption2).foregroundStyle(.secondary) }
                    }
                    if let h = model.historySummary {
                        ForEach(h.lines, id: \.self) { Text($0).font(.caption) }
                    }
                }
                Section("Autorisations") {
                    Button("Apple Santé") { Task { await model.authorizeAndImportHistory() } }
                    Button("Notifications") { Task { _ = await NotificationService.requestAuthorization() } }
                    Button("Entraînements programmés (WorkoutKit)") { Task { status = await WorkoutKitService.shared.requestAuthorization() ? "WorkoutKit autorisé." : "WorkoutKit non autorisé." } }
                    if let status { Text(status).font(.caption) }
                }
                Section {
                    Text("Toutes les données de santé sont lues et traitées sur l'iPhone. Aucune donnée n'est envoyée à un serveur ou à un service d'IA. La base locale est chiffrée par iOS et la synchronisation iCloud est désactivée. La montre reçoit uniquement, par la liaison directe chiffrée iPhone–montre, le contexte nécessaire pour calculer seule votre séance du matin (profil, 90 jours de mesures et de séances).")
                        .font(.footnote)
                    Button("Exporter mes données (JSON)") { exportURL = model.exportJSON() }
                    if let exportURL { ShareLink("Partager l'export", item: exportURL) }
                } header: { Text("Confidentialité") } footer: {
                    Text("L'export n'est partagé que si vous le choisissez explicitement.")
                }
                Section("À propos") {
                    NavigationLink("Méthode et limites") { MethodView() }
                    DisclaimerFooter()
                }
            }
            .navigationTitle("Profil")
        }
    }

}

// MARK: - Sections réutilisées par l'accueil

struct ProfileFields: View {
    @EnvironmentObject var model: AppModel

    func bind<T>(_ kp: WritableKeyPath<ProfileData, T>) -> Binding<T> {
        Binding(get: { model.profile[keyPath: kp] }, set: { v in model.updateProfile { $0[keyPath: kp] = v } })
    }

    var body: some View {
        Section("Profil") {
            TextField("Prénom", text: bind(\.firstName))
            Stepper("Année de naissance : \(String(model.profile.birthYear))", value: bind(\.birthYear), in: 1940...2012)
            Picker("Sexe", selection: bind(\.isMale)) { Text("Homme").tag(true); Text("Femme").tag(false) }
            Stepper("Poids : \(Formatting.kg(model.profile.bodyMassKg))", value: bind(\.bodyMassKg), in: 40...160, step: 0.5)
            Picker("Niveau", selection: bind(\.level)) { ForEach(FitnessLevel.allCases, id: \.self) { Text($0.label).tag($0) } }
            Stepper("Besoin de sommeil : \(Formatting.hours(model.profile.sleepNeedHours))", value: bind(\.sleepNeedHours), in: 6...10, step: 0.25)
            Stepper("FC max : \(Int(model.profile.maxHR())) bpm\(model.profile.maxHROverride == nil ? " (estimée)" : "")",
                    value: Binding(get: { model.profile.maxHR() }, set: { v in model.updateProfile { $0.maxHROverride = v } }), in: 140...220)
        }
    }
}

struct GoalsFields: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Section {
            Toggle("Mode sapeur-pompier", isOn: Binding(get: { model.profile.firefighterMode }, set: { v in model.updateProfile { $0.firefighterMode = v } }))
            ForEach(Goal.allCases, id: \.self) { g in
                let selected = model.profile.goals.contains(g)
                Button {
                    model.updateProfile { p in
                        if selected { p.goals.removeAll { $0 == g } } else { p.goals.append(g) }
                    }
                } label: {
                    HStack {
                        Text(g.label).foregroundStyle(.primary)
                        Spacer()
                        if selected {
                            Text(model.profile.goals.first == g ? "Principal" : "").font(.caption).foregroundStyle(.secondary)
                            Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                        }
                    }
                }
            }
            ForEach([SportKind.running, .cycling, .rowing], id: \.self) { s in
                Toggle("Cardio : \(s.label)", isOn: Binding(get: { model.profile.preferredCardio.contains(s) }, set: { on in
                    model.updateProfile { p in if on { if !p.preferredCardio.contains(s) { p.preferredCardio.append(s) } } else { p.preferredCardio.removeAll { $0 == s } } }
                }))
            }
        } header: { Text("Objectifs") } footer: {
            Text("Le mode sapeur-pompier ajoute la préparation opérationnelle : portés, préhension, escaliers lestés, tractions de charge, circuits et mobilité.")
        }
    }
}

struct EquipmentFields: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Section("Matériel disponible") {
            ForEach(Equipment.allCases.filter { $0 != .bodyweight }, id: \.self) { e in
                Toggle(e.label, isOn: Binding(get: { model.profile.equipment.contains(e) }, set: { on in
                    model.updateProfile { p in if on { if !p.equipment.contains(e) { p.equipment.append(e) } } else { p.equipment.removeAll { $0 == e } } }
                }))
            }
        }
    }
}

/// Matériel de la caserne, appliqué automatiquement les jours de garde.
struct DutyEquipmentFields: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Section {
            Toggle("Matériel différent en garde", isOn: Binding(get: { model.profile.dutyEquipment != nil }, set: { on in
                model.updateProfile { p in p.dutyEquipment = on ? (p.dutyEquipment ?? [.bodyweight]) : nil }
            }))
            if let duty = model.profile.dutyEquipment {
                ForEach(Equipment.allCases.filter { $0 != .bodyweight }, id: \.self) { e in
                    Toggle(e.label, isOn: Binding(get: { duty.contains(e) }, set: { on in
                        model.updateProfile { p in
                            var d = p.dutyEquipment ?? [.bodyweight]
                            if on { if !d.contains(e) { d.append(e) } } else { d.removeAll { $0 == e } }
                            p.dutyEquipment = d
                        }
                    }))
                }
            }
        } header: { Text("Matériel en garde") } footer: {
            Text("Utilisé automatiquement les jours où une garde est enregistrée (onglet Gardes). Vous pouvez toujours changer le matériel du jour depuis l'accueil.")
        }
    }
}

struct AvailabilityFields: View {
    @EnvironmentObject var model: AppModel
    // Lundi → dimanche (convention Calendar : 1 = dimanche)
    let order = [2, 3, 4, 5, 6, 7, 1]
    let names = [1: "Dimanche", 2: "Lundi", 3: "Mardi", 4: "Mercredi", 5: "Jeudi", 6: "Vendredi", 7: "Samedi"]

    var body: some View {
        Section {
            ForEach(order, id: \.self) { wd in
                Stepper("\(names[wd] ?? "") : \(model.profile.availability.minutes(for: wd) == 0 ? "repos" : "\(model.profile.availability.minutes(for: wd)) min")",
                        value: Binding(get: { model.profile.availability.minutes(for: wd) },
                                       set: { v in model.updateProfile { $0.availability.minutesByWeekday[wd] = v } }),
                        in: 0...180, step: 15)
            }
            Stepper("Heure habituelle : \(model.profile.availability.preferredHour) h",
                    value: Binding(get: { model.profile.availability.preferredHour }, set: { v in model.updateProfile { $0.availability.preferredHour = v } }),
                    in: 5...22)
        } header: { Text("Disponibilités") } footer: {
            Text("Le nombre de jours ≥ 20 min détermine le modèle de semaine (2 à 6 séances). Les jours de garde sont exclus automatiquement.")
        }
    }
}

struct MethodView: View {
    var body: some View {
        ScrollView {
            Text("""
            **Ce que fait Adaptive Coach**
            • Lit dans Apple Santé : sommeil et phases, VFC (SDNN), FC de repos, fréquence respiratoire, température poignet, SpO₂, VO2 max, entraînements (FC, distance, énergie, score d'effort), activité quotidienne.
            • Construit vos références sur 7, 28 et 90 jours, puis compare chaque matin vos mesures à VOTRE normale.
            • Calcule une charge d'entraînement (méthode sRPE) et ses moyennes aiguë / chronique.
            • Choisit la séance du jour dans un programme périodisé (blocs de 4 semaines), en tenant compte de votre récupération, vos gardes, vos douleurs, vos muscles sollicités, votre matériel et votre temps.

            **Ce qu'il ne fait pas**
            • Il ne reproduit pas Training Readiness ni Body Battery de Garmin (algorithmes propriétaires) : il s'en inspire avec des méthodes publiées et explicables.
            • Il ne pose aucun diagnostic médical.
            • Il ne peut pas garantir l'heure exacte de la notification du matin : iOS décide quand l'app peut s'exécuter en arrière-plan. Une notification de secours est programmée à l'heure choisie.
            • L'Apple Watch ne mesure pas la VFC en continu : quelques mesures par nuit / jour. Les jours sans mesure, la confiance baisse.

            **Limites connues**
            • Le score d'effort Apple n'existe que sur watchOS 11 et suivants.
            • HealthKit n'est pas lisible quand l'iPhone est verrouillé : le calcul en arrière-plan utilise alors le cache.
            • Les recommandations de charge supposent des séries notées honnêtement (répétitions et RIR).
            """)
            .padding()
        }
        .navigationTitle("Méthode et limites")
    }
}
