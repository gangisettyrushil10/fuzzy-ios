import Foundation

enum AIMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case mock
    case bringYourOwnKey

    var id: String { rawValue }

    var label: String {
        switch self {
        case .mock: "Offline mock"
        case .bringYourOwnKey: "Bring your own key"
        }
    }
}

struct GroundedAnswer: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var documentID: UUID
    var question: String
    var answer: String
    var citations: [SourceCitation]
    var mode: AIMode
    var createdAt: Date
    var isIndexPartial: Bool
}
