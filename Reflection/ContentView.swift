import SwiftUI

struct ContentView: View {
    @EnvironmentObject var journal: JournalStore
    @EnvironmentObject var backendManager: BackendModeManager
    @State private var showingNewEntry = false
    @State private var showingSettings = false
    @State private var searchText = ""
    
    private var filteredEntries: [JournalEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { return journal.visibleEntries }
        return journal.visibleEntries.filter {
            $0.content.localizedCaseInsensitiveContains(query)
        }
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    if journal.visibleEntries.isEmpty && searchText.isEmpty {
                        emptyState
                    } else {
                        entryList
                    }
                    bottomAddButton
                }
            }
            .navigationTitle("Reflection")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(Theme.background, for: .navigationBar)
            .searchable(text: $searchText, prompt: "Search entries")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
            .sheet(isPresented: $showingNewEntry) {
                AddEntryView()
            }
            .sheet(isPresented: $showingSettings) {
                CloudSettingsView()
                    .environmentObject(backendManager)
            }
            .task {
                await backendManager.restorePersistedMode()
            }
        }
    }
    
    private var bottomAddButton: some View {
        Button {
            showingNewEntry = true
        } label: {
            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(0.15))
                    .frame(width: 72, height: 72)
                Circle()
                    .strokeBorder(Theme.accent.opacity(0.4), lineWidth: 1.5)
                    .frame(width: 72, height: 72)
                Image(systemName: "plus")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            .shadow(color: Theme.accent.opacity(0.2), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(Theme.background)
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(Theme.padding)
    }
    
    private var entryList: some View {
        List {
            ForEach(filteredEntries) { entry in
                NavigationLink {
                    EntryDetailView(entryId: entry.id)
                } label: {
                    EntryRowView(entry: entry)
                }
                .listRowBackground(Theme.surface)
                .listRowInsets(EdgeInsets(top: 12, leading: Theme.padding, bottom: 12, trailing: Theme.padding))
                .listRowSeparatorTint(Theme.divider)
            }
            .onDelete { offsets in
                for index in offsets {
                    let entry = filteredEntries[index]
                    journal.delete(entry)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

#Preview {
    ContentView()
        .environmentObject(JournalStore())
        .environmentObject(BackendModeManager(store: JournalStore()))
}
