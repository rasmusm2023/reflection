import SwiftUI

struct EditEntryView: View {
    let entry: JournalEntry
    @EnvironmentObject var journal: JournalStore
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @FocusState private var isFocused: Bool
    
    init(entry: JournalEntry) {
        self.entry = entry
        _text = State(initialValue: entry.content)
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                    .ignoresSafeArea()
                
                TextEditor(text: $text)
                    .font(.body)
                    .foregroundStyle(Theme.text)
                    .scrollContentBackground(.hidden)
                    .padding(Theme.padding)
                    .focused($isFocused)
            }
            .navigationTitle("Edit entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundStyle(Theme.accent)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(canSave ? Theme.accent : Theme.textSecondary)
                    .disabled(!canSave)
                }
            }
            .onAppear {
                isFocused = true
            }
        }
    }
    
    private var canSave: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    private func save() {
        journal.update(entry, content: text)
        dismiss()
    }
}

#Preview {
    EditEntryView(entry: JournalEntry(content: "Existing text to edit."))
        .environmentObject(JournalStore())
}
