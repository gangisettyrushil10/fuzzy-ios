import Foundation

enum BlobSyncPolicy: String, Codable, CaseIterable, Identifiable, Sendable {
    case metadataOnly
    case encryptedDocuments
    case localOnly

    var id: String { rawValue }
}

protocol SyncEngine: Sendable {
    func synchronize() async throws
    func status() async -> SyncStatus
}

protocol SyncClient: Sendable {
    func push(_ operations: [SyncOp]) async throws -> [UUID]
    func pull(after cursor: String?) async throws -> SyncPullResult
}

protocol ConflictResolver: Sendable {
    func resolve(local: SyncOp, remote: SyncOp) throws -> SyncOp
}

struct SyncStatus: Sendable, Equatable {
    var isEnabled: Bool
    var pendingOperationCount: Int
    var lastSyncedAt: Date?
    var message: String

    static let localOnly = SyncStatus(
        isEnabled: false,
        pendingOperationCount: 0,
        lastSyncedAt: nil,
        message: "Reading memory is stored only on this device."
    )
}

struct SyncPullResult: Sendable {
    var operations: [SyncOp]
    var cursor: String?
}

struct LocalOnlySyncEngine: SyncEngine {
    let pendingOperationCount: @Sendable () async -> Int

    func synchronize() async throws {}

    func status() async -> SyncStatus {
        let pending = await pendingOperationCount()
        return SyncStatus(
            isEnabled: false,
            pendingOperationCount: pending,
            lastSyncedAt: nil,
            message: "\(pending) local change\(pending == 1 ? "" : "s") ready for a future sync account."
        )
    }
}
