import Foundation
import SwiftUI

@MainActor
final class JournalStore: ObservableObject {
    @Published private(set) var entries: [JournalEntry] = []
    
    private let saveKey = "reflection.journal.entries"
    
    init() {
        load()
    }
    
    func add(_ content: String) {
        let entry = JournalEntry(content: content.trimmingCharacters(in: .whitespacesAndNewlines))
        entries.insert(entry, at: 0)
        save()
    }
    
    func delete(_ entry: JournalEntry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }
    
    func delete(at offsets: IndexSet) {
        entries.remove(atOffsets: offsets)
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
