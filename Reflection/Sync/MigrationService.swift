import Foundation

/// One-time upload of all local entries when switching from guest to a cloud provider.
@MainActor
final class MigrationService {
    private let store: JournalStore

    init(store: JournalStore) {
        self.store = store
    }

    /// Upload all local entries to the given provider. Call after enable() when transitioning from guest.
    /// Uses uploadPending() (all entries are “pending” before first sync). Throws on failure.
    func uploadAllLocalEntries(to provider: any SyncProvider) async throws {
        try await provider.uploadPending()
    }

    /// Legacy name; forwards to uploadAllLocalEntries(to:).
    func performInitialUpload(provider: any SyncProvider) async {
        do {
            try await uploadAllLocalEntries(to: provider)
        } catch {
            // Caller (e.g. BackendModeManager) will surface error
        }
    }
}
