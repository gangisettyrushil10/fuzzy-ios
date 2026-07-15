import Foundation

enum AtlasNodeKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case concept
    case claim
    case method
    case question

    var id: String { rawValue }
}

struct SourceCitation: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var documentID: UUID
    var passageID: UUID
    var documentTitle: String
    var locatorLabel: String
    var pageNumber: Int?
    var characterOffset: Int?
    var text: String
}

struct AtlasNode: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var documentID: UUID
    var label: String
    var kind: AtlasNodeKind
    var summary: String
    var citations: [SourceCitation]

    var sourceCount: Int { citations.count }

    static let samples: [AtlasNode] = [
        AtlasNode(
            id: UUID(),
            documentID: FuzzyDocument.samples[0].id,
            label: "source grounding",
            kind: .concept,
            summary: "A recurring term found in indexed passages.",
            citations: [
                SourceCitation(
                    id: UUID(),
                    documentID: FuzzyDocument.samples[0].id,
                    passageID: UUID(),
                    documentTitle: FuzzyDocument.samples[0].title,
                    locatorLabel: "Page 42",
                    pageNumber: 42,
                    characterOffset: nil,
                    text: FuzzyHighlight.samples[0].text
                )
            ]
        )
    ]
}
