//
//  LibraryView.swift
//  SDIS Pocket
//
//  Onglet Bibliothèque : dossiers, catégories, favoris, recherche plein texte.
//

import SwiftUI
import SwiftData

struct LibraryView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    @Query(sort: \LibraryDocument.importedAt, order: .reverse) private var documents: [LibraryDocument]
    @Query(sort: \Folder.name) private var folders: [Folder]
    @Query(sort: \DocCategory.sortIndex) private var categories: [DocCategory]

    @State private var vm = LibraryViewModel()
    @State private var actions = LibraryActionCenter()
    @State private var folderToEdit: Folder?
    @State private var folderToDelete: Folder?

    private var rootFolders: [Folder] { folders.filter { $0.parent == nil } }
    private var rootDocuments: [LibraryDocument] { vm.sorted(documents.filter { $0.folder == nil }) }

    var body: some View {
        @Bindable var vm = vm

        NavigationStack {
            List {
                Section {
                    filterChips
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

                if vm.isSearching {
                    searchResults
                } else if vm.isFiltering {
                    filteredSection
                } else {
                    foldersSection
                    rootDocumentsSection
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .overlay {
                if documents.isEmpty && folders.isEmpty && !vm.isSearching {
                    emptyState
                }
            }
            .navigationTitle("Bibliothèque")
            .searchable(text: $vm.searchText, prompt: "Titre, contenu, référence…")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    sortMenu
                }
                ToolbarItem(placement: .topBarTrailing) {
                    LibraryAddMenu(center: actions)
                }
            }
            .navigationDestination(for: Folder.self) { folder in
                FolderDetailView(folder: folder)
            }
            .navigationDestination(for: LibraryDocument.self) { document in
                DocumentReaderView(document: document)
            }
            .navigationDestination(for: ReaderRoute.self) { route in
                DocumentReaderView(document: route.document, initialPage: route.page)
            }
            .libraryActions(actions, folder: nil)
            .sheet(item: $folderToEdit) { folder in
                FolderEditorView(folder: folder, parent: folder.parent)
            }
            .confirmationDialog("Supprimer le dossier ?", isPresented: Binding(
                get: { folderToDelete != nil },
                set: { if !$0 { folderToDelete = nil } }), titleVisibility: .visible) {
                Button("Supprimer le dossier", role: .destructive) {
                    if let folder = folderToDelete {
                        context.delete(folder)
                        try? context.save()
                        Haptics.warning()
                    }
                    folderToDelete = nil
                }
            } message: {
                Text("Ses sous-dossiers seront supprimés. Les documents ne sont pas effacés : ils reviennent à la racine de la bibliothèque.")
            }
            .onAppear(perform: consumeRequests)
            .onChange(of: router.librarySearch) { _, _ in consumeRequests() }
            .onChange(of: router.libraryCategoryID) { _, _ in consumeRequests() }
            .onChange(of: router.requestFileImport) { _, _ in consumeRequests() }
            .onChange(of: router.requestScan) { _, _ in consumeRequests() }
        }
    }

    private func consumeRequests() {
        if router.requestFileImport {
            router.requestFileImport = false
            actions.showImporter = true
        }
        if router.requestScan {
            router.requestScan = false
            actions.showScanner = true
        }
        if let query = router.librarySearch {
            router.librarySearch = nil
            vm.filter = .all
            vm.searchText = query
        }
        if let categoryID = router.libraryCategoryID {
            router.libraryCategoryID = nil
            vm.searchText = ""
            vm.filter = .category(categoryID)
        }
    }

    // MARK: Filtres

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(title: "Tous", symbol: "square.grid.2x2.fill", colorHex: "0B1A33", filter: .all)
                chip(title: "Favoris", symbol: "star.fill", colorHex: "E9A400", filter: .favorites)
                ForEach([DocumentStatus.toCheck, .replaced, .archived]) { status in
                    chip(title: status.label, symbol: status.symbol, colorHex: status.colorHex, filter: .status(status))
                }
                ForEach(categories.filter { $0.parent == nil }) { category in
                    chip(title: category.name, symbol: category.symbol, colorHex: category.colorHex,
                         filter: .category(category.id))
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
        }
    }

    private func chip(title: String, symbol: String, colorHex: String, filter: LibraryFilter) -> some View {
        Button {
            Haptics.selection()
            withAnimation(.snappy) { vm.filter = (vm.filter == filter && filter != .all) ? .all : filter }
        } label: {
            CategoryChip(name: title, symbol: symbol, colorHex: colorHex, isSelected: vm.filter == filter)
        }
        .buttonStyle(PressableStyle())
    }

    private var sortMenu: some View {
        Menu {
            Picker("Trier par", selection: $vm.sort) {
                ForEach(LibrarySort.allCases) { option in
                    Label(option.rawValue, systemImage: option.symbol).tag(option)
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
        }
    }

    // MARK: Sections

    @ViewBuilder
    private var foldersSection: some View {
        if !rootFolders.isEmpty {
            Section("Dossiers") {
                ForEach(rootFolders) { folder in
                    NavigationLink(value: folder) {
                        FolderRow(folder: folder)
                    }
                    .swipeActions(edge: .trailing) {
                        Button { folderToDelete = folder } label: { Label("Supprimer", systemImage: "trash.fill") }
                            .tint(.red)
                        Button { folderToEdit = folder } label: { Label("Modifier", systemImage: "pencil") }
                            .tint(Theme.night)
                    }
                    .contextMenu {
                        Button { folderToEdit = folder } label: { Label("Renommer / personnaliser", systemImage: "pencil") }
                        Button(role: .destructive) { folderToDelete = folder } label: { Label("Supprimer", systemImage: "trash") }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var rootDocumentsSection: some View {
        if !rootDocuments.isEmpty {
            Section(rootFolders.isEmpty ? "Documents" : "Documents non classés") {
                ForEach(rootDocuments) { document in
                    LibraryDocumentRow(document: document)
                }
            }
        }
    }

    @ViewBuilder
    private var filteredSection: some View {
        let docs = vm.sorted(vm.applyFilter(documents))
        Section("\(docs.count) document(s)") {
            if docs.isEmpty {
                Text("Aucun document pour ce filtre.")
                    .foregroundStyle(.secondary)
            }
            ForEach(docs) { document in
                LibraryDocumentRow(document: document, showFolder: true)
            }
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        let titles = vm.titleMatches(documents)
        let hits = vm.contentMatches(documents)
        let matchingFolders = folders.filter { $0.name.range(of: vm.searchText, options: [.caseInsensitive, .diacriticInsensitive]) != nil }

        if !matchingFolders.isEmpty {
            Section("Dossiers") {
                ForEach(matchingFolders) { folder in
                    NavigationLink(value: folder) { FolderRow(folder: folder) }
                }
            }
        }
        if !titles.isEmpty {
            Section("Documents") {
                ForEach(titles) { document in
                    LibraryDocumentRow(document: document, showFolder: true)
                }
            }
        }
        Section("Dans le contenu (\(hits.count))") {
            if hits.isEmpty {
                Text("Aucune occurrence dans le texte des documents indexés.")
                    .foregroundStyle(.secondary)
            }
            ForEach(hits) { hit in
                NavigationLink(value: ReaderRoute(document: hit.document, page: hit.page)) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(hit.document.title)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Spacer()
                            Text("p. \(hit.page)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.red)
                        }
                        Text(hit.snippet)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Bibliothèque vide", systemImage: "books.vertical")
        } description: {
            Text("Importez vos GDO, notes de service et fiches réflexes depuis l'app Fichiers, ou scannez un document papier. Tout reste sur cet iPhone.")
        } actions: {
            Button("Importer des fichiers") { actions.showImporter = true }
                .buttonStyle(.borderedProminent)
                .tint(Theme.red)
            Button("Scanner un document") { actions.showScanner = true }
                .tint(Theme.red)
        }
    }
}

// MARK: - Dossier

struct FolderDetailView: View {
    let folder: Folder

    @Environment(\.modelContext) private var context
    @State private var vm = LibraryViewModel()
    @State private var actions = LibraryActionCenter()
    @State private var showEdit = false
    @State private var folderToEdit: Folder?
    @State private var folderToDelete: Folder?

    var body: some View {
        List {
            if !folder.subfolders.isEmpty {
                Section("Sous-dossiers") {
                    ForEach(folder.subfolders) { sub in
                        NavigationLink(value: sub) { FolderRow(folder: sub) }
                            .swipeActions(edge: .trailing) {
                                Button { folderToDelete = sub } label: { Label("Supprimer", systemImage: "trash.fill") }
                                    .tint(.red)
                                Button { folderToEdit = sub } label: { Label("Modifier", systemImage: "pencil") }
                                    .tint(Theme.night)
                            }
                    }
                }
            }
            Section(folder.documentList.isEmpty ? "" : "Documents") {
                ForEach(vm.sorted(folder.documentList)) { document in
                    LibraryDocumentRow(document: document)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .overlay {
            if folder.subfolders.isEmpty && folder.documentList.isEmpty {
                ContentUnavailableView {
                    Label("Dossier vide", systemImage: folder.symbol)
                } description: {
                    Text("Ajoutez des documents ou créez un sous-dossier avec le bouton +.")
                } actions: {
                    Button("Importer ici") { actions.showImporter = true }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.red)
                }
            }
        }
        .navigationTitle(folder.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showEdit = true } label: { Image(systemName: "slider.horizontal.3") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                LibraryAddMenu(center: actions)
            }
        }
        .libraryActions(actions, folder: folder)
        .sheet(isPresented: $showEdit) {
            FolderEditorView(folder: folder, parent: folder.parent)
        }
        .sheet(item: $folderToEdit) { sub in
            FolderEditorView(folder: sub, parent: folder)
        }
        .confirmationDialog("Supprimer le sous-dossier ?", isPresented: Binding(
            get: { folderToDelete != nil },
            set: { if !$0 { folderToDelete = nil } }), titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                if let sub = folderToDelete {
                    context.delete(sub)
                    try? context.save()
                }
                folderToDelete = nil
            }
        } message: {
            Text("Les documents qu'il contient reviendront à la racine de la bibliothèque.")
        }
    }
}
