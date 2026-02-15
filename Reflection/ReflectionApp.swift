import SwiftUI

@main
struct ReflectionApp: App {
    @StateObject private var journal = JournalStore()
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(journal)
        }
    }
}
