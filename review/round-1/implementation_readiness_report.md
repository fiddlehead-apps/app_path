# Goldfish Review Report: Stage 9 (Implementation Readiness Test)

**Target:** `/Users/christophschneider/Documents/Code/app_path/docs/designs/sola_path.md` (lines 782-1456: Detailed Implementation Plan and Verification Plan)

**Mode:** REVIEW. Lines 1-781 were used for reference only. The repo is greenfield, so the codebase-details lens checked Apple API accuracy, whether the file plan agrees with itself, and reuse opportunities.

## Reviewer Status

| Reviewer | Status | Raw findings (Blocker / Major / Nit) |
| --- | --- | --- |
| `egm-implementation-readiness` | completed | 3 / 21 / 10 |
| `egm-codebase-details` | completed | 2 / 31 / 8 |
| `egm-style` | completed | 1 / 30 / 33 |

**Verdict: not ready.** After deduplication there are **4 Blockers, 38 Majors and 22 Nits**. All three reviewers independently found the same top problem: the module dependency rules make the package impossible to compile.

Severity was re-triaged where reviewers disagreed. Claims marked "verify" depend on Apple behaviour that should be confirmed before the design is changed.

---

## Blockers

### B1. The module dependency rules make the package impossible to compile
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`, `egm-style` (all three)
* **Affected Scope:** Lines 905, 1029, 1032, 1104/1151, 1214, 1260, 1267, 1298, 1315, 1322, 1326-1333; phase 0 at line 792
* **Problem:**
  * Line 905 says `Package.swift` uses the dependencies "exactly as in the Code layout table" (lines 275-287). The file entries break that table in several places:
    * `LocationCapture` reads `RecorderRole.isRecorder`, which lives in Sync (1029).
    * `LocationCapture` "triggers `PipelineRunner`" (1032). Pipeline depends on Capture, so this is a cycle, and SwiftPM rejects cycles.
    * `NotificationScheduler` reads `RecorderRole` (1214).
    * Import creates places and geocode jobs (1151), which is Enrichment logic.
    * SolaPathUI may use only Domain, Store, Stats and SolaKit. Its screens use:
      * Pipeline: pull to refresh (1267), and Diagnostics in the Status and Diagnostics screens (1326-1333).
      * Notifications: `FriendPlaceRules` (1298), and notification permission in onboarding (1260).
      * Import: `ImportService` (1315).
      * Sync: `SyncController` and `RecorderRole` (1322).
      * Capture: `TripSamplingPolicy` (1332), and location permission in onboarding (1260).
      * Enrichment: the HealthKit request in onboarding (1260), and the queue size on the Status screen (1326).
  * Phase 0 (line 792) builds Capture, but Sync, where `RecorderRole` lives, does not arrive until phase 8.
* **Fix:**
  * Define small protocols in Domain, for example:
    * `RecorderRoleProviding { var isRecorder: Bool { get } }`
    * `PipelineTriggering { func requestRun(reason:) }`
    * `ImportControlling`, `BackupControlling`, `PermissionRequesting`, `DiagnosticsProviding`, and a friend-place candidates query.
  * Concrete modules implement these protocols, and `AppEnvironment` injects them.
  * Capture emits events through a closure or `AsyncStream`, and the app target forwards them to Pipeline. This breaks the cycle.
  * Update the Code layout table and line 905 so they match the file entries.
  * State that phases 0-7 use a stub `RecorderRoleProviding` that always returns `true`.

### B2. SchemaV1 cannot be written without guessing, and the CloudKit schema is permanent once deployed
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`, `egm-style`
* **Affected Scope:** Lines 950-952, 919, 926, 1006-1007, 1037, 1054, 1178, 1193, 1234; people models at 1013/1294
* **Problem:**
  * Line 950 only says "every `@Model` listed under Store and data model". That list (lines 375-424) gives field names without Swift types, optionality, defaults or CloudKit field types.
  * These are undefined:
    * Types and encodings for the place centre, `confidence`, `modeConfidence` and `poiCategory`.
    * The `path` encoding and its precision.
    * The `fieldTimestamps` encoding.
    * The cases of `DistanceMethod` and `GapReason`.
    * How `CMMotionActivity`'s flags map to one activity type.
    * The fields of `GeocodeJob`, `DistanceJob`, `ImportJob`, `NotificationLog`, `WakeLog`, `DailySummary` and `SyncState`.
  * These models are used but never defined:
    * Per-stage watermarks (1037, 1178, 1193).
    * MetricKit payload rows (1234).
    * Excluded places (1054).
  * Only edit models carry `fieldTimestamps` (951), yet `ConflictResolver` merges people and tags field by field (1013). `Person` is renamed in `PeopleView` (1294).
* **Fix:**
  * Add a per-model table: property, Swift type, optional or not, default, index, CloudKit key and type, and synced or local.
  * List every enum's cases. Name and define the watermark, MetricKit and excluded-place models.
  * Add `fieldTimestamps` to `Person`, `VisitPerson` and `PlacePerson`.
  * Finish all of this before the production CloudKit deploy.

