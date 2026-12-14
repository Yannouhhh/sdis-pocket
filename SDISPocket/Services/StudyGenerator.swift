//
//  StudyGenerator.swift
//  SDIS Pocket
//
//  Génération de flashcards, de QCM et de fiches de révision à partir
//  du texte d'un document, SANS IA : uniquement des règles d'extraction
//  (définitions « Terme : définition », sigles, valeurs chiffrées).
//  Chaque élément généré conserve sa page source et l'extrait exact,
//  et reçoit le statut « À vérifier ».
//

import Foundation

struct GeneratedCard: Hashable {
    var front: String
    var back: String
    var page: Int
    var excerpt: String
}

struct GeneratedQuestion: Hashable {
    var prompt: String
    var choices: [String]
    var correctIndex: Int
    var explanation: String
    var page: Int
    var excerpt: String
}

struct GenerationOutput {
    var cards: [GeneratedCard] = []
    var questions: [GeneratedQuestion] = []
    var sheet: String = ""

    var isEmpty: Bool { cards.isEmpty && questions.isEmpty }
}

enum RuleBasedGenerator {

    struct Definition: Hashable {
        let term: String
        let definition: String
        let page: Int
        let excerpt: String
        let isAcronym: Bool
    }

    struct KeyFigure: Hashable {
        let sentence: String
        let value: String
        let unit: String
        let page: Int
    }

    // MARK: Point d'entrée

    static func generate(title: String, pages: [String], maxCards: Int = 40, maxQuestions: Int = 25) -> GenerationOutput {
        let definitions = extractDefinitions(from: pages)
        let figures = extractKeyFigures(from: pages)

        var output = GenerationOutput()

        // Flashcards
        var fronts = Set<String>()
        for def in definitions {
            let front = def.isAcronym
                ? "Que signifie le sigle « \(def.term) » ?"
                : "Définition : « \(def.term) »"
            guard fronts.insert(front).inserted else { continue }
            output.cards.append(GeneratedCard(front: front, back: def.definition, page: def.page, excerpt: def.excerpt))
            if output.cards.count >= maxCards { break }
        }
        for figure in figures where output.cards.count < maxCards {
            let blank = figure.sentence.replacingOccurrences(of: figure.value, with: "____", options: [], range: nil)
            guard blank != figure.sentence else { continue }
            let front = "Complétez : \(blank)"
            guard fronts.insert(front).inserted else { continue }
            output.cards.append(GeneratedCard(front: front, back: "\(figure.value) \(figure.unit)".trimmingCharacters(in: .whitespaces),
                                              page: figure.page, excerpt: figure.sentence))
        }

        // QCM à partir des définitions (les distracteurs sont d'autres définitions du même document)
        var rng = SystemRandomNumberGenerator()
        if definitions.count >= 4 {
            for (index, def) in definitions.enumerated() {
                if output.questions.count >= maxQuestions { break }
                let others = definitions.filter { $0.term != def.term && $0.isAcronym == def.isAcronym }
                guard others.count >= 3 else { continue }
                let distractors = Array(others.shuffled(using: &rng).prefix(3))

                if index % 2 == 0 {
                    // « Que signifie X ? » → définitions en propositions
                    var choices = distractors.map { truncate($0.definition, 140) }
                    let correct = truncate(def.definition, 140)
                    guard !choices.contains(correct) else { continue }
                    let position = Int.random(in: 0...3, using: &rng)
                    choices.insert(correct, at: position)
                    let prompt = def.isAcronym
                        ? "Que signifie le sigle « \(def.term) » ?"
                        : "Quelle est la définition de « \(def.term) » ?"
                    output.questions.append(GeneratedQuestion(prompt: prompt, choices: choices, correctIndex: position,
                                                              explanation: "\(def.term) : \(def.definition)",
                                                              page: def.page, excerpt: def.excerpt))
                } else {
                    // Question inverse : définition → terme
                    var choices = distractors.map { $0.term }
                    guard !choices.contains(def.term) else { continue }
                    let position = Int.random(in: 0...3, using: &rng)
                    choices.insert(def.term, at: position)
                    let prompt = "Quel terme correspond à : « \(truncate(def.definition, 160)) » ?"
                    output.questions.append(GeneratedQuestion(prompt: prompt, choices: choices, correctIndex: position,
                                                              explanation: "\(def.term) : \(def.definition)",
                                                              page: def.page, excerpt: def.excerpt))
                }
            }
        }

        // QCM sur les valeurs chiffrées
        for figure in figures where output.questions.count < maxQuestions {
            guard let choices = numericChoices(for: figure.value), choices.count == 4 else { continue }
            let blank = figure.sentence.replacingOccurrences(of: figure.value, with: "____")
            guard blank != figure.sentence else { continue }
            let shuffled = choices.shuffled(using: &rng)
            guard let correctIndex = shuffled.firstIndex(of: figure.value) else { continue }
            let labeled = shuffled.map { "\($0) \(figure.unit)".trimmingCharacters(in: .whitespaces) }
            output.questions.append(GeneratedQuestion(prompt: "Complétez : \(blank)", choices: labeled,
                                                      correctIndex: correctIndex,
                                                      explanation: figure.sentence,
                                                      page: figure.page, excerpt: figure.sentence))
        }

        output.sheet = makeSheet(title: title, definitions: definitions, figures: figures)
        return output
    }

