//
//  AssistantViewModel.swift
//  SDIS Pocket
//
//  Assistant documentaire :
//  1. recherche locale des passages pertinents (toujours, sans IA) ;
//  2. si l'utilisateur l'a activée : réponse rédigée par l'IA embarquée,
//     strictement limitée à ces passages et citant ses sources.
//  Aucune donnée ne quitte l'iPhone.
//

import Foundation
import SwiftUI

struct AssistantExchange: Identifiable {
    let id = UUID()
    let question: String
    let date = Date()
    var passages: [Passage] = []
    var aiAnswer: String?
    var aiError: String?
    var isLoading = true
    var isSummary = false

    var hasNoResult: Bool { !isLoading && passages.isEmpty && aiAnswer == nil }
}

@MainActor
@Observable
final class AssistantViewModel {
    var input = ""
    var exchanges: [AssistantExchange] = []
    var isBusy = false

    func ask(documents: [LibraryDocument], useAI: Bool) async {
        let question = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard question.count >= 3, !isBusy else { return }
        input = ""
        isBusy = true
        Haptics.tap()

        var exchange = AssistantExchange(question: question)
        exchanges.append(exchange)
        let index = exchanges.count - 1

        let snapshots = documents
            .filter { $0.indexing == .indexed && $0.status != .archived }
            .map { DocumentSnapshot(id: $0.id, title: $0.citation(page: nil), pages: $0.pageTexts) }

        let passages = await Task.detached(priority: .userInitiated) {
            SearchEngine.search(question, in: snapshots, limit: 6)
        }.value
        exchange.passages = passages

        if useAI, !passages.isEmpty {
            do {
                var answer = try await OnDeviceAI.answer(question: question, passages: passages)
                let citesSource = answer.range(of: #"\[\d+\]"#, options: .regularExpression) != nil
                if !citesSource && !answer.contains(OnDeviceAI.notFoundAnswer) {
                    answer += "\n\n⚠️ Cette réponse ne cite aucun extrait : vérifiez-la dans les sources ci-dessous."
                }
                exchange.aiAnswer = answer
            } catch {
                exchange.aiError = error.localizedDescription
            }
        }

        exchange.isLoading = false
        if exchanges.indices.contains(index) {
            withAnimation(.spring(duration: 0.4)) { exchanges[index] = exchange }
        }
        isBusy = false
        if passages.isEmpty { Haptics.warning() } else { Haptics.success() }
    }

    func summarize(_ document: LibraryDocument) async {
        guard !isBusy else { return }
        isBusy = true
        var exchange = AssistantExchange(question: "Résumer « \(document.title) »")
        exchange.isSummary = true
        exchanges.append(exchange)
        let index = exchanges.count - 1
        do {
            let result = try await OnDeviceAI.summarize(title: document.title, pages: document.pageTexts)
            let coverage = result.coveredPages < document.pageTexts.count
                ? "\n\nRésumé établi à partir des pages 1 à \(result.coveredPages) sur \(document.pageTexts.count)."
                : ""
            exchange.aiAnswer = result.summary + coverage
            exchange.passages = [Passage(documentID: document.id, documentTitle: document.citation(page: nil), page: 1,
                                         text: String((document.pageTexts.first ?? "").prefix(300)), score: 1)]
        } catch {
            exchange.aiError = error.localizedDescription
        }
        exchange.isLoading = false
        if exchanges.indices.contains(index) {
            withAnimation(.spring(duration: 0.4)) { exchanges[index] = exchange }
        }
        isBusy = false
    }

    func clear() {
        exchanges.removeAll()
    }
}
