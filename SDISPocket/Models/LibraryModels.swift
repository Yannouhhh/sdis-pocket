//
//  LibraryModels.swift
//  SDIS Pocket
//
//  Modèles SwiftData de la bibliothèque documentaire.
//  Toutes les propriétés ont une valeur par défaut et les relations sont
//  optionnelles : cela rend le schéma compatible avec une future
//  synchronisation iCloud (CloudKit), désactivée par défaut.
//

import Foundation
import SwiftData

// MARK: - Dossier (arborescence dossiers / sous-dossiers)

@Model
final class Folder {
    var id: UUID = UUID()
    var name: String = ""
    var symbol: String = "folder.fill"
    var colorHex: String = "C8102E"
    var createdAt: Date = Date()
    var sortIndex: Int = 0

    var parent: Folder?

    @Relationship(deleteRule: .cascade, inverse: \Folder.parent)
    var children: [Folder]? = []

    /// Les documents ne sont jamais supprimés avec un dossier : ils reviennent à la racine.
    @Relationship(deleteRule: .nullify, inverse: \LibraryDocument.folder)
    var documents: [LibraryDocument]? = []

    init(name: String, symbol: String = "folder.fill", colorHex: String = "C8102E", parent: Folder? = nil) {
        self.id = UUID()
        self.name = name
        self.symbol = symbol
        self.colorHex = colorHex
        self.parent = parent
        self.createdAt = Date()
    }

    var subfolders: [Folder] {
        (children ?? []).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var documentList: [LibraryDocument] {
        (documents ?? []).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// Nombre total de documents, sous-dossiers inclus.
    var totalDocumentCount: Int {
        (documents?.count ?? 0) + (children ?? []).reduce(0) { $0 + $1.totalDocumentCount }
    }

    /// Chemin lisible : « GDO › Secours à personne ».
    var path: String {
        var names: [String] = [name]
        var current = parent
        var guardCount = 0
        while let folder = current, guardCount < 20 {
            names.insert(folder.name, at: 0)
            current = folder.parent
            guardCount += 1
        }
        return names.joined(separator: " › ")
    }

    /// Vrai si `other` est ce dossier ou l'un de ses descendants (évite les déplacements circulaires).
    func containsOrIs(_ other: Folder) -> Bool {
        if other.id == id { return true }
        return (children ?? []).contains { $0.containsOrIs(other) }
    }
}

// MARK: - Catégorie (thème personnalisable : GDO, GTO, Notes de service…)

@Model
final class DocCategory {
    var id: UUID = UUID()
    var name: String = ""
    var symbol: String = "tag.fill"
    var colorHex: String = "C8102E"
    var sortIndex: Int = 0

    /// Catégorie parente (nil = catégorie principale ; sinon sous-catégorie).
    var parent: DocCategory?

    @Relationship(deleteRule: .cascade, inverse: \DocCategory.parent)
    var subcategories: [DocCategory]? = []

    @Relationship(deleteRule: .nullify, inverse: \LibraryDocument.category)
    var documents: [LibraryDocument]? = []

    init(name: String, symbol: String = "tag.fill", colorHex: String = "C8102E", sortIndex: Int = 0, parent: DocCategory? = nil) {
        self.id = UUID()
        self.name = name
        self.symbol = symbol
        self.colorHex = colorHex
        self.sortIndex = sortIndex
        self.parent = parent
    }

    var sortedSubcategories: [DocCategory] {
        (subcategories ?? []).sorted { $0.sortIndex == $1.sortIndex ? $0.name < $1.name : $0.sortIndex < $1.sortIndex }
    }

    /// « Incendie › Feux de forêt »
    var fullName: String {
        if let parent { return "\(parent.name) › \(name)" }
        return name
    }

    /// Identifiants de la catégorie et de ses sous-catégories (pour le filtrage).
    var familyIDs: Set<UUID> {
        var ids: Set<UUID> = [id]
        for sub in subcategories ?? [] { ids.formUnion(sub.familyIDs) }
        return ids
    }
}

/// Statut réglementaire d'un document.
enum DocumentStatus: Int, Codable, CaseIterable, Identifiable {
    case inForce = 0      // en vigueur
    case toCheck = 1      // à vérifier
    case archived = 2     // archivé
    case replaced = 3     // remplacé par une version plus récente

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .inForce: return "En vigueur"
        case .toCheck: return "À vérifier"
        case .archived: return "Archivé"
        case .replaced: return "Remplacé"
        }
    }

    var symbol: String {
        switch self {
        case .inForce: return "checkmark.seal.fill"
        case .toCheck: return "exclamationmark.triangle.fill"
        case .archived: return "archivebox.fill"
        case .replaced: return "arrow.triangle.2.circlepath"
        }
    }

    var colorHex: String {
        switch self {
        case .inForce: return "2A9D8F"
        case .toCheck: return "E9A400"
        case .archived: return "6C757D"
        case .replaced: return "6A4C93"
        }
    }
}

