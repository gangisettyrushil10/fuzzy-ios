import Foundation

protocol LocalStore: Sendable {
    func loadDocuments() async throws -> [FuzzyDocument]
    func loadHighlights() async throws -> [FuzzyHighlight]
    func loadPassages(documentID: UUID) async throws -> [Passage]
    func loadSettings() async throws -> AppSettings
}

struct PreviewLocalStore: LocalStore {
    func loadDocuments() async throws -> [FuzzyDocument] {
        FuzzyDocument.samples
    }

    func loadHighlights() async throws -> [FuzzyHighlight] {
        FuzzyHighlight.samples
    }

    func loadPassages(documentID: UUID) async throws -> [Passage] {
        [
            Passage(
                id: UUID(),
                documentID: documentID,
                ordinal: 0,
                pageNumber: 42,
                locatorLabel: "Page 42",
                characterOffset: 0,
                text: FuzzyHighlight.samples[0].text,
                wordCount: 9,
                createdAt: .now
            )
        ]
    }

    func loadSettings() async throws -> AppSettings {
        .defaults
    }
}
