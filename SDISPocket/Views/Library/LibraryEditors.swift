//
//  LibraryEditors.swift
//  SDIS Pocket
//
//  Création / modification des dossiers, catégories et fiches documents.
//

import SwiftUI
import SwiftData

// MARK: - Dossier

struct FolderEditorView: View {
    let folder: Folder?
    let parent: Folder?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var colorHex = "C8102E"
    @State private var symbol = "folder.fill"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        IconBadge(symbol: symbol, color: Color(hex: colorHex), size: 48)
                        TextField("Nom du dossier", text: $name)
                            .font(.title3.weight(.semibold))
                    }
                    .padding(.vertical, 4)
                } footer: {
                    if let parent {
                        Text("Dans : \(parent.path)")
                    }
                }
                ColorSymbolPicker(colorHex: $colorHex, symbol: $symbol)
            }
            .navigationTitle(folder == nil ? "Nouveau dossier" : "Modifier le dossier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let folder {
                    name = folder.name
                    colorHex = folder.colorHex
                    symbol = folder.symbol
                }
            }
        }
        .presentationDetents([.large])
    }

    private func save() {
        let cleanName = name.trimmingCharacters(in: .whitespaces)
        if let folder {
            folder.name = cleanName
            folder.colorHex = colorHex
            folder.symbol = symbol
        } else {
            let newFolder = Folder(name: cleanName, symbol: symbol, colorHex: colorHex, parent: parent)
            context.insert(newFolder)
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }
}

// MARK: - Catégories et sous-catégories

struct CategoryManagerView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \DocCategory.sortIndex) private var categories: [DocCategory]
    @State private var editing: CategoryEditTarget?
    @State private var categoryToDelete: DocCategory?

    private var mainCategories: [DocCategory] { categories.filter { $0.parent == nil } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(mainCategories) { category in
                        categoryRow(category, indent: false)
                        ForEach(category.sortedSubcategories) { sub in
                            categoryRow(sub, indent: true)
                        }
                    }
                } footer: {
                    Text("Balayez une catégorie pour la modifier, la supprimer ou lui ajouter une sous-catégorie. Supprimer une catégorie ne supprime pas ses documents.")
                }
            }
            .navigationTitle("Catégories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        editing = CategoryEditTarget(category: nil, parent: nil)
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(item: $editing) { target in
                CategoryEditorView(category: target.category, parent: target.parent, nextIndex: categories.count)
            }
            .confirmationDialog("Supprimer « \(categoryToDelete?.name ?? "") » ?", isPresented: Binding(
                get: { categoryToDelete != nil },
                set: { if !$0 { categoryToDelete = nil } }), titleVisibility: .visible) {
                Button("Supprimer la catégorie", role: .destructive) {
                    if let category = categoryToDelete {
                        context.delete(category)
                        try? context.save()
                    }
                    categoryToDelete = nil
                }
            } message: {
                Text("Ses sous-catégories seront supprimées. Les documents concernés deviendront « sans catégorie ».")
            }
        }
    }

    private func categoryRow(_ category: DocCategory, indent: Bool) -> some View {
        HStack(spacing: 12) {
            if indent {
                Image(systemName: "arrow.turn.down.right")
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 8)
            }
            IconBadge(symbol: category.symbol, color: Color(hex: category.colorHex), size: indent ? 30 : 36)
            Text(category.name)
                .font(indent ? .subheadline : .body.weight(.medium))
            Spacer()
            Text("\(category.documents?.count ?? 0)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .swipeActions(edge: .trailing) {
            Button { categoryToDelete = category } label: { Label("Supprimer", systemImage: "trash.fill") }
                .tint(.red)
            Button { editing = CategoryEditTarget(category: category, parent: category.parent) } label: {
                Label("Modifier", systemImage: "pencil")
            }
            .tint(Theme.night)
        }
        .swipeActions(edge: .leading) {
            if !indent {
                Button { editing = CategoryEditTarget(category: nil, parent: category) } label: {
                    Label("Sous-catégorie", systemImage: "plus")
                }
                .tint(Theme.red)
            }
        }
    }
}

