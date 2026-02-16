import SwiftUI

#if canImport(FirebaseCore)
import FirebaseCore
import UIKit
#endif

#if canImport(FirebaseCore)
class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        FirebaseApp.configure()
        return true
    }
}
#endif

@main
struct ReflectionApp: App {
    #if canImport(FirebaseCore)
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    #endif

    @StateObject private var journal = JournalStore()
    @StateObject private var backendManager: BackendModeManager

    init() {
        let store = JournalStore()
        _journal = StateObject(wrappedValue: store)
        _backendManager = StateObject(wrappedValue: BackendModeManager(store: store))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(journal)
                .environmentObject(backendManager)
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(JournalStore())
        .environmentObject(BackendModeManager(store: JournalStore()))
}
