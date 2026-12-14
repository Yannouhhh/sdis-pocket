//
//  SDISPocketApp.swift
//  SDIS Pocket
//
//  Point d'entrée de l'application.
//

import SwiftUI
import SwiftData

@main
struct SDISPocketApp: App {
    @State private var router = AppRouter()
    @State private var lock = AppLockManager()

    /// Base SwiftData stockée uniquement sur l'iPhone (CloudKit explicitement désactivé).
    let container: ModelContainer = {
        let schema = Schema([
            Folder.self, DocCategory.self, LibraryDocument.self,
            RevisionDeck.self, Flashcard.self, QuizQuestion.self, StudySession.self, MemoSheet.self
        ])
        let configuration = ModelConfiguration("SDISPocket",
                                               schema: schema,
                                               isStoredInMemoryOnly: false,
                                               allowsSave: true,
                                               groupContainer: .none,
                                               cloudKitDatabase: .none)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Impossible d'ouvrir la base de données locale : \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(router)
                .environment(lock)
                .onOpenURL { url in
                    // Fichier reçu via « Partager › SDIS Pocket » ou « Ouvrir dans… ».
                    router.pendingImportURLs.append(url)
                }
        }
        .modelContainer(container)
    }
}
