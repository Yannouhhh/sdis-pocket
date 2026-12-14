//
//  MemoViews.swift
//  SDIS Pocket
//
//  Fiches personnelles (fiches mémo) : texte enrichi (Markdown),
//  listes, tableaux, image, code couleur, lien vers le document source,
//  impression.
//

import SwiftUI
import SwiftData
import PhotosUI

// MARK: - Liste

struct MemoListSection: View {
    @Query(sort: \MemoSheet.updatedAt, order: .reverse) private var memos: [MemoSheet]
    @State private var showNew = false
    @State private var search = ""

    private var filtered: [MemoSheet] {
        let sorted = memos.sorted { ($0.isPinned ? 1 : 0, $0.updatedAt) > ($1.isPinned ? 1 : 0, $1.updatedAt) }
        guard !search.isEmpty else { return sorted }
        return sorted.filter {
            $0.title.range(of: search, options: [.caseInsensitive, .diacriticInsensitive]) != nil
                || $0.body.range(of: search, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Rechercher dans mes fiches", text: $search)
            }
            .padding(12)
            .glassCardBackground(cornerRadius: 16)

            if memos.isEmpty {
                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Aucune fiche personnelle").font(.headline)
                        Text("Créez vos fiches mémo : titres, listes, tableaux, image, lien vers le document source et impression.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Créer une fiche") { showNew = true }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                }
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(filtered) { memo in
                    NavigationLink(value: memo) {
                        MemoTile(memo: memo)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
        .sheet(isPresented: $showNew) {
            MemoEditorView(memo: nil, sourceDocument: nil, sourcePage: 0)
        }
    }
}

struct MemoTile: View {
    let memo: MemoSheet

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: memo.symbol)
                    .foregroundStyle(Color(hex: memo.colorHex))
                Spacer()
                if memo.isPinned {
                    Image(systemName: "pin.fill").font(.caption).foregroundStyle(Theme.red)
                }
            }
            Text(memo.title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(memo.body.replacingOccurrences(of: "#", with: "").replacingOccurrences(of: "*", with: ""))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(4)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Text(memo.updatedAt.formatted(date: .abbreviated, time: .omitted))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(hex: memo.colorHex).opacity(0.10))
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2).fill(Color(hex: memo.colorHex)).frame(width: 4).padding(.vertical, 14)
        }
        .glassCardBackground(cornerRadius: 20)
    }
}

// MARK: - Consultation

struct MemoDetailView: View {
    @Bindable var memo: MemoSheet
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showEditor = false
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    IconBadge(symbol: memo.symbol, color: Color(hex: memo.colorHex), size: 44)
                    VStack(alignment: .leading) {
                        Text(memo.title).font(.title2.weight(.bold))
                        Text("Modifiée le \(memo.updatedAt.formatted(date: .long, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let data = memo.imageData, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                MarkdownBlockView(markdown: memo.body, accent: Color(hex: memo.colorHex))
                if let source = memo.sourceDocument {
                    NavigationLink(value: ReaderRoute(document: source, page: max(1, memo.sourcePage))) {
                        Label("Source : \(source.citation(page: memo.sourcePage > 0 ? memo.sourcePage : nil))",
                              systemImage: "doc.text.magnifyingglass")
                            .font(.subheadline.weight(.semibold))
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassCardBackground(cornerRadius: 14)
                    }
                }
            }
            .padding(20)
        }
        .background(AppBackground())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Modifier") { showEditor = true }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        memo.isPinned.toggle()
                        try? context.save()
                    } label: {
                        Label(memo.isPinned ? "Désépingler" : "Épingler", systemImage: "pin")
                    }
                    Button {
                        PrintService.printHTML(PrintService.markdownToHTML(memo.body), title: memo.title,
                                               image: memo.imageData.flatMap { UIImage(data: $0) })
                    } label: {
                        Label("Imprimer / PDF", systemImage: "printer")
                    }
                    ShareLink(item: "\(memo.title)\n\n\(memo.body)") {
                        Label("Partager le texte", systemImage: "square.and.arrow.up")
                    }
                    Divider()
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Supprimer", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis")
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            MemoEditorView(memo: memo, sourceDocument: memo.sourceDocument, sourcePage: memo.sourcePage)
        }
        .confirmationDialog("Supprimer cette fiche ?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                context.delete(memo)
                try? context.save()
                dismiss()
            }
        }
    }
}

