//
//  RevisionModels.swift
//  SDIS Pocket
//
//  Paquets de révision, flashcards, QCM et historique des séances.
//

import Foundation
import SwiftData

/// Cycle de vie d'un contenu de révision (traçabilité).
enum ContentStatus: Int, Codable, CaseIterable {
    case generated = 0   // généré automatiquement, à vérifier
    case validated = 1   // vérifié par l'utilisateur
    case modified = 2    // modifié par l'utilisateur
    case archived = 3    // retiré des révisions

    var label: String {
        switch self {
        case .generated: return "À vérifier"
        case .validated: return "Validé"
        case .modified: return "Modifié"
        case .archived: return "Archivé"
        }
    }

    var symbol: String {
        switch self {
        case .generated: return "exclamationmark.circle"
        case .validated: return "checkmark.seal.fill"
        case .modified: return "pencil.circle.fill"
        case .archived: return "archivebox.fill"
        }
    }
}

/// Origine d'un contenu de révision.
enum ContentOrigin: Int, Codable {
    case manual = 0
    case extraction = 1      // règles d'extraction locales (sans IA)
    case onDeviceAI = 2      // Apple Intelligence, exécuté sur l'iPhone
}

// MARK: - Paquet

@Model
final class RevisionDeck {
    var id: UUID = UUID()
    var title: String = ""
    var symbol: String = "rectangle.stack.fill"
    var colorHex: String = "C8102E"
    var createdAt: Date = Date()
    var summary: String = ""
    /// Fiche de révision (texte libre ou généré à partir des définitions).
    var revisionSheet: String = ""

    var sourceDocument: LibraryDocument?

    @Relationship(deleteRule: .cascade, inverse: \Flashcard.deck)
    var cards: [Flashcard]? = []

    @Relationship(deleteRule: .cascade, inverse: \QuizQuestion.deck)
    var questions: [QuizQuestion]? = []

    @Relationship(deleteRule: .cascade, inverse: \StudySession.deck)
    var sessions: [StudySession]? = []

    init(title: String, symbol: String = "rectangle.stack.fill", colorHex: String = "C8102E", sourceDocument: LibraryDocument? = nil) {
        self.id = UUID()
        self.title = title
        self.symbol = symbol
        self.colorHex = colorHex
        self.sourceDocument = sourceDocument
        self.createdAt = Date()
    }

    var activeCards: [Flashcard] {
        (cards ?? []).filter { $0.status != .archived }.sorted { $0.createdAt < $1.createdAt }
    }

    var activeQuestions: [QuizQuestion] {
        (questions ?? []).filter { $0.status != .archived }.sorted { $0.createdAt < $1.createdAt }
    }

    func dueCards(at date: Date = .now) -> [Flashcard] {
        activeCards.filter { $0.dueDate <= date }
    }

    /// Part des cartes « maîtrisées » (intervalle ≥ 21 jours).
    var masteryRatio: Double {
        let active = activeCards
        guard !active.isEmpty else { return 0 }
        return Double(active.filter { $0.intervalDays >= 21 }.count) / Double(active.count)
    }

    var lastSession: StudySession? {
        (sessions ?? []).max { $0.date < $1.date }
    }
}

// MARK: - Flashcard (répétition espacée SM-2 simplifiée)

@Model
final class Flashcard {
    var id: UUID = UUID()
    var front: String = ""
    var back: String = ""
    var sourceRef: String = ""
    var sourceExcerpt: String = ""
    var createdAt: Date = Date()
    var statusRaw: Int = ContentStatus.validated.rawValue
    var originRaw: Int = ContentOrigin.manual.rawValue

    var ease: Double = 2.5
    var intervalDays: Int = 0
    var repetitions: Int = 0
    var lapses: Int = 0
    var dueDate: Date = Date()
    var lastReviewedAt: Date?

    var deck: RevisionDeck?

    init(front: String, back: String, sourceRef: String = "", sourceExcerpt: String = "",
         status: ContentStatus = .validated, origin: ContentOrigin = .manual) {
        self.id = UUID()
        self.front = front
        self.back = back
        self.sourceRef = sourceRef
        self.sourceExcerpt = sourceExcerpt
        self.statusRaw = status.rawValue
        self.originRaw = origin.rawValue
        self.createdAt = Date()
        self.dueDate = Date()
    }

