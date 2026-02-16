import Foundation
import SwiftUI

@MainActor
final class JournalStore: ObservableObject {
    @Published private(set) var entries: [JournalEntry] = []

    private let saveKey = "reflection.journal.entries"
    private let lastSyncedAtKey = "reflection.journal.lastSyncedAt"

    /// For UI: non-tombstone entries, newest first.
    var visibleEntries: [JournalEntry] {
        entries
            .filter { !$0.isTombstone }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// Entries that need to be pushed (updated or new since lastSync, or tombstones).
    func entriesNeedingUpload() -> [JournalEntry] {
        let lastSync = lastSyncedAt ?? .distantPast
        return entries.filter { $0.updatedAt > lastSync || $0.deletedAt != nil }
    }

    /// Last successful full sync (upload + download). Used for LWW and "needs upload" filter.
    private(set) var lastSyncedAt: Date? {
        get { UserDefaults.standard.object(forKey: lastSyncedAtKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: lastSyncedAtKey) }
    }

    init() {
        load()
    }

    func add(_ content: String) {
        let entry = JournalEntry(content: content.trimmingCharacters(in: .whitespacesAndNewlines))
        entries.insert(entry, at: 0)
        save()
    }

    /// Soft-delete: set deletedAt so sync can push tombstone; UI hides via visibleEntries.
    func delete(_ entry: JournalEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        let now = Date()
        entries[index] = JournalEntry(
            id: entry.id,
            content: entry.content,
            createdAt: entry.createdAt,
            updatedAt: now,
            deletedAt: now
        )
        save()
    }

    func delete(at offsets: IndexSet) {
        let visible = visibleEntries
        for index in offsets {
            if index < visible.count {
                delete(visible[index])
            }
        }
    }

    func update(_ entry: JournalEntry, content: String) {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = entries.firstIndex(where: { $0.id == entry.id }),
              !entries[index].isTombstone else { return }
        let now = Date()
        entries[index] = JournalEntry(
            id: entry.id,
            content: trimmed,
            createdAt: entry.createdAt,
            updatedAt: now,
            deletedAt: nil
        )
        save()
    }

    // MARK: - Sync

    /// Merge remote entries into local: LWW by updatedAt; apply tombstones.
    func merge(remote: [JournalEntry], strategy: MergeStrategy = .lastWriteWins) {
        for remoteEntry in remote {
            if let idx = entries.firstIndex(where: { $0.id == remoteEntry.id }) {
                let local = entries[idx]
                if remoteEntry.isTombstone {
                    entries[idx] = remoteEntry
                } else if strategy.shouldReplace(local: local, remote: remoteEntry) {
                    entries[idx] = remoteEntry
                }
            } else {
                entries.append(remoteEntry)
            }
        }
        entries = entries.sorted { $0.createdAt > $1.createdAt }
        save()
    }

    /// Call after successful upload so server has all pending changes.
    func setLastSyncedAt(_ date: Date) {
        lastSyncedAt = date
    }

    /// Remove local tombstones after they have been uploaded (call after uploadPending succeeds).
    func purgeSyncedTombstones() {
        entries.removeAll { $0.isTombstone }
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: saveKey),
              let decoded = try? JSONDecoder().decode([JournalEntry].self, from: data) else { return }
        entries = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        UserDefaults.standard.set(data, forKey: saveKey)
    }
}

enum MergeStrategy {
    case lastWriteWins

    func shouldReplace(local: JournalEntry, remote: JournalEntry) -> Bool {
        switch self {
        case .lastWriteWins: return remote.updatedAt >= local.updatedAt
        }
    }
}
