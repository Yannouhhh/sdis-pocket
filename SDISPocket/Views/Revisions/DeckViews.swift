//
//  DeckViews.swift
//  SDIS Pocket
//
//  Détail d'un paquet, éditeurs de paquet / carte / question,
//  validation humaine des contenus générés.
//

import SwiftUI
import SwiftData

struct DeckDetailView: View {
    @Bindable var deck: RevisionDeck

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0
    @State private var launch: StudyLaunch?
    @State private var quizSetup: QuizSetupTarget?
    @State private var showEditDeck = false
    @State private var editingCard: CardEditTarget?
    @State private var editingQuestion: QuestionEditTarget?
    @State private var confirmDelete = false
    @State private var showArchived = false

    private var cards: [Flashcard] {
        (deck.cards ?? []).filter { showArchived || $0.status != .archived }.sorted { $0.createdAt < $1.createdAt }
    }

    private var questions: [QuizQuestion] {
        (deck.questions ?? []).filter { showArchived || $0.status != .archived }.sorted { $0.createdAt < $1.createdAt }
    }

    private var pendingCount: Int {
        (deck.cards ?? []).filter { $0.status == .generated }.count + (deck.questions ?? []).filter { $0.status == .generated }.count
    }

    var body: some View {
        List {
            Section {
                header
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))

            if pendingCount > 0 {
                Section {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(pendingCount) élément(s) généré(s) à vérifier")
                                .font(.subheadline.weight(.semibold))
                            Text("Comparez chaque carte avec le document source avant de la valider.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button("Tout marquer comme vérifié") {
                                for card in deck.cards ?? [] where card.status == .generated { card.status = .validated }
                                for question in deck.questions ?? [] where question.status == .generated { question.status = .validated }
                                try? context.save()
                                Haptics.success()
                            }
                            .font(.caption.weight(.semibold))
                            .tint(Theme.red)
                        }
                    }
                }
            }

            if !deck.revisionSheet.isEmpty {
                Section {
                    NavigationLink {
                        RevisionSheetView(deck: deck)
                    } label: {
                        Label("Fiche de révision", systemImage: "doc.plaintext.fill")
                    }
                }
            }

            if let source = deck.sourceDocument {
                Section("Document source") {
                    NavigationLink(value: source) {
                        DocumentRow(document: source)
                    }
                }
            }

            Section {
                Picker("Contenu", selection: $tab) {
                    Text("Flashcards (\(cards.count))").tag(0)
                    Text("QCM (\(questions.count))").tag(1)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                if tab == 0 {
                    ForEach(cards) { card in
                        cardRow(card)
                    }
                    Button {
                        editingCard = CardEditTarget(card: nil)
                    } label: {
                        Label("Ajouter une flashcard", systemImage: "plus.circle.fill")
                    }
                } else {
                    ForEach(questions) { question in
                        questionRow(question)
                    }
                    Button {
                        editingQuestion = QuestionEditTarget(question: nil)
                    } label: {
                        Label("Ajouter une question", systemImage: "plus.circle.fill")
                    }
                }
            } footer: {
                Toggle("Afficher les éléments archivés", isOn: $showArchived)
                    .font(.caption)
                    .padding(.top, 8)
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle(deck.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showEditDeck = true } label: { Label("Modifier le paquet", systemImage: "pencil") }
                    Button { editingCard = CardEditTarget(card: nil) } label: { Label("Nouvelle flashcard", systemImage: "rectangle.badge.plus") }
                    Button { editingQuestion = QuestionEditTarget(question: nil) } label: { Label("Nouvelle question", systemImage: "checklist") }
                    Button {
                        for card in deck.cards ?? [] {
                            card.repetitions = 0; card.intervalDays = 0; card.ease = 2.5; card.dueDate = Date()
                        }
                        try? context.save()
                        Haptics.warning()
                    } label: { Label("Réinitialiser la progression", systemImage: "arrow.counterclockwise") }
                    Divider()
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Supprimer le paquet", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis")
                }
            }
        }
        .sheet(isPresented: $showEditDeck) { DeckEditorView(deck: deck) }
        .sheet(item: $editingCard) { target in CardEditorView(deck: deck, card: target.card) }
        .sheet(item: $editingQuestion) { target in QuestionEditorView(deck: deck, question: target.question) }
        .sheet(item: $quizSetup) { target in
            QuizSetupView(target: target) { questions, config in
                launch = StudyLaunch(kind: .quiz(questions, config), deck: deck)
            }
        }
        .fullScreenCover(item: $launch) { launch in
            StudySessionContainer(launch: launch)
        }
        .confirmationDialog("Supprimer ce paquet ?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                context.delete(deck)
                try? context.save()
                dismiss()
            }
        } message: {
            Text("Ses flashcards, questions et l'historique associé seront supprimés.")
        }
    }

    // MARK: En-tête

    private var header: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                IconBadge(symbol: deck.symbol, color: Color(hex: deck.colorHex), size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(deck.title).font(.title3.weight(.bold))
                    if !deck.summary.isEmpty {
                        Text(deck.summary).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    }
                }
                Spacer()
                ZStack {
                    ProgressRing(progress: deck.masteryRatio, lineWidth: 6, color: Color(hex: deck.colorHex))
                    Text("\(Int(deck.masteryRatio * 100))%").font(.caption2.weight(.bold))
                }
                .frame(width: 48, height: 48)
            }
            HStack(spacing: 10) {
                Button {
                    let due = deck.dueCards()
                    launch = StudyLaunch(kind: .flashcards(due.isEmpty ? deck.activeCards : due), deck: deck)
                } label: {
                    Label(deck.dueCards().isEmpty ? "Flashcards" : "Réviser (\(deck.dueCards().count))",
                          systemImage: "rectangle.on.rectangle.angled")
                        .font(.subheadline.weight(.bold))
                }
                .buttonStyle(PrimaryButtonStyle(color: Color(hex: deck.colorHex)))
                .disabled(deck.activeCards.isEmpty)
                .opacity(deck.activeCards.isEmpty ? 0.5 : 1)

                Button {
                    quizSetup = QuizSetupTarget(deck: deck, questions: deck.activeQuestions, mode: .deck)
                } label: {
                    Label("QCM", systemImage: "checklist")
                        .font(.subheadline.weight(.bold))
                }
                .buttonStyle(PrimaryButtonStyle(color: Theme.night))
                .disabled(deck.activeQuestions.isEmpty)
                .opacity(deck.activeQuestions.isEmpty ? 0.5 : 1)
            }
        }
        .padding(16)
        .glassCardBackground()
    }

    // MARK: Lignes

    private func cardRow(_ card: Flashcard) -> some View {
        Button {
            editingCard = CardEditTarget(card: card)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(card.front).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.primaryText).lineLimit(2)
                    Spacer()
                    StatusBadge(status: card.status, origin: card.origin)
                }
                Text(card.back).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                HStack {
                    if !card.sourceRef.isEmpty {
                        Text(card.sourceRef).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                    }
                    Spacer()
                    Text(card.dueDate <= Date() ? "À réviser" : "Le \(card.dueDate.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(card.dueDate <= Date() ? Theme.red : .secondary)
                }
            }
        }
        .swipeActions(edge: .leading) {
            Button { card.status = .validated; try? context.save(); Haptics.success() } label: {
                Label("Valider", systemImage: "checkmark.seal")
            }.tint(Color(hex: "2A9D8F"))
        }
        .swipeActions(edge: .trailing) {
            Button { context.delete(card); try? context.save() } label: {
                Label("Supprimer", systemImage: "trash")
            }.tint(.red)
            Button { card.status = card.status == .archived ? .validated : .archived; try? context.save() } label: {
                Label(card.status == .archived ? "Désarchiver" : "Archiver", systemImage: "archivebox")
            }.tint(.gray)
        }
    }

    private func questionRow(_ question: QuizQuestion) -> some View {
        Button {
            editingQuestion = QuestionEditTarget(question: question)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(question.prompt).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.primaryText).lineLimit(3)
                    Spacer()
                    StatusBadge(status: question.status, origin: question.origin)
                }
                if question.choices.indices.contains(question.correctIndex) {
                    Label(question.choices[question.correctIndex], systemImage: "checkmark")
                        .font(.caption)
                        .foregroundStyle(Color(hex: "2A9D8F"))
                        .lineLimit(2)
                }
                if question.timesAnswered > 0 {
                    Text("Réussite : \(Int(question.successRate * 100)) % sur \(question.timesAnswered) réponse(s)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .swipeActions(edge: .leading) {
            Button { question.status = .validated; try? context.save(); Haptics.success() } label: {
                Label("Valider", systemImage: "checkmark.seal")
            }.tint(Color(hex: "2A9D8F"))
        }
        .swipeActions(edge: .trailing) {
            Button { context.delete(question); try? context.save() } label: {
                Label("Supprimer", systemImage: "trash")
            }.tint(.red)
            Button { question.status = question.status == .archived ? .validated : .archived; try? context.save() } label: {
                Label(question.status == .archived ? "Désarchiver" : "Archiver", systemImage: "archivebox")
            }.tint(.gray)
        }
    }
}