struct CategoryEditTarget: Identifiable {
    let id = UUID()
    let category: DocCategory?
    let parent: DocCategory?
}

struct CategoryEditorView: View {
    let category: DocCategory?
    let parent: DocCategory?
    let nextIndex: Int

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var colorHex = "C8102E"
    @State private var symbol = "tag.fill"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        IconBadge(symbol: symbol, color: Color(hex: colorHex), size: 48)
                        TextField(parent == nil ? "Nom de la catégorie" : "Nom de la sous-catégorie", text: $name)
                            .font(.title3.weight(.semibold))
                    }
                } footer: {
                    if let parent { Text("Sous-catégorie de : \(parent.name)") }
                }
                ColorSymbolPicker(colorHex: $colorHex, symbol: $symbol,
                                  symbols: ["tag.fill"] + Theme.folderSymbols)
            }
            .navigationTitle(category == nil ? "Nouvelle catégorie" : "Modifier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        let clean = name.trimmingCharacters(in: .whitespaces)
                        if let category {
                            category.name = clean
                            category.colorHex = colorHex
                            category.symbol = symbol
                        } else {
                            context.insert(DocCategory(name: clean, symbol: symbol, colorHex: colorHex,
                                                       sortIndex: nextIndex, parent: parent))
                        }
                        try? context.save()
                        Haptics.success()
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let category {
                    name = category.name
                    colorHex = category.colorHex
                    symbol = category.symbol
                } else if let parent {
                    colorHex = parent.colorHex
                    symbol = parent.symbol
                }
            }
        }
    }
}

// MARK: - Sélecteur de dossier (arborescence aplatie)

struct FolderPickerRow: Identifiable {
    let folder: Folder
    let depth: Int
    var id: UUID { folder.id }
}

