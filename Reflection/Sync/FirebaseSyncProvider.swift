import Foundation

#if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
import FirebaseAuth
import FirebaseFirestore
#endif

// Firestore path: /users/{uid}/entries/{entryId}
private let entriesCollectionName = "entries"
private let fieldID = "id"
private let fieldContent = "content"
private let fieldCreatedAt = "createdAt"
private let fieldUpdatedAt = "updatedAt"
private let fieldDeletedAt = "deletedAt"

/// Firebase Auth (Google) + Firestore sync. Path: /users/{uid}/entries/{entryId}.
/// First sign-in: upload all local entries (migration), then incremental sync.
@MainActor
final class FirebaseSyncProvider: SyncProvider {
    private(set) var state: SyncState = .disabled
    private let store: JournalStore

    #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
    private var auth: Auth { Auth.auth() }
    private var db: Firestore { Firestore.firestore() }
    #endif

    init(store: JournalStore) {
        self.store = store
    }

    func enable() async throws {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        if auth.currentUser == nil {
            state = .error(.authRequired)
            throw NSError(domain: "FirebaseSyncProvider", code: -1, userInfo: [NSLocalizedDescriptionKey: "Sign in required"])
        }
        state = .initialUpload
        #else
        state = .error(.authRequired)
        throw NSError(domain: "FirebaseSyncProvider", code: -1, userInfo: [NSLocalizedDescriptionKey: "Add Firebase SDK to enable"])
        #endif
    }

    func disable() {
        state = .disabled
    }

    /// Upload local changes (new/updated/tombstones since last sync).
    func uploadPending() async throws {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        state = .syncing
        let pending = store.entriesNeedingUpload()
        guard let uid = auth.currentUser?.uid else { return }
        let col = db.collection("users").document(uid).collection(entriesCollectionName)
        for entry in pending {
            let ref = col.document(entry.id.uuidString)
            var data: [String: Any] = [
                fieldID: entry.id.uuidString,
                fieldContent: entry.content,
                fieldCreatedAt: Timestamp(date: entry.createdAt),
                fieldUpdatedAt: Timestamp(date: entry.updatedAt),
            ]
            if let deleted = entry.deletedAt {
                data[fieldDeletedAt] = Timestamp(date: deleted)
            } else {
                data[fieldDeletedAt] = NSNull()
            }
            try await ref.setData(data, merge: true)
        }
        store.purgeSyncedTombstones()
        store.setLastSyncedAt(Date())
        #else
        state = .syncing
        store.setLastSyncedAt(Date())
        #endif
    }

    /// Fetch remote changes since lastSync (incremental). If lastSync is nil, fetch all.
    func downloadAndMerge() async throws {
        #if canImport(FirebaseAuth) && canImport(FirebaseFirestore)
        state = .syncing
        guard let uid = auth.currentUser?.uid else { return }
        let col = db.collection("users").document(uid).collection(entriesCollectionName)
        let snapshot: QuerySnapshot
        if let lastSync = store.lastSyncedAt {
            let since = Timestamp(date: lastSync)
            snapshot = try await col.whereField(fieldUpdatedAt, isGreaterThanOrEqualTo: since).getDocuments()
        } else {
            snapshot = try await col.getDocuments()
        }
        var remote: [JournalEntry] = []
        for doc in snapshot.documents {
            let d = doc.data()
            guard let idStr = d[fieldID] as? String,
                  let id = UUID(uuidString: idStr),
                  let content = d[fieldContent] as? String,
                  let createdAt = (d[fieldCreatedAt] as? Timestamp)?.dateValue(),
                  let updatedAt = (d[fieldUpdatedAt] as? Timestamp)?.dateValue() else { continue }
            let deletedAt: Date? = (d[fieldDeletedAt] as? Timestamp)?.dateValue()
            remote.append(JournalEntry(id: id, content: content, createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
        }
        store.merge(remote: remote, strategy: .lastWriteWins)
        store.setLastSyncedAt(Date())
        #else
        state = .syncing
        #endif
    }

    /// Upload pending then fetch remote changes (incremental). Migration (first sign-in) uploads all local via uploadPending, then this runs.
    func runFullSync() async throws {
        try await uploadPending()
        try await downloadAndMerge()
    }
}
