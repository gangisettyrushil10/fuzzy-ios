import Foundation
import UniformTypeIdentifiers

enum FileTypeDetector {
    static let supportedExtensions = ["pdf", "epub", "txt", "md", "markdown"]
    static let recognizedFutureExtensions = ["docx", "mobi", "azw3"]

    static func kind(for url: URL) -> FuzzyDocumentKind? {
        kind(forExtension: url.pathExtension)
    }

    static func kind(forExtension pathExtension: String) -> FuzzyDocumentKind? {
        switch pathExtension.lowercased() {
        case "pdf": .pdf
        case "epub": .epub
        case "txt", "text": .text
        case "md", "markdown": .markdown
        case "docx": .docx
        case "mobi", "azw3": .mobi
        default: nil
        }
    }

    static var importContentTypes: [UTType] {
        let identifiers = ["pdf", "epub", "txt", "md", "markdown", "docx", "mobi", "azw3"]
        return identifiers.compactMap { UTType(filenameExtension: $0) }
    }
}
