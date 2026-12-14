//
//  AppState.swift
//  SDIS Pocket
//
//  Navigation globale, réglages et retours haptiques.
//

import SwiftUI
import UIKit

enum AppTab: Hashable {
    case home, library, revisions, assistant, profile
}

enum SettingsKeys {
    static let faceIDEnabled = "faceIDEnabled"
    static let remindersEnabled = "remindersEnabled"
    static let reminderHour = "reminderHour"
    static let reminderMinute = "reminderMinute"
    static let aiEnabled = "onDeviceAIEnabled"
    static let iCloudEnabled = "iCloudEnabled"
    static let appearance = "appearance"          // 0 système, 1 clair, 2 sombre
    static let hapticsEnabled = "hapticsEnabled"
    static let didSeed = "didSeedDefaults"
    static let userName = "userName"
    static let userGrade = "userGrade"
    static let dailyGoal = "dailyGoal"
    static let sdisName = "sdisName"
    static let dailyQuestionID = "dailyQuestionID"
    static let dailyQuestionDay = "dailyQuestionDay"
}

struct Toast: Equatable, Identifiable {
    let id = UUID()
    var message: String
    var symbol: String = "checkmark.circle.fill"
}

@MainActor
@Observable
final class AppRouter {
    var tab: AppTab = .home
    var pendingImportURLs: [URL] = []
    var toast: Toast?

    /// Demandes d'actions rapides depuis l'accueil.
    var requestFileImport = false
    var requestScan = false
    var requestReviewAll = false
    /// Recherche globale lancée depuis l'accueil.
    var librarySearch: String?
    /// Ouverture directe d'une catégorie depuis l'accueil.
    var libraryCategoryID: UUID?

    func show(_ message: String, symbol: String = "checkmark.circle.fill") {
        withAnimation(.spring(duration: 0.35)) {
            toast = Toast(message: message, symbol: symbol)
        }
        let current = toast?.id
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            if toast?.id == current {
                withAnimation(.easeOut(duration: 0.3)) { toast = nil }
            }
        }
    }
}

enum Haptics {
    private static var enabled: Bool {
        UserDefaults.standard.object(forKey: SettingsKeys.hapticsEnabled) as? Bool ?? true
    }

    static func tap() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func medium() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func selection() {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func success() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func error() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}
