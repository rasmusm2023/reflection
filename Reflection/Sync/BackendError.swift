import Foundation
import CloudKit

/// UI-facing errors for backend mode transitions. Use for alerts and status text.
enum BackendError: Equatable {
    case authRequired
    case iCloudNotAvailable
    case googleSignInCancelled
    case network(String)
    case server(String)
    case unknown

    var userMessage: String {
        switch self {
        case .authRequired: return "Sign in required"
        case .iCloudNotAvailable: return "iCloud not available"
        case .googleSignInCancelled: return "Google sign-in cancelled"
        case .network(let msg): return msg.isEmpty ? "Network error" : msg
        case .server(let msg): return msg.isEmpty ? "Server error" : msg
        case .unknown: return "Something went wrong"
        }
    }

    static func from(_ error: Error) -> BackendError {
        let ns = error as NSError
        // Google Sign-In cancelled: domain com.google.GIDSignIn, code -5
        if ns.domain == "com.google.GIDSignIn" && ns.code == -5 {
            return .googleSignInCancelled
        }
        if ns.domain == CKError.errorDomain {
            switch CKError.Code(rawValue: ns.code) {
            case .notAuthenticated, .permissionFailure: return .authRequired
            case .networkUnavailable, .networkFailure: return .network("iCloud temporarily unavailable")
            default: return .server(ns.localizedDescription)
            }
        }
        if ns.domain == "CloudKitSyncProvider" {
            if ns.localizedDescription.contains("iCloud account") { return .iCloudNotAvailable }
            if ns.localizedDescription.contains("temporarily unavailable") { return .network(ns.localizedDescription) }
            return .unknown
        }
        if ns.domain == "FirebaseSyncProvider" || ns.domain == "FirebaseAuthService" {
            if ns.localizedDescription.contains("Sign in") || ns.localizedDescription.contains("cancelled") {
                return .authRequired
            }
            return .unknown
        }
        return .unknown
    }
}