// MARK: - Document

@Model
final class LibraryDocument {
    var id: UUID = UUID()
    var title: String = ""
    /// Nom du fichier dans le dossier privé de l'application (Application Support/Library).
    var storedFileName: String = ""
    var originalFileName: String = ""
    var fileExtension: String = "pdf"
    var fileSize: Int64 = 0
    var pageCount: Int = 0
    var importedAt: Date = Date()
    var lastOpenedAt: Date?
    var lastPageIndex: Int = 0
    var isFavorite: Bool = false
    var notes: String = ""
    /// Description libre.
    var docDescription: String = ""
    /// Mots-clés séparés par des virgules.
    var keywords: String = ""
    /// Numéro de référence (ex. numéro de note de service).
    var reference: String = ""
    /// Numéro de version (ex. « v2 », « 2024-03 »).
    var version: String = ""
    /// Date de publication du document.
    var documentDate: Date?
    var statusRaw: Int = DocumentStatus.inForce.rawValue
    /// Nombre d'ouvertures (statistiques « documents consultés »).
    var openCount: Int = 0

    /// Texte extrait, pages séparées par le caractère « form feed » (U+000C).
    var extractedText: String = ""
    var indexingState: Int = IndexingState.pending.rawValue
    var usedOCR: Bool = false

    var folder: Folder?
    var category: DocCategory?

    /// Version précédente de ce document (historique des versions).
    var previousVersion: LibraryDocument?

    @Relationship(deleteRule: .nullify, inverse: \LibraryDocument.previousVersion)
    var newerVersions: [LibraryDocument]? = []

    @Relationship(deleteRule: .nullify, inverse: \RevisionDeck.sourceDocument)
    var decks: [RevisionDeck]? = []

    @Relationship(deleteRule: .nullify, inverse: \MemoSheet.sourceDocument)
    var memos: [MemoSheet]? = []

    init(title: String, storedFileName: String, originalFileName: String, fileExtension: String, fileSize: Int64) {
        self.id = UUID()
        self.title = title
        self.storedFileName = storedFileName
        self.originalFileName = originalFileName
        self.fileExtension = fileExtension.lowercased()
        self.fileSize = fileSize
        self.importedAt = Date()
    }

    static let pageSeparator: Character = "\u{000C}"

    var pageTexts: [String] {
        guard !extractedText.isEmpty else { return [] }
        return extractedText.split(separator: Self.pageSeparator, omittingEmptySubsequences: false).map(String.init)
    }

    var isPDF: Bool { fileExtension == "pdf" }

    var status: DocumentStatus {
        get { DocumentStatus(rawValue: statusRaw) ?? .inForce }
        set { statusRaw = newValue.rawValue }
    }

    var keywordList: [String] {
        keywords.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Chaîne des versions, de la plus ancienne à la plus récente.
    var versionChain: [LibraryDocument] {
        var older: [LibraryDocument] = []
        var current = previousVersion
        var guardCount = 0
        while let doc = current, guardCount < 50 {
            older.insert(doc, at: 0)
            current = doc.previousVersion
            guardCount += 1
        }
        var newer: [LibraryDocument] = []
        var next = newerVersions?.first
        guardCount = 0
        while let doc = next, guardCount < 50 {
            newer.append(doc)
            next = doc.newerVersions?.first
            guardCount += 1
        }
        return older + [self] + newer
    }

    var indexing: IndexingState {
        get { IndexingState(rawValue: indexingState) ?? .pending }
        set { indexingState = newValue.rawValue }
    }

    var fileURL: URL { FileStorage.url(forStoredFile: storedFileName) }

    var kindSymbol: String {
        switch fileExtension {
        case "pdf": return "doc.richtext.fill"
        case "jpg", "jpeg", "png", "heic", "heif", "tiff", "gif": return "photo.fill"
        case "txt", "md", "rtf": return "doc.plaintext.fill"
        case "doc", "docx", "pages": return "doc.text.fill"
        case "xls", "xlsx", "numbers", "csv": return "tablecells.fill"
        case "ppt", "pptx", "key": return "rectangle.on.rectangle.angled.fill"
        default: return "doc.fill"
        }
    }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    /// Libellé de citation : « Titre — p. 12 ».
    func citation(page: Int?) -> String {
        var label = title
        if !version.isEmpty { label += " (\(version))" }
        if let page { label += " — p. \(page)" }
        return label
    }
}

enum IndexingState: Int, Codable {
    case pending = 0
    case indexed = 1
    case noText = 2
    case failed = 3

    var label: String {
        switch self {
        case .pending: return "Indexation en cours"
        case .indexed: return "Contenu indexé"
        case .noText: return "Aucun texte détecté"
        case .failed: return "Échec de l'indexation"
        }
    }
}
