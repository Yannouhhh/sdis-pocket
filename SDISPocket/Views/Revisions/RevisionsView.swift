//
//  RevisionsView.swift
//  SDIS Pocket
//
//  Onglet Révisions : paquets (flashcards + QCM), examens blancs,
//  révision des erreurs et fiches personnelles.
//

import SwiftUI
import SwiftData

/// Lancement d'une séance en plein écran.
struct StudyLaunch: Identifiable {
    enum Kind {
        case flashcards([Flashcard])
        case quiz([QuizQuestion], QuizConfiguration)
    }
    let id = UUID()
    let kind: Kind
    let deck: RevisionDeck?
}

enum RevisionSegment: String, CaseIterable, Identifiable {
    case decks = "Paquets"
    case memos = "Mes fiches"
    var id: String { rawValue }
}

struct RevisionsView: View {
    @Environment(AppRouter.self) private var router
    @Query(sort: \RevisionDeck.createdAt, order: .reverse) private var decks: [RevisionDeck]
    @Query private var allQuestions: [QuizQuestion]
    @Query private var allCards: [Flashcard]

    @State private var segment: RevisionSegment = .decks
    @State private var launch: StudyLaunch?
    @State private var showNewDeck = false
    @State private var showGenerate = false
    @State private var quizSetup: QuizSetupTarget?
    @State private var showNewMemo = false

    private var dueCards: [Flashcard] {
        allCards.filter { $0.status != .archived && $0.dueDate <= Date() }
    }

    private var activeQuestions: [QuizQuestion] {
        allQuestions.filter { $0.status != .archived }
    }

