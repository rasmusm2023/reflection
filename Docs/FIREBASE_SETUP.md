# Firebase setup for Reflection (Google sign-in + Firestore sync)

Privacy: no analytics; only Auth and Firestore are used. No data collection beyond what you store in Firestore.

---

## 1. Firebase Console setup

### 1.1 Create a project (if needed)

1. Go to [Firebase Console](https://console.firebase.google.com/).
2. **Add project** (or pick an existing one).
3. Name it (e.g. `Reflection`). Disable Google Analytics if you don’t want it.
4. Finish **Create project**.

### 1.2 Add an iOS app

1. In the project overview, click the **iOS** icon to add an app.
2. **iOS bundle ID**: use the exact bundle ID from Xcode (e.g. `com.reflection.app`).  
   Find it in Xcode: target **Reflection** → **Signing & Capabilities** or **General** → **Bundle Identifier**.
3. **App nickname** (optional): e.g. `Reflection iOS`.
4. **App Store ID**: leave blank.
5. Click **Register app**.

### 1.3 Download GoogleService-Info.plist

1. On the next step, click **Download GoogleService-Info.plist**.
2. Keep this file; you’ll add it to the Xcode project in section 2.

### 1.4 Enable Google sign-in

1. In the left sidebar: **Build** → **Authentication**.
2. Click **Get started** if prompted.
3. Open the **Sign-in method** tab.
4. Click **Google** → toggle **Enable** → set **Project support email** → **Save**.

### 1.5 Create Firestore database

1. In the left sidebar: **Build** → **Firestore Database**.
2. Click **Create database**.
3. Choose **Start in test mode** for initial setup (we’ll lock it down with rules next), or **Production mode** if you’re ready to paste rules.
4. Pick a **location** (e.g. `europe-west1`) → **Enable**.

### 1.6 Firestore Security Rules (recommended)

1. In Firestore, open the **Rules** tab.
2. Replace the rules with:

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Users can only read/write their own entries.
    match /users/{userId}/entries/{entryId} {
      allow read, write: if request.auth != null && request.auth.uid == userId;
    }
  }
}
```

3. Click **Publish**.

No other collections need to exist; the app creates `users/{uid}/entries` when it first writes.

---

## 2. Xcode setup

### 2.1 Add GoogleService-Info.plist

1. In Xcode, in the **Project navigator**, select the **Reflection** group (the one that contains `ReflectionApp.swift`, `ContentView.swift`, etc.).
2. Right‑click → **Add Files to "Reflection"…** (or drag the file in).
3. Select **GoogleService-Info.plist**.
4. Leave **Copy items if needed** unchecked if the file is already inside the project folder; otherwise check it.
5. Ensure the **Reflection** target is checked under **Add to targets**.
6. Click **Add**.

The file must be in the app target so it’s copied into the bundle. It must **not** be in `.gitignore` if you want it in the repo; otherwise add it to `.gitignore` and use a copy or config for each environment.

### 2.2 Add URL scheme for Google Sign-In

1. Select the **Reflection** project in the navigator → **Reflection** target.
2. Open the **Info** tab.
3. Under **URL Types**, click **+**.
4. **URL Schemes**: use the **reversed client ID** from `GoogleService-Info.plist` (e.g. `com.googleusercontent.apps.123456789-abcdef`).  
   In the plist it’s under `REVERSED_CLIENT_ID`; use that value exactly, without any `https://` or path.
5. **Identifier**: e.g. `Google Sign-In`.  
6. **Role**: Editor.

### 2.3 Add Swift Package dependencies

1. **File** → **Add Package Dependencies…**.
2. Enter: `https://github.com/firebase/firebase-ios-sdk`
3. **Dependency Rule**: Up to Next Major (e.g. 11.0.0 or leave default).
4. Click **Add Package**.
5. Select these products (leave others unchecked):
   - **FirebaseAuth**
   - **FirebaseFirestore**
   - **FirebaseCore**
6. Click **Add Package** again.
7. Add Google Sign-In: **File** → **Add Package Dependencies…** → `https://github.com/google/GoogleSignIn-iOS` → add **GoogleSignIn** (and **GoogleSignInSwift** if you use the Swift UI helpers; the current code uses the ObjC API).

### 2.4 Initialize Firebase in the app

Firebase is initialized in `ReflectionApp.init()` with:

```swift
#if canImport(FirebaseCore)
import FirebaseCore
#endif
// ...
#if canImport(FirebaseCore)
FirebaseApp.configure()
#endif
```

No further init code is required.

---

## 3. Firestore structure and sync behavior

- **Path:** `users/{uid}/entries/{entryId}`
  - `{uid}` = Firebase Auth UID (from Google sign-in).
  - `{entryId}` = `UUID.uuidString` of the journal entry.

- **Document fields:**

  - `id` (string): same as `entryId`
  - `content` (string)
  - `createdAt` (timestamp)
  - `updatedAt` (timestamp)
  - `deletedAt` (timestamp or missing): if set, entry is a tombstone (soft-deleted).

- **Sync strategy:**
  - **First time after sign-in (migration):** `CloudModeManager` calls `MigrationService.performInitialUpload(provider)`, which uploads all local entries via `uploadPending()`, then `runFullSync()` runs (upload + incremental download). So all existing local entries are pushed to Firestore once, then normal incremental sync applies.
  - **Ongoing:**  
    - **Upload:** send all local changes (new/updated/deleted since `lastSyncedAt`).  
    - **Download:** fetch only documents with `updatedAt >= lastSyncedAt`, merge with local (last-write-wins), then set `lastSyncedAt = now`.

Collections and documents are created by the app on first write; you don’t create them manually in the console.

---

## 4. Summary checklist

- [ ] Firebase project created (Analytics optional).
- [ ] iOS app added with correct bundle ID.
- [ ] `GoogleService-Info.plist` downloaded and added to the Reflection target in Xcode.
- [ ] Authentication → Sign-in method → **Google** enabled.
- [ ] Firestore database created.
- [ ] Firestore Rules set to the rules above and published.
- [ ] Xcode: URL scheme = reversed client ID from plist.
- [ ] Xcode: SPM packages Firebase (Core, Auth, Firestore) and GoogleSignIn added.
- [ ] Firebase initialized in app (already in `ReflectionApp`).

After this, “Sign in with Google” in the app will use Firebase Auth, and journal entries will sync to `users/{uid}/entries` with the described structure and incremental sync.

---

## 5. Swift code reference (in this repo)

| What | Where |
|------|--------|
| **FirebaseAuthService** | `Reflection/Auth/FirebaseAuthService.swift` |
| **FirebaseSyncProvider** | `Reflection/Sync/FirebaseSyncProvider.swift` |
| **Firestore path** | `/users/{uid}/entries/{entryId}` |
| **App init** | `Reflection/ReflectionApp.swift` → `FirebaseApp.configure()` in `init()` |

**FirebaseAuthService** (singleton): `signInWithGoogle() async throws`, `signOut() throws`, `currentUserID: String?`, `isSignedIn: Bool`.

**FirebaseSyncProvider**: Uploads local changes since `lastSyncedAt`; downloads with `updatedAt >= lastSyncedAt` (or all if first sync); migration uploads all local on first sign-in, then incremental.
