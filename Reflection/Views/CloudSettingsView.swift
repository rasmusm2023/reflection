import SwiftUI

struct CloudSettingsView: View {
    @EnvironmentObject var backendManager: BackendModeManager
    @Environment(\.dismiss) private var dismiss
    @State private var selectedMode: BackendMode = .guest

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                    .ignoresSafeArea()
                List {
                    if let error = backendManager.lastError {
                        Section {
                            Label(error.userMessage, systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(Theme.text)
                        }
                    }
                    Section {
                        Picker("Storage", selection: $selectedMode) {
                            Text("Local only").tag(BackendMode.guest)
                            Text("Google").tag(BackendMode.firebase)
                            Text("iCloud").tag(BackendMode.cloudKit)
                        }
                        .pickerStyle(.menu)
                        .onChange(of: selectedMode) { _, newMode in
                            Task {
                                switch newMode {
                                case .guest: await backendManager.disableCloudSync()
                                case .firebase: await backendManager.enableFirebase()
                                case .cloudKit: await backendManager.enableCloudKit()
                                }
                            }
                        }
                    } header: {
                        Text("Backup & sync")
                    } footer: {
                        Text("Local only keeps everything on this device. Google or iCloud sync entries across devices when signed in.")
                    }

                    if backendManager.mode == .firebase {
                        Section("Google account") {
                            if FirebaseAuthService.shared.isSignedIn {
                                Text("Signed in")
                                    .foregroundStyle(Theme.textSecondary)
                                Button("Sign out", role: .destructive) {
                                    try? FirebaseAuthService.shared.signOut()
                                    Task { await backendManager.disableCloudSync() }
                                }
                            } else {
                                Button("Sign in with Google") {
                                    backendManager.lastError = nil
                                    Task { @MainActor in
                                        do {
                                            try await FirebaseAuthService.shared.signInWithGoogle()
                                            await backendManager.enableFirebase()
                                        } catch {
                                            backendManager.lastError = BackendError.from(error)
                                        }
                                    }
                                }
                                .foregroundStyle(Theme.accent)
                                .buttonStyle(.borderless)
                            }
                        }
                    }

                    if backendManager.mode != .guest {
                        Section("Status") {
                            Label(syncStateText, systemImage: syncStateIcon)
                                .foregroundStyle(Theme.text)
                            Button("Sync now") {
                                Task { await backendManager.runSync() }
                            }
                            .foregroundStyle(Theme.accent)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Cloud & backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .onAppear { selectedMode = backendManager.mode }
        .onChange(of: backendManager.mode) { _, m in selectedMode = m }
    }

    private var syncStateText: String {
        switch backendManager.syncState {
        case .disabled: return "Off"
        case .initialUpload: return "Uploading…"
        case .syncing: return "Up to date"
        case .error(let e):
            switch e {
            case .authRequired: return "Sign in required"
            case .network: return "Network error"
            case .server: return "Server error"
            case .unknown: return "Error"
            }
        }
    }

    private var syncStateIcon: String {
        switch backendManager.syncState {
        case .disabled: return "cloud.slash"
        case .initialUpload, .syncing: return "cloud.fill"
        case .error: return "exclamationmark.triangle"
        }
    }
}
