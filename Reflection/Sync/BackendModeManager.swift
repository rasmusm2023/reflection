import Foundation
import SwiftUI

/// Only one backend can be active: local-only (guest), Firebase, or CloudKit.
enum BackendMode: String, CaseIterable {
    case guest
    case firebase
    case cloudKit
}

/// Persists backend mode, runs transitions (pause → migrate → start sync), and exposes UI hooks and errors.
@MainActor
final class BackendModeManager: ObservableObject {
    private static let modeKey = "reflection.backendMode"

    @Published private(set) var mode: BackendMode = .guest
    @Published private(set) var syncState: SyncState = .disabled
    /// Set when a transition fails; clear on success or when starting a new transition.
    @Published var lastError: BackendError?

    private var provider: (any SyncProvider)?
    private let store: JournalStore
    private let migration: MigrationService

    init(store: JournalStore) {
        self.store = store
        self.migration = MigrationService(store: store)
        self.mode = Self.loadPersistedMode()
    }

    // MARK: - UI hooks

    /// Switch to Firebase (Google sign-in + Firestore). Migrates all local entries if coming from guest.
    func enableFirebase() async {
        lastError = nil
        await transition(to: .firebase)
    }

    /// Switch to CloudKit (iCloud). Migrates all local entries if coming from guest.
    func enableCloudKit() async {
        lastError = nil
        await transition(to: .cloudKit)
    }

    /// Switch to local-only (guest). Pauses and disables current cloud provider.
    func disableCloudSync() async {
        lastError = nil
        await transition(to: .guest)
    }

    /// Run a sync with the current provider (no-op if guest).
    func runSync() async {
        guard let provider else { return }
        lastError = nil
        do {
            try await provider.runFullSync()
            syncState = .syncing
        } catch {
            syncState = provider.state
            lastError = BackendError.from(error)
        }
    }

    /// Restore persisted mode on launch (e.g. re-enable iCloud/Firebase and sync).
    func restorePersistedMode() async {
        let persisted = Self.loadPersistedMode()
        guard persisted != .guest else { return }
        await transition(to: persisted)
    }

    // MARK: - Transition (pause → migrate → start)

    private func transition(to newMode: BackendMode) async {
        if mode == newMode { return }

        let wasGuest = (mode == .guest)

        // 1. Pause sync for previous provider
        provider?.disable()
        provider = nil
        mode = newMode
        persistMode(newMode)

        if newMode == .guest {
            syncState = .disabled
            return
        }

        // 2. Create and enable new provider
        let newProvider: any SyncProvider = newMode == .firebase
            ? FirebaseSyncProvider(store: store)
            : CloudKitSyncProvider(store: store)
        provider = newProvider

        do {
            try await newProvider.enable()
            syncState = newProvider.state

            // 3. Migrate: upload all local entries when upgrading from guest
            if wasGuest {
                try await migration.uploadAllLocalEntries(to: newProvider)
            } else if store.visibleEntries.isEmpty {
                try await newProvider.downloadAndMerge()
            }

            // 4. Set active + start incremental sync
            try await newProvider.runFullSync()
            syncState = .syncing
            lastError = nil
        } catch {
            syncState = newProvider.state
            lastError = BackendError.from(error)
        }
    }

    private func persistMode(_ mode: BackendMode) {
        UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey)
    }

    static func loadPersistedMode() -> BackendMode {
        guard let raw = UserDefaults.standard.string(forKey: modeKey),
              let mode = BackendMode(rawValue: raw) else { return .guest }
        return mode
    }
}
