import Foundation

#if canImport(FirebaseAuth) && canImport(GoogleSignIn)
import FirebaseAuth
import FirebaseCore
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

    /// Presents Google sign-in. Call from main actor. Presents from topmost VC (e.g. when Settings is in a sheet).
    @MainActor
    func signInWithGoogle() async throws {
        #if canImport(FirebaseAuth) && canImport(GoogleSignIn)
        if GIDSignIn.sharedInstance.configuration == nil {
            let clientID = FirebaseApp.app()?.options.clientID ?? Self.clientIDFromPlist()
            if let clientID {
                GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
            } else {
                throw NSError(domain: "FirebaseAuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Google Sign-In not configured. In Firebase Console, enable Google sign-in and download GoogleService-Info.plist (with CLIENT_ID). In Xcode, add a URL Type with scheme = REVERSED_CLIENT_ID from that plist."])
            }
        }
        guard let presentingVC = await Self.topmostViewController() else {
            throw NSError(domain: "FirebaseAuthService", code: -1, userInfo: [NSLocalizedDescriptionKey: "No window for sign-in"])
        }
        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presentingVC)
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

    #if canImport(FirebaseAuth) && canImport(GoogleSignIn)
    @MainActor
    private static func clientIDFromPlist() -> String? {
        guard let url = Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url) as? [String: Any] else { return nil }
        return dict["CLIENT_ID"] as? String
    }

    @MainActor
    private static func topmostViewController() async -> UIViewController? {
        guard let windowScene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
              let rootVC = windowScene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
            return nil
        }
        var top = rootVC
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }
    #endif
}
