# Reflection — Optional Cloud Sync Architecture

## 1. Data model contract (local store)

Single source of truth for journal entries; supports migration and sync.

```
JournalEntry (local + sync payload)
├── id: UUID                    // stable, generated client-side
├── content: String             // body text
├── createdAt: Date             // immutable; set on first create
├── updatedAt: Date              // last local or reconciled update (for LWW)
├── deletedAt: Date?            // tombstone: non-nil = soft-deleted (sync then purge)
└── syncStatus: SyncStatus?     // optional: .pending | .synced(provider, at: Date)
```

- **Tombstones**: When user deletes, set `deletedAt = now`, keep row until after successful sync, then remove locally (or keep for a short retention window).
- **LWW**: Conflict resolution uses `updatedAt` only; server and client both send `updatedAt`; newer wins; on tie, keep existing or server (document once and stick to it).
- **Migration**: Guest → Firebase or Guest → iCloud = one-time **initial upload** of all local entries (no `deletedAt`, `updatedAt` set from existing `createdAt` or current time). No merge from cloud during initial upload; after that, normal sync runs.

---

## 2. Sync provider protocol and state machine

**SyncProvider** (protocol):

- `var state: SyncState { get }` (published or callback)
- `func enable() async throws` — prepare (auth, init client)
- `func disable()` — tear down, clear tokens/cache
- `func uploadPending() async throws` — push local pending/changed
- `func downloadAndMerge() async throws` — pull remote, merge into local (LWW + tombstones)
- `func runFullSync() async throws` — upload then download (e.g. on connect or after migration)

**SyncState** (enum, state machine):

```
disabled     — no cloud; local-only (guest).
initialUpload — one-time upload of all local entries (migration); no pull yet.
syncing      — normal operation: push + pull when online.
error(SyncError) — last operation failed; message + optional retry.
```

Transitions:

- Guest → enable(Firebase) or enable(CloudKit) → **initialUpload** → run full sync (upload only) → **syncing**.
- **syncing** ↔ **error** on network/auth failures; retry moves back to **syncing** (or stays **error** until success).
- User switches provider or turns off cloud → **disabled**; current provider’s `disable()` called. No dual-write; no cross-provider merge.

---

## 3. Migration and edge cases

| Scenario | Behavior |
|----------|----------|
| **Guest → Firebase** | User opts in; Auth (Google); set mode = Firebase; state = initialUpload; upload all local entries (createdAt/updatedAt preserved); then state = syncing; thereafter normal sync. |
| **Guest → iCloud** | Same idea: set mode = CloudKit; initialUpload; upload all local; then syncing. |
| **Reinstall + sign-in (cloud has data)** | After auth, run **download only** (or upload-empty then download). Remote becomes baseline; **merge into local**: LWW by updatedAt, apply tombstones. Do not wipe cloud. Safe default: **pull-first** so user never loses server data. Optional prompt: “We found existing entries in the cloud. Use them to restore this device?” → Yes: pull and merge. No: keep local-only and optionally “Replace cloud with this device” (upload-only, overwrite — use with care). |
| **Conflict policy** | Last-write-wins by `updatedAt`. If same `updatedAt`, prefer server (or document “prefer client” and stick to it). Tombstones: if remote has `deletedAt` for id, apply delete locally; if local has `deletedAt`, push and then remove from local after ack. |
| **Provider switch (Firebase ↔ iCloud)** | Treated as “disable current; enable other.” No automatic data copy between providers. Optional future: “Export from Firebase and import to iCloud” as a separate, explicit flow. |

---

## 4. File / module breakdown

```
Reflection/
├── Models/
│   ├── JournalEntry.swift       # extend: updatedAt, deletedAt, syncStatus
│   └── SyncState.swift          # enum + SyncError
├── Storage/
│   ├── JournalStore.swift       # local CRUD + “pending” / dirty tracking; no cloud
│   └── LocalPersistence.swift  # (optional) UserDefaults / SwiftData abstraction
├── Sync/
│   ├── SyncProvider.swift       # protocol + state machine description
│   ├── CloudModeManager.swift   # current mode (guest | firebase | cloudkit), holds SyncProvider?
│   ├── MigrationService.swift   # guest→provider: initial upload only
│   ├── FirebaseSyncProvider.swift   # implements SyncProvider; Auth + Firestore
│   └── CloudKitSyncProvider.swift   # implements SyncProvider; CKContainer + private DB
├── Auth/
│   ├── AuthService.swift        # protocol; Firebase + (if needed) CloudKit identity
│   └── FirebaseAuthService.swift
├── Settings/                    # or Features/Settings
│   └── CloudSettingsView.swift # UI: mode picker, sync status, retry, sign-out
```