struct StatusBadge: View {
    let status: ContentStatus
    let origin: ContentOrigin

    var body: some View {
        HStack(spacing: 4) {
            if origin == .onDeviceAI {
                Text("IA")
                    .font(.caption2.weight(.heavy))
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(Capsule().fill(Color.purple.opacity(0.18)))
                    .foregroundStyle(.purple)
            }
            if status != .validated {
                Image(systemName: status.symbol)
                    .font(.caption)
                    .foregroundStyle(status == .generated ? .orange : .secondary)
                    .accessibilityLabel(status.label)
            }
        }
    }
}

// MARK: - Fiche de révision

struct RevisionSheetView: View {
    @Bindable var deck: RevisionDeck
    @State private var isEditing = false

    var body: some View {
        Group {
            if isEditing {
                TextEditor(text: $deck.revisionSheet)
                    .font(.body)
                    .padding(.horizontal, 12)
            } else {
                ScrollView {
                    Text(deck.revisionSheet)
                        .font(.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                }
            }
        }
        .background(AppBackground())
        .navigationTitle("Fiche de révision")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(isEditing ? "OK" : "Modifier") { isEditing.toggle() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ShareLink(item: deck.revisionSheet) { Label("Partager", systemImage: "square.and.arrow.up") }
                    Button { PrintService.printText(deck.revisionSheet, title: deck.title) } label: {
                        Label("Imprimer", systemImage: "printer")
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
    }
}

// MARK: - Éditeur de paquet

struct DeckEditorView: View {
    let deck: RevisionDeck?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var summary = ""
    @State private var colorHex = "C8102E"
    @State private var symbol = "rectangle.stack.fill"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        IconBadge(symbol: symbol, color: Color(hex: colorHex), size: 48)
                        TextField("Nom du paquet (ex. ARI, SUAP…)", text: $title)
                            .font(.title3.weight(.semibold))
                    }
                    TextField("Description", text: $summary, axis: .vertical)
                }
                ColorSymbolPicker(colorHex: $colorHex, symbol: $symbol,
                                  symbols: ["rectangle.stack.fill"] + Theme.folderSymbols)
            }
            .navigationTitle(deck == nil ? "Nouveau paquet" : "Modifier le paquet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        let clean = title.trimmingCharacters(in: .whitespaces)
                        if let deck {
                            deck.title = clean; deck.summary = summary; deck.colorHex = colorHex; deck.symbol = symbol
                        } else {
                            let newDeck = RevisionDeck(title: clean, symbol: symbol, colorHex: colorHex)
                            newDeck.summary = summary
                            context.insert(newDeck)
                        }
                        try? context.save()
                        Haptics.success()
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let deck {
                    title = deck.title; summary = deck.summary; colorHex = deck.colorHex; symbol = deck.symbol
                }
            }
        }
    }
}

