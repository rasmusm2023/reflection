import SwiftUI

struct EntryDetailView: View {
    let entryId: UUID
    @EnvironmentObject var journal: JournalStore
    @Environment(\.dismiss) private var dismiss
    @State private var showDeleteConfirm = false
    @State private var showingEdit = false
    
    private var entry: JournalEntry? {
        journal.visibleEntries.first { $0.id == entryId }
    }
    
    var body: some View {
        ZStack {
            Theme.background
                .ignoresSafeArea()
            
            if let entry = entry {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(entry.createdAt, style: .date)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                        Text(entry.content)
                            .font(.body)
                            .foregroundStyle(Theme.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(Theme.padding)
                }
            } else {
                ContentUnavailableView("Entry not found", systemImage: "doc.text")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.background, for: .navigationBar)
        .toolbar {
            if entry != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingEdit = true
                    } label: {
                        Image(systemName: "pencil")
                    }
                }
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Image(systemName: "trash")
                    }
                }
            }
        }
        .sheet(isPresented: $showingEdit) {
            if let entry = entry {
                EditEntryView(entry: entry)
            }
        }
        .confirmationDialog("Delete entry?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let entry = entry {
                    journal.delete(entry)
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This cannot be undone.")
        }
    }
}

#Preview {
    NavigationStack {
        EntryDetailView(entryId: JournalEntry(content: "A peaceful moment to remember.").id)
            .environmentObject(JournalStore())
    }
}
