# CloudKit setup for Reflection (iCloud sync)

Minimal backend/sync only. No conflict UI; last-write-wins and tombstones.

---

## 1. CloudKit concepts (brief)

- **Container** — The app’s CloudKit “bucket.” One per app (or shared). Identified by a bundle-id–based name (e.g. `iCloud.com.reflection.app`). You enable it in Xcode under iCloud capability.
- **Database** — Where records live. **Private** = per user, only that iCloud account. Public = shared by all. We use **private** only.
- **Record type** — Like a table name. We use one: **Entry**.
- **Fields** — Keys on a record. We use: `id` (String), `text` (String), `createdAt` (Date), `updatedAt` (Date), `deletedAt` (Date, optional for tombstones).

Records live in a **zone**. We use the **default zone** (no custom zone). Record ID = `recordName: entryId.uuidString`, `zoneID: default().zoneID`.

---

## 2. Xcode setup

1. Select the **Reflection** project → **Reflection** target.
2. Open **Signing & Capabilities**.
3. Click **+ Capability**.
4. Add **iCloud**.
5. Under iCloud, check **CloudKit**.
6. Under **Containers**, check the default container (e.g. `iCloud.com.reflection.app`). If none exists, click **+** and create one (e.g. `iCloud.$(CFBundleIdentifier)`).

No other capabilities required for private-only sync.

---

## 3. CloudKit Dashboard setup

1. Open [CloudKit Console](https://icloud.developer.apple.com/) → select your app’s container (same as in Xcode).
2. **Schema** → **Record Types** → **+** to add a type.
3. **Record Type:** `Entry` (exact name).
4. **Fields:**

   | Field name   | Type   | Notes                    |
   |-------------|--------|--------------------------|
   | `id`        | String | UUID string              |
   | `text`      | String | Entry body               |
   | `createdAt` | Date/Time | Creation time         |
   | `updatedAt` | Date/Time | Last update (for LWW)  |
   | `deletedAt` | Date/Time | Optional; tombstone when set |

5. **Save** the record type.
6. **Indexes:** For incremental fetch we query `updatedAt >= lastSync`. Add an index on **Queryable** for `updatedAt` (or let CloudKit suggest it when you first run the query).

Deploy schema: **Schema** → **Save** / **Deploy to Production** when ready (development is enough for testing).

---

## 4. Swift code: CloudKitSyncProvider

- **iCloud availability:** `CKContainer.accountStatus()` → `.available` to enable; else error.
- **Upload:** For each `store.entriesNeedingUpload()`, save a record to the private DB: record type `Entry`, recordName = `entry.id.uuidString`, default zone; set `id`, `text` (from `content`), `createdAt`, `updatedAt`, `deletedAt`. Then purge tombstones and set `lastSyncedAt`.
- **Download (incremental):** If `lastSyncedAt != nil`, query `Entry` with predicate `updatedAt >= lastSyncedAt`; else fetch all. Map records to `JournalEntry` (content ← `text`), merge into store (LWW), set `lastSyncedAt`.
- **Deletions:** Tombstone = set `deletedAt` on the record and upload; merge applies it; after upload, purge local tombstones.
- **lastSync:** Stored in `JournalStore.lastSyncedAt` (UserDefaults). Used as `updatedAt` threshold for the next fetch.

Migration: When enabling iCloud mode (guest → iCloud), `MigrationService.performInitialUpload` runs and calls `uploadPending()` (all local entries are “pending” before first sync), then `runFullSync()`; after that, only incremental sync runs.

---

## 5. Migration (guest → iCloud)

1. User selects **iCloud** in Settings.
2. `CloudModeManager.setMode(.cloudKit)` runs.
3. After `provider.enable()` (iCloud check), if coming from guest, `MigrationService.performInitialUpload(provider)` is called.
4. That calls `provider.uploadPending()`: every local entry has `updatedAt > lastSyncedAt` (or no lastSync), so all are uploaded.
5. Then `runFullSync()` runs (upload again is no-op, then download). From then on, only entries with `updatedAt >= lastSyncedAt` are fetched (incremental).

No separate “migration” path in code; the same upload logic handles the first-time full upload.

---

## 6. Limitations and testing

- **Simulator:** iCloud works only if the simulator is signed into an Apple ID (Settings → Apple ID). Prefer a **device** for reliable testing.
- **Account:** User must be signed into iCloud on the device. No account → `accountStatus()` returns `.noAccount` and we show an error.
- **Quotas:** CloudKit has rate and storage limits; for a personal journal app they are rarely hit.
- **Conflict resolution:** We do **last-write-wins** by `updatedAt`; no merge UI. Good for single-user journaling.
- **Default zone:** We use the default zone (no custom zone or `CKServerChangeToken`). Incremental is done by querying `updatedAt >= lastSync`. For very large datasets, a custom zone + `fetchRecordZoneChanges(changeToken:)` would scale better and give true delta sync; not implemented here.
- **Schema:** Record type and fields must match the dashboard. If you change the schema, redeploy and ensure the app’s field names and types match.

**How to test**

1. Enable iCloud + CloudKit in Xcode (correct container).
2. Define **Entry** in CloudKit Dashboard with the fields above.
3. On device (or simulator with Apple ID), sign into iCloud.
4. In the app, switch to **iCloud** in Settings. Add/edit/delete entries and confirm they appear in CloudKit Console (Data → Records, select private DB and Entry).
5. Reinstall the app (or use another device with same iCloud account), enable iCloud again, and confirm entries download (pull-first when local is empty).

---

## 7. Code reference

| What | Where |
|------|--------|
| **CloudKitSyncProvider** | `Reflection/Sync/CloudKitSyncProvider.swift` |
| **Record type** | `Entry` |
| **Fields** | `id`, `text`, `createdAt`, `updatedAt`, `deletedAt` |
| **Database** | `container.privateCloudDatabase` |
| **Zone** | `CKRecordZone.default()` |
| **lastSync** | `JournalStore.lastSyncedAt` (UserDefaults) |
