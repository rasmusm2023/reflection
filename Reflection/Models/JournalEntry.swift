import Foundation

struct JournalEntry: Identifiable, Codable, Equatable {
    let id: UUID
    var content: String
    var createdAt: Date
    
    init(id: UUID = UUID(), content: String, createdAt: Date = Date()) {
        self.id = id
        self.content = content
        self.createdAt = createdAt
    }
}
