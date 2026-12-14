//
//  OnDeviceAI.swift
//  SDIS Pocket
//
//  IA FACULTATIVE, désactivée par défaut, exécutée 100 % sur l'iPhone
//  grâce au modèle Apple Intelligence (framework Foundation Models).
//  Aucun texte n'est transmis à un service externe.
//
//  Disponible sur iPhone compatible Apple Intelligence (iPhone 15 Pro et
//  modèles plus récents) avec Apple Intelligence activé dans Réglages.
//

import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

enum OnDeviceAIError: LocalizedError {
    case unavailable(String)
    case emptyContext

    var errorDescription: String? {
        switch self {
        case .unavailable(let reason): return reason
        case .emptyContext: return "Aucun extrait pertinent n'a été trouvé dans vos documents."
        }
    }
}

#if canImport(FoundationModels)
@Generable
struct AIFlashcard {
    @Guide(description: "Question courte en français, posée au recto de la carte")
    var question: String
    @Guide(description: "Réponse exacte et concise, reprise uniquement du texte fourni")
    var answer: String
}

@Generable
struct AIFlashcardSet {
    @Guide(description: "Entre 3 et 6 cartes de révision tirées uniquement du texte fourni")
    var cards: [AIFlashcard]
}

@Generable
struct AIQuestion {
    @Guide(description: "Énoncé de la question en français")
    var question: String
    @Guide(description: "Exactement quatre propositions de réponse, une seule correcte")
    var choices: [String]
    @Guide(description: "Position de la bonne réponse dans choices, de 0 à 3")
    var correctIndex: Int
    @Guide(description: "Courte justification reprenant le texte fourni")
    var explanation: String
}

@Generable
struct AIQuestionSet {
    @Guide(description: "Entre 2 et 5 questions à choix multiples tirées uniquement du texte fourni")
    var questions: [AIQuestion]
}
#endif

enum OnDeviceAI {

    static let notFoundAnswer = "Je ne trouve pas cette information dans vos documents."

