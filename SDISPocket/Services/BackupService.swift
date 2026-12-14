//
//  BackupService.swift
//  SDIS Pocket
//
//  Sauvegarde complète (documents + annotations + révisions + progression)
//  sous la forme d'un dossier exporté où vous le souhaitez (app Fichiers,
//  clé USB, Mac…), et restauration depuis ce dossier.
//

import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Format de sauvegarde (JSON)

struct BackupManifest: Codable {
    var formatVersion: Int = 1
    var appVersion: String
    var exportedAt: Date
    var folders: [FolderDTO]
    var categories: [CategoryDTO]
    var documents: [DocumentDTO]
    var decks: [DeckDTO]
    var memos: [MemoDTO]?
}

struct FolderDTO: Codable {
    var id: UUID; var name: String; var symbol: String; var colorHex: String; var parentID: UUID?
}

struct CategoryDTO: Codable {
    var id: UUID; var name: String; var symbol: String; var colorHex: String; var sortIndex: Int
    var parentID: UUID?
}

struct MemoDTO: Codable {
    var id: UUID; var title: String; var body: String; var colorHex: String; var symbol: String
    var isPinned: Bool; var createdAt: Date; var updatedAt: Date; var sourceDocumentID: UUID?
    var sourcePage: Int; var imageBase64: String?
}

struct DocumentDTO: Codable {
    var id: UUID; var title: String; var exportedFileName: String; var originalFileName: String
    var fileExtension: String; var importedAt: Date; var isFavorite: Bool; var notes: String
    var reference: String; var folderID: UUID?; var categoryID: UUID?; var lastPageIndex: Int
    var docDescription: String?; var keywords: String?; var version: String?; var documentDate: Date?
    var status: Int?; var previousVersionID: UUID?; var openCount: Int?
}

struct CardDTO: Codable {
    var id: UUID; var front: String; var back: String; var sourceRef: String; var sourceExcerpt: String
    var status: Int; var origin: Int; var ease: Double; var intervalDays: Int; var repetitions: Int
    var lapses: Int; var dueDate: Date; var lastReviewedAt: Date?
}

struct QuestionDTO: Codable {
    var id: UUID; var prompt: String; var choices: [String]; var correctIndex: Int; var explanation: String
    var sourceRef: String; var sourceExcerpt: String; var status: Int; var origin: Int
    var timesAnswered: Int; var timesCorrect: Int
    var lastAnswerCorrect: Bool?
}

struct SessionDTO: Codable {
    var id: UUID; var date: Date; var kind: String; var total: Int; var correct: Int; var durationSeconds: Int
}

struct DeckDTO: Codable {
    var id: UUID; var title: String; var symbol: String; var colorHex: String; var createdAt: Date
    var summary: String; var revisionSheet: String; var sourceDocumentID: UUID?
    var cards: [CardDTO]; var questions: [QuestionDTO]; var sessions: [SessionDTO]
}

// MARK: - Document exportable (dossier)

struct BackupFolderDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.folder] }
    let directoryURL: URL

    init(directoryURL: URL) { self.directoryURL = directoryURL }

    init(configuration: ReadConfiguration) throws {
        throw CocoaError(.fileReadUnsupportedScheme)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(url: directoryURL, options: [])
    }
}

// MARK: - Service

@MainActor
enum BackupService {

    static let manifestName = "sdispocket-sauvegarde.json"

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    /// Prépare le dossier de sauvegarde dans le répertoire temporaire.
    static func prepareExport(context: ModelContext) throws -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm"
        let root = FileStorage.exportWorkDirectory.appendingPathComponent("SDIS Pocket - Sauvegarde \(formatter.string(from: Date()))", isDirectory: true)
        let fm = FileManager.default
        try? fm.removeItem(at: root)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let docsDir = root.appendingPathComponent("Documents", isDirectory: true)
        try fm.createDirectory(at: docsDir, withIntermediateDirectories: true)

        let folders = try context.fetch(FetchDescriptor<Folder>())
        let categories = try context.fetch(FetchDescriptor<DocCategory>())
        let documents = try context.fetch(FetchDescriptor<LibraryDocument>())
        let decks = try context.fetch(FetchDescriptor<RevisionDeck>())
        let memos = try context.fetch(FetchDescriptor<MemoSheet>())

