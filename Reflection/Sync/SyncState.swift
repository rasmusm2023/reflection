import Foundation

/// Sync state machine: disabled | initialUpload | syncing | error.
enum SyncState: Equatable {
    case disabled
    case initialUpload
    case syncing
    case error(SyncError)
}

enum SyncError: Equatable {
    case authRequired
    case network(String)
    case server(String)
    case unknown
}