### B3. Several user actions have no record to store them
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`, `egm-style`
* **Affected Scope:** Lines 971, 1205, 1276, 1278, 1294, 1298, 1302, 1322 (against Goal line 79 and CUJ 9 line 215)
* **Problem:**
  * **Split:** "Split at a time" (1276) has no edit field. It is also undefined who creates the second visit, given that computed rows are recorder-only.
  * **Delete a place:** `PlaceEdit` has no `isDeleted`.
  * **Delete a day or range:** setting `VisitEdit.isDeleted` covers only existing IDs. A rebuild that produces a new ID brings the day back, which breaks CUJ 9.
  * **Declined friend prompt:** "No" (1298) and "not yet asked" (1205) are not stored anywhere.
  * **Friend place:** `PlaceEdit.isFriendPlace` and `PlacePerson.confirmed` both mean "friend place". It is unclear which one the toggle (1278) and the prompt write.
  * **Merge:** its effect on times and tags is undefined.
  * **Settings deletes:** "the delete options" in Settings (1322) are not listed.
* **Fix:**
  * Add a synced `DeletedRange` record (id, startUTC, endUTC, fieldTimestamps). The builder never emits rows inside it. Decide whether raw rows in the range are purged.
  * Add `PlaceEdit.isDeleted` and `PlacePerson.promptAnswer` (none / confirmed / declined).
  * Pick one friend-place field as the source of truth.
  * Define split, either as `VisitEdit.splitAtUTC` or as a split record that the recorder applies.
  * Spell out merge semantics.
  * List the delete scopes, each with a matching `StoreWriter` method (`deleteVisit`, `deleteDay`, `deleteRange`, `deletePlace`, `deletePerson`) and the rows it marks.

### B4. The pre-unlock condition is wrong, and the store is opened before the first unlock
* **Reviewer Lens:** `egm-codebase-details`, `egm-implementation-readiness`
* **Affected Scope:** Lines 866, 961, 1030, 1049-1050
* **Problem:**
  * "When protected data isn't available" (1030) maps to `isProtectedDataAvailable`. That flag tracks Complete-class protection, which goes away every time the phone locks, not only before the first unlock.
  * Taken literally, most background wakes would write coordinates to the unprotected buffer file. That contradicts lines 311 and 743.
  * `AppEnvironment` builds the `ModelContainer` at launch (866). Before the first unlock, a `completeUntilFirstUserAuthentication` store cannot be opened, so the app either crashes or has no store. `UserDefaults` and Keychain reads can also fail at that point.
  * The buffer has no line schema. A crash after the insert but before the file is deleted duplicates raw rows.
* **Fix:**
  * Detect "before first unlock" by trying to open the store, or by reading a sentinel file with class C protection.
  * Create the container lazily and retry it on `protectedDataDidBecomeAvailable`. Until then, write only to the buffer and make pipeline runs no-ops.
  * Give each buffer line a UUID that becomes the raw row's `id`, and insert-or-ignore on drain.
  * Rotate the file before draining, and delete it only after the save succeeds.
  * Write the file with `.noFileProtection`.

---

## Major

### M1. Sync changes are tracked in memory and lost on a crash
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`, `egm-style`
* **Affected Scope:** Line 970 (against line 440)
* **Problem:** The plan keeps changes in an in-memory list that is drained after the save. A kill between the save and the drain loses the change, but line 440 promises that pending changes survive a restart. The text also does not say that nothing is recorded while backup is off.
* **Fix:** Pick one:
  * Add pending changes to `CKSyncEngine` state right after the save, only when backup is on.
  * Persist a `PendingSyncChange` row in the same save.
  * Use SwiftData history (`fetchHistory`), which also gives `DailySummaryBuilder` and `NotificationPlanner` their "changed since" sets, including hard deletes.

### M2. CloudKit record mapping cannot find models or keep server state
* **Reviewer Lens:** `egm-codebase-details`, `egm-implementation-readiness`
* **Affected Scope:** Lines 951, 971, 999, 1006, 1009
* **Problem:**
  * The record name is a bare UUID, so `nextRecordZoneChangeBatch` cannot tell which model type to load.
  * No CKRecord system fields are stored. Every update after the first fails with `serverRecordChanged`, and unknown fields from newer app versions are lost when the record is saved again.
  * The plan does not say whether an edit record's ID equals its target's ID. If edits get random IDs, two devices create two edit records and the field merge never runs.
  * Tag pairs can duplicate.
* **Fix:**
  * Use the record name `<Type>.<uuid>`, or keep a local index from UUID to type.
  * Add a local-only `ckSystemFields: Data?` to every synced model and rebuild records from it.
  * Set `VisitEdit.id = visitID`, and likewise for the other edit records.
  * Give tags a deterministic UUIDv5 of (visitID, personID).

### M3. The CKSyncEngine event and error handling is incomplete
* **Reviewer Lens:** `egm-codebase-details`, `egm-implementation-readiness`
* **Affected Scope:** Line 999
* **Problem:**
  * These events have no action: `fetchedDatabaseChanges` (zone deleted, purged or reset by another device) and `sentDatabaseChanges`.
  * These per-record errors have no action: `zoneNotFound`, `unknownItem` and `quotaExceeded`.
  * A fetched remote edit overwrites a local change that has not been sent yet.
  * "Bypassing sync" needs an explicit origin flag on writes.