    var status: ContentStatus {
        get { ContentStatus(rawValue: statusRaw) ?? .validated }
        set { statusRaw = newValue.rawValue }
    }

    var origin: ContentOrigin {
        get { ContentOrigin(rawValue: originRaw) ?? .manual }
        set { originRaw = newValue.rawValue }
    }
}

// MARK: - Question de QCM

@Model
final class QuizQuestion {
    var id: UUID = UUID()
    var prompt: String = ""
    var choices: [String] = []
    var correctIndex: Int = 0
    var explanation: String = ""
    var sourceRef: String = ""
    var sourceExcerpt: String = ""
    var createdAt: Date = Date()
    var statusRaw: Int = ContentStatus.validated.rawValue
    var originRaw: Int = ContentOrigin.manual.rawValue
    var timesAnswered: Int = 0
    var timesCorrect: Int = 0
    /// Résultat de la dernière réponse (nil = jamais répondue) : sert à « Réviser mes erreurs ».
    var lastAnswerCorrect: Bool?
    var lastAnsweredAt: Date?

    var deck: RevisionDeck?

    static let trueLabel = "Vrai"
    static let falseLabel = "Faux"

    var isTrueFalse: Bool { choices == [Self.trueLabel, Self.falseLabel] }

    init(prompt: String, choices: [String], correctIndex: Int, explanation: String = "",
         sourceRef: String = "", sourceExcerpt: String = "",
         status: ContentStatus = .validated, origin: ContentOrigin = .manual) {
        self.id = UUID()
        self.prompt = prompt
        self.choices = choices
        self.correctIndex = correctIndex
        self.explanation = explanation
        self.sourceRef = sourceRef
        self.sourceExcerpt = sourceExcerpt
        self.statusRaw = status.rawValue
        self.originRaw = origin.rawValue
        self.createdAt = Date()
    }

    var status: ContentStatus {
        get { ContentStatus(rawValue: statusRaw) ?? .validated }
        set { statusRaw = newValue.rawValue }
    }

    var origin: ContentOrigin {
        get { ContentOrigin(rawValue: originRaw) ?? .manual }
        set { originRaw = newValue.rawValue }
    }

    var successRate: Double {
        guard timesAnswered > 0 else { return 0 }
        return Double(timesCorrect) / Double(timesAnswered)
    }
}

// MARK: - Séance de révision (suivi de progression)

enum SessionKind: String, Codable {
    case flashcards
    case quiz
}

@Model
final class StudySession {
    var id: UUID = UUID()
    var date: Date = Date()
    var kindRaw: String = SessionKind.flashcards.rawValue
    var total: Int = 0
    var correct: Int = 0
    var durationSeconds: Int = 0

    var deck: RevisionDeck?

    init(kind: SessionKind, total: Int, correct: Int, durationSeconds: Int, deck: RevisionDeck?) {
        self.id = UUID()
        self.date = Date()
        self.kindRaw = kind.rawValue
        self.total = total
        self.correct = correct
        self.durationSeconds = durationSeconds
        self.deck = deck
    }

    var kind: SessionKind { SessionKind(rawValue: kindRaw) ?? .flashcards }

    var scoreRatio: Double {
        guard total > 0 else { return 0 }
        return Double(correct) / Double(total)
    }
}

// MARK: - Fiche personnelle (fiche mémo)

@Model
final class MemoSheet {
    var id: UUID = UUID()
    var title: String = ""
    /// Contenu au format Markdown (titres, gras, listes, tableaux simples, liens).
    var body: String = ""
    var colorHex: String = "C8102E"
    var symbol: String = "note.text"
    var isPinned: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    /// Document source lié (optionnel) et page.
    var sourceDocument: LibraryDocument?
    var sourcePage: Int = 0
    /// Image jointe (stockée dans la base, hors du fichier principal).
    @Attribute(.externalStorage) var imageData: Data?

    init(title: String, body: String = "", colorHex: String = "C8102E") {
        self.id = UUID()
        self.title = title
        self.body = body
        self.colorHex = colorHex
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}
