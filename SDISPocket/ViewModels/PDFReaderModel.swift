//
//  PDFReaderModel.swift
//  SDIS Pocket
//
//  Logique du lecteur PDF : navigation, recherche (texte + index OCR),
//  surlignage, soulignement, notes et enregistrement des annotations
//  directement dans le fichier PDF (lisibles par toute autre app PDF).
//

import Foundation
import PDFKit
import UIKit
import SwiftUI

struct ReaderSearchHit: Identifiable {
    let id = UUID()
    let pageIndex: Int
    let snippet: String
    let selection: PDFSelection?
}

enum AnnotationTool: String, CaseIterable, Identifiable {
    case highlight, underline, strike

    var id: String { rawValue }

    var label: String {
        switch self {
        case .highlight: return "Surligner"
        case .underline: return "Souligner"
        case .strike: return "Barrer"
        }
    }

    var symbol: String {
        switch self {
        case .highlight: return "highlighter"
        case .underline: return "underline"
        case .strike: return "strikethrough"
        }
    }

    var subtype: PDFAnnotationSubtype {
        switch self {
        case .highlight: return .highlight
        case .underline: return .underline
        case .strike: return .strikeOut
        }
    }
}

@MainActor
@Observable
final class PDFReaderModel {
    let document: LibraryDocument
    let url: URL

    var pdf: PDFDocument?
    @ObservationIgnored weak var pdfView: PDFView?

    var currentPageIndex = 0
    var pageCount = 0
    var searchText = ""
    var results: [ReaderSearchHit] = []
    var isSearching = false
    var hasUnsavedChanges = false
    var highlightColor: UIColor = UIColor(red: 1.0, green: 0.85, blue: 0.1, alpha: 0.55)
    var loadError: String?

    static let colors: [(String, UIColor)] = [
        ("Jaune", UIColor(red: 1.0, green: 0.85, blue: 0.1, alpha: 0.55)),
        ("Vert", UIColor(red: 0.3, green: 0.85, blue: 0.4, alpha: 0.5)),
        ("Bleu", UIColor(red: 0.3, green: 0.6, blue: 1.0, alpha: 0.45)),
        ("Rose", UIColor(red: 1.0, green: 0.4, blue: 0.6, alpha: 0.45)),
        ("Rouge", UIColor(red: 0.85, green: 0.1, blue: 0.2, alpha: 0.45))
    ]

    init(document: LibraryDocument) {
        let fileURL = document.fileURL
        self.document = document
        self.url = fileURL
        if let pdf = PDFDocument(url: fileURL) {
            self.pdf = pdf
            self.pageCount = pdf.pageCount
        } else {
            self.loadError = "Impossible d'ouvrir ce PDF. Le fichier est peut-être endommagé ou protégé par mot de passe."
        }
    }

    var pageLabel: String {
        pageCount > 0 ? "\(currentPageIndex + 1) / \(pageCount)" : ""
    }

    // MARK: Navigation

    func go(toPageIndex index: Int) {
        guard let pdf, let page = pdf.page(at: max(0, min(index, pdf.pageCount - 1))) else { return }
        pdfView?.go(to: page)
    }

    func go(to hit: ReaderSearchHit) {
        if let selection = hit.selection, let view = pdfView {
            view.setCurrentSelection(selection, animate: true)
            view.go(to: selection)
        } else {
            go(toPageIndex: hit.pageIndex)
        }
        Haptics.selection()
    }

    // MARK: Recherche

    func search() {
        results = []
        pdfView?.highlightedSelections = nil
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2, let pdf else { return }

        let selections = pdf.findString(query, withOptions: [.caseInsensitive, .diacriticInsensitive])
        if !selections.isEmpty {
            for selection in selections.prefix(300) {
                guard let page = selection.pages.first else { continue }
                let index = pdf.index(for: page)
                var snippet = query
                if let context = selection.copy() as? PDFSelection {
                    context.extend(atStart: 45)
                    context.extend(atEnd: 70)
                    snippet = (context.string ?? query).replacingOccurrences(of: "\n", with: " ")
                }
                results.append(ReaderSearchHit(pageIndex: index, snippet: snippet, selection: selection))
            }
            for selection in selections { selection.color = UIColor.systemOrange.withAlphaComponent(0.5) }
            pdfView?.highlightedSelections = selections
        } else {
            // PDF scanné : recherche dans l'index OCR.
            for (index, text) in document.pageTexts.enumerated() {
                if let snippet = SearchEngine.snippet(of: text, around: query) {
                    results.append(ReaderSearchHit(pageIndex: index, snippet: snippet, selection: nil))
                }
            }
        }
        Haptics.selection()
    }

