import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @State private var step = 0
    @State private var accepted = false
    @State private var working = false

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case 0: welcome
                case 1: Form { ProfileFields(); GoalsFields() }
                case 2: Form { EquipmentFields(); AvailabilityFields() }
                default: permissions
                }
            }
            .navigationTitle(["Bienvenue", "Votre profil", "Matériel et temps", "Autorisations"][min(step, 3)])
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    HStack {
                        if step > 0 { Button("Retour") { step -= 1 } }
                        Spacer()
                        if step < 3 {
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
                Image(systemName: "flame.circle.fill").font(.system(size: 64)).foregroundStyle(Theme.accent)
                Text("Adaptive Coach").font(.largeTitle.bold())
                Text("Votre coach de préparation physique, adapté chaque matin à votre récupération, à vos gardes et à vos objectifs.")
                    .font(.title3)
                VStack(alignment: .leading, spacing: 10) {
                    Label("Analyse de votre sommeil, VFC, FC de repos et charge d'entraînement", systemImage: "waveform.path.ecg")
                    Label("Programme sur plusieurs semaines : course, vélo, rameur, musculation, préparation opérationnelle", systemImage: "calendar")
                    Label("Séance et notification sur l'Apple Watch", systemImage: "applewatch")
                    Label("100 % local : aucune donnée envoyée à un serveur", systemImage: "lock.shield.fill")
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

    var permissions: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Adaptive Coach a besoin de lire vos données Santé pour calculer votre récupération. Vous pouvez choisir précisément les catégories autorisées, et modifier ce choix à tout moment dans Réglages › Santé.")
                Text("Les notifications servent au bilan du matin (relayé sur la montre). WorkoutKit permet d'envoyer vos séances cardio dans l'app Exercice.")
                    .foregroundStyle(.secondary)
                Button {
                    working = true
                    Task {
                        try? await HealthKitService.shared.requestAuthorization()
                        _ = await NotificationService.requestAuthorization()
                        _ = await WorkoutKitService.shared.requestAuthorization()
                        model.completeOnboarding()
                        await model.refresh(force: true)
                        working = false
                    }
                } label: {
                    HStack { if working { ProgressView() }; Text("Autoriser et commencer") }.frame(maxWidth: .infinity).padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .disabled(working)
            }
            .padding()
        }
    }
}
