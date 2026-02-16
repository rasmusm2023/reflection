import Foundation

/// Abstraction for provider-specific sign-in. Used by sync providers.
protocol AuthServiceProtocol: AnyObject {
    var isSignedIn: Bool { get }
    var currentUserID: String? { get }
    func signIn() async throws
    func signOut() throws
}
