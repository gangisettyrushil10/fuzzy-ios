import Foundation

enum FuzzyDocumentKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case pdf
    case epub
    case text
    case markdown
    case docx
    case mobi

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pdf: "PDF"
        case .epub: "EPUB"
        case .text: "Text"
        case .markdown: "Markdown"
        case .docx: "Word"
        case .mobi: "Kindle"
        }
    }

    var systemImage: String {
        switch self {
        case .pdf: "doc.richtext"
        case .epub: "book.closed"
        case .text, .markdown: "doc.text"
        case .docx: "doc"
        case .mobi: "books.vertical"
        }
    }

    var isReadable: Bool {
        switch self {
        case .pdf, .epub, .text, .markdown: true
        case .docx, .mobi: false
        }
    }
}

enum DocumentIndexState: String, Codable, CaseIterable, Sendable {
    case queued
    case indexing
    case ready
    case partial
    case failed

    var label: String {
        switch self {
        case .queued: "Queued"
        case .indexing: "Indexing"
        case .ready: "Ready"
        case .partial: "Partially indexed"
        case .failed: "Index needs attention"
        }
    }
}

struct FuzzyDocument: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var stableID: String
    var title: String
    var author: String?
    var kind: FuzzyDocumentKind
    var fileName: String
    var relativePath: String
    var fileHash: String
    var fileSize: Int64
    var importedAt: Date
    var updatedAt: Date
    var lastOpenedAt: Date?
    var readingProgress: Double
    var currentPage: Int?
    var pageCount: Int?
    var indexState: DocumentIndexState
    var indexedPassageCount: Int
    var expectedPassageCount: Int?
    var sampleExcerpt: String

    var clampedProgress: Double {
        min(max(readingProgress, 0), 1)
    }

    var indexingProgress: Double? {
        guard let expectedPassageCount, expectedPassageCount > 0 else { return nil }
        return min(Double(indexedPassageCount) / Double(expectedPassageCount), 1)
    }

    var isFullyIndexed: Bool {
        guard indexState == .ready else { return false }
        guard let expectedPassageCount else { return true }
        return indexedPassageCount >= expectedPassageCount
    }

    static let samples: [FuzzyDocument] = [
        FuzzyDocument(
            id: UUID(uuidString: "42D5D0FC-4B09-42F2-91CC-28B9B4FB1801")!,
            stableID: "doc_42D5D0FC-4B09-42F2-91CC-28B9B4FB1801",
            title: "A Field Guide to Difficult Ideas",
            author: "Fuzzy Demo",
            kind: .pdf,
            fileName: "field-guide.pdf",
            relativePath: "Library/field-guide.pdf",
            fileHash: "preview-pdf",
            fileSize: 7_048_151,
            importedAt: .now,
            updatedAt: .now,
            lastOpenedAt: .now,
            readingProgress: 0.18,
            currentPage: 79,
            pageCount: 439,
            indexState: .partial,
            indexedPassageCount: 96,
            expectedPassageCount: 439,
            sampleExcerpt: "A useful reading tool should help a reader connect difficult claims back to their evidence."
        ),
        FuzzyDocument(
            id: UUID(uuidString: "666E7054-A2CA-4CED-8417-AE27B164FD5E")!,
            stableID: "doc_666E7054-A2CA-4CED-8417-AE27B164FD5E",
            title: "Graph Neural Networks Notes",
            author: nil,
            kind: .markdown,
            fileName: "gnn-notes.md",
            relativePath: "Library/gnn-notes.md",
            fileHash: "preview-markdown",
            fileSize: 18_211,
            importedAt: .now.addingTimeInterval(-86_400),
            updatedAt: .now.addingTimeInterval(-8_400),
            lastOpenedAt: .now.addingTimeInterval(-8_400),
            readingProgress: 0.42,
            currentPage: nil,
            pageCount: nil,
            indexState: .ready,
            indexedPassageCount: 12,
            expectedPassageCount: 12,
            sampleExcerpt: "Message passing, aggregation, and oversmoothing become clearer when prerequisites stay visible."
        )
    ]
}