    /// Message expliquant pourquoi l'IA n'est pas disponible (nil si disponible).
    static var unavailabilityReason: String? {
        #if canImport(FoundationModels)
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible:
                return "Cet iPhone n'est pas compatible avec Apple Intelligence."
            case .appleIntelligenceNotEnabled:
                return "Activez Apple Intelligence dans Réglages › Apple Intelligence et Siri."
            case .modelNotReady:
                return "Le modèle Apple Intelligence est en cours de téléchargement. Réessayez plus tard."
            @unknown default:
                return "Apple Intelligence n'est pas disponible."
            }
        @unknown default:
            return "Apple Intelligence n'est pas disponible."
        }
        #else
        return "Cette version d'iOS ne permet pas l'IA embarquée."
        #endif
    }

    static var isAvailable: Bool { unavailabilityReason == nil }

    static let assistantInstructions = """
    Tu es l'assistant documentaire d'un sapeur-pompier. Règles impératives :
    1. Réponds UNIQUEMENT à partir des extraits numérotés fournis. N'utilise aucune connaissance extérieure.
    2. Après chaque information, cite la source entre crochets, par exemple [1] ou [2].
    3. Si les extraits ne permettent pas de répondre, réponds exactement : « \(notFoundAnswer) »
    4. N'invente jamais de procédure opérationnelle, de consigne, de valeur chiffrée ou d'étape.
    5. Si deux extraits se contredisent, signale-le explicitement sans trancher.
    6. Réponds en français, de manière concise et structurée.
    """

    static let generatorInstructions = """
    Tu crées du matériel de révision pour des sapeurs-pompiers. Utilise UNIQUEMENT le texte fourni.
    N'ajoute aucune information extérieure et n'invente aucune procédure. Rédige en français.
    """

    // MARK: Assistant

    static func answer(question: String, passages: [Passage]) async throws -> String {
        guard !passages.isEmpty else { throw OnDeviceAIError.emptyContext }
        if let reason = unavailabilityReason { throw OnDeviceAIError.unavailable(reason) }

        #if canImport(FoundationModels)
        // Contexte limité pour respecter la fenêtre du modèle embarqué.
        var context = ""
        for (index, passage) in passages.enumerated() {
            let block = "[\(index + 1)] Source : \(passage.citation)\n\(passage.text)\n\n"
            if context.count + block.count > 6000 { break }
            context += block
        }
        let prompt = """
        EXTRAITS :
        \(context)
        QUESTION : \(question)
        """
        let session = LanguageModelSession(instructions: assistantInstructions)
        let response = try await session.respond(to: prompt)
        return response.content
        #else
        throw OnDeviceAIError.unavailable("IA indisponible.")
        #endif
    }

    // MARK: Résumé

    /// Résumé fidèle d'un document (limité aux ~6 000 premiers caractères pour le modèle embarqué).
    static func summarize(title: String, pages: [String]) async throws -> (summary: String, coveredPages: Int) {
        if let reason = unavailabilityReason { throw OnDeviceAIError.unavailable(reason) }
        #if canImport(FoundationModels)
        var text = ""
        var covered = 0
        for page in pages {
            let trimmed = page.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.count + trimmed.count > 6000 { break }
            text += trimmed + "\n"
            covered += 1
        }
        if text.isEmpty, let first = pages.first { text = String(first.prefix(6000)); covered = 1 }
        guard !text.isEmpty else { throw OnDeviceAIError.emptyContext }
        let session = LanguageModelSession(instructions: """
        Tu résumes fidèlement des documents professionnels de sapeurs-pompiers. Utilise uniquement le texte fourni.
        N'ajoute aucune information, ne complète aucune procédure. Réponds en français avec une liste à puces.
        """)
        let response = try await session.respond(to: "Résume ce texte extrait de « \(title) » :\n\(text)")
        return (response.content, covered)
        #else
        throw OnDeviceAIError.unavailable("IA indisponible.")
        #endif
    }

    // MARK: Génération de révisions

    static func generate(title: String, pages: [String], maxChunks: Int = 6) async throws -> GenerationOutput {
        if let reason = unavailabilityReason { throw OnDeviceAIError.unavailable(reason) }

        #if canImport(FoundationModels)
        var output = GenerationOutput()
        // Sélection de blocs de texte (≈ 3 000 caractères) répartis dans le document.
        var blocks: [(page: Int, text: String)] = []
        var current = ""
        var currentPage = 1
        for (index, page) in pages.enumerated() {
            let trimmed = page.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if current.isEmpty { currentPage = index + 1 }
            current += trimmed + "\n"
            if current.count >= 3000 {
                blocks.append((currentPage, String(current.prefix(3500))))
                current = ""
            }
        }
        if current.count > 200 { blocks.append((currentPage, String(current.prefix(3500)))) }
        guard !blocks.isEmpty else { throw OnDeviceAIError.emptyContext }

        let step = max(1, blocks.count / maxChunks)
        let selected = stride(from: 0, to: blocks.count, by: step).prefix(maxChunks).map { blocks[$0] }

        for block in selected {
            let cardSession = LanguageModelSession(instructions: generatorInstructions)
            if let cards = try? await cardSession.respond(
                to: "Crée des cartes de révision à partir de ce texte :\n\(block.text)",
                generating: AIFlashcardSet.self).content.cards {
                for card in cards where !card.question.isEmpty && !card.answer.isEmpty {
                    output.cards.append(GeneratedCard(front: card.question, back: card.answer,
                                                      page: block.page, excerpt: String(block.text.prefix(400))))
                }
            }

            let quizSession = LanguageModelSession(instructions: generatorInstructions)
            if let questions = try? await quizSession.respond(
                to: "Crée des questions à choix multiples à partir de ce texte :\n\(block.text)",
                generating: AIQuestionSet.self).content.questions {
                for q in questions where q.choices.count == 4 && (0...3).contains(q.correctIndex) {
                    output.questions.append(GeneratedQuestion(prompt: q.question, choices: q.choices,
                                                              correctIndex: q.correctIndex,
                                                              explanation: q.explanation,
                                                              page: block.page,
                                                              excerpt: String(block.text.prefix(400))))
                }
            }
        }
        // La fiche de révision reste générée par règles (traçable, sans reformulation).
        output.sheet = RuleBasedGenerator.generate(title: title, pages: pages).sheet
        return output
        #else
        throw OnDeviceAIError.unavailable("IA indisponible.")
        #endif
    }
}