        var documentDTOs: [DocumentDTO] = []
        var usedNames = Set<String>()
        for doc in documents {
            let base = FileStorage.safeFileName(doc.title)
            var name = "\(base).\(doc.fileExtension)"
            var counter = 2
            while usedNames.contains(name.lowercased()) {
                name = "\(base) \(counter).\(doc.fileExtension)"
                counter += 1
            }
            usedNames.insert(name.lowercased())
            let source = doc.fileURL
            if fm.fileExists(atPath: source.path) {
                try? fm.copyItem(at: source, to: docsDir.appendingPathComponent(name))
            }
            documentDTOs.append(DocumentDTO(id: doc.id, title: doc.title, exportedFileName: name,
                                            originalFileName: doc.originalFileName, fileExtension: doc.fileExtension,
                                            importedAt: doc.importedAt, isFavorite: doc.isFavorite, notes: doc.notes,
                                            reference: doc.reference, folderID: doc.folder?.id,
                                            categoryID: doc.category?.id, lastPageIndex: doc.lastPageIndex,
                                            docDescription: doc.docDescription, keywords: doc.keywords,
                                            version: doc.version, documentDate: doc.documentDate,
                                            status: doc.statusRaw, previousVersionID: doc.previousVersion?.id,
                                            openCount: doc.openCount))
        }

        let manifest = BackupManifest(
            appVersion: appVersion,
            exportedAt: Date(),
            folders: folders.map { FolderDTO(id: $0.id, name: $0.name, symbol: $0.symbol, colorHex: $0.colorHex, parentID: $0.parent?.id) },
            categories: categories.map { CategoryDTO(id: $0.id, name: $0.name, symbol: $0.symbol, colorHex: $0.colorHex, sortIndex: $0.sortIndex, parentID: $0.parent?.id) },
            documents: documentDTOs,
            decks: decks.map { deck in
                DeckDTO(id: deck.id, title: deck.title, symbol: deck.symbol, colorHex: deck.colorHex,
                        createdAt: deck.createdAt, summary: deck.summary, revisionSheet: deck.revisionSheet,
                        sourceDocumentID: deck.sourceDocument?.id,
                        cards: (deck.cards ?? []).map {
                            CardDTO(id: $0.id, front: $0.front, back: $0.back, sourceRef: $0.sourceRef,
                                    sourceExcerpt: $0.sourceExcerpt, status: $0.statusRaw, origin: $0.originRaw,
                                    ease: $0.ease, intervalDays: $0.intervalDays, repetitions: $0.repetitions,
                                    lapses: $0.lapses, dueDate: $0.dueDate, lastReviewedAt: $0.lastReviewedAt)
                        },
                        questions: (deck.questions ?? []).map {
                            QuestionDTO(id: $0.id, prompt: $0.prompt, choices: $0.choices, correctIndex: $0.correctIndex,
                                        explanation: $0.explanation, sourceRef: $0.sourceRef,
                                        sourceExcerpt: $0.sourceExcerpt, status: $0.statusRaw, origin: $0.originRaw,
                                        timesAnswered: $0.timesAnswered, timesCorrect: $0.timesCorrect,
                                        lastAnswerCorrect: $0.lastAnswerCorrect)
                        },
                        sessions: (deck.sessions ?? []).map {
                            SessionDTO(id: $0.id, date: $0.date, kind: $0.kindRaw, total: $0.total,
                                       correct: $0.correct, durationSeconds: $0.durationSeconds)
                        })
            },
            memos: memos.map {
                MemoDTO(id: $0.id, title: $0.title, body: $0.body, colorHex: $0.colorHex, symbol: $0.symbol,
                        isPinned: $0.isPinned, createdAt: $0.createdAt, updatedAt: $0.updatedAt,
                        sourceDocumentID: $0.sourceDocument?.id, sourcePage: $0.sourcePage,
                        imageBase64: $0.imageData?.base64EncodedString())
            })

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(manifest)
        try data.write(to: root.appendingPathComponent(manifestName))

