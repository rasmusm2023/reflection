import Foundation

/// Single cloud provider; local-first. No dual-write, no cross-provider merge.
protocol SyncProvider: AnyObject {
    var state: SyncState { get }

    /// Prepare (auth, init client). Transition to initialUpload or syncing.
    func enable() async throws

    /// Tear down; clear tokens/cache. Call before switching provider.
    func disable()

    /// Push local pending/changed entries.
    func uploadPending() async throws

    /// Pull remote and merge into local (LWW + tombstones).
    func downloadAndMerge() async throws

    /// Upload then download (or upload-only during initial migration).
    func runFullSync() async throws
}
