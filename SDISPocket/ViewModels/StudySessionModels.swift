//
//  StudySessionModels.swift
//  SDIS Pocket
//
//  Logique des séances de flashcards et de QCM (dont quiz chronométrés,
//  examens blancs et révision des erreurs).
//

import Foundation
import SwiftData
import SwiftUI

// MARK: - Flashcards

@MainActor
@Observable
final class FlashcardSessionModel {
    let deck: RevisionDeck?
    private(set) var queue: [Flashcard]
    private(set) var index = 0
    var isFlipped = false
    private(set) var reviewed = 0
    private(set) var successes = 0
    private var requeueCount: [UUID: Int] = [:]
    private let startedAt = Date()
    private(set) var isRecorded = false

    init(cards: [Flashcard], deck: RevisionDeck?) {
        self.deck = deck
        self.queue = cards.shuffled()
    }

    var current: Flashcard? { index < queue.count ? queue[index] : nil }
    var isFinished: Bool { index >= queue.count }
    var progress: Double { queue.isEmpty ? 1 : Double(index) / Double(queue.count) }
    var remaining: Int { max(0, queue.count - index) }

    func flip() {
        withAnimation(.spring(duration: 0.45, bounce: 0.2)) { isFlipped.toggle() }
        Haptics.tap()
    }

    func grade(_ grade: ReviewGrade) {
        guard let card = current else { return }
        SpacedRepetition.apply(grade, to: card)
        reviewed += 1
        if grade.isSuccess {
            successes += 1
            Haptics.success()
        } else {
            Haptics.warning()
            // Une carte ratée revient en fin de séance (2 fois maximum).
            let count = requeueCount[card.id, default: 0]
            if count < 2 {
                requeueCount[card.id] = count + 1
                queue.append(card)
            }
        }
        isFlipped = false
        withAnimation(.spring(duration: 0.35)) { index += 1 }
    }

    func record(in context: ModelContext) {
        guard !isRecorded, reviewed > 0 else { return }
        let session = StudySession(kind: .flashcards, total: reviewed, correct: successes,
                                   durationSeconds: Int(Date().timeIntervalSince(startedAt)), deck: deck)
        context.insert(session)
        try? context.save()
        isRecorded = true
    }
}

// MARK: - QCM

struct QuizConfiguration {
    var questionCount: Int = 10
    var timeLimitMinutes: Int? = nil
    var errorsOnly: Bool = false
    var title: String = "QCM"
}

struct QuizAnswer: Identifiable {
    let id = UUID()
    let question: QuizQuestion
    let selected: Int?
    let isCorrect: Bool
}

@MainActor
@Observable
final class QuizSessionModel {
    let deck: RevisionDeck?
    let configuration: QuizConfiguration
    let questions: [QuizQuestion]
    /// Ordre d'affichage des propositions (mélangées, sauf vrai/faux).
    private let orders: [UUID: [Int]]

    private(set) var index = 0
    private(set) var selectedOriginalIndex: Int?
    private(set) var answers: [QuizAnswer] = []
    private(set) var isFinished = false
    private(set) var remainingSeconds: Int?
    private var timerTask: Task<Void, Never>?
    private let startedAt = Date()
    private var isRecorded = false

    init(questions: [QuizQuestion], deck: RevisionDeck?, configuration: QuizConfiguration) {
        self.deck = deck
        self.configuration = configuration
        let selection = Array(questions.shuffled().prefix(max(1, configuration.questionCount)))
        self.questions = selection
        var orders: [UUID: [Int]] = [:]
        for question in selection {
            let indices = Array(question.choices.indices)
            orders[question.id] = question.isTrueFalse ? indices : indices.shuffled()
        }
        self.orders = orders
        if let minutes = configuration.timeLimitMinutes {
            remainingSeconds = minutes * 60
        }
    }

    var current: QuizQuestion? { index < questions.count ? questions[index] : nil }
    var isAnswered: Bool { selectedOriginalIndex != nil }
    var correctCount: Int { answers.filter { $0.isCorrect }.count }
    var progress: Double { questions.isEmpty ? 1 : Double(index + (isAnswered ? 1 : 0)) / Double(questions.count) }
    var scoreRatio: Double { questions.isEmpty ? 0 : Double(correctCount) / Double(questions.count) }

    /// Propositions dans l'ordre affiché : (index d'origine, texte).
    var displayedChoices: [(original: Int, text: String)] {
        guard let question = current else { return [] }
        let order = orders[question.id] ?? Array(question.choices.indices)
        return order.compactMap { idx in
            question.choices.indices.contains(idx) ? (original: idx, text: question.choices[idx]) : nil
        }
    }

    var timerLabel: String? {
        guard let seconds = remainingSeconds else { return nil }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    func start() {
        guard remainingSeconds != nil, timerTask == nil else { return }
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                if self.isFinished { return }
                if let seconds = self.remainingSeconds {
                    if seconds <= 1 {
                        self.remainingSeconds = 0
                        self.timeUp()
                        return
                    }
                    self.remainingSeconds = seconds - 1
                }
            }
        }
    }

    func select(originalIndex: Int) {
        guard let question = current, selectedOriginalIndex == nil else { return }
        selectedOriginalIndex = originalIndex
        let correct = originalIndex == question.correctIndex
        question.timesAnswered += 1
        if correct { question.timesCorrect += 1 }
        question.lastAnswerCorrect = correct
        question.lastAnsweredAt = Date()
        answers.append(QuizAnswer(question: question, selected: originalIndex, isCorrect: correct))
        if correct { Haptics.success() } else { Haptics.error() }
    }

    func next() {
        guard isAnswered else { return }
        if index + 1 < questions.count {
            withAnimation(.spring(duration: 0.4)) {
                index += 1
                selectedOriginalIndex = nil
            }
            Haptics.tap()
        } else {
            finish()
        }
    }

    private func timeUp() {
        // Les questions non répondues sont comptées comme fausses.
        for question in questions[index...] where !answers.contains(where: { $0.question.id == question.id }) {
            question.timesAnswered += 1
            question.lastAnswerCorrect = false
            answers.append(QuizAnswer(question: question, selected: nil, isCorrect: false))
        }
        Haptics.warning()
        finish()
    }

    func finish() {
        timerTask?.cancel()
        withAnimation(.spring(duration: 0.5)) { isFinished = true }
    }

    func stop() {
        timerTask?.cancel()
    }

    func record(in context: ModelContext) {
        guard !isRecorded, !answers.isEmpty else { return }
        let session = StudySession(kind: .quiz, total: questions.count, correct: correctCount,
                                   durationSeconds: Int(Date().timeIntervalSince(startedAt)), deck: deck)
        context.insert(session)
        try? context.save()
        isRecorded = true
    }
}