// MARK: - Éditeur de flashcard

struct CardEditTarget: Identifiable {
    let id = UUID()
    let card: Flashcard?
}

struct CardEditorView: View {
    let deck: RevisionDeck
    let card: Flashcard?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var front = ""
    @State private var back = ""
    @State private var sourceRef = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Recto (question)") {
                    TextField("Question", text: $front, axis: .vertical).lineLimit(2...6)
                }
                Section("Verso (réponse)") {
                    TextField("Réponse", text: $back, axis: .vertical).lineLimit(3...10)
                }
                Section {
                    TextField("Ex. GDO SAP — p. 12", text: $sourceRef)
                } header: {
                    Text("Référence du document source")
                } footer: {
                    if let card, !card.sourceExcerpt.isEmpty {
                        Text("Extrait d'origine : « \(card.sourceExcerpt) »")
                    }
                }
                if let card {
                    Section("Statut") {
                        LabeledContent("Statut", value: card.status.label)
                        LabeledContent("Origine", value: card.origin == .manual ? "Saisie manuelle" : (card.origin == .onDeviceAI ? "IA embarquée" : "Extraction automatique"))
                        LabeledContent("Prochaine révision", value: card.dueDate.formatted(date: .abbreviated, time: .shortened))
                    }
                }
            }
            .navigationTitle(card == nil ? "Nouvelle flashcard" : "Flashcard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(card?.status == .generated ? "Valider" : "Enregistrer") {
                        if let card {
                            let changed = card.front != front || card.back != back
                            card.front = front; card.back = back; card.sourceRef = sourceRef
                            card.status = changed ? .modified : .validated
                        } else {
                            let newCard = Flashcard(front: front, back: back, sourceRef: sourceRef)
                            newCard.deck = deck
                            context.insert(newCard)
                        }
                        try? context.save()
                        Haptics.success()
                        dismiss()
                    }
                    .disabled(front.trimmingCharacters(in: .whitespaces).isEmpty || back.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let card { front = card.front; back = card.back; sourceRef = card.sourceRef }
                else if let source = deck.sourceDocument { sourceRef = source.citation(page: nil) }
            }
        }
    }
}

