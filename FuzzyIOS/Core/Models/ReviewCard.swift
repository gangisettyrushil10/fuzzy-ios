import Foundation

enum ReviewGrade: String, Codable, CaseIterable, Identifiable, Sendable {
    case again
    case hard
    case good
    case easy

    var id: String { rawValue }

    var label: String { rawValue.capitalized }

    var systemImage: String {
        switch self {
        case .again: "arrow.counterclockwise"
        case .hard: "tortoise"
        case .good: "checkmark"
        case .easy: "bolt"
        }
    }
}

struct ReviewCard: Identifiable, Hashable, Sendable {
    var id: UUID { highlight.id }
    var highlight: FuzzyHighlight

    var prompt: String { "What did you want to remember?" }
    var answer: String { highlight.text }
    var sourceTitle: String { highlight.documentTitle }
    var dueAt: Date { highlight.dueAt }

    static let samples = FuzzyHighlight.samples.map(ReviewCard.init(highlight:))
}
