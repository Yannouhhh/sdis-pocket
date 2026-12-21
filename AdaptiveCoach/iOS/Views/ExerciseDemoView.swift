import SwiftUI
import UIKit

/// Démonstration d'un exercice : illustrations embarquées (position de départ / d'arrivée, animées en boucle),
/// consigne technique et lien vers des vidéos.
/// Illustrations : free-exercise-db (github.com/yuhonas/free-exercise-db), domaine public (Unlicense).
/// Tout est local ; seul le bouton vidéo ouvre YouTube et ne transmet que le nom de l'exercice.
enum ExerciseMedia {
    static func frames(for exerciseID: String) -> [UIImage] {
        (0...1).compactMap { UIImage(named: "ex_\(exerciseID)_\($0)") }
    }

    /// Recherche YouTube (ouvre l'app YouTube si elle est installée, sinon Safari).
    static func videoSearchURL(for name: String) -> URL? {
        var c = URLComponents(string: "https://www.youtube.com/results")
        c?.queryItems = [URLQueryItem(name: "search_query", value: "\(name) exécution technique")]
        return c?.url
    }
}

struct ExerciseDemoButton: View {
    var exerciseID: String
    var name: String
    @State private var show = false

    var body: some View {
        Button { show = true } label: {
            Label("Voir l'exécution", systemImage: "play.rectangle.fill").font(.footnote.bold())
        }
        .buttonStyle(.borderless)
        .tint(Theme.accent)
        .sheet(isPresented: $show) {
            NavigationStack { ExerciseDemoView(exerciseID: exerciseID, fallbackName: name) }
                .presentationDetents([.large])
        }
    }
}

struct ExerciseDemoView: View {
    var exerciseID: String
    var fallbackName: String
    @Environment(\.dismiss) private var dismiss
    @State private var paused = false
    @State private var manualFrame = 0

    private var exercise: Exercise? { ExerciseLibrary.byID[exerciseID] }
    private var name: String { exercise?.name ?? fallbackName }
    private var frames: [UIImage] { ExerciseMedia.frames(for: exerciseID) }

    var body: some View {
        List {
            Section {
                if frames.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "figure.strengthtraining.functional").font(.system(size: 48)).foregroundStyle(Theme.accent)
                        Text("Pas d'illustration pour cet exercice : suivez les étapes détaillées ci-dessous ou les vidéos.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical)
                } else {
                    animation
                    if paused { Button("Reprendre l'animation") { paused = false }.font(.footnote) }
                    Text("Départ ⇄ arrivée, en boucle. Touchez l'image pour figer et passer d'une position à l'autre ; « Reprendre » relance la boucle.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            if let e = exercise {
                Section("En bref") {
                    Text(e.cue).font(.subheadline.bold())
                    LabeledContent("Mouvement", value: e.pattern.label)
                    LabeledContent("Muscles", value: e.primaryMuscles.map(\.label).joined(separator: ", "))
                }
            }
            if let g = ExerciseGuides.guide(for: exerciseID) {
                Section("Installation") { Text(g.setup) }
                Section("Exécution, étape par étape") {
                    ForEach(Array(g.steps.enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(i + 1)").font(.subheadline.bold().monospacedDigit())
                                .frame(width: 22, height: 22).background(Circle().fill(Theme.accent)).foregroundStyle(.black)
                            Text(step)
                        }
                    }
                }
                Section("Respiration") { Label(g.breathing, systemImage: "wind") }
                Section("Erreurs fréquentes") {
                    ForEach(g.mistakes, id: \.self) { m in
                        Label(m, systemImage: "xmark.octagon.fill").symbolRenderingMode(.multicolor)
                    }
                }
                if let easier = g.easier {
                    Section("Trop difficile ou douloureux ?") { Label(easier, systemImage: "arrow.down.circle") }
                }
            }
            if let e = exercise, !e.stressedRegions.isEmpty {
                Section {
                    Text("Zones sollicitées : \(e.stressedRegions.map(\.label).joined(separator: ", ")). Arrêtez en cas de douleur vive, de vertige ou d'essoufflement anormal.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("Intensité") { EffortScaleLink() }
            Section {
                if let url = ExerciseMedia.videoSearchURL(for: name) {
                    Link(destination: url) {
                        Label("Vidéos de démonstration (YouTube)", systemImage: "play.tv.fill")
                    }
                }
            } footer: {
                Text("Ouvre YouTube avec une recherche sur le nom de l'exercice. Aucune donnée de santé n'est transmise. Vérifiez que la vidéo provient d'une source fiable (coach diplômé, fédération).")
            }
            Section {
                Text("Illustrations : free-exercise-db, domaine public. L'exercice illustré peut différer légèrement de la variante prescrite (matériel, prise).")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Fermer") { dismiss() } }
    }

    private var animation: some View {
        TimelineView(.periodic(from: .now, by: 1.1)) { ctx in
            let auto = Int(ctx.date.timeIntervalSinceReferenceDate / 1.1) % frames.count
            let index = paused ? manualFrame % frames.count : auto
            Image(uiImage: frames[index])
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .animation(.easeInOut(duration: 0.35), value: index)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: paused ? "pause.circle.fill" : "repeat.circle.fill")
                        .font(.title2).foregroundStyle(.white, Theme.accent).padding(6)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if paused { manualFrame += 1 } else { manualFrame = auto; paused = true }
                }
                .accessibilityLabel("Illustration de \(name), \(index == 0 ? "position de départ" : "position d'arrivée")")
        }
    }
}

/// Explication RIR / RPE.
struct EffortScaleView: View {
    var highlightRIR: Int?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section { Text(EffortScale.summary) }
            Section("Correspondance") {
                ForEach(EffortScale.table, id: \.rir) { row in
                    let isCurrent = highlightRIR.map { "\($0)" == row.rir || ($0 >= 5 && row.rir == "5+") } ?? false
                    HStack(alignment: .top) {
                        VStack(alignment: .leading) {
                            Text("RIR \(row.rir)").font(.headline.monospacedDigit())
                            Text("RPE \(row.rpe)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        .frame(width: 70, alignment: .leading)
                        Text(row.meaning).font(.subheadline)
                    }
                    .listRowBackground(isCurrent ? Theme.accent.opacity(0.25) : nil)
                }
            }
            Section("En pratique") { Text(EffortScale.howTo) }
            Section {
                Text("Sur le dernier exercice ou en cas de doute, gardez plutôt une répétition de plus en réserve : la technique passe avant la charge.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("RIR et RPE")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Fermer") { dismiss() } }
    }
}

struct EffortScaleLink: View {
    var highlightRIR: Int? = nil
    var compact = false
    @State private var show = false

    var body: some View {
        Button { show = true } label: {
            if compact {
                Image(systemName: "info.circle").accessibilityLabel("Comprendre RIR et RPE")
            } else {
                Label("Comprendre RIR et RPE", systemImage: "info.circle")
            }
        }
        .buttonStyle(.borderless)
        .tint(Theme.accent)
        .sheet(isPresented: $show) {
            NavigationStack { EffortScaleView(highlightRIR: highlightRIR) }
        }
    }
}
