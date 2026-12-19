import SwiftUI

/// Accueil en 6 étapes : consentement, import Apple Santé (365 j), profil et objectifs,
/// expérience et repères, matériel et disponibilités, Apple Watch et notifications.
struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @State private var step = 0
    @State private var accepted = false
    @State private var working = false
    @State private var healthAsked = false

    let titles = ["Bienvenue", "Apple Santé", "Profil et objectifs", "Expérience", "Matériel et temps", "Apple Watch"]

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case 0: welcome
                case 1: health
                case 2: Form { ProfileFields(); GoalsFields() }
                case 3: Form { ExperienceFields() }
                case 4: Form { EquipmentFields(); AvailabilityFields() }
                default: finish
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .navigationTitle(titles[min(step, titles.count - 1)])
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    HStack {
                        if step > 0 { Button("Retour") { step -= 1 } }
                        Spacer()
                        Text("\(step + 1)/\(titles.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Spacer()
                        if step < titles.count - 1 {
                            Button("Continuer") { step += 1 }.buttonStyle(.borderedProminent).disabled(step == 0 && !accepted)
                        }
                    }
                }
            }
        }
    }

    var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ZStack {
                    Circle().fill(Theme.accent.opacity(0.15)).frame(width: 96, height: 96)
                    Image(systemName: "bolt.heart.fill").font(.system(size: 46)).foregroundStyle(Theme.accent)
                }
                Text("Adaptive Coach").font(.largeTitle.bold())
                Text("Votre coach de préparation physique, adapté chaque matin à votre récupération, à vos gardes et à vos objectifs — directement sur votre Apple Watch.")
                    .font(.title3)
                VStack(alignment: .leading, spacing: 10) {
                    Label("Récupération calculée sur la montre dès votre réveil", systemImage: "applewatch")
                    Label("Force, hypertrophie, endurance, VO2 max et préparation opérationnelle", systemImage: "figure.strengthtraining.traditional")
                    Label("Bilans hebdomadaires et mensuels qui ajustent le programme", systemImage: "chart.line.uptrend.xyaxis")
                    Label("100 % local, sans abonnement ni IA externe", systemImage: "lock.shield.fill")
                }
                .font(.subheadline)
                Card {
                    Text("Les scores sont des estimations d'entraînement, pas des diagnostics médicaux. Les recommandations ne remplacent pas un avis médical ni l'aptitude délivrée par le service de santé de votre SDIS. En cas de douleur, malaise ou maladie, arrêtez et consultez.")
                        .font(.footnote)
                    Toggle("J'ai compris", isOn: $accepted)
                }
            }
            .padding()
        }
    }

    var health: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Adaptive Coach lit vos données Santé (sommeil, VFC, FC de repos, VO2 max, entraînements) pour calculer votre récupération. Elles restent sur vos appareils. Vous choisissez précisément les catégories autorisées.")
                Button {
                    working = true
                    Task {
                        await model.authorizeAndImportHistory()
                        healthAsked = true
                        working = false
                    }
                } label: {
                    HStack { if working { ProgressView() }; Text(healthAsked ? "Réimporter l'historique" : "Autoriser et importer 12 mois d'historique") }
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .disabled(working)
                if working { Text("Lecture de l'historique… (quelques secondes)").font(.caption).foregroundStyle(.secondary) }
                if let d = model.healthDiagnostic, d.verdict != .ok { HealthDiagnosticCard(diagnostic: d) }
                if let s = model.historySummary { HistorySummaryCard(summary: s) }
                Text("Les références personnelles (7, 28 et 90 jours) sont calculées dès cet import : les recommandations sont personnalisées dès le premier jour si la montre a été portée la nuit.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
    }

    var finish: some View {
        Form {
            WatchModeFields()
            Section {
                Text("Notifications : bilan du matin et bouton « Démarrer ». WorkoutKit : envoi des séances cardio dans l'app Exercice.")
                    .font(.footnote)
                Button {
                    working = true
                    Task {
                        _ = await NotificationService.requestAuthorization()
                        _ = await WorkoutKitService.shared.requestAuthorization()
                        model.completeOnboarding()
                        await model.refresh(force: true)
                        working = false
                    }
                } label: {
                    HStack { if working { ProgressView() }; Text("Autoriser et commencer") }.frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(working)
            } footer: {
                Text("Sur la montre : ouvrez Adaptive Coach une fois et autorisez Santé et notifications. Pour le bouton Action de l'Ultra : Réglages › Bouton Action › Exercice › Adaptive Coach.")
            }
        }
    }
}
