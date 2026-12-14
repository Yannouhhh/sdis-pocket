//
//  DocumentImporter.swift
//  SDIS Pocket
//
//  Importation depuis l'app Fichiers, le menu de partage iOS
//  (« Ouvrir dans SDIS Pocket ») et le scanner de documents.
//

import Foundation
import SwiftData
import UniformTypeIdentifiers
import PDFKit
import UIKit

struct ImportReport {
    var imported: [LibraryDocument] = []
    var failures: [String] = []

    var message: String {
        if imported.isEmpty && failures.isEmpty { return "Aucun fichier importé" }
        var parts: [String] = []
        if !imported.isEmpty {
            parts.append(imported.count == 1 ? "1 document importé" : "\(imported.count) documents importés")
        }
        if !failures.isEmpty {
            parts.append("\(failures.count) échec(s)")
        }
        return parts.joined(separator: " · ")
    }
}

@MainActor
enum DocumentImporter {

    /// Types acceptés par le sélecteur de fichiers.
    static var supportedTypes: [UTType] {
        var types: [UTType] = [.pdf, .image, .plainText, .text, .rtf, .commaSeparatedText, .presentation, .spreadsheet]
        let extra = ["com.microsoft.word.doc", "org.openxmlformats.wordprocessingml.document",
                     "com.microsoft.excel.xls", "org.openxmlformats.spreadsheetml.sheet",
                     "com.microsoft.powerpoint.ppt", "org.openxmlformats.presentationml.presentation",
                     "com.apple.iwork.pages.sffpages"]
        types.append(contentsOf: extra.compactMap { UTType($0) })
        return types
    }

    // MARK: Fichiers

    static func importFiles(_ urls: [URL],
                            into folder: Folder?,
                            category: DocCategory? = nil,
                            context: ModelContext) -> ImportReport {
        var report = ImportReport()

        for url in urls {
            let accessing = url.startAccessingSecurityScopedResource()
            defer {
                if accessing { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let copy = try FileStorage.copyIntoLibrary(from: url)
                let title = url.deletingPathExtension().lastPathComponent
                let doc = LibraryDocument(title: title,
                                          storedFileName: copy.storedName,
                                          originalFileName: url.lastPathComponent,
                                          fileExtension: url.pathExtension.isEmpty ? "bin" : url.pathExtension,
                                          fileSize: copy.size)
                doc.folder = folder
                doc.category = category
                if doc.isPDF, let pdf = PDFDocument(url: doc.fileURL) {
                    doc.pageCount = pdf.pageCount
                    if let pdfTitle = pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String,
                       pdfTitle.count > 3, title.count < 4 {
                        doc.title = pdfTitle
                    }
                }
                context.insert(doc)
                report.imported.append(doc)
                FileStorage.cleanInboxCopy(url)
            } catch {
                report.failures.append(url.lastPathComponent)
            }
        }

        try? context.save()
        for doc in report.imported {
            index(doc, context: context)
        }
        return report
    }

    // MARK: Nouvelle version d'un document

    /// Importe une nouvelle version : l'ancienne est conservée avec le statut « Remplacé ».
    static func importNewVersion(of old: LibraryDocument, from url: URL, version: String,
                                 context: ModelContext) -> LibraryDocument? {
        let report = importFiles([url], into: old.folder, category: old.category, context: context)
        guard let doc = report.imported.first else { return nil }
        doc.title = old.title
        doc.reference = old.reference
        doc.keywords = old.keywords
        doc.docDescription = old.docDescription
        doc.version = version
        doc.status = .inForce
        doc.isFavorite = old.isFavorite
        doc.previousVersion = old
        old.status = .replaced
        old.isFavorite = false
        try? context.save()
        return doc
    }

    // MARK: Scanner

    static func importScan(images: [UIImage],
                           title: String,
                           into folder: Folder?,
                           category: DocCategory? = nil,
                           context: ModelContext) -> LibraryDocument? {
        guard !images.isEmpty else { return nil }
        let pdf = PDFDocument()
        for (index, image) in images.enumerated() {
            // Recompression JPEG pour limiter la taille du PDF.
            let compressed = image.jpegData(compressionQuality: 0.7).flatMap { UIImage(data: $0) } ?? image
            if let page = PDFPage(image: compressed) {
                pdf.insert(page, at: index)
            }
        }
        guard let data = pdf.dataRepresentation(),
              let stored = try? FileStorage.writeIntoLibrary(data: data, fileExtension: "pdf") else {
            return nil
        }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let doc = LibraryDocument(title: cleanTitle.isEmpty ? defaultScanTitle() : cleanTitle,
                                  storedFileName: stored.storedName,
                                  originalFileName: "Scan.pdf",
                                  fileExtension: "pdf",
                                  fileSize: stored.size)
        doc.pageCount = pdf.pageCount
        doc.folder = folder
        doc.category = category
        context.insert(doc)
        try? context.save()
        index(doc, context: context)
        return doc
    }

    static func defaultScanTitle() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "d MMM yyyy HH'h'mm"
        return "Scan du \(formatter.string(from: Date()))"
    }

    // MARK: Indexation (texte + OCR), en arrière-plan

    static func index(_ doc: LibraryDocument, context: ModelContext, forceOCR: Bool = false) {
        let url = doc.fileURL
        let ext = doc.fileExtension
        doc.indexing = .pending
        Task.detached(priority: .utility) {
            let result = TextExtractor.extract(from: url, fileExtension: ext, forceOCR: forceOCR)
            await MainActor.run {
                doc.extractedText = result.joined
                doc.usedOCR = result.usedOCR
                if result.pageCount > 0 { doc.pageCount = result.pageCount }
                doc.indexing = result.hasText ? .indexed : .noText
                try? context.save()
            }
        }
    }

    // MARK: Suppression

    static func delete(_ doc: LibraryDocument, context: ModelContext) {
        FileStorage.deleteStoredFile(named: doc.storedFileName)
        context.delete(doc)
        try? context.save()
    }
}