    func clearSearch() {
        searchText = ""
        results = []
        pdfView?.highlightedSelections = nil
    }

    // MARK: Annotations

    /// Annote la sélection de texte courante. Retourne false si rien n'est sélectionné.
    @discardableResult
    func annotateSelection(with tool: AnnotationTool) -> Bool {
        guard let view = pdfView, let selection = view.currentSelection,
              let text = selection.string, !text.trimmingCharacters(in: .whitespaces).isEmpty else {
            Haptics.warning()
            return false
        }
        for line in selection.selectionsByLine() {
            for page in line.pages {
                let bounds = line.bounds(for: page)
                let annotation = PDFAnnotation(bounds: bounds, forType: tool.subtype, withProperties: nil)
                annotation.color = tool == .highlight ? highlightColor : highlightColor.withAlphaComponent(0.95)
                annotation.userName = "SDIS Pocket"
                page.addAnnotation(annotation)
            }
        }
        view.clearSelection()
        hasUnsavedChanges = true
        Haptics.success()
        return true
    }

    /// Ajoute une note visible en haut de la page courante.
    func addNote(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let page = pdfView?.currentPage ?? pdf?.page(at: currentPageIndex) else { return }
        let pageBounds = page.bounds(for: .mediaBox)
        let width = min(260, pageBounds.width - 40)
        let font = UIFont.systemFont(ofSize: 11)
        let textHeight = (trimmed as NSString).boundingRect(with: CGSize(width: width - 12, height: .greatestFiniteMagnitude),
                                                            options: [.usesLineFragmentOrigin],
                                                            attributes: [.font: font], context: nil).height
        let height = min(220, textHeight + 16)
        // Décalage pour ne pas superposer plusieurs notes.
        let existing = page.annotations.filter { $0.type == "FreeText" }.count
        let originY = max(20, pageBounds.maxY - 30 - height - CGFloat(existing) * (height + 8))
        let bounds = CGRect(x: pageBounds.maxX - width - 20, y: originY, width: width, height: height)
        let note = PDFAnnotation(bounds: bounds, forType: .freeText, withProperties: nil)
        note.contents = trimmed
        note.font = font
        note.fontColor = .black
        note.color = UIColor(red: 1.0, green: 0.95, blue: 0.6, alpha: 0.95)
        note.userName = "SDIS Pocket"
        page.addAnnotation(note)
        hasUnsavedChanges = true
        Haptics.success()
    }

    /// Supprime les annotations ajoutées sur la page courante.
    func clearAnnotationsOnCurrentPage() {
        guard let page = pdfView?.currentPage else { return }
        let removable: Set<String> = ["Highlight", "Underline", "StrikeOut", "FreeText", "Ink"]
        for annotation in page.annotations where removable.contains(annotation.type ?? "") {
            page.removeAnnotation(annotation)
        }
        hasUnsavedChanges = true
        Haptics.warning()
    }

    var annotationCountOnCurrentPage: Int {
        guard let page = pdf?.page(at: currentPageIndex) else { return 0 }
        let types: Set<String> = ["Highlight", "Underline", "StrikeOut", "FreeText", "Ink"]
        return page.annotations.filter { types.contains($0.type ?? "") }.count
    }

    // MARK: Enregistrement

    func saveIfNeeded() {
        guard hasUnsavedChanges, let pdf else { return }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        if pdf.write(to: temp) {
            do {
                _ = try FileManager.default.replaceItemAt(url, withItemAt: temp)
                FileStorage.protect(url)
                document.fileSize = FileStorage.fileSize(url)
                ThumbnailCache.shared.clear()
                hasUnsavedChanges = false
            } catch {
                try? FileManager.default.removeItem(at: temp)
            }
        }
    }

    func rememberPosition() {
        document.lastPageIndex = currentPageIndex
    }
}