* **Fix:**
  * Give each event and error its action.
  * On fetch, merge with `EditMerge.mergeFields` whenever a local pending change exists for that record.
  * Add `origin: .local | .remote` to `StoreWriter` methods.
  * When the zone is deleted remotely, stop the engine, keep local data and turn backup off.

### M4. The recorder role does not stop recording when it is lost, and its edge cases are undefined
* **Reviewer Lens:** `egm-codebase-details`, `egm-implementation-readiness`, `egm-style`
* **Affected Scope:** Lines 862, 1019-1021, 1029
* **Problem:**
  * Visit and significant-change monitoring persist across launches. Because the plan only starts them "if `isRecorder`", nothing ever stops them (line 464 requires that).
  * These cases are undefined:
    * The first enable, when no claim exists.
    * Two devices claiming at the same time (`RecorderClaim` is not in the conflict table).
    * Offline or pre-unlock launches, when the claim cannot be read.
    * How the claim is synced.
  * The Keychain accessibility class for the device ID is not given.
* **Fix:**
  * Keep a cached local `isRecorder` (default true) that is readable before the first unlock.
  * Auto-claim when no claim exists.
  * Resolve conflicts with "newest `claimedAt` wins", using a fixed record name.
  * Have `LocationCapture` observe the role and call `stopMonitoringVisits()` and `stopMonitoringSignificantLocationChanges()` when it is lost.
  * Store the device ID with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.

### M5. The delete-merge rule contradicts itself and the Technical Plan
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`, `egm-style`
* **Affected Scope:** Lines 933, 1352, 1368 (against lines 447-448)
* **Problem:**
  * Line 933 says `isDeleted == true` always wins, for every record. That means nothing can ever be restored.
  * The tests ("an older un-delete", "an older edit") imply a timestamp rule instead.
  * The Technical Plan applies sticky deletes only to people and tags.
  * "Higher DeviceID" is not defined.
* **Fix:**
  * Limit sticky deletes to `Person`, `VisitPerson` and `PlacePerson`. Edit records merge by timestamp.
  * Align the test wording with that rule.
  * Define the DeviceID comparison, for example lexicographic `uuidString`.

### M6. Burst trip sampling cannot be built as described, and background location setup is missing
* **Reviewer Lens:** `egm-codebase-details`
* **Affected Scope:** Lines 1031, 1042 (inherits line 309)
* **Problem:**
  * iOS cannot wake a suspended app every 5 minutes for a 60-second burst.
  * Neither `allowsBackgroundLocationUpdates` nor `pausesLocationUpdatesAutomatically` is set.
  * Wakes get about 10 seconds, and no `beginBackgroundTask` is planned.
* **Fix:**
  * Redefine burst as continuous low-accuracy updates with a large `distanceFilter` while motion is automotive, or use `CLBackgroundActivitySession` with `CLLocationUpdate.liveUpdates`.
  * Set `allowsBackgroundLocationUpdates = true`.
  * Wrap each wake's work in `beginBackgroundTask`.

### M7. The AppDelegate's responsibilities are out of order or missing
* **Reviewer Lens:** `egm-style`, `egm-codebase-details`, `egm-implementation-readiness`
* **Affected Scope:** Lines 862, 1212, 1310
* **Problem:**
  * "Starts `LocationCapture` before anything else" is impossible, because `LocationCapture` needs the store or buffer and the role, which `AppEnvironment` creates.
  * `registerForRemoteNotifications()` is never called, so CKSyncEngine pushes do not arrive.
  * No `UNUserNotificationCenterDelegate` is set, so tapping the recap does not open `WeeklyRecapView` (CUJ 7).
  * No step requests notification authorisation.
* **Fix:** State this order in `didFinishLaunching`:
  1. Build the environment.
  2. Start capture.
  3. Register background tasks.
  4. Set the notification delegate (route `weekly-recap`, handle `willPresent`).
  5. Register for remote notifications.

### M8. The Precise Location step has no API path and no Info.plist key
* **Reviewer Lens:** `egm-codebase-details`
* **Affected Scope:** Lines 870-877, 1260
* **Problem:** Once the user has chosen approximate location, asking for precise needs `requestTemporaryFullAccuracyAuthorization(withPurposeKey:)` or `CLServiceSession(authorization:fullAccuracyPurposeKey:)`. Both require `NSLocationTemporaryUsageDescriptionDictionary`, which is missing from Info.plist.
* **Fix:** Add the key and a purpose key, and say the step otherwise links to Settings. Or drop the step and rely on the precise toggle in the initial system prompt.

### M9. Package code uses iOS-only APIs without guards, but the commands build and test on macOS
* **Reviewer Lens:** `egm-codebase-details`, `egm-style`
* **Affected Scope:** Lines 1050, 1111, 1228, 1286-1290 (against 1438, 1440)
* **Problem:** These files are not guarded, so `swift build` and `swift test` on macOS fail:
  * `BGTaskScheduler`
  * `UIApplication` protected-data notifications (`PreUnlockBuffer`, `JobQueue`)
  * `CNContactPickerViewController` (`ContactPicker`)
* **Fix:** Add `#if os(iOS)` or `canImport(UIKit)` per file, or put the protected-data signal behind a Domain protocol and implement it in the app target.

