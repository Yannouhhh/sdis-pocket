import SwiftUI

/// Transparence : détail de chaque composante, références individuelles et méthode.
struct ExplainView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let r = model.report {
                    Section {
                        HStack {
                            Text("Score de récupération").font(.headline)
                            Spacer()
                            Text(r.recovery.score.map { "\($0)/100" } ?? "—").font(.headline.monospacedDigit())
                        }
                        ConfidenceBadge(level: r.recovery.confidence)
                        Text("Confiance \(Int(r.recovery.confidenceScore * 100)) % : part des données disponibles aujourd'hui et ancienneté de vos références.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Section("Composantes (moyenne pondérée)") {
                        ForEach(r.recovery.components) { ComponentRow(c: $0) }
                    }
                    if !r.recovery.modifiers.isEmpty {
                        Section("Ajustements") { ForEach(r.recovery.modifiers, id: \.self) { Text($0).font(.subheadline) } }
                    }
                    if !r.recovery.missingData.isEmpty {
                        Section("Données manquantes") {
                            Text(r.recovery.missingData.joined(separator: ", ")).font(.subheadline)
                            Text("Les poids sont redistribués sur les composantes disponibles et la confiance diminue.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Section("Énergie disponible : \(r.energy.current)/100") {
                        Text("Départ du matin \(r.energy.morning) (60 % récupération + 40 % sommeil), puis diminution avec le temps d'éveil, l'entraînement et l'activité. Estimation simplifiée, sans mesure du stress en continu.")
                            .font(.caption).foregroundStyle(.secondary)
                        ForEach(r.energy.drains, id: \.self) { Text($0).font(.subheadline) }
                    }
                    Section("Fatigue : \(r.fatigue.score)/100 (\(r.fatigue.label.lowercased()))") {
                        ForEach(r.fatigue.components) { ComponentRow(c: $0) }
                    }
                    Section("Charge d'entraînement") {
                        LabeledContent("Fatigue aiguë (EWMA 7 j)", value: "\(Int(r.load.atl)) UA/j")
                        LabeledContent("Forme de fond (EWMA 42 j)", value: "\(Int(r.load.ctl)) UA/j")
                        LabeledContent("Fraîcheur (fond − aiguë)", value: Formatting.signed(r.load.form))
                        LabeledContent("Ratio aigu/chronique", value: r.load.acwr.map { Formatting.number($0, decimals: 2) } ?? "—")
                        if let m = r.load.monotony { LabeledContent("Monotonie (Foster)", value: Formatting.number(m, decimals: 1)) }
                        Text("Charge d'une séance = durée × intensité (RPE). Intensité : votre RPE saisi, sinon le score d'effort Apple, sinon la FC moyenne (% de FC de réserve), sinon une valeur par type de sport.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Section("Vos références (moyenne ± écart-type)") {
                        BaselineRow(name: "VFC (SDNN)", metric: .lnHRV, set: r.baselines, transform: { exp($0) }, unit: "ms")
                        BaselineRow(name: "FC de repos", metric: .restingHR, set: r.baselines, unit: "bpm")
                        BaselineRow(name: "Sommeil", metric: .sleepAsleep, set: r.baselines, unit: "h")
                        BaselineRow(name: "Fréq. respiratoire", metric: .respiratoryRate, set: r.baselines, unit: "/min")
                        BaselineRow(name: "VO2 max", metric: .vo2max, set: r.baselines, unit: "")
                        Text("Le jour évalué est exclu de ses propres références. Référence principale : 28 jours (90 jours si l'historique récent est incomplet).")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Text("Pas encore de calcul : tirez vers le bas sur l'écran Aujourd'hui.")
                }
                Section("Méthode") {
                    Text("""
                    • Chaque mesure est comparée à VOTRE normale (z-score) : sous-score = 65 + 17 × z, borné entre 0 et 100.
                    • Poids : VFC 30 %, sommeil 30 %, FC de repos 20 %, charge récente 20 %.
                    • La VFC Apple est un SDNN (pas un RMSSD) : seules ses variations par rapport à votre référence sont interprétées.
                    • Signaux de maladie : FC de repos, fréquence respiratoire ou température poignet nettement au-dessus de la normale.
                    • Ressenti du matin : 20 % du score. Maladie déclarée : plafond 25. Sortie de garde de nuit : plafond 45 à 65.
                    • Inspiré de méthodes publiées (VFC ln-transformée, sRPE de Foster, EWMA aigu/chronique). Ce n'est pas l'algorithme de Garmin ni d'un autre fabricant.
                    """)
                    .font(.caption)
                }
                Section { DisclaimerFooter() }
            }
            .navigationTitle("Comprendre mes scores")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("OK") { dismiss() } }
        }
    }
}

struct ComponentRow: View {
    var c: ScoreComponent

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(c.name).font(.subheadline.weight(.semibold))
                Spacer()
                Text(c.subscore.map { "\(Int($0))" } ?? "n/d").font(.subheadline.monospacedDigit())
                    .foregroundStyle(c.isAvailable ? Theme.recoveryColor(c.subscore.map { Int($0) }) : .secondary)
                Text("× \(Int(c.weight * 100)) %").font(.caption).foregroundStyle(.secondary)
            }
            Text(c.valueText).font(.caption.monospacedDigit())
            Text(c.explanation).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct BaselineRow: View {
    var name: String
    var metric: TrackedMetric
    var set: BaselineSet
    var transform: (Double) -> Double = { $0 }
    var unit: String

    func text(_ b: Baseline?) -> String {
        guard let b else { return "—" }
        let m = transform(b.mean)
        return Formatting.number(m, decimals: m < 20 ? 1 : 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(name) \(unit.isEmpty ? "" : "(\(unit))")").font(.subheadline)
            HStack {
                Text("7 j : \(text(set.short[metric]))")
                Spacer()
                Text("28 j : \(text(set.medium[metric]))")
                Spacer()
                Text("90 j : \(text(set.long[metric]))")
            }
            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
    }
}
