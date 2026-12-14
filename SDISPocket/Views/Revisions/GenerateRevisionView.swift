//
//  GenerateRevisionView.swift
//  SDIS Pocket
//
//  Génération de flashcards, QCM et fiche de révision depuis un document.
//  Deux méthodes : extraction par règles (toujours disponible, sans IA)
//  ou IA Apple Intelligence embarquée (facultative, sur l'iPhone).
//  Tout contenu généré reçoit le statut « À vérifier ».
//

import SwiftUI
import SwiftData

enum GenerationMethod: String, CaseIterable, Identifiable {
    case rules = "Extraction (sans IA)"
    case onDeviceAI = "IA sur l'iPhone"
    var id: String { rawValue }
}

@MainActor
@Observable
final class GenerationViewModel {
    var method: GenerationMethod = .rules
    var makeCards = true
    var makeQuestions = true
    var makeSheet = true
    var isWorking = false
    var errorMessage: String?
    var preview: GenerationOutput?

    func generate(from document: LibraryDocument) async {
        isWorking = true
        errorMessage = nil
        preview = nil
        let pages = document.pageTexts
        let title = document.title
        guard pages.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            errorMessage = "Ce document ne contient pas de texte exploitable (indexation non terminée, ou texte non reconnu)."
            isWorking = false
            return
        }
        do {
            switch method {
            case .rules:
                preview = await Task.detached(priority: .userInitiated) {
                    RuleBasedGenerator.generate(title: title, pages: pages)
                }.value
            case .onDeviceAI:
                preview = try await OnDeviceAI.generate(title: title, pages: pages)
            }
            if preview?.isEmpty == true {
                errorMessage = method == .rules
                    ? "Aucune définition, sigle ou valeur chiffrée n'a été détecté. Essayez l'IA sur l'iPhone (si disponible) ou créez vos cartes manuellement."
                    : "L'IA n'a produit aucun contenu exploitable pour ce document."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isWorking = false
    }

    func save(document: LibraryDocument, into existingDeck: RevisionDeck?, context: ModelContext) -> RevisionDeck? {
        guard let output = preview else { return nil }
        let deck: RevisionDeck
        if let existingDeck {
            deck = existingDeck
        } else {
            deck = RevisionDeck(title: document.title, symbol: document.category?.symbol ?? "rectangle.stack.fill",
                                colorHex: document.category?.colorHex ?? "C8102E", sourceDocument: document)
            deck.summary = "Généré le \(Date().formatted(date: .abbreviated, time: .shortened)) à partir de « \(document.title) »."
            context.insert(deck)
        }
        let origin: ContentOrigin = method == .rules ? .extraction : .onDeviceAI
        if makeCards {
            for item in output.cards {
                let card = Flashcard(front: item.front, back: item.back,
                                     sourceRef: document.citation(page: item.page), sourceExcerpt: item.excerpt,
                                     status: .generated, origin: origin)
                card.deck = deck
                context.insert(card)
            }
        }
        if makeQuestions {
            for item in output.questions {
                let question = QuizQuestion(prompt: item.prompt, choices: item.choices, correctIndex: item.correctIndex,
                                            explanation: item.explanation,
                                            sourceRef: document.citation(page: item.page), sourceExcerpt: item.excerpt,
                                            status: .generated, origin: origin)
                question.deck = deck
                context.insert(question)
            }
        }
        if makeSheet, !output.sheet.isEmpty {
            deck.revisionSheet = output.sheet
        }
        try? context.save()
        return deck
    }
}

struct GenerateRevisionView: View {
    /// nil : l'utilisateur choisit le document dans la liste.
    let document: LibraryDocument?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router
    @AppStorage(SettingsKeys.aiEnabled) private var aiEnabled = false
    @Query(sort: \LibraryDocument.title) private var documents: [LibraryDocument]
    @Query(sort: \RevisionDeck.title) private var decks: [RevisionDeck]

    @State private var vm = GenerationViewModel()
    @State private var selectedDocumentID: UUID?
    @State private var targetDeckID: UUID?