### M10. SwiftData has no file-protection parameter
* **Reviewer Lens:** `egm-codebase-details`
* **Affected Scope:** Line 961
* **Problem:** `ModelConfiguration` cannot set file protection (verify).
* **Fix:**
  * Create the Application Support subfolder.
  * Set `.completeUntilFirstUserAuthentication` on it with `FileAttributeKey.protectionKey`.
  * Pass the explicit URL to `ModelConfiguration(url:)`.

### M11. Enum storage and the "no mode" case are not specified
* **Reviewer Lens:** `egm-codebase-details`, `egm-implementation-readiness`
* **Affected Scope:** Lines 919-920, 926, 1087
* **Problem:**
  * Codable enums stored directly in `@Model` may skip the custom decoder, so unknown values can fail to load. `#Predicate` also cannot reliably filter on them, for example `source == .import`.
  * `TransportMode` has no case for "Moving", which is what legs show when Motion access is denied (line 315).
* **Fix:**
  * Store raw strings (`modeRaw`, `sourceRaw` and so on) with computed enum accessors.
  * Make `Leg.mode` optional, or add `.unknown` and display it as "Moving".

### M12. Where settings are stored is undefined
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`
* **Affected Scope:** Lines 862, 983, 1043, 1322
* **Problem:** No storage, keys or defaults are given for:
  * backup on/off
  * recap time
  * notification toggles
  * units
  * retention
  * business names
  * sampling policy
  * onboarding done
  * algorithm version
* **Fix:** Add an `AppSettings` type backed by `UserDefaults`, with explicit keys and defaults, not synced. Keep a pre-unlock-readable copy of the keys that Capture needs.

### M13. Pause, permission loss and excluded places have no data path
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`, `egm-style`
* **Affected Scope:** Lines 1054, 1073, 1091
* **Problem:**
  * "The time is marked" has no storage.
  * `FlightAndGapRules` needs excluded places, but `ExcludedPlaces` lives in iOS-only Capture, and Timeline may use only Domain.
  * Nothing records permission changes or pause and resume.
* **Fix:**
  * Add a raw `RawStatusEvent` model (time; kind: pause, resume, permissionRevoked, permissionRestored, excludedEnter, excludedExit).
  * Include it in `TimelineInput`.
  * Move the excluded-place value type to Domain.

### M14. The Timeline builder's types and identity rules are undefined
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-style`, `egm-codebase-details`
* **Affected Scope:** Lines 1066, 1072-1098
* **Problem:**
  * `TimelineInput` and `TimelineOutput` have no fields.
  * "50% overlap" does not say 50% of what, and ongoing visits are not covered.
  * Legs have no centre, so "within 150 m" does not apply to them.
  * Gap IDs are not stable, so every run churns CloudKit records.
  * These rules are missing:
    * How sparse points form a stationary cluster.
    * How a visit event and an overlapping cluster are deduplicated.
    * How visits that cross the window edge are handled.
    * What happens to tags pointing at deleted IDs.
* **Fix:**
  * Write out the structs.
  * Define overlap as the intersection divided by the shorter duration, with an open end treated as now.
  * Define leg identity as the same from/to visits plus time overlap, and gap identity as a UUIDv5 of start and reason.
  * Never delete visits that have tags or edits.
  * Freeze rows that touch the window edge.

### M15. Pedometer rows cover the whole period since the watermark
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`
* **Affected Scope:** Line 1037
* **Problem:** `queryPedometerData(from:to:)` returns one total per call, so a row covering hours cannot be split across legs. The first-run watermark is not given either.
* **Fix:**
  * Query per walking or running motion interval, or in 5-minute buckets.
  * Start the first-run watermark 7 days back.
  * Name where the watermark is stored.

### M16. Provider protocols have no Swift signatures
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-style`
* **Affected Scope:** Lines 939-943
* **Problem:**
  * No async or throws, no result types, and no named error type.
  * No error cases for `RouteProvider`, `PlaceNameProvider` or `HealthDistanceProvider`.
  * "Kind" in `HealthDistanceProvider` is undefined.
* **Fix:** Give full signatures, for example `func reverseGeocode(_: Coordinate) async throws(GeocodeError) -> GeocodeResult`. Define "kind" as `walkingRunning` or `cycling`.

### M17. The job queue has no retry limit, terminal state or creation rules
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`
* **Affected Scope:** Lines 1109-1112, 1137-1138
* **Problem:**
  * There is no backoff or maximum number of attempts for `.failed`.
  * An empty geocode result (open sea, remote areas) retries forever.
  * Nobody is named as creating `DistanceJob` (new leg, changed leg, mode edit arriving by sync).
  * Partial pedometer overlap and paths with fewer than two points are undefined.
* **Fix:**
  * Define `maxAttempts`, a `failedPermanently` status and a "no address" result.
  * List the job fields.
  * Name who creates each job type.

### M18. Background task parameters are undecided
* **Reviewer Lens:** `egm-codebase-details`, `egm-style`, `egm-implementation-readiness`
* **Affected Scope:** Lines 1222, 1228-1229 (against 749)
* **Problem:**
  * "Prefers external power" is not an API option, because `requiresExternalPower` is a Bool.
  * `requiresNetworkConnectivity` and `earliestBeginDate` are unset.
  * "A long limit" is not a number, and "10-second" does not say CPU or wall-clock time.
  * No expiration handler or `setTaskCompleted` is planned.
