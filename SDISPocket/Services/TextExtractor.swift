//
//  TextExtractor.swift
//  SDIS Pocket
//
//  Extraction du texte des documents, entièrement sur l'iPhone :
//  - PDF « texte » : PDFKit ;
//  - PDF scannés et images : reconnaissance de texte Vision (OCR) ;
//  - fichiers texte : lecture directe.
//

import Foundation
import PDFKit
import Vision
import UIKit

struct ExtractionResult {
    var pages: [String]
    var usedOCR: Bool
    var pageCount: Int

    var joined: String { pages.joined(separator: String(LibraryDocument.pageSeparator)) }
    var hasText: Bool { pages.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
}

enum TextExtractor {

    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tiff", "gif"]
    static let textExtensions: Set<String> = ["txt", "md", "csv"]

    /// Point d'entrée : à appeler hors du thread principal.
    static func extract(from url: URL, fileExtension: String, forceOCR: Bool = false) -> ExtractionResult {
        let ext = fileExtension.lowercased()
        if ext == "pdf" {
            return extractPDF(url: url, forceOCR: forceOCR)
        }
        if imageExtensions.contains(ext) {
            guard let image = UIImage(contentsOfFile: url.path), let cg = image.cgImage else {
                return ExtractionResult(pages: [], usedOCR: true, pageCount: 1)
            }
            return ExtractionResult(pages: [recognizeText(in: cg)], usedOCR: true, pageCount: 1)
        }
        if textExtensions.contains(ext) {
            let text = (try? String(contentsOf: url, encoding: .utf8))
                ?? (try? String(contentsOf: url, encoding: .isoLatin1))
                ?? ""
            return ExtractionResult(pages: [text], usedOCR: false, pageCount: 1)
        }
        // Formats Office, Pages, etc. : consultables via Quick Look, non indexés en V1.
        return ExtractionResult(pages: [], usedOCR: false, pageCount: 0)
    }

    // MARK: PDF

    static func extractPDF(url: URL, forceOCR: Bool) -> ExtractionResult {
        guard let pdf = PDFDocument(url: url) else {
            return ExtractionResult(pages: [], usedOCR: false, pageCount: 0)
        }
        let count = pdf.pageCount
        var pages: [String] = []
        var usedOCR = false

        for index in 0..<count {
            autoreleasepool {
                guard let page = pdf.page(at: index) else { pages.append(""); return }
                let native = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                // Page sans couche texte (scan) : OCR de repli.
                if forceOCR || native.count < 20 {
                    let ocr = ocrPage(page)
                    if ocr.count > native.count {
                        pages.append(ocr)
                        usedOCR = true
                        return
                    }
                }
                pages.append(native)
            }
        }
        return ExtractionResult(pages: pages, usedOCR: usedOCR, pageCount: count)
    }

    static func ocrPage(_ page: PDFPage) -> String {
        let bounds = page.bounds(for: .mediaBox)
        let longest = max(bounds.width, bounds.height)
        guard longest > 0 else { return "" }
        // Rendu à ~2500 px sur le plus grand côté : bon compromis précision / mémoire.
        let scale = min(4.0, 2500.0 / longest)
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        let image = page.thumbnail(of: size, for: .mediaBox)
        guard let cg = image.cgImage else { return "" }
        return recognizeText(in: cg)
    }

    // MARK: Vision OCR

    static func recognizeText(in image: CGImage) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["fr-FR", "en-US"]
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return ""
        }
        let observations = request.results ?? []
        return observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }
}
