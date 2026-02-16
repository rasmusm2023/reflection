# Reflection

A minimalistic, calm journaling app for iOS. Built with SwiftUI.

## Setup

1. Open `Reflection.xcodeproj` in Xcode.
2. Select a simulator or device and run (⌘R).

## Optional cloud backup & sync

The app supports three modes (Settings → gear icon):

- **Local only (guest)** — Everything stays on device (default).
- **Google** — Firebase Auth (Google sign-in) + Firestore. Choose "Google" then "Sign in with Google". Requires:
  - Add [Firebase iOS SDK](https://github.com/firebase/firebase-ios-sdk) via File → Add Package Dependencies (FirebaseAuth, FirebaseFirestore, FirebaseCore).
  - Add [Google Sign-In](https://github.com/google/GoogleSignIn-iOS) and add your app’s URL scheme from the Firebase console.
  - Download `GoogleService-Info.plist` into the project.
- **iCloud** — CloudKit private database. Enable the iCloud capability in Xcode (Signing & Capabilities → + Capability → iCloud → CloudKit).

Only one cloud provider is active at a time. Switching from guest to Google or iCloud uploads existing local entries once, then syncs. After reinstall, signing in again restores from cloud (pull-first).

## Pushing the dev branch

The `dev` branch is created locally. To push it (and `main`) to the remote after authenticating with GitHub:

```bash
git push -u origin main
git push -u origin dev
```