* **Fix:**
  * Give explicit values.
  * Wake passes stop after 10 seconds of wall-clock time; processing passes run until the expiration handler fires.
  * Spell out the expiration handler, task cancellation and `setTaskCompleted(success:)`.

### M19. City keys change with the device language, and "region" is ambiguous
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`
* **Affected Scope:** Lines 1121-1124, 1142
* **Problem:**
  * `MKReverseGeocodingRequest` returns names in the device locale unless `preferredLocale` is set (context file line 115). A language change therefore splits one city into several keys, which breaks "been here X times".
  * The iOS 26 address API's `regionName` may mean country rather than state (verify in phase 1).
  * When a `City` row is created, and how its centre is set, are both undefined.
* **Fix:**
  * Set a fixed `preferredLocale` (for example `en_US_POSIX`) for the request that produces the key.
  * Take display names from a device-locale request.
  * Define the fallback field used when no administrative area is available.

### M20. Imported and native rows have no defined time zone
* **Reviewer Lens:** `egm-codebase-details`
* **Affected Scope:** Lines 1167, 1178
* **Problem:** Google formats carry a UTC offset or nothing. `CLVisit` carries no time zone. `DailySummary` bucketing depends on `timeZoneID`.
* **Fix:**
  * Use `MKMapItem.timeZone` from the place's geocode result (a reuse opportunity).
  * Until it resolves, fall back to a fixed offset (imports) or the device time zone (native rows).
  * Rebuild the affected summaries when the time zone resolves.

### M21. Import file handling fails on Takeout folders, zips and resume
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`, `egm-style`
* **Affected Scope:** Lines 1149, 1316 (against 473)
* **Problem:**
  * Legacy Takeout is one file per month (context line 110), so a single-file importer keyed by one hash cannot import it.
  * A `.json`-only importer makes the `.zip` behaviour at line 473 impossible.
  * The security-scoped URL does not survive a kill, so resume fails.
  * Re-picking a completed file is undefined.
* **Fix:**
  * Allow multiple selection or folder selection, with one `ImportJob` per file.
  * Accept `.zip` only to show the unzip instruction.
  * Copy files into a protected staging folder and delete them when the import finishes.

### M22. Format detection and the scanner do not match the real file layouts
* **Reviewer Lens:** `egm-codebase-details`, `egm-style`, `egm-implementation-readiness`
* **Affected Scope:** Lines 1155, 1160, 1404
* **Problem:**
  * Two formats keep their array under a top-level key (`semanticSegments`, `timelineObjects`), not at the root.
  * Phone exports also contain a large `rawSignals` array, and key order is not guaranteed, so detection from the first 64 KB can reject valid files.
  * The case names (`.androidTimeline`) state a device origin that the context does not support.
* **Fix:**
  * Give the scanner a key path and have it skip sibling values.
  * Detect on any of `semanticSegments`, `rawSignals` or `userLocationProfile`.
  * Reject `Records.json` with a specific message.
  * Name the cases by structure until phase 1 confirms which device produces which.

### M23. The import ID hash, overlap rule and progress measure are unspecified
* **Reviewer Lens:** `egm-codebase-details`, `egm-implementation-readiness`, `egm-style`
* **Affected Scope:** Lines 1151, 1167
* **Problem:**
  * The `externalID` algorithm is not given. Swift `Hasher` is seeded per process, so it would silently break dedupe.
  * Including the format in the hash duplicates the same visit across formats.
  * "Skips anything that overlaps" is vague.
  * Progress by element count does not match the file-size measure in the Technical Plan.
* **Fix:**
  * Use CryptoKit SHA-256 over a canonical string: start time (ISO 8601), plus place ID or the coordinate rounded to 1e-5.
  * Define the overlap rule.
  * Measure progress as byte offset over file size.

### M24. The Google mode mapping table is incomplete
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`, `egm-style`
* **Affected Scope:** Line 1172
* **Problem:**
  * "For example" leaves the table open.
  * These values are missing: `RUNNING` (which currently maps to other), `IN_VEHICLE`, `IN_ROAD_VEHICLE`, `IN_RAIL_VEHICLE`, `MOTORCYCLING`, `IN_TAXI`, `STILL`, `UNKNOWN_ACTIVITY_TYPE`, and the `travelMode` values `WALK`, `DRIVE` and `CYCLE`.
* **Fix:** List the full table, and normalise case and separators before lookup.

### M25. Import and PlaceMatcher both create imported places, and import is not limited to the recorder
* **Reviewer Lens:** `egm-codebase-details`, `egm-implementation-readiness`
* **Affected Scope:** Lines 1104, 1151
* **Problem:** Both files claim to create imported places. Import also writes computed rows from any device, which breaks the single-writer rule (line 385).
* **Fix:** Import writes visits and legs only, and `PlaceMatcher` alone creates places and jobs. Allow import only when `isRecorder` is true.

### M26. "Confirmed in phase 1" is undefined
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Lines 1155, 1167-1168, 793
* **Problem:** The author can produce only their own export, so at most one format can be confirmed that way.
* **Fix:**
  * Define confirmation, for example a real file, or a redacted public sample cited in `GoogleExportFormats.md`.
  * State which adapters ship if only one format is confirmed.
  * Phase 1 writes the final rules to that file.

### M27. The notification rules are ambiguous
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-style`
* **Affected Scope:** Lines 1193-1214, 1419
* **Problem:**
  * "Once per visit" fires "Welcome back" at every café during one stay. The key should be the city stay.
  * Whether "N visits" includes the current visit differs between line 502 and CUJ 5 (line 179).
  * "6-hour wait" reads as a delay, but line 496 describes a retry window.
  * The recap's repeat and empty-week behaviour are undefined.