        let readme = """
        Sauvegarde SDIS Pocket
        Exportée le \(Date().formatted(date: .long, time: .shortened))

        • Documents/ : vos fichiers (PDF annotés inclus).
        • \(manifestName) : dossiers, catégories, favoris, révisions et progression.

        Pour restaurer : SDIS Pocket › Profil › Restaurer une sauvegarde, puis sélectionnez ce dossier.
        Attention : ce dossier contient vos documents en clair. Conservez-le en lieu sûr.
        """
        try? readme.write(to: root.appendingPathComponent("LISEZ-MOI.txt"), atomically: true, encoding: .utf8)
        return root
    }

    /// Restaure une sauvegarde (fusion : les éléments déjà présents sont ignorés).
    static func restore(from folderURL: URL, context: ModelContext) throws -> String {
        let accessing = folderURL.startAccessingSecurityScopedResource()
        defer { if accessing { folderURL.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: folderURL.appendingPathComponent(manifestName))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let manifest = try decoder.decode(BackupManifest.self, from: data)

        let existingFolders = try context.fetch(FetchDescriptor<Folder>())
        let existingCategories = try context.fetch(FetchDescriptor<DocCategory>())
        let existingDocuments = try context.fetch(FetchDescriptor<LibraryDocument>())
        let existingDecks = try context.fetch(FetchDescriptor<RevisionDeck>())

        var folderMap: [UUID: Folder] = Dictionary(existingFolders.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var categoryMap: [UUID: DocCategory] = Dictionary(existingCategories.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var documentMap: [UUID: LibraryDocument] = Dictionary(existingDocuments.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let existingDeckIDs = Set(existingDecks.map { $0.id })

        var restoredDocs = 0
        var restoredDecks = 0

        for dto in manifest.categories where categoryMap[dto.id] == nil {
            let category = DocCategory(name: dto.name, symbol: dto.symbol, colorHex: dto.colorHex, sortIndex: dto.sortIndex)
            category.id = dto.id
            context.insert(category)
            categoryMap[dto.id] = category
        }
        for dto in manifest.categories {
            if let parentID = dto.parentID, let category = categoryMap[dto.id], category.parent == nil {
                category.parent = categoryMap[parentID]
            }
        }
        for dto in manifest.folders where folderMap[dto.id] == nil {
            let folder = Folder(name: dto.name, symbol: dto.symbol, colorHex: dto.colorHex)
            folder.id = dto.id
            context.insert(folder)
            folderMap[dto.id] = folder
        }
        for dto in manifest.folders {
            if let parentID = dto.parentID, let folder = folderMap[dto.id], folder.parent == nil {
                folder.parent = folderMap[parentID]
            }
        }

        let docsDir = folderURL.appendingPathComponent("Documents", isDirectory: true)
        var newDocs: [LibraryDocument] = []
        for dto in manifest.documents where documentMap[dto.id] == nil {
            let source = docsDir.appendingPathComponent(dto.exportedFileName)
            guard FileManager.default.fileExists(atPath: source.path),
                  let copy = try? FileStorage.copyIntoLibrary(from: source) else { continue }
            let doc = LibraryDocument(title: dto.title, storedFileName: copy.storedName,
                                      originalFileName: dto.originalFileName, fileExtension: dto.fileExtension,
                                      fileSize: copy.size)
            doc.id = dto.id
            doc.importedAt = dto.importedAt
            doc.isFavorite = dto.isFavorite
            doc.notes = dto.notes
            doc.reference = dto.reference
            doc.lastPageIndex = dto.lastPageIndex
            doc.folder = dto.folderID.flatMap { folderMap[$0] }
            doc.category = dto.categoryID.flatMap { categoryMap[$0] }
            doc.docDescription = dto.docDescription ?? ""
            doc.keywords = dto.keywords ?? ""
            doc.version = dto.version ?? ""
            doc.documentDate = dto.documentDate
            doc.statusRaw = dto.status ?? DocumentStatus.inForce.rawValue
            doc.openCount = dto.openCount ?? 0
            context.insert(doc)
            documentMap[dto.id] = doc
            newDocs.append(doc)
            restoredDocs += 1
        }

        for dto in manifest.documents {
            if let previousID = dto.previousVersionID, let doc = documentMap[dto.id], doc.previousVersion == nil {
                doc.previousVersion = documentMap[previousID]
            }
        }

        let existingMemoIDs = Set(((try? context.fetch(FetchDescriptor<MemoSheet>())) ?? []).map { $0.id })
        var restoredMemos = 0
        for dto in manifest.memos ?? [] where !existingMemoIDs.contains(dto.id) {
            let memo = MemoSheet(title: dto.title, body: dto.body, colorHex: dto.colorHex)
            memo.id = dto.id
            memo.symbol = dto.symbol
            memo.isPinned = dto.isPinned
            memo.createdAt = dto.createdAt
            memo.updatedAt = dto.updatedAt
            memo.sourceDocument = dto.sourceDocumentID.flatMap { documentMap[$0] }
            memo.sourcePage = dto.sourcePage
            memo.imageData = dto.imageBase64.flatMap { Data(base64Encoded: $0) }
            context.insert(memo)
            restoredMemos += 1
        }

        for dto in manifest.decks where !existingDeckIDs.contains(dto.id) {
            let deck = RevisionDeck(title: dto.title, symbol: dto.symbol, colorHex: dto.colorHex,
                                    sourceDocument: dto.sourceDocumentID.flatMap { documentMap[$0] })
            deck.id = dto.id
            deck.createdAt = dto.createdAt
            deck.summary = dto.summary
            deck.revisionSheet = dto.revisionSheet
            context.insert(deck)
            for c in dto.cards {
                let card = Flashcard(front: c.front, back: c.back, sourceRef: c.sourceRef, sourceExcerpt: c.sourceExcerpt)
                card.id = c.id
                card.statusRaw = c.status
                card.originRaw = c.origin
                card.ease = c.ease
                card.intervalDays = c.intervalDays
                card.repetitions = c.repetitions
                card.lapses = c.lapses
                card.dueDate = c.dueDate
                card.lastReviewedAt = c.lastReviewedAt
                card.deck = deck
                context.insert(card)
            }
            for q in dto.questions {
                let question = QuizQuestion(prompt: q.prompt, choices: q.choices, correctIndex: q.correctIndex,
                                            explanation: q.explanation, sourceRef: q.sourceRef, sourceExcerpt: q.sourceExcerpt)
                question.id = q.id
                question.statusRaw = q.status
                question.originRaw = q.origin
                question.timesAnswered = q.timesAnswered
                question.timesCorrect = q.timesCorrect
                question.lastAnswerCorrect = q.lastAnswerCorrect
                question.deck = deck
                context.insert(question)
            }
            for s in dto.sessions {
                let session = StudySession(kind: SessionKind(rawValue: s.kind) ?? .flashcards, total: s.total,
                                           correct: s.correct, durationSeconds: s.durationSeconds, deck: deck)
                session.id = s.id
                session.date = s.date
                context.insert(session)
            }
            restoredDecks += 1
        }

        try context.save()
        for doc in newDocs {
            DocumentImporter.index(doc, context: context)
        }
        return "\(restoredDocs) document(s), \(restoredDecks) paquet(s) et \(restoredMemos) fiche(s) restaurés"
    }

    /// Efface toutes les données locales.
    static func eraseAll(context: ModelContext) throws {
        try context.delete(model: MemoSheet.self)
        try context.delete(model: StudySession.self)
        try context.delete(model: Flashcard.self)
        try context.delete(model: QuizQuestion.self)
        try context.delete(model: RevisionDeck.self)
        try context.delete(model: LibraryDocument.self)
        try context.delete(model: Folder.self)
        try context.delete(model: DocCategory.self)
        try context.save()
        let fm = FileManager.default
        if let items = try? fm.contentsOfDirectory(at: FileStorage.libraryDirectory, includingPropertiesForKeys: nil) {
            for item in items { try? fm.removeItem(at: item) }
        }
        UserDefaults.standard.set(false, forKey: SettingsKeys.didSeed)
    }
}
