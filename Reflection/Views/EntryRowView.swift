import SwiftUI

struct EntryRowView: View {
    let entry: JournalEntry
    
    private var preview: String {
        let trimmed = entry.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "No content" }
        if trimmed.count <= 80 { return trimmed }
        return String(trimmed.prefix(80)) + "…"
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(preview)
                .font(.body)
                .foregroundStyle(Theme.text)
                .lineLimit(2)
            Text(entry.createdAt, style: .date)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    List {
        EntryRowView(entry: JournalEntry(content: "Today I felt calm and focused. A short walk helped clear my mind."))
    }
}