* **Fix:**
  * Key `NotificationLog` on (cityID, stay start).
  * Decide what N counts.
  * Reword as "retries an unresolved city for up to 6 hours, then drops it".
  * Define the recap trigger.

### M28. Pipeline concurrency and the non-recorder device's behaviour are undefined
* **Reviewer Lens:** `egm-implementation-readiness`
* **Affected Scope:** Lines 1221-1229
* **Problem:** These are undefined:
  * Whether triggers that arrive during a run are coalesced.
  * How import and sync writes are serialised against the pipeline.
  * Where the algorithm version is stored.
  * Which stages run on a device that only displays data.
  * What "sync hand-off" means.
* **Fix:**
  * Use one write actor, and run one follow-up pass if a trigger arrives mid-run.
  * Non-recorder devices run daily summaries only.
  * The full rebuild runs only in the processing task.

### M29. MetricKit cannot measure battery
* **Reviewer Lens:** `egm-style`, `egm-codebase-details`
* **Affected Scope:** Lines 792, 1234, 1331, 1449
* **Problem:** MetricKit reports CPU time and location-activity time, not a battery percentage per day (verify). Both the phase 0 exit condition and the battery success metric depend on it.
* **Fix:** Take battery % from Settings > Battery, logged daily, and treat MetricKit figures as proxies.

### M30. Phase plan hazards
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-style`, `egm-codebase-details`
* **Affected Scope:** Lines 784, 788, 792-801, 825-831
* **Problem:**
  * Phase 0 needs the visit miss rate and per-mode distance error, which require code from phases 3 and 4.
  * Phase 0's exit condition is a list of things to collect, not a pass/fail gate.
  * No file holds the phase 1 geocoder test.
  * `<prefix>` is needed in phase 0 (bundle ID, task IDs, iCloud container), not just before TestFlight.
  * Phase 0 installs a schema that phase 2 changes.
  * Line 800 and line 757 name different gates for the production CloudKit deploy.
  * "Settle the assumptions in Open Questions" overclaims: phases 0 and 1 cover only some of the open questions.
* **Fix:**
  * Move visit and distance error measurement to phases 3 and 4.
  * Give each phase a pass/fail gate.
  * Name a file for the geocoder test.
  * Decide the prefix before phase 0, or add the iCloud capability only in phase 8.
  * Export phase 0 traces, then wipe the store, until SchemaV1 is frozen at the first TestFlight build.
  * Use one CloudKit deploy gate name in both places.
  * List which questions phases 0 and 1 settle.

### M31. The PathReplay contracts are undefined
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-style`, `egm-codebase-details`
* **Affected Scope:** Lines 906, 1236, 1340-1343, 1445
* **Problem:**
  * The trace and expected JSON schemas are undefined.
  * The Diagnostics export (1236) exports no raw rows and strips coordinates by default, yet it is named as the trace source.
  * "Regression" has no threshold or baseline.
  * `swift run path-replay` fails without a product of that name, and nothing loops over the fixtures.
* **Fix:**
  * Document both schemas, for example in `Fixtures/Replay/README.md`.
  * Add a raw-rows export to Diagnostics.
  * Define a regression as "worse than the baseline stored with the fixture".
  * Declare `.executable(name: "path-replay", targets: ["PathReplay"])`.
  * Add a `--all <dir>` mode or a script.

### M32. The test infrastructure is undefined
* **Reviewer Lens:** `egm-codebase-details`, `egm-implementation-readiness`
* **Affected Scope:** Lines 907, 1341, 1372
* **Problem:**
  * `CKSyncEngine` is a final class, so it needs a protocol wrapper for the fake engine.
  * PathReplay needs the fakes, but no library target holds them.
  * Line 907 requires one test target per library, but Capture, Pipeline, SolaKit and SolaPathUI have no test files, and SwiftPM rejects test targets with no sources.
* **Fix:**
  * Add a `TestSupport` target with fake providers, clock and sync engine, plus a `SyncEngineProtocol`.
  * Add the missing test files or drop those test targets.

### M33. The test plan misses whole components
* **Reviewer Lens:** `egm-implementation-readiness`
* **Affected Scope:** Lines 1347-1432
* **Problem:** No tests cover:
  * **Capture:** `PreUnlockBuffer` drain idempotency; `MotionHistoryCopier` watermark and 7-day cap; Capture recorder gating.
  * **Pipeline:** `PipelineRunner` order, single-flight and time budget.
  * **Enrichment:** the `JobQueue` HealthKit wait and retries; `CityKey` region fallback and fixed-locale keys.
  * **Store:** `Retention`; `ExportService` (JSON schema, GPX 1.1 against the XSD); `StoreWriter` merge, split and delete scopes.
  * **Timeline:** leg and gap identity; pause and permission gaps.
  * **Import:** `GoogleModeMapping`; `ImportJob` resume after a kill.
  * **Sync:** fetched zone deletion; unknown-field and system-field round-trips.
  * **Notifications:** `FriendPlaceRules` counts; `NotificationScheduler` recap replacement and time zone handling.
  * **Diagnostics:** the export leaving out coordinates.