    private var wrongQuestions: [QuizQuestion] {
        activeQuestions.filter { $0.lastAnswerCorrect == false }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Picker("Section", selection: $segment) {
                        ForEach(RevisionSegment.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if segment == .decks {
                        dueCard
                        quickModes
                        decksSection
                    } else {
                        MemoListSection()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 100)
            }
            .background(AppBackground())
            .navigationTitle("Révisions")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if segment == .decks {
                            Button { showNewDeck = true } label: { Label("Nouveau paquet", systemImage: "plus.rectangle.on.rectangle") }
                            Button { showGenerate = true } label: { Label("Générer depuis un document", systemImage: "wand.and.stars") }
                        } else {
                            Button { showNewMemo = true } label: { Label("Nouvelle fiche", systemImage: "note.text.badge.plus") }
                        }
                    } label: {
                        Image(systemName: "plus").fontWeight(.semibold)
                    }
                }
            }
            .navigationDestination(for: RevisionDeck.self) { deck in
                DeckDetailView(deck: deck)
            }
            .navigationDestination(for: MemoSheet.self) { memo in
                MemoDetailView(memo: memo)
            }
            .navigationDestination(for: LibraryDocument.self) { document in
                DocumentReaderView(document: document)
            }
            .navigationDestination(for: ReaderRoute.self) { route in
                DocumentReaderView(document: route.document, initialPage: route.page)
            }
            .sheet(isPresented: $showNewDeck) { DeckEditorView(deck: nil) }
            .sheet(isPresented: $showGenerate) { GenerateRevisionView(document: nil) }
            .sheet(isPresented: $showNewMemo) { MemoEditorView(memo: nil, sourceDocument: nil, sourcePage: 0) }
            .sheet(item: $quizSetup) { target in
                QuizSetupView(target: target) { questions, config in
                    launch = StudyLaunch(kind: .quiz(questions, config), deck: target.deck)
                }
            }
            .fullScreenCover(item: $launch) { launch in
                StudySessionContainer(launch: launch)
            }
            .onAppear(perform: consumeRequest)
            .onChange(of: router.requestReviewAll) { _, _ in consumeRequest() }
        }
    }

    private func consumeRequest() {
        guard router.requestReviewAll else { return }
        router.requestReviewAll = false
        segment = .decks
        if !dueCards.isEmpty {
            launch = StudyLaunch(kind: .flashcards(dueCards), deck: nil)
        } else {
            router.show("Aucune carte à réviser pour le moment", symbol: "checkmark.seal.fill")
        }
    }

    // MARK: Cartes du jour

    private var dueCard: some View {
        GlassCard(tint: Theme.red) {
            HStack(spacing: 16) {
                ZStack {
                    ProgressRing(progress: allCards.isEmpty ? 0 : 1 - Double(dueCards.count) / Double(max(allCards.count, 1)),
                                 lineWidth: 7)
                    Image(systemName: "brain.head.profile")
                        .font(.title3)
                        .foregroundStyle(Theme.red)
                }
                .frame(width: 62, height: 62)
                VStack(alignment: .leading, spacing: 4) {
                    Text(dueCards.isEmpty ? "Tout est à jour" : "\(dueCards.count) carte(s) à réviser")
                        .font(.headline)
                    Text(dueCards.isEmpty
                         ? "Revenez plus tard : la répétition espacée programme vos prochaines cartes."
                         : "Répétition espacée : les cartes reviennent au bon moment pour être mémorisées.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if !dueCards.isEmpty {
                Button {
                    launch = StudyLaunch(kind: .flashcards(dueCards), deck: nil)
                } label: {
                    Label("Réviser maintenant", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 12)
            }
        }
    }

    // MARK: Modes rapides

    private var quickModes: some View {
        HStack(spacing: 12) {
            modeButton(title: "Examen blanc", subtitle: "\(activeQuestions.count) questions", symbol: "timer", color: Theme.night) {
                quizSetup = QuizSetupTarget(deck: nil, questions: activeQuestions, mode: .exam)
            }
            .disabled(activeQuestions.isEmpty)
            modeButton(title: "Mes erreurs", subtitle: "\(wrongQuestions.count) à revoir", symbol: "arrow.uturn.backward.circle.fill", color: Theme.red) {
                quizSetup = QuizSetupTarget(deck: nil, questions: wrongQuestions, mode: .errors)
            }
            .disabled(wrongQuestions.isEmpty)
        }
    }

    private func modeButton(title: String, subtitle: String, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                IconBadge(symbol: symbol, color: color, size: 38)
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Theme.primaryText)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .glassCardBackground(cornerRadius: 20)
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: Paquets

    @ViewBuilder
    private var decksSection: some View {
        SectionHeader(title: "Paquets par thème", symbol: "rectangle.stack.fill")
        if decks.isEmpty {
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Aucun paquet").font(.headline)
                    Text("Créez un paquet manuellement ou générez des flashcards et QCM à partir d'un de vos documents.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button("Générer depuis un document") { showGenerate = true }
                        .buttonStyle(PrimaryButtonStyle())
                }
            }
        }
        LazyVStack(spacing: 12) {
            ForEach(decks) { deck in
                NavigationLink(value: deck) {
                    DeckCard(deck: deck)
                }
                .buttonStyle(PressableStyle())
            }
        }
    }
}

// MARK: - Carte de paquet

struct DeckCard: View {
    let deck: RevisionDeck

    var body: some View {
        let due = deck.dueCards().count
        let toCheck = (deck.cards ?? []).filter { $0.status == .generated }.count
            + (deck.questions ?? []).filter { $0.status == .generated }.count
        HStack(spacing: 14) {
            IconBadge(symbol: deck.symbol, color: Color(hex: deck.colorHex), size: 50)
            VStack(alignment: .leading, spacing: 5) {
                Text(deck.title)
                    .font(.headline)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 10) {
                    Label("\(deck.activeCards.count)", systemImage: "rectangle.on.rectangle")
                    Label("\(deck.activeQuestions.count)", systemImage: "checklist")
                    if due > 0 {
                        Label("\(due)", systemImage: "clock.badge.exclamationmark")
                            .foregroundStyle(Theme.red)
                    }
                    if toCheck > 0 {
                        Label("\(toCheck)", systemImage: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                    }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                ProgressView(value: deck.masteryRatio)
                    .tint(Color(hex: deck.colorHex))
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .glassCardBackground()
    }
}

// MARK: - Conteneur de séance

struct StudySessionContainer: View {
    let launch: StudyLaunch

    var body: some View {
        switch launch.kind {
        case .flashcards(let cards):
            FlashcardSessionView(model: FlashcardSessionModel(cards: cards, deck: launch.deck))
        case .quiz(let questions, let config):
            QuizSessionView(model: QuizSessionModel(questions: questions, deck: launch.deck, configuration: config))
        }
    }
}
