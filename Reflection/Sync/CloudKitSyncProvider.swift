import Foundation
import CloudKit

// Record type and fields must match CloudKit Dashboard (Entry: id, text, createdAt, updatedAt, deletedAt).
private let recordTypeEntry = "Entry"
private let fieldID = "id"
private let fieldText = "text"
private let fieldCreatedAt = "createdAt"
private let fieldUpdatedAt = "updatedAt"
private let fieldDeletedAt = "deletedAt"

/// CloudKit private database sync. Uses default container and default zone.
/// Incremental fetch: query Entry where updatedAt >= lastSyncedAt (or fetch all if first sync).
@MainActor
final class CloudKitSyncProvider: SyncProvider {
    private(set) var state: SyncState = .disabled
    private let store: JournalStore
    private let container: CKContainer
    private let database: CKDatabase

    init(store: JournalStore, container: CKContainer = .default()) {
        self.store = store
        self.container = container
        self.database = container.privateCloudDatabase
    }

    func enable() async throws {
        let status = try await container.accountStatus()
        switch status {
        case .available:
            state = .initialUpload
        case .noAccount, .restricted:
            state = .error(.authRequired)
            throw NSError(domain: "CloudKitSyncProvider", code: -1, userInfo: [NSLocalizedDescriptionKey: "iCloud account required"])
        case .couldNotDetermine:
            state = .error(.unknown("Could not determine iCloud status"))
            throw NSError(domain: "CloudKitSyncProvider", code: -1, userInfo: [NSLocalizedDescriptionKey: "Could not determine iCloud status"])
        case .temporarilyUnavailable:
            state = .error(.network("iCloud temporarily unavailable"))
            throw NSError(domain: "CloudKitSyncProvider", code: -1, userInfo: [NSLocalizedDescriptionKey: "iCloud temporarily unavailable"])
        @unknown default:
            state = .error(.unknown("Unknown iCloud status"))
            throw NSError(domain: "CloudKitSyncProvider", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unknown iCloud status"])
        }
    }

    func disable() {
        state = .disabled
    }

    /// Upload local changes (create/update/tombstones). Record name = entry.id.uuidString.
    func uploadPending() async throws {
        state = .syncing
        let pending = store.entriesNeedingUpload()
        let zoneID = CKRecordZone.default().zoneID
        for entry in pending {
            let recordID = CKRecord.ID(recordName: entry.id.uuidString, zoneID: zoneID)
            let record = CKRecord(recordType: recordTypeEntry, recordID: recordID)
            record[fieldID] = entry.id.uuidString
            record[fieldText] = entry.content
            record[fieldCreatedAt] = entry.createdAt
            record[fieldUpdatedAt] = entry.updatedAt
            record[fieldDeletedAt] = entry.deletedAt
            _ = try await database.save(record)
        }
        store.purgeSyncedTombstones()
        store.setLastSyncedAt(Date())
    }

    /// Fetch changes incrementally: if lastSyncedAt set, query updatedAt >= lastSyncedAt; else fetch all.
    func downloadAndMerge() async throws {
        state = .syncing
        let predicate: NSPredicate
        if let lastSync = store.lastSyncedAt {
            predicate = NSPredicate(format: "%K >= %@", fieldUpdatedAt, lastSync as NSDate)
        } else {
            predicate = NSPredicate(value: true)
        }
        let query = CKQuery(recordType: recordTypeEntry, predicate: predicate)
        let (matchResults, _) = try await database.records(matching: query, resultsLimit: 500)
        var remote: [JournalEntry] = []
        for (_, result) in matchResults {
            switch result {
            case .success(let record):
                guard let idStr = record[fieldID] as? String,
                      let id = UUID(uuidString: idStr),
                      let text = record[fieldText] as? String,
                      let createdAt = record[fieldCreatedAt] as? Date,
                      let updatedAt = record[fieldUpdatedAt] as? Date else { continue }
                let deletedAt = record[fieldDeletedAt] as? Date
                remote.append(JournalEntry(id: id, content: text, createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt))
            case .failure:
                continue
            }
        }
        store.merge(remote: remote, strategy: .lastWriteWins)
        store.setLastSyncedAt(Date())
    }

    func runFullSync() async throws {
        try await uploadPending()
        try await downloadAndMerge()
    }
}
