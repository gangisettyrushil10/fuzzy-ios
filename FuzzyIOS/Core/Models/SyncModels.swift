import Foundation

enum SyncEntityType: String, Codable, Sendable {
    case document
    case readingPosition
    case highlight
    case reviewEvent
    case settings
}

enum SyncOperationKind: String, Codable, Sendable {
    case create
    case update
    case delete
}

enum SyncOperationState: String, Codable, Sendable {
    case pending
    case pushed
    case acknowledged
    case failed
}

struct SyncOp: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var deviceID: String
    var entityType: SyncEntityType
    var entityID: String
    var operation: SyncOperationKind
    var payloadJSON: String
    var hybridLogicalClock: String
    var state: SyncOperationState
    var createdAt: Date
}