Responsibilities:

- **JournalStore**: Local-only. Exposes entries, add/update/delete; marks “needs sync” or maintains `updatedAt`/`deletedAt`. Does not call cloud.
- **CloudModeManager**: Holds current mode (enum: .guest | .firebase | .cloudKit). Creates and owns one SyncProvider; on mode change, disables previous, enables new; triggers migration when going guest → cloud.
- **MigrationService**: Called once when switching from guest to a provider: “upload all current local entries” (initial upload); then hand off to provider’s normal sync.
- **FirebaseSyncProvider** / **CloudKitSyncProvider**: Implement SyncProvider; handle auth, upload pending, download and merge (LWW + tombstones), state transitions.
- **AuthService**: Sign-in/sign-out; token or identity for the active provider. CloudKit may use container’s account status only.

---

## 5. Pragmatic rules

- **Local-first**: Every read/write goes to local store. Sync is asynchronous and best-effort.
- **Single provider**: Only one of Guest | Firebase | CloudKit active. No dual-write, no cross-provider merge.
- **Migration = one-time upload**: Guest → cloud = upload existing local entries; then normal sync (upload + download).
- **Reinstall**: Default = pull-from-cloud to restore; optional prompt. Never silently overwrite cloud with empty.
- **LWW + tombstones**: `updatedAt` for conflicts; `deletedAt` for deletes; then purge tombstones after sync.

---

## 6. Pseudocode scaffolding

### 6.1 JournalEntry (extended)

```swift
struct JournalEntry: Identifiable, Codable, Equatable {
    let id: UUID
    var content: String
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    // syncStatus optional; use for "pending upload" or "synced at"
}
```

### 6.2 SyncState + SyncProvider

```swift
enum SyncState: Equatable {
    case disabled
    case initialUpload
    case syncing
    case error(SyncError)
}
enum SyncError { case authRequired, network(Error), server(Error), unknown }

protocol SyncProvider: AnyObject {
    var state: SyncState { get }
    var statePublisher: AnyPublisher<SyncState, Never> { get }
    func enable() async throws
    func disable()
    func uploadPending() async throws
    func downloadAndMerge() async throws
    func runFullSync() async throws  // upload then download (or upload-only for initial)
}
```

### 6.3 CloudModeManager

```swift
enum CloudMode { case guest, firebase, cloudKit }

@MainActor
final class CloudModeManager: ObservableObject {
    @Published private(set) var mode: CloudMode = .guest
    @Published private(set) var syncState: SyncState = .disabled
    private var provider: (any SyncProvider)?
    private let store: JournalStore
    private let migration: MigrationService

    func setMode(_ newMode: CloudMode) async {
        if mode == newMode { return }
        provider?.disable()
        provider = nil
        mode = newMode
        if case .guest = newMode { syncState = .disabled; return }
        provider = newMode == .firebase ? FirebaseSyncProvider(store: store) : CloudKitSyncProvider(store: store)
        try? await provider?.enable()
        if wasGuestBefore { await migration.performInitialUpload(provider!) }
        await runSync()
    }

    func runSync() async { try? await provider?.runFullSync() }
}
```

### 6.4 MigrationService

```swift
@MainActor
final class MigrationService {
    func performInitialUpload(_ provider: some SyncProvider) async {
        // assert provider.state == .initialUpload or similar
        // get all local entries from store (non-deleted)
        // await provider.uploadOnly(entries)
        // then transition to syncing; first download can run next
    }
}
```

### 6.5 FirebaseSyncProvider (sketch)

```swift
final class FirebaseSyncProvider: SyncProvider {
    func uploadPending() async throws {
        let pending = store.entriesNeedingUpload()
        for entry in pending { try await firestore.upsert(entry) }
        store.markSynced(pending)
    }
    func downloadAndMerge() async throws {
        let remote = try await firestore.fetchEntries(modifiedAfter: lastFetch)
        store.merge(remote, strategy: .lastWriteWins)
    }
}
```

### 6.6 Reinstall / pull-first

```swift
// In enable() or first launch after auth:
if userJustSignedIn && remoteHasEntries && localIsEmptyOrNew {
    // prompt: "Restore from cloud?" 
    // Yes: downloadAndMerge() only (or runFullSync which does upload then download; if local empty, upload is no-op)
    // No: optional "Use this device as source" → uploadOnly (overwrite cloud)
}
```

---

End of architecture doc. Implement in order: data model → SyncState + protocol → CloudModeManager → MigrationService → one provider (e.g. Firebase) → UI for mode and status.
