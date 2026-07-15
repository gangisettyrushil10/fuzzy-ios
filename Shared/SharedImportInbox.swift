import Foundation

enum SharedImportInbox {
    static let appGroupIdentifier = "group.com.rushilgangisetty.fuzzyios"

    static func directory(fileManager: FileManager = .default) throws -> URL {
        guard let container = fileManager.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupIdentifier
        ) else {
            throw SharedImportInboxError.appGroupUnavailable
        }
        let directory = container.appendingPathComponent("Incoming", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func copy(_ sourceURL: URL, preferredName: String? = nil) throws -> URL {
        let name = sanitizedFileName(preferredName ?? sourceURL.lastPathComponent)
        let destination = try uniqueDestination(for: name)
        try FileManager.default.copyItem(at: sourceURL, to: destination)
        return destination
    }

    static func saveText(_ text: String, preferredName: String) throws -> URL {
        let destination = try uniqueDestination(for: sanitizedFileName(preferredName))
        try text.write(to: destination, atomically: true, encoding: .utf8)
        return destination
    }

    private static func uniqueDestination(for fileName: String) throws -> URL {
        let directory = try directory()
        let sourceName = fileName.isEmpty ? "Shared with Fuzzy.txt" : fileName
        let base = (sourceName as NSString).deletingPathExtension
        let pathExtension = (sourceName as NSString).pathExtension
        var candidate = directory.appendingPathComponent(sourceName)
        var suffix = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            let nextName = pathExtension.isEmpty
                ? "\(base) \(suffix)"
                : "\(base) \(suffix).\(pathExtension)"
            candidate = directory.appendingPathComponent(nextName)
            suffix += 1
        }
        return candidate
    }

    private static func sanitizedFileName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/:\\")
        return name.components(separatedBy: invalid).joined(separator: "-")
    }
}

enum SharedImportInboxError: LocalizedError {
    case appGroupUnavailable
    case noSupportedItems

    var errorDescription: String? {
        switch self {
        case .appGroupUnavailable:
            "Fuzzy's shared import container is unavailable."
        case .noSupportedItems:
            "No supported files, links, or text were found in this share."
        }
    }
}
