//
//  HomeView.swift
//  SDIS Pocket
//
//  Tableau de bord : recherche globale, actions rapides, statistiques,
//  question du jour, notes de service récentes, reprise de lecture,
//  favoris, derniers ajouts, révisions en cours, catégories.
//

import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(AppRouter.self) private var router
    @Query(sort: \LibraryDocument.importedAt, order: .reverse) private var documents: [LibraryDocument]
    @Query(sort: \RevisionDeck.createdAt, order: .reverse) private var decks: [RevisionDeck]
    @Query private var cards: [Flashcard]
    @Query private var questions: [QuizQuestion]
    @Query(sort: \StudySession.date, order: .reverse) private var sessions: [StudySession]
    @Query(sort: \DocCategory.sortIndex) private var categories: [DocCategory]
    @AppStorage(SettingsKeys.userName) private var userName = ""
    @AppStorage(SettingsKeys.sdisName) private var sdisName = ""

    @State private var searchText = ""

    private var dueCount: Int { cards.filter { $0.status != .archived && $0.dueDate <= Date() }.count }
    private var favorites: [LibraryDocument] { documents.filter { $0.isFavorite } }
    private var recentlyOpened: [LibraryDocument] {
        documents.filter { $0.lastOpenedAt != nil }
            .sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
    }
    private var newServiceNotes: [LibraryDocument] {
        let limit = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        return documents.filter {
            guard let name = $0.category?.name ?? $0.category?.parent?.name else { return false }
            return SearchEngine.normalize(name).contains("note") && $0.importedAt >= limit && $0.status != .replaced
        }
    }
    private var activeDecks: [RevisionDeck] { decks.filter { !$0.dueCards().isEmpty } }

    private var successRate: Int {
        let quiz = sessions.filter { $0.kind == .quiz }
        let total = quiz.reduce(0) { $0 + $1.total }
        guard total > 0 else { return 0 }
        return Int((Double(quiz.reduce(0) { $0 + $1.correct }) / Double(total) * 100).rounded())
    }

    private var streak: Int {
        let calendar = Calendar.current
        let days = Set(sessions.map { calendar.startOfDay(for: $0.date) })
        var count = 0
        var day = calendar.startOfDay(for: Date())
        if !days.contains(day) {
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        while days.contains(day) {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }

    /// Question du jour : identique toute la journée.
    private var dailyQuestion: QuizQuestion? {
        let pool = questions.filter { $0.status != .archived }.sorted { $0.createdAt < $1.createdAt }
        guard !pool.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return pool[day % pool.count]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    searchBar
                    quickActions
                    statsRow
                    if let question = dailyQuestion {
                        DailyQuestionCard(question: question)
                    }
                    if !newServiceNotes.isEmpty {
                        documentCarousel(title: "Nouvelles notes de service", symbol: "megaphone.fill", items: newServiceNotes)
                    }
                    if !recentlyOpened.isEmpty {
                        documentCarousel(title: "Reprendre la lecture", symbol: "book.pages.fill", items: recentlyOpened, showPage: true)
                    }
                    if !favorites.isEmpty {
                        documentCarousel(title: "Favoris", symbol: "star.fill", items: favorites)
                    }
                    if !documents.isEmpty {
                        documentCarousel(title: "Derniers ajouts", symbol: "clock.fill", items: Array(documents.prefix(10)))
                    }
                    if !activeDecks.isEmpty {
                        revisionsInProgress
                    }
                    categoriesGrid
                    DisclaimerBanner(text: "SDIS Pocket est un outil personnel de consultation et de révision. Il ne remplace ni les référentiels officiels ni les outils opérationnels de votre SDIS.")
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 100)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationDestination(for: LibraryDocument.self) { DocumentReaderView(document: $0) }
            .navigationDestination(for: ReaderRoute.self) { DocumentReaderView(document: $0.document, initialPage: $0.page) }
            .navigationDestination(for: RevisionDeck.self) { DeckDetailView(deck: $0) }
        }
    }

    // MARK: En-tête

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            SDISLogoView(size: 54)
            VStack(alignment: .leading, spacing: 2) {
                Text(greeting)
                    .font(.largeTitle.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(sdisName.isEmpty ? Date().formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized : sdisName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.top, 12)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let base = (hour >= 18 || hour < 5) ? "Bonsoir" : "Bonjour"
        return userName.isEmpty ? base : "\(base) \(userName)"
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Rechercher dans tous les documents", text: $searchText)
                .submitLabel(.search)
                .onSubmit {
                    let query = searchText.trimmingCharacters(in: .whitespaces)
                    guard query.count >= 2 else { return }
                    router.librarySearch = query
                    router.tab = .library
                    searchText = ""
                }
        }
        .padding(14)
        .glassCardBackground(cornerRadius: 18)
    }

    // MARK: Actions rapides

    private var quickActions: some View {
        HStack(spacing: 10) {
            quickAction("Importer", "square.and.arrow.down.fill", Theme.red) {
                router.requestFileImport = true
                router.tab = .library
            }
            quickAction("Scanner", "doc.viewfinder.fill", Color(hex: "1982C4")) {
                router.requestScan = true
                router.tab = .library
            }
            quickAction("Réviser", "rectangle.stack.fill", Color(hex: "2A9D8F")) {
                router.requestReviewAll = true
                router.tab = .revisions
            }
            quickAction("Assistant", "sparkle.magnifyingglass", Theme.night) {
                router.tab = .assistant
            }
        }
    }

    private func quickAction(_ title: String, _ symbol: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(color.gradient))
                    .shadow(color: color.opacity(0.35), radius: 8, y: 4)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.primaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .glassCardBackground(cornerRadius: 20)
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: Statistiques

    private var statsRow: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            StatTile(value: "\(documents.count)", label: "documents", symbol: "books.vertical.fill", color: Theme.night)
            StatTile(value: "\(dueCount)", label: "cartes à réviser", symbol: "clock.badge.exclamationmark.fill", color: Theme.red)
            StatTile(value: "\(successRate) %", label: "réussite aux QCM", symbol: "target", color: Color(hex: "2A9D8F"))
            StatTile(value: "\(streak) j", label: "série de révisions", symbol: "flame.fill", color: .orange)
        }
    }

    // MARK: Carrousels

    private func documentCarousel(title: String, symbol: String, items: [LibraryDocument], showPage: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: title, symbol: symbol)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(items.prefix(12)) { doc in
                        NavigationLink(value: ReaderRoute(document: doc, page: showPage ? doc.lastPageIndex + 1 : 0)) {
                            VStack(alignment: .leading, spacing: 8) {
                                DocumentThumbnail(document: doc, width: 110)
                                Text(doc.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.primaryText)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .frame(width: 110, alignment: .leading)
                                if showPage, doc.pageCount > 0 {
                                    ProgressView(value: Double(doc.lastPageIndex + 1), total: Double(max(doc.pageCount, 1)))
                                        .tint(Theme.red)
                                        .frame(width: 110)
                                } else if let category = doc.category {
                                    Text(category.name)
                                        .font(.caption2)
                                        .foregroundStyle(Color(hex: category.colorHex))
                                        .lineLimit(1)
                                        .frame(width: 110, alignment: .leading)
                                }
                            }
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
            }
            .scrollClipDisabled()
        }
    }

    private var revisionsInProgress: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Révisions en cours", symbol: "rectangle.stack.fill", actionTitle: "Tout réviser") {
                router.requestReviewAll = true
                router.tab = .revisions
            }
            ForEach(activeDecks.prefix(3)) { deck in
                NavigationLink(value: deck) {
                    DeckCard(deck: deck)
                }
                .buttonStyle(PressableStyle())
            }
        }
    }

    private var categoriesGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Catégories", symbol: "square.grid.2x2.fill")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                ForEach(categories.filter { $0.parent == nil }) { category in
                    Button {
                        Haptics.tap()
                        router.libraryCategoryID = category.id
                        router.tab = .library
                    } label: {
                        VStack(spacing: 8) {
                            Image(systemName: category.symbol)
                                .font(.title3)
                                .foregroundStyle(Color(hex: category.colorHex))
                            Text(category.name)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Theme.primaryText)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.85)
                            let count = (category.documents?.count ?? 0) + (category.subcategories ?? []).reduce(0) { $0 + ($1.documents?.count ?? 0) }
                            Text("\(count)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 92)
                        .padding(8)
                        .glassCardBackground(cornerRadius: 18)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
    }
}

