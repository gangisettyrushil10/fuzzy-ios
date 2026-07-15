import Foundation

enum HighlightColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case yellow
    case mint
    case blue
    case coral
    case violet

    var id: String { rawValue }
}

enum SourceLocatorKind: String, Codable, Sendable {
    case pdfPage
    case textRange
    case epubLocation
}

struct NormalizedRect: Codable, Hashable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
}

struct SourceLocator: Codable, Hashable, Sendable {
    var kind: SourceLocatorKind
    var label: String
    var pageNumber: Int?
    var characterOffset: Int?
    var characterLength: Int?
    var rects: [NormalizedRect]

    static func pdf(page: Int, rects: [NormalizedRect] = []) -> SourceLocator {
        SourceLocator(
            kind: .pdfPage,
            label: "Page \(page)",
            pageNumber: page,
            characterOffset: nil,
            characterLength: nil,
            rects: rects
        )
    }

    static func text(offset: Int, length: Int, progress: Double) -> SourceLocator {
        SourceLocator(
            kind: .textRange,
            label: "\(Int(progress * 100))%",
            pageNumber: nil,
            characterOffset: offset,
            characterLength: length,
            rects: []
        )
    }
}

struct FuzzyHighlight: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var documentID: UUID
    var documentTitle: String
    var text: String
    var note: String
    var tags: [String]
    var color: HighlightColor
    var isFavorite: Bool
    var locator: SourceLocator
    var ease: Double
    var intervalDays: Double
    var repetitions: Int
    var dueAt: Date
    var lastReviewedAt: Date?
    var createdAt: Date
    var updatedAt: Date

    var isDue: Bool { dueAt <= .now }

    static let samples: [FuzzyHighlight] = [
        FuzzyHighlight(
            id: UUID(uuidString: "D68C09F2-6E8C-42F9-98CF-9A46C4D8743F")!,
            documentID: FuzzyDocument.samples[0].id,
            documentTitle: FuzzyDocument.samples[0].title,
            text: "Understanding depends on connecting claims back to their source passages.",
            note: "A useful north star for Atlas.",
            tags: ["atlas", "mobile"],
            color: .yellow,
            isFavorite: true,
            locator: .pdf(page: 42),
            ease: 2.5,
            intervalDays: 0,
            repetitions: 0,
            dueAt: .now,
            lastReviewedAt: nil,
            createdAt: .now,
            updatedAt: .now
        )
    ]
}
