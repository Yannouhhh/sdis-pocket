//
//  SearchEngine.swift
//  SDIS Pocket
//
//  Recherche plein texte locale (aucun envoi réseau) :
//  découpage des pages en passages, pondération TF-IDF,
//  insensible aux accents et à la casse. Chaque passage garde
//  la trace de son document et de sa page pour les citations.
//

import Foundation

/// Copie légère d'un document, utilisable hors du thread principal.
struct DocumentSnapshot: Sendable {
    let id: UUID
    let title: String
    let pages: [String]
}

struct Passage: Identifiable, Hashable, Sendable {
    let id = UUID()
    let documentID: UUID
    let documentTitle: String
    let page: Int        // numéro de page (1 = première page)
    let text: String
    let score: Double

    var citation: String { "\(documentTitle) — p. \(page)" }
}

enum SearchEngine {

    static let locale = Locale(identifier: "fr_FR")

    static func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: locale)
    }

    static let stopwords: Set<String> = [
        "le", "la", "les", "un", "une", "des", "de", "du", "d", "l", "et", "ou", "a", "au", "aux",
        "en", "dans", "par", "pour", "sur", "avec", "sans", "sous", "ce", "ces", "cet", "cette",
        "qui", "que", "quoi", "quel", "quelle", "quels", "quelles", "dont", "est", "sont", "etre",
        "il", "elle", "ils", "elles", "on", "nous", "vous", "je", "tu", "se", "sa", "son", "ses",
        "leur", "leurs", "ne", "pas", "plus", "moins", "comment", "pourquoi", "quand", "faut",
        "doit", "dois", "peut", "y", "c", "s", "n", "qu", "j", "t", "m", "me", "te", "mon", "ma",
        "mes", "tes", "nos", "vos", "the", "of", "and", "to"
    ]

    static func terms(of query: String) -> [String] {
        let normalized = normalize(query)
        let parts = normalized.components(separatedBy: CharacterSet.alphanumerics.inverted)
        var seen = Set<String>()
        var result: [String] = []
        for part in parts where part.count >= 2 && !stopwords.contains(part) {
            if seen.insert(part).inserted { result.append(part) }
        }
        return result
    }

    /// Découpe une page en passages d'environ `size` caractères, sur les fins de paragraphe.
    static func chunks(of page: String, size: Int = 700) -> [String] {
        let paragraphs = page
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var chunks: [String] = []
        var current = ""
        for paragraph in paragraphs {
            if current.count + paragraph.count > size, !current.isEmpty {
                chunks.append(current)
                current = ""
            }
            current += current.isEmpty ? paragraph : "\n" + paragraph
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }

    /// Retourne les meilleurs passages pour une question.
    static func search(_ query: String, in documents: [DocumentSnapshot], limit: Int = 6) -> [Passage] {
        let queryTerms = terms(of: query)
        guard !queryTerms.isEmpty else { return [] }
        let normalizedQuery = normalize(query).trimmingCharacters(in: .whitespacesAndNewlines)

        struct Candidate {
            let doc: DocumentSnapshot
            let page: Int
            let text: String
            let normalized: String
        }

        var candidates: [Candidate] = []
        for doc in documents {
            for (pageIndex, page) in doc.pages.enumerated() {
                for chunk in chunks(of: page) {
                    candidates.append(Candidate(doc: doc, page: pageIndex + 1, text: chunk, normalized: normalize(chunk)))
                }
            }
        }
        guard !candidates.isEmpty else { return [] }

        // Fréquence documentaire de chaque terme (IDF).
        var documentFrequency: [String: Int] = [:]
        for term in queryTerms {
            documentFrequency[term] = candidates.reduce(0) { $0 + ($1.normalized.contains(term) ? 1 : 0) }
        }
        let total = Double(candidates.count)

        var scored: [Passage] = []
        for candidate in candidates {
            var score = 0.0
            var matched = 0
            for term in queryTerms {
                let tf = occurrences(of: term, in: candidate.normalized)
                guard tf > 0 else { continue }
                matched += 1
                let df = Double(documentFrequency[term] ?? 1)
                let idf = log(1 + total / df)
                score += (1 + log(Double(tf))) * idf
            }
            guard matched > 0 else { continue }
            let coverage = Double(matched) / Double(queryTerms.count)
            score *= (0.5 + coverage)
            if normalizedQuery.count > 6, candidate.normalized.contains(normalizedQuery) {
                score *= 1.8
            }
            // Bonus si le titre du document correspond.
            let normalizedTitle = normalize(candidate.doc.title)
            if queryTerms.contains(where: { normalizedTitle.contains($0) }) {
                score *= 1.15
            }
            scored.append(Passage(documentID: candidate.doc.id,
                                  documentTitle: candidate.doc.title,
                                  page: candidate.page,
                                  text: candidate.text,
                                  score: score))
        }
        return Array(scored.sorted { $0.score > $1.score }.prefix(limit))
    }

    static func occurrences(of term: String, in text: String) -> Int {
        var count = 0
        var range = text.startIndex..<text.endIndex
        while let found = text.range(of: term, options: [], range: range) {
            count += 1
            range = found.upperBound..<text.endIndex
            if count > 50 { break }
        }
        return count
    }

    /// Extrait autour de la première occurrence de `query` dans `text`.
    static func snippet(of text: String, around query: String, radius: Int = 70) -> String? {
        guard let range = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) else { return nil }
        let start = text.index(range.lowerBound, offsetBy: -radius, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: radius, limitedBy: text.endIndex) ?? text.endIndex
        var result = String(text[start..<end]).replacingOccurrences(of: "\n", with: " ")
        if start > text.startIndex { result = "…" + result }
        if end < text.endIndex { result += "…" }
        return result
    }
}
