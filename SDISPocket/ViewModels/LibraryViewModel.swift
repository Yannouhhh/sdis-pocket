//
//  LibraryViewModel.swift
//  SDIS Pocket
//
//  Filtrage, tri et recherche (titre + contenu) de la bibliothèque.
//

import Foundation
import SwiftData
import SwiftUI

enum LibrarySort: String, CaseIterable, Identifiable {
    case recent = "Ajout récent"
    case title = "Titre"
    case lastOpened = "Dernière ouverture"
    case size = "Taille"
    case publication = "Date de publication"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .recent: return "clock"
        case .title: return "textformat"
        case .lastOpened: return "eye"
        case .size: return "internaldrive"
        case .publication: return "calendar"
        }
    }
}

enum LibraryFilter: Hashable {
    case all
    case favorites
    case category(UUID)
    case status(DocumentStatus)
}

struct ContentHit: Identifiable {
    let id = UUID()
    let document: LibraryDocument
    let page: Int
    let snippet: String
}

@MainActor
@Observable
final class LibraryViewModel {
    var searchText = ""
    var filter: LibraryFilter = .all
    var sort: LibrarySort = .recent

    var isSearching: Bool { searchText.trimmingCharacters(in: .whitespaces).count >= 2 }
    var isFiltering: Bool { filter != .all }

    func sorted(_ docs: [LibraryDocument]) -> [LibraryDocument] {
        switch sort {
        case .recent:
            return docs.sorted { $0.importedAt > $1.importedAt }
        case .title:
            return docs.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .lastOpened:
            return docs.sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
        case .size:
            return docs.sorted { $0.fileSize > $1.fileSize }
        case .publication:
            return docs.sorted { ($0.documentDate ?? .distantPast) > ($1.documentDate ?? .distantPast) }
        }
    }

    func applyFilter(_ docs: [LibraryDocument]) -> [LibraryDocument] {
        switch filter {
        case .all: return docs
        case .favorites: return docs.filter { $0.isFavorite }
        case .category(let id): return docs.filter { $0.category?.id == id || $0.category?.parent?.id == id }
        case .status(let status): return docs.filter { $0.status == status }
        }
    }

    /// Documents dont le titre, la référence ou les notes correspondent.
    func titleMatches(_ docs: [LibraryDocument]) -> [LibraryDocument] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return sorted(applyFilter(docs).filter {
            $0.title.range(of: query, options: options) != nil
                || $0.reference.range(of: query, options: options) != nil
                || $0.notes.range(of: query, options: options) != nil
                || $0.keywords.range(of: query, options: options) != nil
                || $0.docDescription.range(of: query, options: options) != nil
                || $0.version.range(of: query, options: options) != nil
                || ($0.category?.name.range(of: query, options: options) != nil)
        })
    }

    /// Occurrences dans le contenu des documents (texte extrait / OCR), avec page.
    func contentMatches(_ docs: [LibraryDocument], limitPerDocument: Int = 3, totalLimit: Int = 60) -> [ContentHit] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard query.count >= 2 else { return [] }
        var hits: [ContentHit] = []
        for doc in applyFilter(docs) where !doc.extractedText.isEmpty {
            guard doc.extractedText.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil else { continue }
            var perDoc = 0
            for (index, page) in doc.pageTexts.enumerated() {
                if let snippet = SearchEngine.snippet(of: page, around: query) {
                    hits.append(ContentHit(document: doc, page: index + 1, snippet: snippet))
                    perDoc += 1
                    if perDoc >= limitPerDocument { break }
                }
            }
            if hits.count >= totalLimit { break }
        }
        return hits
    }
}

/// États des actions « + » (import, scan, nouveau dossier) d'un écran de bibliothèque.
@MainActor
@Observable
final class LibraryActionCenter {
    var showImporter = false
    var showScanner = false
    var showNewFolder = false
    var showCategories = false
    var scanNotSupported = false
}