// MARK: - Question du jour

struct DailyQuestionCard: View {
    let question: QuizQuestion
    @Environment(\.modelContext) private var context
    @State private var selected: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Question du jour", systemImage: "questionmark.bubble.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.red)
                Spacer()
                if let deck = question.deck {
                    Text(deck.title)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Text(question.prompt)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(question.choices.enumerated()), id: \.offset) { index, choice in
                Button {
                    guard selected == nil else { return }
                    selected = index
                    let correct = index == question.correctIndex
                    question.timesAnswered += 1
                    if correct { question.timesCorrect += 1 }
                    question.lastAnswerCorrect = correct
                    question.lastAnsweredAt = Date()
                    try? context.save()
                    if correct { Haptics.success() } else { Haptics.error() }
                } label: {
                    HStack(alignment: .top) {
                        Image(systemName: icon(for: index))
                            .foregroundStyle(color(for: index))
                        Text(choice)
                            .font(.subheadline)
                            .foregroundStyle(Theme.primaryText)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(color(for: index).opacity(selected == nil ? 0.06 : 0.14)))
                }
                .buttonStyle(PressableStyle())
                .disabled(selected != nil)
            }
            if selected != nil {
                if !question.explanation.isEmpty {
                    Text(question.explanation).font(.caption)
                }
                if !question.sourceRef.isEmpty {
                    Label(question.sourceRef, systemImage: "doc.text.magnifyingglass")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .glassCardBackground()
        .animation(.spring(duration: 0.35), value: selected)
    }

    private func icon(for index: Int) -> String {
        guard let selected else { return "circle" }
        if index == question.correctIndex { return "checkmark.circle.fill" }
        if index == selected { return "xmark.circle.fill" }
        return "circle"
    }

    private func color(for index: Int) -> Color {
        guard let selected else { return Theme.night }
        if index == question.correctIndex { return Color(hex: "2A9D8F") }
        if index == selected { return Theme.red }
        return .secondary
    }
}

// MARK: - Logo du SDIS (personnalisable dans Profil)

struct SDISLogoView: View {
    var size: CGFloat = 54
    @State private var logo: UIImage?
    @AppStorage("logoVersion") private var logoVersion = 0

    var body: some View {
        Group {
            if let logo {
                Image(uiImage: logo)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.08)
                    .frame(width: size, height: size)
                    .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(.white))
            } else {
                Image(systemName: "flame.fill")
                    .font(.system(size: size * 0.45, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(Theme.redGradient))
            }
        }
        .shadow(color: Theme.red.opacity(0.25), radius: 10, y: 4)
        .task(id: logoVersion) { logo = LogoStore.load() }
    }
}

enum LogoStore {
    static var url: URL { FileStorage.libraryDirectory.deletingLastPathComponent().appendingPathComponent("sdis-logo.png") }

    static func load() -> UIImage? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    static func save(_ data: Data?) {
        if let data, let image = UIImage(data: data),
           let png = (image.preparingThumbnail(of: CGSize(width: 400, height: 400 * image.size.height / max(image.size.width, 1))) ?? image).pngData() {
            try? png.write(to: url, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "logoVersion") + 1, forKey: "logoVersion")
    }
}