    // MARK: Fiche de révision

    static func makeSheet(title: String, definitions: [Definition], figures: [KeyFigure]) -> String {
        var lines: [String] = ["FICHE DE RÉVISION — \(title)", ""]
        let acronyms = definitions.filter { $0.isAcronym }
        let terms = definitions.filter { !$0.isAcronym }
        if !acronyms.isEmpty {
            lines.append("SIGLES")
            lines += acronyms.prefix(40).map { "• \($0.term) : \($0.definition) (p. \($0.page))" }
            lines.append("")
        }
        if !terms.isEmpty {
            lines.append("DÉFINITIONS ET NOTIONS CLÉS")
            lines += terms.prefix(40).map { "• \($0.term) : \($0.definition) (p. \($0.page))" }
            lines.append("")
        }
        if !figures.isEmpty {
            lines.append("VALEURS À RETENIR")
            lines += figures.prefix(30).map { "• \($0.sentence) (p. \($0.page))" }
            lines.append("")
        }
        if lines.count <= 2 {
            lines.append("Aucune définition ni valeur chiffrée n'a été détectée automatiquement dans ce document.")
        }
        lines.append("Fiche générée automatiquement à partir du document : vérifiez-la avant de l'utiliser.")
        return lines.joined(separator: "\n")
    }

    // MARK: Extraction des définitions

