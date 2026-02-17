import Foundation
import CloudKit

/// UI-facing errors for backend mode transitions. Use for alerts and status text.
enum BackendError: Equatable {
    case authRequired
    case iCloudNotAvailable
    case googleSignInCancelled
    case network(String)
    case server(String)
    case unknown(String?)

    var userMessage: String {
        switch self {
        case .authRequired: return "Sign in required"
        case .iCloudNotAvailable: return "iCloud not available"
        case .googleSignInCancelled: return "Google sign-in cancelled"
        case .network(let msg): return msg.isEmpty ? "Network error" : msg
        case .server(let msg): return msg.isEmpty ? "Server error" : msg
        case .unknown(let msg): return (msg?.isEmpty == false) ? msg! : "Something went wrong"
        }
    }

    static func from(_ error: Error) -> BackendError {
        let ns = error as NSError
        let desc = ns.localizedDescription
        // Google Sign-In: domain com.google.GIDSignIn
        if ns.domain == "com.google.GIDSignIn" {
            if ns.code == -5 { return .googleSignInCancelled }
            // -1 unknown, -2 keychain, -4 no auth in keychain, etc. — surface message
            return .unknown(desc.isEmpty ? "Google Sign-In error" : desc)
        }
        // Firebase Auth: domain FIRAuthErrorDomain or AuthErrorDomain
        if ns.domain == "FIRAuthErrorDomain" || ns.domain.hasSuffix("AuthErrorDomain") {
            if ns.code == 17010 { return .googleSignInCancelled } // user cancelled
            return .unknown(desc.isEmpty ? "Sign-in failed" : desc)
        }
        if ns.domain == CKError.errorDomain {
            switch CKError.Code(rawValue: ns.code) {
            case .notAuthenticated, .permissionFailure: return .authRequired
            case .networkUnavailable, .networkFailure: return .network("iCloud temporarily unavailable")
            default: return .server(desc)
            }
        }
        if ns.domain == "CloudKitSyncProvider" {
            if desc.contains("iCloud account") { return .iCloudNotAvailable }
            if desc.contains("temporarily unavailable") { return .network(desc) }
            return .unknown(desc)
        }
        if ns.domain == "FirebaseSyncProvider" || ns.domain == "FirebaseAuthService" {
            if desc.contains("Sign in") || desc.contains("cancelled") { return .authRequired }
            return .unknown(desc)
        }
        return .unknown(desc)
    }
}
