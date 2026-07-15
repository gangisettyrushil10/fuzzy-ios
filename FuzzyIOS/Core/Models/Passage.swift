import Foundation

struct Passage: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var documentID: UUID
    var ordinal: Int
    var pageNumber: Int?
    var locatorLabel: String
    var characterOffset: Int?
    var text: String
    var wordCount: Int
    var createdAt: Date

    var citationLabel: String {
        if let pageNumber { return "Page \(pageNumber)" }
        return locatorLabel
    }
}

struct ReadingPosition: Codable, Hashable, Sendable {
    var documentID: UUID
    var progress: Double
    var pageNumber: Int?
    var characterOffset: Int?
    var updatedAt: Date
}
