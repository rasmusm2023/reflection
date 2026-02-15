import SwiftUI

struct ContentView: View {
    @EnvironmentObject var journal: JournalStore
    @State private var showingNewEntry = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                    .ignoresSafeArea()
                
                if journal.entries.isEmpty {
                    emptyState
                } else {
                    entryList
                }
            }
            .navigationTitle("Reflection")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingNewEntry = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
            .sheet(isPresented: $showingNewEntry) {
                AddEntryView()
            }
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 24) {
            Image(systemName: "leaf.fill")
                .font(.system(size: 56))
                .foregroundStyle(Theme.accent.opacity(0.7))
            Text("Begin your reflection")
                .font(.title2)
                .fontWeight(.medium)
                .foregroundStyle(Theme.text)
            Text("Tap + to write your first entry")
                .font(.body)
                .foregroundStyle(Theme.textSecondary)
            Button {
                showingNewEntry = true
            } label: {
                Text("New entry")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                    .background(Theme.accent)
                    .clipShape(Capsule())
            }
            .padding(.top, 8)
        }
        .padding(Theme.padding)
    }
    
    private var entryList: some View {
        List {
            ForEach(journal.entries) { entry in
                NavigationLink {
                    EntryDetailView(entry: entry)
                } label: {
                    EntryRowView(entry: entry)
                }
                .listRowBackground(Theme.surface)
                .listRowInsets(EdgeInsets(top: 12, leading: Theme.padding, bottom: 12, trailing: Theme.padding))
                .listRowSeparatorTint(Theme.divider)
            }
            .onDelete(perform: journal.delete(at:))
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

#Preview {
    ContentView()
        .environmentObject(JournalStore())
}