func flattenFolders(_ folders: [Folder]) -> [FolderPickerRow] {
    var rows: [FolderPickerRow] = []
    func visit(_ folder: Folder, depth: Int) {
        rows.append(FolderPickerRow(folder: folder, depth: depth))
        for child in folder.subfolders { visit(child, depth: depth + 1) }
    }
    for root in folders.filter({ $0.parent == nil }).sorted(by: { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) {
        visit(root, depth: 0)
    }
    return rows
}

// MARK: - Fiche document (métadonnées, statut, versions)

struct DocumentInfoView: View {
    @Bindable var document: LibraryDocument

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router
    @Query(sort: \Folder.name) private var folders: [Folder]
    @Query(sort: \DocCategory.sortIndex) private var categories: [DocCategory]

    @State private var hasDate = false
    @State private var showNewVersionImporter = false
    @State private var newVersionLabel = ""
    @State private var showVersionPrompt = false
    @State private var pendingVersionURL: URL?

    private var categoryRows: [DocCategory] {
        var rows: [DocCategory] = []
        for main in categories.filter({ $0.parent == nil }) {
            rows.append(main)
            rows.append(contentsOf: main.sortedSubcategories)
        }
        return rows
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Identification") {
                    TextField("Titre", text: $document.title, axis: .vertical)
                    TextField("N° de référence (ex. NS 2024-015)", text: $document.reference)
                    TextField("Version (ex. v2, 2024-03)", text: $document.version)
                    Toggle("Date de publication", isOn: $hasDate)
                    if hasDate {
                        DatePicker("Publié le", selection: Binding(
                            get: { document.documentDate ?? Date() },
                            set: { document.documentDate = $0 }), displayedComponents: .date)
                    }
                    Picker("Statut", selection: Binding(
                        get: { document.status },
                        set: { document.status = $0 })) {
                        ForEach(DocumentStatus.allCases) { status in
                            Label(status.label, systemImage: status.symbol).tag(status)
                        }
                    }
                    Toggle(isOn: $document.isFavorite) {
                        Label("Favori", systemImage: "star.fill")
                    }
                }

                Section("Classement") {
                    Picker("Catégorie", selection: Binding(
                        get: { document.category?.id },
                        set: { id in document.category = categories.first { $0.id == id } })) {
                        Text("Aucune").tag(UUID?.none)
                        ForEach(categoryRows) { category in
                            Text(category.parent == nil ? category.name : "   ↳ \(category.name)")
                                .tag(UUID?.some(category.id))
                        }
                    }
                    Picker("Dossier", selection: Binding(
                        get: { document.folder?.id },
                        set: { id in document.folder = folders.first { $0.id == id } })) {
                        Text("Racine de la bibliothèque").tag(UUID?.none)
                        ForEach(flattenFolders(folders)) { row in
                            Text(String(repeating: "   ", count: row.depth) + row.folder.name)
                                .tag(UUID?.some(row.folder.id))
                        }
                    }
                    TextField("Mots-clés (séparés par des virgules)", text: $document.keywords, axis: .vertical)
                }

                Section("Description et annotations personnelles") {
                    TextField("Description", text: $document.docDescription, axis: .vertical)
                        .lineLimit(2...6)
                    TextField("Mes notes", text: $document.notes, axis: .vertical)
                        .lineLimit(3...10)
                }

                Section {
                    ForEach(document.versionChain) { version in
                        HStack {
                            Image(systemName: version.id == document.id ? "smallcircle.filled.circle.fill" : "circle")
                                .foregroundStyle(version.status == .inForce ? Theme.red : .secondary)
                            VStack(alignment: .leading) {
                                Text(version.version.isEmpty ? "Version sans numéro" : version.version)
                                    .font(.subheadline.weight(.semibold))
                                Text("Ajouté le \(version.importedAt.formatted(date: .abbreviated, time: .omitted)) · \(version.status.label)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Button {
                        showNewVersionImporter = true
                    } label: {
                        Label("Importer une nouvelle version", systemImage: "arrow.triangle.2.circlepath.doc.on.clipboard")
                    }
                } header: {
                    Text("Versions")
                } footer: {
                    Text("L'ancienne version est conservée avec le statut « Remplacé ». La version en vigueur est signalée en rouge.")
                }

                Section("Fichier") {
                    LabeledContent("Format", value: document.fileExtension.uppercased())
                    LabeledContent("Taille", value: document.formattedSize)
                    if document.pageCount > 0 {
                        LabeledContent("Pages", value: "\(document.pageCount)")
                    }
                    LabeledContent("Ajouté le", value: document.importedAt.formatted(date: .long, time: .shortened))
                    LabeledContent("Consultations", value: "\(document.openCount)")
                    LabeledContent("Recherche", value: document.indexing.label + (document.usedOCR ? " (OCR)" : ""))
                    if document.isPDF || TextExtractor.imageExtensions.contains(document.fileExtension) {
                        Button {
                            DocumentImporter.index(document, context: context, forceOCR: true)
                            router.show("Reconnaissance du texte relancée", symbol: "text.viewfinder")
                        } label: {
                            Label("Relancer la reconnaissance de texte (OCR)", systemImage: "text.viewfinder")
                        }
                    }
                    ShareLink(item: document.fileURL) {
                        Label("Télécharger / partager le fichier", systemImage: "square.and.arrow.up")
                    }
                }
            }
            .navigationTitle("Infos du document")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") {
                        if !hasDate { document.documentDate = nil }
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .onAppear { hasDate = document.documentDate != nil }
            .fileImporter(isPresented: $showNewVersionImporter,
                          allowedContentTypes: DocumentImporter.supportedTypes,
                          allowsMultipleSelection: false) { result in
                if case .success(let urls) = result, let url = urls.first {
                    pendingVersionURL = url
                    newVersionLabel = ""
                    showVersionPrompt = true
                }
            }
            .alert("Numéro de la nouvelle version", isPresented: $showVersionPrompt) {
                TextField("Ex. v3 ou 2025-01", text: $newVersionLabel)
                Button("Importer") {
                    if let url = pendingVersionURL,
                       DocumentImporter.importNewVersion(of: document, from: url, version: newVersionLabel, context: context) != nil {
                        router.show("Nouvelle version importée", symbol: "arrow.triangle.2.circlepath")
                        Haptics.success()
                        dismiss()
                    }
                    pendingVersionURL = nil
                }
                Button("Annuler", role: .cancel) { pendingVersionURL = nil }
            } message: {
                Text("La version actuelle passera au statut « Remplacé ».")
            }
        }
    }
}
