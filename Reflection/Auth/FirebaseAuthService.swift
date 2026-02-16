import Foundation

#if canImport(FirebaseAuth) && canImport(GoogleSignIn)
import FirebaseAuth
import GoogleSignIn
import UIKit
#endif

/// Handles Google sign-in for Firebase. Requires Firebase and GoogleSignIn SDKs + GoogleService-Info.plist + URL scheme.
final class FirebaseAuthService {
    static let shared = FirebaseAuthService()

    private init() {}

    var isSignedIn: Bool {
        #if canImport(FirebaseAuth)
        return Auth.auth().currentUser != nil
        #else
        return false
        #endif
    }

    var currentUserID: String? {
        #if canImport(FirebaseAuth)
        return Auth.auth().currentUser?.uid
        #else
        return nil
        #endif
    }

    /// Presents Google sign-in. Call from main actor. Requires key window and root VC.
    func signInWithGoogle() async throws {
        #if canImport(FirebaseAuth) && canImport(GoogleSignIn)
        guard let windowScene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
              let rootVC = windowScene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
            throw NSError(domain: "FirebaseAuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: "No window for sign-in"])
        }
        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootVC)
        guard let idToken = result.user.idToken?.tokenString else {
            throw NSError(domain: "FirebaseAuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: "No ID token"])
        }
        let credential = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: result.user.accessToken.tokenString)
        _ = try await Auth.auth().signIn(with: credential)
        #else
        throw NSError(domain: "FirebaseAuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Add Firebase and Google Sign-In SDK to enable"])
        #endif
    }

    func signOut() throws {
        #if canImport(FirebaseAuth) && canImport(GoogleSignIn)
        try Auth.auth().signOut()
        GIDSignIn.sharedInstance.signOut()
        #endif
    }
}
