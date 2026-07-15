import Foundation

enum AppPaths {
    static let appGroupIdentifier = SharedImportInbox.appGroupIdentifier

    static func root(fileManager: FileManager = .default) throws -> URL {
        let base = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let root = base.appendingPathComponent("Fuzzy", isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    static func library(fileManager: FileManager = .default) throws -> URL {
        let directory = try root(fileManager: fileManager).appendingPathComponent("Library", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func database(fileManager: FileManager = .default) throws -> URL {
        try root(fileManager: fileManager).appendingPathComponent("fuzzy.sqlite3")
    }

    static func url(for document: FuzzyDocument, fileManager: FileManager = .default) throws -> URL {
        try root(fileManager: fileManager).appendingPathComponent(document.relativePath)
    }

    static func sharedInbox(fileManager: FileManager = .default) throws -> URL? {
        try? SharedImportInbox.directory(fileManager: fileManager)
    }
}