    static func extractDefinitions(from pages: [String]) -> [Definition] {
        var results: [Definition] = []
        var seenTerms = Set<String>()

        let acronymPattern = try? NSRegularExpression(
            pattern: #"([A-ZÀ-Ý][\p{L}'’\- ]{6,90}?)\s*\(([A-Z][A-Z0-9]{1,9})\)"#, options: [])

        for (pageIndex, page) in pages.enumerated() {
            let pageNumber = pageIndex + 1
            let lines = page.components(separatedBy: .newlines)

            for rawLine in lines {
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                guard line.count >= 8, line.count <= 400 else { continue }

                // 1) « Terme : définition » ou « Terme = définition »
                if let separator = line.range(of: " : ") ?? line.range(of: ": ") ?? line.range(of: " = ") {
                    let term = cleanTerm(String(line[..<separator.lowerBound]))
                    let definition = line[separator.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                    if isValidTerm(term), definition.count >= 10, definition.count <= 300,
                       definition.rangeOfCharacter(from: .letters) != nil {
                        let key = SearchEngine.normalize(term)
                        if seenTerms.insert(key).inserted {
                            results.append(Definition(term: term, definition: capitalizeFirst(definition),
                                                      page: pageNumber, excerpt: line,
                                                      isAcronym: isAcronym(term)))
                        }
                        continue
                    }
                }

                // 2) « Développement complet (SIGLE) »
                if let regex = acronymPattern {
                    let nsLine = line as NSString
                    for match in regex.matches(in: line, range: NSRange(location: 0, length: nsLine.length)) {
                        guard match.numberOfRanges == 3 else { continue }
                        let expansion = nsLine.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
                        let acronym = nsLine.substring(with: match.range(at: 2))
                        guard acronymMatches(acronym, expansion: expansion) else { continue }
                        let key = SearchEngine.normalize(acronym)
                        if seenTerms.insert(key).inserted {
                            results.append(Definition(term: acronym, definition: capitalizeFirst(trimmedExpansion(expansion, acronym: acronym)),
                                                      page: pageNumber, excerpt: line, isAcronym: true))
                        }
                    }
                }
            }
        }
        return results
    }

    // MARK: Extraction des valeurs chiffrées

    static func extractKeyFigures(from pages: [String]) -> [KeyFigure] {
        let pattern = #"(\d+(?:[.,]\d+)?)\s?(m³/h|l/min|L/min|km/h|bars?|°C|%|mètres?|litres?|minutes?|secondes?|heures?|kg|km|cm|mm|ans|min|m|l|L|s|h)(?![\p{L}])"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        var figures: [KeyFigure] = []
        var seen = Set<String>()

        for (pageIndex, page) in pages.enumerated() {
            let flattened = page.replacingOccurrences(of: "\n", with: " ")
            let sentences = flattened.components(separatedBy: CharacterSet(charactersIn: ".;!?•"))
            for rawSentence in sentences {
                let sentence = rawSentence.trimmingCharacters(in: .whitespacesAndNewlines)
                guard sentence.count >= 30, sentence.count <= 220 else { continue }
                let ns = sentence as NSString
                guard let match = regex.firstMatch(in: sentence, range: NSRange(location: 0, length: ns.length)),
                      match.numberOfRanges == 3 else { continue }
                let value = ns.substring(with: match.range(at: 1))
                let unit = ns.substring(with: match.range(at: 2))
                // On évite les dates, numéros d'articles, etc.
                if value.count >= 4, !value.contains(","), !value.contains(".") { continue }
                let key = SearchEngine.normalize(sentence)
                guard seen.insert(key).inserted else { continue }
                figures.append(KeyFigure(sentence: sentence, value: value, unit: unit, page: pageIndex + 1))
                if figures.count >= 60 { return figures }
            }
        }
        return figures
    }

    static func numericChoices(for value: String) -> [String]? {
        let usesComma = value.contains(",")
        guard let number = Double(value.replacingOccurrences(of: ",", with: ".")), number > 0 else { return nil }
        let isInteger = number.rounded() == number
        var candidates: [Double] = [number * 2, number / 2, number * 1.5, number + (isInteger ? 1 : 0.5), number * 3, max(0, number - (isInteger ? 1 : 0.5))]
        if isInteger { candidates = candidates.map { $0.rounded() } }
        var set: [String] = [value]
        for candidate in candidates {
            let text = format(candidate, integer: isInteger, comma: usesComma)
            if candidate > 0, !set.contains(text) { set.append(text) }
            if set.count == 4 { break }
        }
        return set.count == 4 ? set : nil
    }

    static func format(_ value: Double, integer: Bool, comma: Bool) -> String {
        if integer { return String(Int(value)) }
        let text = String(format: "%.1f", value)
        return comma ? text.replacingOccurrences(of: ".", with: ",") : text
    }

    // MARK: Utilitaires

    static func cleanTerm(_ raw: String) -> String {
        var term = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let bullets = CharacterSet(charactersIn: "•-–—*·▪►✓0123456789.) ")
        while let first = term.unicodeScalars.first, bullets.contains(first) {
            term.removeFirst()
        }
        return term.trimmingCharacters(in: .whitespaces)
    }

    static func isValidTerm(_ term: String) -> Bool {
        guard term.count >= 2, term.count <= 60 else { return false }
        let words = term.split(separator: " ")
        guard words.count <= 7 else { return false }
        guard let first = term.unicodeScalars.first, CharacterSet.letters.contains(first) else { return false }
        let lower = term.lowercased()
        let banned = ["http", "www", "page", "tél", "tel", "mail", "fax", "date", "objet", "réf", "ref", "pj", "copie", "destinataire", "signé", "le chef", "annexe", "version"]
        if banned.contains(where: { lower.hasPrefix($0) }) { return false }
        return true
    }

    static func isAcronym(_ term: String) -> Bool {
        let letters = term.filter { $0.isLetter }
        return term.count <= 10 && letters.count >= 2 && letters == letters.uppercased() && !term.contains(" ")
    }

    static func acronymMatches(_ acronym: String, expansion: String) -> Bool {
        let initials = expansion
            .split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "'" || $0 == "’" })
            .compactMap { $0.first }
            .map { String($0).uppercased() }
            .joined()
        let normalizedInitials = SearchEngine.normalize(initials).uppercased()
        let letters = acronym.filter { $0.isLetter }
        guard let firstLetter = letters.first else { return false }
        return normalizedInitials.contains(String(firstLetter))
    }

    static func trimmedExpansion(_ expansion: String, acronym: String) -> String {
        // Garde uniquement les derniers mots plausibles (≈ 2 mots par lettre du sigle).
        let words = expansion.split(separator: " ")
        let keep = min(words.count, max(acronym.count * 2, 3))
        return words.suffix(keep).joined(separator: " ")
    }

    static func capitalizeFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    static func truncate(_ text: String, _ length: Int) -> String {
        text.count > length ? String(text.prefix(length - 1)) + "…" : text
    }
}