    private var selectedDocument: LibraryDocument? {
        document ?? documents.first { $0.id == selectedDocumentID }
    }

    var body: some View {
        @Bindable var vm = vm

        NavigationStack {
            Form {
                if document == nil {
                    Section("Document") {
                        Picker("Document", selection: $selectedDocumentID) {
                            Text("Choisir…").tag(UUID?.none)
                            ForEach(documents.filter { $0.indexing == .indexed }) { doc in
                                Text(doc.title).tag(UUID?.some(doc.id))
                            }
                        }
                    }
                } else if let document {
                    Section("Document") {
                        DocumentRow(document: document)
                    }
                }

                Section {
                    Picker("Méthode", selection: $vm.method) {
                        ForEach(GenerationMethod.allCases) { method in
                            Text(method.rawValue).tag(method)
                        }
                    }
                    .pickerStyle(.segmented)
                    if vm.method == .onDeviceAI {
                        if !aiEnabled {
                            Label("L'IA est désactivée. Activez-la dans Profil › Assistant IA.", systemImage: "lock.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        } else if let reason = OnDeviceAI.unavailabilityReason {
                            Label(reason, systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        } else {
                            Label("Traitement 100 % sur l'iPhone : aucun texte ne quitte l'appareil.", systemImage: "iphone.gen3")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Méthode")
                } footer: {
                    Text(vm.method == .rules
                         ? "Repère les définitions « Terme : définition », les sigles et les valeurs chiffrées. Aucune reformulation : le texte du document est repris tel quel."
                         : "L'IA reformule le texte : vérifiez soigneusement chaque carte avant de l'utiliser.")
                }

                Section("Contenu à créer") {
                    Toggle("Flashcards", isOn: $vm.makeCards)
                    Toggle("QCM", isOn: $vm.makeQuestions)
                    Toggle("Fiche de révision", isOn: $vm.makeSheet)
                    Picker("Ajouter à", selection: $targetDeckID) {
                        Text("Nouveau paquet").tag(UUID?.none)
                        ForEach(decks) { deck in
                            Text(deck.title).tag(UUID?.some(deck.id))
                        }
                    }
                }

                Section {
                    Button {
                        guard let doc = selectedDocument else { return }
                        Task { await vm.generate(from: doc) }
                    } label: {
                        HStack {
                            Spacer()
                            if vm.isWorking {
                                ProgressView()
                                Text("  Analyse en cours…")
                            } else {
                                Label("Analyser le document", systemImage: "wand.and.stars")
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                        }
                    }
                    .disabled(selectedDocument == nil || vm.isWorking
                              || (vm.method == .onDeviceAI && (!aiEnabled || !OnDeviceAI.isAvailable)))
                }

                if let message = vm.errorMessage {
                    Section {
                        Label(message, systemImage: "info.circle")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                if let preview = vm.preview, !preview.isEmpty {
                    Section {
                        LabeledContent("Flashcards", value: "\(preview.cards.count)")
                        LabeledContent("Questions QCM", value: "\(preview.questions.count)")
                        ForEach(Array(preview.cards.prefix(3).enumerated()), id: \.offset) { _, card in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(card.front).font(.subheadline.weight(.semibold))
                                Text(card.back).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                Text("p. \(card.page)").font(.caption2).foregroundStyle(.tertiary)
                            }
                        }
                    } header: {
                        Text("Aperçu")
                    } footer: {
                        Text("Les éléments seront marqués « À vérifier » jusqu'à votre validation.")
                    }
                }
            }
            .navigationTitle("Générer des révisions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Créer") {
                        guard let doc = selectedDocument else { return }
                        let target = decks.first { $0.id == targetDeckID }
                        if vm.save(document: doc, into: target, context: context) != nil {
                            router.show("Révisions créées — à vérifier", symbol: "wand.and.stars")
                            Haptics.success()
                            dismiss()
                        }
                    }
                    .disabled(vm.preview?.isEmpty ?? true)
                }
            }
        }
    }
}