// MARK: - Éditeur de question (QCM ou vrai/faux)

struct QuestionEditTarget: Identifiable {
    let id = UUID()
    let question: QuizQuestion?
}

struct QuestionEditorView: View {
    let deck: RevisionDeck
    let question: QuizQuestion?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isTrueFalse = false
    @State private var prompt = ""
    @State private var choices: [String] = ["", "", "", ""]
    @State private var correctIndex = 0
    @State private var explanation = ""
    @State private var sourceRef = ""

    private var isValid: Bool {
        guard !prompt.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        if isTrueFalse { return true }
        let filled = choices.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return filled.count >= 2 && !choices[correctIndex].trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $isTrueFalse) {
                        Text("QCM").tag(false)
                        Text("Vrai / Faux").tag(true)
                    }
                    .pickerStyle(.segmented)
                    TextField(isTrueFalse ? "Affirmation à évaluer" : "Énoncé de la question", text: $prompt, axis: .vertical)
                        .lineLimit(2...6)
                }
                if isTrueFalse {
                    Section("Bonne réponse") {
                        Picker("Réponse", selection: $correctIndex) {
                            Text("Vrai").tag(0)
                            Text("Faux").tag(1)
                        }
                        .pickerStyle(.segmented)
                    }
                } else {
                    Section {
                        ForEach(0..<4, id: \.self) { index in
                            HStack {
                                Button {
                                    correctIndex = index
                                    Haptics.selection()
                                } label: {
                                    Image(systemName: correctIndex == index ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(correctIndex == index ? Color(hex: "2A9D8F") : .secondary)
                                        .font(.title3)
                                }
                                .buttonStyle(.plain)
                                TextField("Proposition \(index + 1)", text: $choices[index], axis: .vertical)
                            }
                        }
                    } header: {
                        Text("Propositions")
                    } footer: {
                        Text("Touchez le cercle pour désigner la bonne réponse. Les propositions vides sont ignorées.")
                    }
                }
                Section("Correction") {
                    TextField("Explication", text: $explanation, axis: .vertical).lineLimit(2...8)
                    TextField("Référence du document source", text: $sourceRef)
                }
            }
            .navigationTitle(question == nil ? "Nouvelle question" : "Question")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(question?.status == .generated ? "Valider" : "Enregistrer") { save() }
                        .disabled(!isValid)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        if let question {
            prompt = question.prompt
            explanation = question.explanation
            sourceRef = question.sourceRef
            isTrueFalse = question.isTrueFalse
            correctIndex = question.correctIndex
            if !question.isTrueFalse {
                var padded = question.choices
                while padded.count < 4 { padded.append("") }
                choices = Array(padded.prefix(4))
            }
        } else if let source = deck.sourceDocument {
            sourceRef = source.citation(page: nil)
        }
    }

    private func save() {
        var finalChoices: [String]
        var finalCorrect = correctIndex
        if isTrueFalse {
            finalChoices = [QuizQuestion.trueLabel, QuizQuestion.falseLabel]
            finalCorrect = min(correctIndex, 1)
        } else {
            // Supprime les propositions vides en conservant la bonne réponse.
            let correctText = choices[correctIndex]
            finalChoices = choices.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            finalCorrect = finalChoices.firstIndex(of: correctText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        }
        if let question {
            let changed = question.prompt != prompt || question.choices != finalChoices || question.correctIndex != finalCorrect
            question.prompt = prompt
            question.choices = finalChoices
            question.correctIndex = finalCorrect
            question.explanation = explanation
            question.sourceRef = sourceRef
            question.status = changed ? .modified : .validated
        } else {
            let newQuestion = QuizQuestion(prompt: prompt, choices: finalChoices, correctIndex: finalCorrect,
                                           explanation: explanation, sourceRef: sourceRef)
            newQuestion.deck = deck
            context.insert(newQuestion)
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }
}
