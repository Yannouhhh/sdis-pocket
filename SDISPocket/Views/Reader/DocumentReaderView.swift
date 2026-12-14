//
//  DocumentReaderView.swift
//  SDIS Pocket
//
//  Lecteur de documents : PDFKit pour les PDF, Quick Look pour les autres
//  formats (Word, Excel, PowerPoint, images…). Fonctionne hors connexion.
//

import SwiftUI
import SwiftData
import PDFKit
import QuickLook

struct DocumentReaderView: View {
    let document: LibraryDocument
    var initialPage: Int? = nil

    var body: some View {
        Group {
            if document.isPDF {
                PDFReaderScreen(document: document, initialPage: initialPage)
            } else {
                QuickLookScreen(document: document)
            }
        }
        .onAppear {
            document.lastOpenedAt = Date()
            document.openCount += 1
        }
    }
}

// MARK: - Lecteur PDF

struct PDFReaderScreen: View {
    let document: LibraryDocument
    var initialPage: Int?

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppRouter.self) private var router
    @State private var model: PDFReaderModel
    @State private var showSearch = false
    @State private var showNoteEditor = false
    @State private var noteText = ""
    @State private var showInfo = false
    @State private var showGenerate = false
    @State private var showGoTo = false
    @State private var goToPage = ""
    @State private var showNewMemo = false

    init(document: LibraryDocument, initialPage: Int?) {
        self.document = document
        self.initialPage = initialPage
        _model = State(initialValue: PDFReaderModel(document: document))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if let error = model.loadError {
                ContentUnavailableView("Lecture impossible", systemImage: "exclamationmark.triangle", description: Text(error))
            } else {
                PDFKitView(model: model,
                           startPage: (initialPage ?? 0) > 0 ? (initialPage ?? 1) - 1 : document.lastPageIndex)
                    .ignoresSafeArea(edges: .bottom)
            }

            annotationBar
                .padding(.bottom, 12)
        }
        .background(Color(uiColor: .secondarySystemBackground))
        .navigationTitle(document.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text(document.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(model.pageLabel)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showSearch = true
                } label: {
                    Image(systemName: "magnifyingglass")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        document.isFavorite.toggle()
                        try? context.save()
                        Haptics.success()
                    } label: {
                        Label(document.isFavorite ? "Retirer des favoris" : "Ajouter aux favoris",
                              systemImage: document.isFavorite ? "star.slash" : "star")
                    }
                    Button { showGoTo = true } label: {
                        Label("Aller à la page…", systemImage: "arrow.right.doc.on.clipboard")
                    }
                    Button { showInfo = true } label: {
                        Label("Infos, statut et versions", systemImage: "info.circle")
                    }
                    Button { showGenerate = true } label: {
                        Label("Générer des révisions", systemImage: "wand.and.stars")
                    }
                    Button { showNewMemo = true } label: {
                        Label("Créer une fiche depuis cette page", systemImage: "note.text.badge.plus")
                    }
                    Divider()
                    Button {
                        model.saveIfNeeded()
                    } label: {
                        Label("Enregistrer les annotations", systemImage: "square.and.arrow.down")
                    }
                    .disabled(!model.hasUnsavedChanges)
                    ShareLink(item: document.fileURL) {
                        Label("Partager / exporter le PDF", systemImage: "square.and.arrow.up")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $showSearch) {
            ReaderSearchSheet(model: model)
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        .sheet(isPresented: $showInfo) { DocumentInfoView(document: document) }
        .sheet(isPresented: $showGenerate) { GenerateRevisionView(document: document) }
        .sheet(isPresented: $showNewMemo) {
            MemoEditorView(memo: nil, sourceDocument: document, sourcePage: model.currentPageIndex + 1)
        }
        .alert("Ajouter une note", isPresented: $showNoteEditor) {
            TextField("Votre note", text: $noteText, axis: .vertical)
            Button("Ajouter") {
                model.addNote(noteText)
                noteText = ""
            }
            Button("Annuler", role: .cancel) { noteText = "" }
        } message: {
            Text("La note sera ajoutée en haut de la page \(model.currentPageIndex + 1).")
        }
        .alert("Aller à la page", isPresented: $showGoTo) {
            TextField("Numéro (1 à \(model.pageCount))", text: $goToPage)
                .keyboardType(.numberPad)
            Button("Aller") {
                if let number = Int(goToPage) { model.go(toPageIndex: number - 1) }
                goToPage = ""
            }
            Button("Annuler", role: .cancel) { goToPage = "" }
        }
        .onDisappear {
            model.rememberPosition()
            model.saveIfNeeded()
            try? context.save()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                model.rememberPosition()
                model.saveIfNeeded()
            }
        }
    }

    // MARK: Barre d'annotation flottante (accessible au pouce)

    private var annotationBar: some View {
        HStack(spacing: 4) {
            ForEach(AnnotationTool.allCases) { tool in
                Button {
                    if !model.annotateSelection(with: tool) {
                        router.show("Sélectionnez d'abord du texte (appui long)", symbol: "hand.point.up.left")
                    }
                } label: {
                    Image(systemName: tool.symbol)
                        .font(.body.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(tool.label)
            }

            Menu {
                ForEach(PDFReaderModel.colors, id: \.0) { item in
                    Button {
                        model.highlightColor = item.1
                        Haptics.selection()
                    } label: {
                        Label(item.0, systemImage: "circle.fill")
                    }
                }
            } label: {
                Circle()
                    .fill(Color(uiColor: model.highlightColor.withAlphaComponent(1)))
                    .frame(width: 22, height: 22)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .frame(width: 44, height: 44)
            }

            Divider().frame(height: 24)

            Button {
                showNoteEditor = true
            } label: {
                Image(systemName: "note.text.badge.plus")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Ajouter une note")

            Button {
                model.clearAnnotationsOnCurrentPage()
            } label: {
                Image(systemName: "eraser")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Effacer les annotations de la page")
        }
        .tint(Theme.primaryText)
        .padding(.horizontal, 8)
        .glassCapsule()
    }
}

// MARK: - Recherche dans le document

struct ReaderSearchSheet: View {
    @Bindable var model: PDFReaderModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            List {
                if model.results.isEmpty && !model.searchText.isEmpty {
                    Text("Aucun résultat. Appuyez sur « Rechercher » du clavier.")
                        .foregroundStyle(.secondary)
                }
                if !model.results.isEmpty {
                    Section("\(model.results.count) résultat(s)") {
                        ForEach(model.results) { hit in
                            Button {
                                model.go(to: hit)
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Text("p. \(hit.pageIndex + 1)")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(Theme.red)
                                        .frame(width: 44, alignment: .leading)
                                    Text(hit.snippet)
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.primaryText)
                                        .lineLimit(3)
                                }
                            }
                        }
                    }
                }
                if model.document.usedOCR {
                    Section {
                        Label("Document scanné : la recherche utilise le texte reconnu par OCR.", systemImage: "text.viewfinder")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .searchable(text: $model.searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Rechercher dans le document")
            .onSubmit(of: .search) { model.search() }
            .navigationTitle("Rechercher")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Effacer") { model.clearSearch() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Pont UIKit → SwiftUI pour PDFView

struct PDFKitView: UIViewRepresentable {
    let model: PDFReaderModel
    let startPage: Int

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.document = model.pdf
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.pageShadowsEnabled = true
        view.backgroundColor = .secondarySystemBackground
        view.usePageViewController(false)
        model.pdfView = view

        context.coordinator.observe(view)

        if startPage > 0, let page = model.pdf?.page(at: min(startPage, (model.pdf?.pageCount ?? 1) - 1)) {
            DispatchQueue.main.async {
                view.go(to: page)
            }
        }
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    final class Coordinator: NSObject {
        let model: PDFReaderModel
        private var observer: NSObjectProtocol?

        init(model: PDFReaderModel) { self.model = model }

        func observe(_ view: PDFView) {
            observer = NotificationCenter.default.addObserver(forName: .PDFViewPageChanged, object: view, queue: .main) { [weak self, weak view] _ in
                guard let self, let view, let page = view.currentPage, let pdf = view.document else { return }
                let index = pdf.index(for: page)
                MainActor.assumeIsolated {
                    self.model.currentPageIndex = index
                }
            }
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }
    }
}

// MARK: - Quick Look (Word, Excel, PowerPoint, images, texte…)

struct QuickLookScreen: View {
    let document: LibraryDocument
    @State private var showInfo = false

    var body: some View {
        QuickLookPreview(url: document.fileURL)
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(document.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { showInfo = true } label: { Label("Infos et classement", systemImage: "info.circle") }
                        ShareLink(item: document.fileURL) { Label("Partager le fichier", systemImage: "square.and.arrow.up") }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                }
            }
            .sheet(isPresented: $showInfo) { DocumentInfoView(document: document) }
    }
}

struct QuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}