* **Fix:** Add test files or cases for each of these.

### M34. The verification commands are incomplete
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`, `egm-style`
* **Affected Scope:** Lines 1441-1443
* **Problem:**
  * The 85% coverage target has no measurement command, and "Notifications rules" is not a file list.
  * The SolaPath scheme has no test target, and the command has no `-project`.
  * No `.swift-format` config file is listed.
  * Swift 6 mode is not set in `Package.swift` or the project.
  * `xcodebuild analyze` lacks `-project`, `-scheme` and `-destination`.
* **Fix:**
  * Add `swift test --enable-code-coverage` plus `xcrun llvm-cov report` with a file filter, and name `NotificationPlanner`, `CityStayCounter` and `FriendPlaceRules`.
  * Name the iOS test target, or use `SolaPathKit-Package` or a test plan.
  * List the config file and the Swift 6 settings.

### M35. Resources and strings are unreachable from package code
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`
* **Affected Scope:** Lines 887-897
* **Problem:**
  * `ImportInstructions.json`, `Localizable.xcstrings` and the colours sit in the app target, but the UI and the notification text live in package modules. Plural rules would not apply ("1 times").
  * Colours come from two sources: the asset catalog and `DesignTokens`.
* **Fix:**
  * Set `defaultLocalization: "en"`, give each package target its own catalog, and use `Bundle.module`, or say explicitly that the code uses `Bundle.main`.
  * Make SolaKit the single colour source.

### M36. The success metrics do not match the Goals
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Lines 1449-1451
* **Problem:**
  * Battery should be "any 7-day period", as in Goal line 40.
  * "80% timing accuracy" is vague.
  * The driving metric drops the "longer than 2 km" condition and names no source for the true distance.
  * "Walking within 5% of Health" only checks HealthKit's own data, not the distance method.
* **Fix:**
  * Restate each metric to match its Goal, for example "arrival and departure within 10 minutes for 80% or more of visits".
  * Add a pedometer-fallback check with Health turned off.

### M37. The privacy check claims more than it can show
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Line 1452
* **Problem:**
  * A proxy cannot attribute daemon traffic to the app.
  * One recorded day does not exercise import, routing, points-of-interest search or export.
* **Fix:** Reword to: "During one recorded day plus one import and one export, no connection from the app process goes to a host outside [listed allowlist]."

### M38. The fixture policy contradicts itself
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Lines 821 vs 1432
* **Problem:** Line 821 says real traces are never committed. Line 1432 allows real traces with shifted coordinates, which keep their real timing and route shape.
* **Fix:** Allow only synthetic traces, or reword line 821 to match line 1432.

---

## Nits

### N1. The test boundaries contradict the rules
* **Reviewer Lens:** all three
* **Affected Scope:** Lines 1385-1386 (against 331-332)
* **Problem:** The rules say "above 250 km/h" and "longer than 3 hours". The tests fire at exactly 250 km/h and exactly 3 hours.
* **Fix:** Test at 251 km/h and 3 h 1 min, and add negative cases at exactly 250 km/h and exactly 3 h.

### N2. "Four helpers" lists only three
* **Reviewer Lens:** `egm-style`, `egm-codebase-details`
* **Affected Scope:** Line 1075
* **Problem:** Only three helpers come before `IdentityMatcher`.
* **Fix:** Name them: `VisitDetector`, `LegSegmenter`, `FlightAndGapRules`.

### N3. The sampling picker's screen and build types disagree
* **Reviewer Lens:** all three
* **Affected Scope:** Lines 1044 vs 1332
* **Problem:** The two lines name different screens. TestFlight builds use the Release configuration, so "release builds" cannot exclude them.
* **Fix:** Say the picker appears only in Diagnostics, in Debug and TestFlight builds. Detect TestFlight with `AppTransaction` (sandbox environment).

### N4. Some tests sit in files named for other subjects
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-style`
* **Affected Scope:** Lines 1353, 1361, 1369
* **Problem:** TransportMode decoding is in `EditMergeTests`, `StoreWriter` is in `EffectiveTimelineTests`, and `RecordMapping` is in `ConflictResolverTests`.
* **Fix:** Move each test to a matching file.

### N5. `TimelineItem` leaves out gaps, which the day view shows
* **Reviewer Lens:** `egm-implementation-readiness`
* **Affected Scope:** Line 976 vs 1266
* **Problem:** `EffectiveTimeline` returns only visits and legs.
* **Fix:** Add gaps and define the struct's fields.

### N6. Picking a contact on a restored phone duplicates `Person`
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`
* **Affected Scope:** Line 1289
* **Problem:** `PersonContactLink` is local, so it is missing on a restored phone. The picker also needs a host view controller.
* **Fix:** Offer to match an existing person by name, use `CNContactFormatter` for the display name, and present the picker from a host view controller.

### N7. The simulator name may not exist
* **Reviewer Lens:** `egm-implementation-readiness`
* **Affected Scope:** Line 1441
* **Problem:** "iPhone 17" may not exist as a simulator for iOS 27.
* **Fix:** Pin the OS and device in the destination.

