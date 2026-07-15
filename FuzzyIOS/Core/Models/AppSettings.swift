import Foundation

struct AppSettings: Codable, Hashable, Sendable {
    var localOnly: Bool
    var aiMode: AIMode
    var syncEnabled: Bool
    var includeSensitiveTextInExports: Bool
    var hapticsEnabled: Bool
    var reviewNotificationsEnabled: Bool

    static let defaults = AppSettings(
        localOnly: true,
        aiMode: .mock,
        syncEnabled: false,
        includeSensitiveTextInExports: true,
        hapticsEnabled: true,
        reviewNotificationsEnabled: false
    )
}