// MARK: - Rendu Markdown (titres, listes, tableaux, gras, italique, surlignage ==texte==)

struct MarkdownBlockView: View {
    let markdown: String
    var accent: Color = Theme.red

    private enum Block {
        case heading(Int, String)
        case bullet(String)
        case table([[String]])
        case paragraph(String)
        case spacer
    }

    private var blocks: [Block] {
        var result: [Block] = []
        var tableRows: [[String]] = []
        func flushTable() {
            if !tableRows.isEmpty { result.append(.table(tableRows)); tableRows = [] }
        }
        for raw in markdown.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("|") {
                let cells = line.trimmingCharacters(in: CharacterSet(charactersIn: "|"))
                    .components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                if !cells.allSatisfy({ $0.allSatisfy { $0 == "-" || $0 == ":" } }) { tableRows.append(cells) }
                continue
            }
            flushTable()
            if line.hasPrefix("### ") { result.append(.heading(3, String(line.dropFirst(4)))) }
            else if line.hasPrefix("## ") { result.append(.heading(2, String(line.dropFirst(3)))) }
            else if line.hasPrefix("# ") { result.append(.heading(1, String(line.dropFirst(2)))) }
            else if line.hasPrefix("- ") || line.hasPrefix("• ") || line.hasPrefix("* ") { result.append(.bullet(String(line.dropFirst(2)))) }
            else if line.isEmpty { result.append(.spacer) }
            else { result.append(.paragraph(line)) }
        }
        flushTable()
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(let level, let text):
                    inlineText(text)
                        .font(level == 1 ? .title2.weight(.bold) : (level == 2 ? .title3.weight(.bold) : .headline))
                        .foregroundStyle(level == 1 ? accent : Theme.primaryText)
                        .padding(.top, 6)
                case .bullet(let text):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(accent).frame(width: 6, height: 6)
                        inlineText(text)
                    }
                case .table(let rows):
                    tableView(rows)
                case .paragraph(let text):
                    inlineText(text)
                case .spacer:
                    Spacer().frame(height: 4)
                }
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func inlineText(_ text: String) -> Text {
        // ==surlignage== → gras coloré ; le reste est interprété en Markdown inline.
        let converted = text.replacingOccurrences(of: #"==(.+?)=="#, with: "**$1**", options: .regularExpression)
        if let attributed = try? AttributedString(markdown: converted,
                                                  options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            return Text(attributed)
        }
        return Text(text)
    }

    private func tableView(_ rows: [[String]]) -> some View {
        let columns = rows.map { $0.count }.max() ?? 1
        return Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                GridRow {
                    ForEach(0..<columns, id: \.self) { col in
                        inlineText(col < row.count ? row[col] : "")
                            .font(rowIndex == 0 ? .caption.weight(.bold) : .caption)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(rowIndex == 0 ? accent.opacity(0.15) : Color.clear)
                            .overlay(Rectangle().stroke(Color.primary.opacity(0.12), lineWidth: 0.5))
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

// MARK: - Édition

struct MemoEditorView: View {
    let memo: MemoSheet?
    let sourceDocument: LibraryDocument?
    let sourcePage: Int

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \LibraryDocument.title) private var documents: [LibraryDocument]

    @State private var title = ""
    @State private var text = ""
    @State private var colorHex = "C8102E"
    @State private var symbol = "note.text"
    @State private var documentID: UUID?
    @State private var page = 0
    @State private var photoItem: PhotosPickerItem?
    @State private var imageData: Data?
    @State private var showPreview = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Titre de la fiche", text: $title)
                        .font(.title3.weight(.semibold))
                }
                Section {
                    if showPreview {
                        MarkdownBlockView(markdown: text, accent: Color(hex: colorHex))
                    } else {
                        TextEditor(text: $text)
                            .frame(minHeight: 260)
                            .font(.body.monospaced())
                    }
                    formattingBar
                } header: {
                    HStack {
                        Text("Contenu")
                        Spacer()
                        Button(showPreview ? "Éditer" : "Aperçu") { showPreview.toggle() }
                            .font(.caption.weight(.semibold))
                    }
                } footer: {
                    Text("# Titre · **gras** · *italique* · ==surligné== · - liste · | tableau | à | colonnes |")
                }
                Section("Image (schéma, photo)") {
                    if let imageData, let image = UIImage(data: imageData) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 180)
                        Button("Retirer l'image", role: .destructive) { self.imageData = nil }
                    }
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(imageData == nil ? "Ajouter une image" : "Remplacer l'image", systemImage: "photo.badge.plus")
                    }
                }
                Section("Document source") {
                    Picker("Document", selection: $documentID) {
                        Text("Aucun").tag(UUID?.none)
                        ForEach(documents) { doc in
                            Text(doc.title).tag(UUID?.some(doc.id))
                        }
                    }
                    if documentID != nil {
                        Stepper("Page : \(page == 0 ? "—" : String(page))", value: $page, in: 0...9999)
                    }
                }
                ColorSymbolPicker(colorHex: $colorHex, symbol: $symbol,
                                  symbols: ["note.text", "list.bullet.clipboard", "exclamationmark.triangle.fill",
                                            "flame.fill", "cross.case.fill", "car.fill", "atom", "bolt.fill",
                                            "antenna.radiowaves.left.and.right", "person.3.fill", "wrench.and.screwdriver.fill", "star.fill"])
            }
            .navigationTitle(memo == nil ? "Nouvelle fiche" : "Modifier la fiche")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer", action: save)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        let resized = image.preparingThumbnail(of: CGSize(width: 1600, height: 1600 * image.size.height / max(image.size.width, 1))) ?? image
                        imageData = resized.jpegData(compressionQuality: 0.8)
                    }
                }
            }
        }
    }

    private var formattingBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                formatButton("Titre", "textformat.size") { text += (text.isEmpty || text.hasSuffix("\n") ? "" : "\n") + "# " }
                formatButton("Gras", "bold") { text += "**texte**" }
                formatButton("Surligné", "highlighter") { text += "==important==" }
                formatButton("Liste", "list.bullet") { text += (text.isEmpty || text.hasSuffix("\n") ? "" : "\n") + "- " }
                formatButton("Tableau", "tablecells") {
                    text += (text.isEmpty || text.hasSuffix("\n") ? "" : "\n") + "| Colonne 1 | Colonne 2 |\n|---|---|\n| Valeur | Valeur |\n"
                }
            }
        }
    }

    private func formatButton(_ label: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
            showPreview = false
        } label: {
            Label(label, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.red.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }

    private func load() {
        if let memo {
            title = memo.title
            text = memo.body
            colorHex = memo.colorHex
            symbol = memo.symbol
            imageData = memo.imageData
            documentID = memo.sourceDocument?.id
            page = memo.sourcePage
        } else {
            documentID = sourceDocument?.id
            page = sourcePage
            if let sourceDocument {
                title = "Fiche — \(sourceDocument.title)"
            }
        }
    }

    private func save() {
        let target = memo ?? MemoSheet(title: title)
        if memo == nil { context.insert(target) }
        target.title = title.trimmingCharacters(in: .whitespaces)
        target.body = text
        target.colorHex = colorHex
        target.symbol = symbol
        target.imageData = imageData
        target.sourceDocument = documents.first { $0.id == documentID }
        target.sourcePage = documentID == nil ? 0 : page
        target.updatedAt = Date()
        try? context.save()
        Haptics.success()
        dismiss()
    }
}