### N8. Entitlement and manifest details are missing
* **Reviewer Lens:** all three
* **Affected Scope:** Lines 881, 885, 904
* **Problem:**
  * The `aps-environment` value is not given.
  * "Read only" for HealthKit comes from the `requestAuthorization` call, not from the entitlement.
  * The required-reason codes are not named.
  * `.v27` needs a matching `swift-tools-version`.
* **Fix:**
  * Give `aps-environment` per configuration.
  * Name the codes (C617.1 for file timestamps, CA92.1 for `UserDefaults`).
  * State the tools version.

### N9. "Delete everything" is incomplete
* **Reviewer Lens:** `egm-implementation-readiness`
* **Affected Scope:** Line 998
* **Problem:** The scope does not cover the buffer file, `UserDefaults`, pending notifications or the Keychain device ID.
* **Fix:** List each item and say whether it is deleted or kept.

### N10. Address fields are deferred without a deadline
* **Reviewer Lens:** `egm-implementation-readiness`
* **Affected Scope:** Line 1124
* **Problem:** The field names wait on phase 1 with no update step, and the plan does not say which map item to use when several are returned.
* **Fix:** Update the design doc with the exact `MKMapItem` properties before phase 4, and use the first item returned.

### N11. People, Status and Import have no navigation entry points
* **Reviewer Lens:** `egm-implementation-readiness`, `egm-codebase-details`
* **Affected Scope:** Line 858
* **Problem:** The four tabs leave no route to these screens.
* **Fix:** State where each screen is reached from.

### N12. How the Xcode project is created is unstated
* **Reviewer Lens:** `egm-codebase-details`
* **Affected Scope:** Line 807
* **Problem:** No third-party project generators are allowed, but the plan does not say how the project is made.
* **Fix:** Say it is created from the Xcode template.

### N13. Time zone rescheduling for the recap may be unnecessary
* **Reviewer Lens:** `egm-codebase-details`
* **Affected Scope:** Lines 1186, 1213
* **Problem:** A calendar trigger with no time zone already follows the device's time zone (verify).
* **Fix:** Drop the rescheduling if confirmed. Use the ISO 8601 calendar for the Monday start of the week.

### N14. Some wording is vague
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Lines 784, 889, 999, 1083, 1109, 1136, 1151, 1266, 1271, 1294, 1384
* **Problem and fix:**
  * 784: "fixed" can mean repaired. Write "decided".
  * 889: "when Google moves the menu" is informal. Write "when Google changes the export steps".
  * 999: "bypassing sync" should be "without adding pending changes".
  * 1083: "Respects fixed boundaries" should be "does not move, merge across or drop fixed boundaries".
  * 1109: "native first, then imported, newest first" is ambiguous. Write "native before imported; newest first within each group".
  * 1136: "start and end at the same place" should be "within 500 m", as in line 364.
  * 1151: "anything that overlaps" should be "visits and legs whose time range overlaps native data".
  * 1266: "measured how" should be "the `distanceMethod` label".
  * 1271: Write "`MapPolyline` with `contourStyle: .geodesic`" in a full sentence.
  * 1294: "removes their tags" should be "marks the `VisitPerson`/`PlacePerson` rows deleted".
  * 1384: "is handled" gives no expected result. State it.

### N15. "Onboarding polish" is vague
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Line 801
* **Problem:** No phase creates the basic `OnboardingFlow`, even though phase 0 needs the permission prompts.
* **Fix:** List the phase 9 deliverables and give the phase that creates `OnboardingFlow`.

### N16. `Spikes.md` leaves out two results
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Lines 825-832
* **Problem:** The business-name result and the chosen sampling policy are missing.
* **Fix:** Add both.

### N17. Some names and lists are not spelled out
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Lines 921, 952
* **Problem:** The "auto-detectable" property has no name, and the plan does not say which models get the `externalID` and `googlePlaceID` indexes.
* **Fix:** Name the property (for example `isAutoDetected`) and list its true cases. Name the indexed models.

### N18. Rate limiter details are missing
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Lines 1116, 1121
* **Problem:** No backoff factor is given, and the `.throttled` mapping is described only for the geocoder.
* **Fix:** Give the backoff factor (for example doubling), and say whether the place-name and route providers also map `.throttled`.

### N19. HealthKit does not reveal read denial
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Line 1131
* **Problem:** A denied read looks the same as no data, so "returns `nil` when access is denied" cannot be implemented as a separate case.
* **Fix:** Write "Returns `nil` when the query returns no samples."

### N20. Keychain survival across a reinstall is not documented
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Line 1021
* **Problem:** Apple does not document that Keychain items survive a reinstall; it is observed behaviour.
* **Fix:** Write "normally survives", and add a reinstall check to `DeviceTests.md`.

### N21. Day assignment disagrees with its test
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Line 1178 vs 1426
* **Problem:** Line 1178 assigns each item to one day, but the test counts a midnight-crossing visit toward more than one day.
* **Fix:** State the split rule.

### N22. The diagnostics coordinate toggle has no location
* **Reviewer Lens:** `egm-style`
* **Affected Scope:** Line 1236
* **Problem:** The plan does not say where the user turns on coordinates in the diagnostics export.
* **Fix:** Name where the toggle lives, for example in `DiagnosticsView`.
