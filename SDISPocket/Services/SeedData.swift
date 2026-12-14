//
//  SeedData.swift
//  SDIS Pocket
//
//  Données créées au premier lancement : catégories par défaut
//  (modifiables) et un paquet de prise en main de l'application.
//  Aucun contenu opérationnel n'est fourni : seuls vos documents font foi.
//

import Foundation
import SwiftData

@MainActor
enum SeedData {

    static let defaultCategories: [(String, String, String)] = [
        ("Notes de service", "doc.text.fill", "0B1A33"),
        ("Notes opérationnelles", "doc.badge.gearshape.fill", "1B2C4C"),
        ("Fiches techniques", "wrench.and.screwdriver.fill", "1982C4"),
        ("Fiches réflexes", "bolt.badge.clock.fill", "E4572E"),
        ("Règlement opérationnel", "building.columns.fill", "0B1A33"),
        ("Règlement intérieur", "building.2.fill", "6C757D"),
        ("GDO", "book.closed.fill", "C8102E"),
        ("GTO", "book.fill", "9E0B22"),
        ("Référentiels de formation", "graduationcap.fill", "2A9D8F"),
        ("SSUAP", "cross.case.fill", "D7263D"),
        ("Incendie", "flame.fill", "E4572E"),
        ("Secours routier", "car.fill", "1982C4"),
        ("Risques chimiques et technologiques", "atom", "6A4C93"),
        ("Risques électriques", "bolt.fill", "E9A400"),
        ("Opérations diverses", "square.grid.2x2.fill", "2A9D8F"),
        ("Matériels et engins", "truck.box.fill", "C8102E"),
        ("Transmissions radio", "antenna.radiowaves.left.and.right", "1982C4"),
        ("Commandement", "person.3.fill", "0B1A33"),
        ("Sécurité des intervenants", "shield.lefthalf.filled", "E9A400"),
        ("Formations et examens", "checklist", "2A9D8F")
    ]

    static func seedIfNeeded(context: ModelContext) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: SettingsKeys.didSeed) else { return }

        let existing = (try? context.fetchCount(FetchDescriptor<DocCategory>())) ?? 0
        if existing == 0 {
            for (index, item) in defaultCategories.enumerated() {
                context.insert(DocCategory(name: item.0, symbol: item.1, colorHex: item.2, sortIndex: index))
            }
        }

        let deckCount = (try? context.fetchCount(FetchDescriptor<RevisionDeck>())) ?? 0
        if deckCount == 0 {
            let deck = RevisionDeck(title: "Démo — Prise en main de SDIS Pocket", symbol: "sparkles", colorHex: "0B1A33")
            deck.summary = "Paquet de démonstration (aide à l'utilisation de l'application, aucun contenu opérationnel). Vous pouvez le supprimer."
            context.insert(deck)
            let cards: [(String, String)] = [
                ("Comment importer un PDF ?", "Bibliothèque › bouton + › Importer des fichiers, ou depuis une autre app : Partager › SDIS Pocket."),
                ("Comment scanner un document papier ?", "Bibliothèque › bouton + › Scanner. Le texte est reconnu automatiquement (OCR) sur l'iPhone."),
                ("Où sont stockés mes documents ?", "Uniquement sur cet iPhone, chiffrés par iOS. Rien n'est envoyé sur Internet."),
                ("Comment créer des révisions depuis un document ?", "Ouvrez le document › menu ••• › Générer des révisions. Vérifiez ensuite chaque carte."),
                ("Que signifient les boutons « À revoir », « Bien »… ?", "Ils programment le prochain passage de la carte : plus elle est connue, plus elle revient tard.")
            ]
            for (front, back) in cards {
                let card = Flashcard(front: front, back: back, sourceRef: "Aide SDIS Pocket")
                card.deck = deck
                context.insert(card)
            }
            let question = QuizQuestion(prompt: "Où SDIS Pocket stocke-t-il vos documents par défaut ?",
                                        choices: ["Sur un serveur du SDIS", "Uniquement sur cet iPhone", "Sur iCloud", "Chez un prestataire d'IA"],
                                        correctIndex: 1,
                                        explanation: "Par défaut, tout reste sur l'iPhone. iCloud et l'IA sont facultatifs.",
                                        sourceRef: "Aide SDIS Pocket")
            question.deck = deck
            context.insert(question)
        }

        try? context.save()
        defaults.set(true, forKey: SettingsKeys.didSeed)
    }
}
