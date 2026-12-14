//
//  FileStorage.swift
//  SDIS Pocket
//
//  Stockage local des fichiers. Les documents sont copiés dans
//  Application Support (invisible dans l'app Fichiers) et protégés par
//  le chiffrement matériel de l'iPhone (Data Protection « complete ») :
//  ils sont illisibles tant que l'iPhone est verrouillé.
//

import Foundation

enum FileStorage {

    private static var fm: FileManager { .default }

    /// Dossier privé contenant les documents importés.
    static var libraryDirectory: URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Library", isDirectory: true)
        ensureDirectory(dir)
        return dir
    }

    /// Dossier temporaire de travail pour les exports.
    static var exportWorkDirectory: URL {
        let dir = fm.temporaryDirectory.appendingPathComponent("Exports", isDirectory: true)
        ensureDirectory(dir)
        return dir
    }

    static func url(forStoredFile name: String) -> URL {
        libraryDirectory.appendingPathComponent(name, isDirectory: false)
    }

    static func ensureDirectory(_ url: URL) {
        if !fm.fileExists(atPath: url.path) {
            try? fm.createDirectory(at: url, withIntermediateDirectories: true,
                                    attributes: [.protectionKey: FileProtectionType.complete])
        }
    }

    /// Copie un fichier externe dans la bibliothèque privée.
    /// - Returns: le nom de stockage et la taille.
    static func copyIntoLibrary(from source: URL) throws -> (storedName: String, size: Int64) {
        let ext = source.pathExtension.isEmpty ? "bin" : source.pathExtension.lowercased()
        let storedName = "\(UUID().uuidString).\(ext)"
        let destination = url(forStoredFile: storedName)
        try fm.copyItem(at: source, to: destination)
        protect(destination)
        return (storedName, fileSize(destination))
    }

    /// Écrit des données (ex. PDF issu du scanner) dans la bibliothèque.
    static func writeIntoLibrary(data: Data, fileExtension: String) throws -> (storedName: String, size: Int64) {
        let storedName = "\(UUID().uuidString).\(fileExtension)"
        let destination = url(forStoredFile: storedName)
        try data.write(to: destination, options: [.atomic, .completeFileProtection])
        return (storedName, Int64(data.count))
    }

    static func protect(_ url: URL) {
        try? fm.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
    }

    static func fileSize(_ url: URL) -> Int64 {
        let attrs = try? fm.attributesOfItem(atPath: url.path)
        return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }

    static func deleteStoredFile(named name: String) {
        guard !name.isEmpty else { return }
        try? fm.removeItem(at: url(forStoredFile: name))
    }

    /// Espace occupé par la bibliothèque.
    static func librarySize() -> Int64 {
        guard let items = try? fm.contentsOfDirectory(at: libraryDirectory, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        return items.reduce(0) { $0 + fileSize($1) }
    }

    /// Nettoie un nom de fichier pour l'export.
    static func safeFileName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        let cleaned = name.components(separatedBy: invalid).joined(separator: "-")
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Document" : String(trimmed.prefix(120))
    }

    /// Supprime les fichiers reçus via « Ouvrir dans… » (dossier Inbox).
    static func cleanInboxCopy(_ url: URL) {
        if url.path.contains("/Documents/Inbox/") {
            try? fm.removeItem(at: url)
        }
    }
}
