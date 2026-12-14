//
//  SpacedRepetition.swift
//  SDIS Pocket
//
//  Algorithme de répétition espacée (variante simplifiée de SM-2,
//  celui d'Anki) : plus une carte est connue, plus elle revient tard.
//

import Foundation

enum ReviewGrade: Int, CaseIterable, Identifiable {
    case again = 0, hard, good, easy

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .again: return "À revoir"
        case .hard: return "Difficile"
        case .good: return "Bien"
        case .easy: return "Facile"
        }
    }

    var symbol: String {
        switch self {
        case .again: return "arrow.counterclockwise"
        case .hard: return "tortoise.fill"
        case .good: return "hand.thumbsup.fill"
        case .easy: return "bolt.fill"
        }
    }

    var isSuccess: Bool { self != .again }
}

enum SpacedRepetition {

    static func apply(_ grade: ReviewGrade, to card: Flashcard, now: Date = .now) {
        let calendar = Calendar.current
        card.lastReviewedAt = now

        switch grade {
        case .again:
            card.repetitions = 0
            card.lapses += 1
            card.intervalDays = 0
            card.ease = max(1.3, card.ease - 0.2)
            card.dueDate = now.addingTimeInterval(10 * 60) // revient dans 10 minutes
            return
        case .hard:
            card.ease = max(1.3, card.ease - 0.15)
            card.intervalDays = max(1, Int((Double(max(card.intervalDays, 1)) * 1.2).rounded()))
        case .good:
            switch card.repetitions {
            case 0: card.intervalDays = 1
            case 1: card.intervalDays = 3
            default: card.intervalDays = max(card.intervalDays + 1, Int((Double(card.intervalDays) * card.ease).rounded()))
            }
        case .easy:
            card.ease = min(3.0, card.ease + 0.15)
            switch card.repetitions {
            case 0: card.intervalDays = 4
            default: card.intervalDays = max(card.intervalDays + 2, Int((Double(max(card.intervalDays, 1)) * card.ease * 1.3).rounded()))
            }
        }

        card.repetitions += 1
        card.intervalDays = min(card.intervalDays, 365)
        let startOfToday = calendar.startOfDay(for: now)
        card.dueDate = calendar.date(byAdding: .day, value: card.intervalDays, to: startOfToday) ?? now
    }

    /// Texte d'aide affiché sous chaque bouton de notation.
    static func preview(_ grade: ReviewGrade, for card: Flashcard) -> String {
        switch grade {
        case .again: return "10 min"
        case .hard: return "\(max(1, Int((Double(max(card.intervalDays, 1)) * 1.2).rounded()))) j"
        case .good:
            switch card.repetitions {
            case 0: return "1 j"
            case 1: return "3 j"
            default: return "\(max(card.intervalDays + 1, Int((Double(card.intervalDays) * card.ease).rounded()))) j"
            }
        case .easy:
            return card.repetitions == 0 ? "4 j" : "\(max(card.intervalDays + 2, Int((Double(max(card.intervalDays, 1)) * min(3.0, card.ease + 0.15) * 1.3).rounded()))) j"
        }
    }
}
