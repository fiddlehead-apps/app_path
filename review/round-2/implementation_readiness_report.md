# Goldfish Review Report: Stage 9, Implementation Readiness Test (round 2)

**Target:** `/Users/christophschneider/Documents/Code/app_path/docs/designs/sola_path.md`, revision 2, lines 956-1200 (Detailed Implementation Plan and Verification Plan). Reviewers also read the Technical Plan sections these lines point to (lines 258-764).

## Reviewer Status

| Reviewer | Status | Raw result (Blocker / Major / Nit) |
| --- | --- | --- |
| `egm-implementation-readiness` | completed | 1 / 16 / 14 |
| `egm-codebase-details` | completed | 2 / 17 / 14 |
| `egm-style` | completed | 0 / 10 / 17 |

After merging duplicates: **3 Blockers, 30 Majors, 39 Nits.**

Line numbers refer to revision 2. "(verify)" marks claims that depend on Apple behaviour the reviewers could not confirm.

## Verdict

**Not ready.** The round-1 Blockers are fixed: the module graph, `SchemaV1` completeness and pre-unlock handling. The pointer-style file entries mostly work. What remains:
- Two defects that cause silent data loss or permanent bad data: the live window overwrites restored and imported rows, and the job queue permanently fails geocodes after a few minutes offline.
- One build failure: the package has no library products.
- Missing decisions an implementer would otherwise have to make. These cover cross-module APIs, the `StoreWriter` API, permanent synced-ID and CloudKit field formats, the sync enable sequence, how notification candidates are chosen, visit detection, the phase-to-file mapping, and measurable gates.

None of these needs a new architecture. Most fixes are short additions to the referenced Technical Plan sections, plus a Phase column in the file tables.

---

## Blockers

### B1. The live window deletes or duplicates restored and imported rows
* **Reviewer:** `implementation-readiness`
* **Location:** lines 1064, 1066, 1114, 1165; Technical Plan lines 408, 423-430, 649, 669.
* **Problem:** Every pass rebuilds the last 48 hours, and the builder returns "IDs to delete" for existing unpinned rows it doesn't reproduce. The `TimelineInput` snapshot (line 1064) has no `source` field, and nothing says whether a row is supported by raw data on this phone. The consequences:
  - After a restore (CUJ 8), the new phone has no raw data for downloaded rows from the last 48 hours. Its first pass deletes or replaces them, and those deletions sync to iCloud.
  - An import that covers the last 48 hours gets deleted, or ends up with overlapping native rows beside it.
  - On first launch, a `noData` gap covers the time before install.

  Line 649 protects restored history only in rebuild mode, not in the live window.
* **Fix:**
  - Add `source` and a "covered by local raw data" flag to the existing-row snapshot.
  - Rule: the builder never deletes or reuses imported rows, or rows outside local raw coverage. It treats them like pinned occupied time.
  - Clamp the window start to the earliest local raw event.
  - Add `IdentityTests` cases for restored rows and imported rows inside the window.

### B2. The package declares no library products, so the app can't link any module
* **Reviewer:** `codebase-details`
* **Location:** line 1016 (`Package.swift`), line 989 ("Links the local package").
* **Problem:** Line 1016 lists only the `path-replay` executable product. Xcode links package products, not bare targets, so the app target can't import `SolaPathUI`, `Capture`, `Sync`, `Import`, `Pipeline` and the rest. The phase 0 build fails. Choosing how to group the products (one umbrella library or one per module) is left to the implementer.
* **Fix:** Declare the library product or products in line 1016. One option: `.library(name: "SolaPathKit", targets: [...])` containing every module the app imports, with no product for `TestSupport`. Line 989 should say which products the app links.

### B3. Geocode jobs fail permanently after about 8.5 minutes offline
* **Reviewer:** `codebase-details`
* **Location:** line 1077 (`JobQueue`), line 1115 (`requiresNetworkConnectivity = false`), line 995 (device test "airplane mode abroad"); rules at lines 448-449.
* **Problem:** A failed job retries with a delay that doubles from 2 seconds, up to 8 attempts. That is about 510 seconds in total. The job then becomes `failedPermanently`, and nothing ever revisits it. The plan doesn't say whether `.network` or `.throttled` errors count as attempts, and the processing task may run with no network at all. One flight, or one night of import backlog without network, leaves places named "Unnamed place" for good. That breaks the naming goal (line 81) and fails the plan's own device test.
* **Fix:**
  - `.network` and `.throttled` don't count as attempts.
  - The queue pauses while offline. `NWPathMonitor`, a system API, can drive the pause, so no new dependency is needed.
  - Either set `requiresNetworkConnectivity = true` for passes that geocode, or skip network jobs while offline.
  - Add a test to file 98 (line 1166).

---

## Majors

### Cross-module APIs and write paths

#### M1. The service protocols have no signatures
* **Reviewers:** `implementation-readiness`, `codebase-details`, `style`
* **Location:** line 1027; Wiring table at lines 345-354; also line 1026.
* **Problem:** The provider protocols have full signatures (line 1026), but the service protocols are only named:
  - `RecorderRoleProviding`
  - `PipelineTriggering`
  - `PipelineStage`
  - `ImportControlling`
  - `BackupControlling`
  - `PermissionRequesting`
  - `StatusProviding`
  - `DiagnosticsProviding`
  - `ProtectedDataSignal`

  Their value types have no cases or fields. `RunReason` shows only `.locationEvent` and `.userRefresh`. `ImportProgress`, `ImportReport`, `PermissionKind`, `PermissionState`, `RecordingStatus`, `BackupState` and `BackupChoice` have no shape at all. Some contracts need more than one member:
  - Capture needs a change stream for `RecorderRoleProviding`, not only a Bool, so that it can stop monitoring when the role is lost.
  - `PipelineStage` needs inputs (budget, cancellation) and a result for `WakeLog`.
  - `BackupState` must carry the Settings messages and the upload progress.

  In line 1026, `POIResult` and `Clock` have no shape. `GeocodeResult` can be read as either a struct or an enum.
* **Fix:** Write the Swift signatures in file 24, including async and throwing members and `AsyncStream` members. List every enum case and every struct field. Give `POIResult` its fields, and state the shape of `GeocodeResult`.

#### M2. The `StoreWriter` API is incomplete, and no path for raw writes is named
* **Reviewers:** `implementation-readiness`, `codebase-details`, `style`
* **Location:** line 1036; also lines 305, 369, 565-576, 725-727.
* **Problem:** `StoreWriter` is "the only write path", yet these writes have no method:
  - change a visit's times or place
  - create a `Person` and its `PersonContactLink`, rename a person, unmark a friend place
  - write imported visits and legs
  - create places and `GeocodeJob`s (`PlaceMatcher`)
  - update job state, geocode results and distances
  - write `NotificationLog`, `WakeLog`, `MetricDay` and `PipelineState` watermarks
  - "delete everything"

  Raw appends and the buffer drain (Capture, from phase 0) have no named writer. The diagram says all writes go through `StoreWriter`, but its entry covers computed rows only.
* **Fix:** List every `StoreWriter` method with its signature and the rows it touches. Either add `appendRaw...` methods or name a separate raw-writer actor. Extend test 90 to cover the new methods.

#### M3. No file-to-phase mapping, and phases depend on later phases
* **Reviewers:** `implementation-readiness`, `codebase-details`
* **Location:** lines 964-981 and the file tables at lines 983-1171.
* **Problem:**
  - Phase 0 appends raw rows, but `StoreWriter`, `AppSettings` and `capture-config.json` arrive in phase 2. `StoreContainer`, `TripSampler` and the Diagnostics policy picker are needed in phase 0 but aren't named in it.
  - The phase 1 geocoder probe needs `MapKitProviders` and `RateLimiter`, which arrive in phase 4.
  - `Package.swift` declares every target from phase 0, but the plan doesn't say which placeholder files make the package build.
  - The phase 0 onboarding can't request Health or notification permission. Nothing says how the author is prompted when those arrive in phases 4 and 7.
  - Test files aren't mapped to phase gates.
* **Fix:** Add a Phase column to every file table. Name the placeholder files that phase 0 creates. Move `StoreContainer`, the capture-config part of `AppSettings`, the raw-append API and the MapKit probe dependencies into their earliest phase.

#### M4. Paths aren't repo-relative, and the file list is incomplete
* **Reviewers:** `implementation-readiness`, `style`, `codebase-details`
* **Location:** line 958 versus lines 1019-1171; also lines 997, 1012/1018, 1107, 1122-1125, 1144, 1168.
* **Problem:**
  - Line 958 says paths are relative to the repo root, but entries 19-103 (`Sources/...`, `Tests/...`) are relative to `SolaPathKit/`. The flat headings hide the nesting, so the list can't serve as a write allowlist.
  - No file loads the notification planner's inputs and calls `NotificationScheduler` during a pass, so a notification stage adapter is missing.
  - The `SolaKit` views contain user-facing text, but `SolaKit` has no `Localizable.xcstrings`.
  - `Package.swift` declares no `resources:` for the two strings catalogs or for `Tests/ImportTests/Fixtures`.
  - `Fixtures/Replay/*.json` is a glob over hand-written files. The standard allows globs only for generated output.
* **Fix:**
  - Prefix the package paths with `SolaPathKit/`.
  - Add `SolaPathKit/Sources/Pipeline/NotificationStage.swift` and `SolaPathKit/Sources/SolaKit/Resources/Localizable.xcstrings`.
  - Declare `.process("Resources")` and `.copy("Fixtures")`.
  - Name the replay fixture files.

#### M5. The fake sync engine breaks the module dependency rules
* **Reviewer:** `codebase-details`
* **Location:** line 1150; also lines 335, 338, 1046, 1178.
* **Problem:** `TestSupport` may depend only on `Domain`, but it is to hold a fake `SyncEngineProtocol`, and that protocol lives in `Sync`. The explicit-import check fails. Letting `TestSupport` depend on `Sync` instead would pull `Sync` into `PathReplay`.
* **Fix:** Move the fake to `Tests/SyncTests/FakeSyncEngine.swift`, and remove it from file 87 and line 335.

#### M6. `changes: AsyncStream<StoreChange>` isn't a broadcast stream
* **Reviewer:** `codebase-details`
* **Location:** line 1036, line 1132; also lines 581, 605.
* **Problem:** An `AsyncStream` delivers each element to only one consumer. Several view models plus `SyncController` would each miss changes.
* **Fix:** Use `func changes() -> AsyncStream<StoreChange>`, which creates a new continuation per subscriber and removes it on termination. Add a test with two subscribers.

### Data, edits and behaviour rules

#### M7. User edits have undefined side effects, and an edit doesn't trigger a pass
* **Reviewer:** `implementation-readiness`
* **Location:** lines 1005, 1036, 1114, 1134; Technical Plan lines 423-424, 452-453, 570.
* **Problem:**
  - A merged or retimed visit overlaps the legs and gaps around it. Outside the 48-hour window nothing ever recomputes them, because rebuild skips pinned days.
  - The plan doesn't say whether the merged-away visit's `VisitPerson` rows are removed.
  - After `relabelLeg` or marking a friend place, nothing calls `requestRun`. CUJ 3 ("distance is recalculated") and CUJ 5 then wait for the next wake.
* **Fix:**
  - `StoreWriter` marks the covered legs and gaps as removed in the same save.
  - State what happens to the old tag rows.
  - Add `RunReason.userEdit`, and call `requestRun` after local-origin user actions.

#### M8. Setting Home has no owner and conflicts with "only `PlaceMatcher` creates places"
* **Reviewers:** `implementation-readiness`, `codebase-details`
* **Location:** lines 1131, 1137; Technical Plan lines 172, 441, 571, 680-681.
* **Problem:** Onboarding sets Home before any visit or place exists, so no `Place` exists to mark as home. "I'm at home now" needs a one-off location fix, and `SolaPathUI` can't import `Capture`. Until Home is set, every city notification is skipped, so the CUJ 6 gate depends on this.
* **Fix:**
  - Add `StoreWriter.setHome(at: Coordinate)`, which creates the `Place`, its `PlaceEdit` and a `GeocodeJob`. Change line 441 to match.
  - Add a current-location call to a Domain protocol, either `PermissionRequesting` or a new `CurrentLocationProviding`, implemented by Capture.

#### M9. Google import: a missing schema field, and no mechanism for the Home/Work suggestion
* **Reviewers:** `implementation-readiness`, `codebase-details`
* **Location:** lines 1089, 1091, 1166-1167; Technical Plan lines 443, 524, 660, 668, 671.
* **Problem:**
  - Line 668 sets `googlePlaceID` on imported visits, but `Visit` (line 524) has no such field. This is a synced schema that freezes at milestone A.
  - Nothing stores the `frequentPlaces` HOME and WORK labels until the pipeline pass that creates the places.
  - No file or screen shows the suggestion. CUJ 4 is the phase 6 gate.
* **Fix:**
  - Add `googlePlaceID: String?` to `Visit` and state whether it syncs.
  - Store the labelled place IDs, for example on `ImportJob`.
  - Specify where the suggestion appears (for example through `ImportReport`) and which `StoreWriter` call accepts it.

#### M10. The notification planner's candidate set is undefined
* **Reviewer:** `implementation-readiness`
* **Location:** lines 1104, 1169; Technical Plan lines 556, 677, 684, 689.
* **Problem:** Line 1104 feeds the planner "changed visits". Line 677 says "native visits of at least 10 minutes", with no lookback. Each reading fails:
  - With "changed visits", the 6-hour retry never fires, because finishing a geocode doesn't change the visit.
  - With no lookback, a restore (whose `NotificationLog` is local-only, so empty) sends notifications for past visits. Marking a friend place does the same for every earlier visit there.
* **Fix:** Define the set exactly, for example: native visits that started within the last 6 hours or are still ongoing, minus those already logged, excluding restored rows. Add tests for the restore case and the friend-place case.

#### M11. The city-stay rule is ambiguous
* **Reviewer:** `implementation-readiness`
* **Location:** lines 1105, 1169; Technical Plan lines 38, 685-686.
* **Problem:** "More than 12 hours outside the city" can mean the wall-clock time between visits in the city, or the time spent in visits in another known city. Visits with no city aren't covered. The "Welcome back, N times" count depends on this.
* **Fix:** Choose one definition, and say that visits with no city are ignored. Add boundary cases (exactly 12 hours) to test 101.

#### M12. The sync enable sequence, the recorder claim and the metadata reset are under-specified
* **Reviewers:** `implementation-readiness`, `codebase-details`
* **Location:** lines 1047-1049, 1161; Technical Plan lines 613-645.
* **Problem:**
  - When a new phone downloads the zone, it fetches `RecorderClaim.current`, which still holds the old device ID. By line 618 that triggers role loss on the new phone. No ordering rule prevents it.
  - "iCloud copy exists" needs a direct `CKDatabase` call, which `SyncEngineProtocol` doesn't cover.
  - "Data on this phone: none" is undefined. A new phone has always recorded something since onboarding, so CUJ 8 would always land in the "ask" case.
  - `RecorderClaim` isn't a SwiftData model, and its name breaks the `<Type>.<uuid>` rule, yet `RecordMapping` covers only synced models.
  - Disabling backup, switching account or losing the zone keeps `SyncEngineState`, `ckSystemFields` and pending rows. Re-enabling then starts with stale tokens.
* **Fix:**
  - Specify the enable sequence step by step: check whether the zone exists, decide the case, write the claim, then fetch or send. Ignore claims fetched while taking the role.
  - Define both "exists" checks. Suggested for "data on this phone": no computed rows.
  - Add an explicit `RecorderClaim` mapping and send path.
  - Add a "reset sync metadata" step for disable, account switch and zone loss. Extend test 93.

#### M13. CloudKit field types for Date, Int, Bool and Double aren't given, and they become permanent
* **Reviewer:** `codebase-details`
* **Location:** line 1048; Technical Plan lines 600, 916-921.
* **Problem:** Line 600 covers only UUID, enums and Data. CloudKit may store dates at millisecond precision (verify). If so, `syncHash` changes after a restore, and the round-trip test in file 94 fails.
* **Fix:** Add a mapping table: Date to Date/Time, Int to Int64, Bool to Int64 (0 or 1), Double to Double, and nil optionals left out. Round dates to milliseconds before hashing.

#### M14. The UUIDv5 namespace and name formats aren't specified
* **Reviewers:** `implementation-readiness`, `codebase-details`
* **Location:** lines 1022, 1157; Technical Plan lines 429, 526, 543-544.
* **Problem:** The `Gap`, `VisitPerson` and `PlacePerson` IDs become permanent CloudKit record names. The namespace UUID isn't given. The name strings aren't defined either: date format, UUID letter case and separator. The Mac app in v1.1 must reproduce these IDs exactly.
* **Fix:** Write the namespace UUID literal into the plan. Give each exact name string, for example `"gap|<epoch seconds>|<reasonRaw>"` and `"<visitID>|<personID>"`, and state the letter case. Add a fixed-vector test to file 89.

### Pipeline, capture and timeline

#### M15. The wake-pass budget isn't shared between stages
* **Reviewer:** `implementation-readiness`
* **Location:** lines 1077, 1113; Technical Plan lines 447-454, 907.
* **Problem:** Line 1077 cites a "time budget" in "Job queue", but that section doesn't define one. At 1 geocode per second, the job queue can use the whole 10-second wake budget, and then notifications and the sync hand-off never run. Processing passes also have gaps:
  - Where rebuild and retention go in the stage order isn't stated.
  - "Run until cancelled" doesn't say whether a pass ends when no work is left.
* **Fix:** Reserve time for the later stages, for example "the job queue stops when less than 2 seconds of the budget remain". Give the full stage order for processing passes, and say that a pass ends when the queue and the rebuild are empty.

#### M16. Nothing keeps the app awake for the pipeline pass after a wake
* **Reviewer:** `codebase-details`
* **Location:** lines 1055, 1113; Technical Plan line 368.
* **Problem:** Only Capture's own work runs inside `beginBackgroundTask`. Once Capture ends that, iOS can suspend the app in the middle of the pass, possibly during a SwiftData save. `Pipeline` can't call `UIApplication`.
* **Fix:** Add a `BackgroundExecution` protocol to Domain, implemented by the app target and held by `PipelineRunner` for each wake pass. Alternatively, Capture keeps its assertion until the pass it triggered finishes.

#### M17. The visit detection rules are incomplete
* **Reviewer:** `implementation-readiness`
* **Location:** lines 1067-1069, 1096; Technical Plan lines 413-421.
* **Problem:** These rules decide the phase 3 gate, but several are missing:
  - How the open arrival `CLVisit` is paired with the later complete one.
  - How a visit found from point clusters merges with a visit-event visit for the same stay.
  - How a visit's centre is chosen.
  - The motion refinement rule: which transition counts, and within what time window.
  - Whether a `locationMissing` gap and motion-derived legs over the same interval both appear.
* **Fix:**
  - Pair events by matching arrival time within N seconds.
  - Drop cluster visits that overlap an event visit.
  - Use the nearest stationary start or end within 10 minutes of the event.
  - Gaps exclude legs.
  - Put the constants in `TimelineConfig`.

#### M18. Pinned rows are handled last, but the rules need them during detection
* **Reviewer:** `codebase-details`
* **Location:** lines 1066-1070; Technical Plan lines 423-425.
* **Problem:** Step 5 must stop steps 1-4 from merging across, splitting or recreating pinned rows. The file split puts pinned handling in `IdentityMatcher`, which runs after detection.
* **Fix:** Cut pinned intervals, including removed ones, out of the input before step 1, and run steps 1-4 only in the unpinned intervals. Alternatively, add a first helper for pinned rows and update "four helpers".

#### M19. Rebuild and window tests are in the wrong module, and `TimelineStage` has no tests
* **Reviewers:** `codebase-details`, `implementation-readiness`
* **Location:** lines 1114, 1165, 1171; Technical Plan lines 408, 433-437.
* **Problem:** These are `TimelineStage` (Pipeline) logic:
  - skipping days during rebuild
  - the `rebuildOldestFinishedDay` watermark
  - extending the window back for a long visit
  - creating `DistanceJob`s

  The pure `TimelineTests` can't import Pipeline, and `PipelineTests` doesn't cover these behaviours.
* **Fix:** Add `Tests/PipelineTests/TimelineStageTests.swift` as a new file entry, and move those cases into it.

#### M20. The motion copier's watermark and open intervals are undefined
* **Reviewers:** `implementation-readiness`, `codebase-details`
* **Location:** lines 1056, 1163; Technical Plan lines 315, 370-371, 559.
* **Problem:** The plan doesn't say:
  - whether the still-open activity's pedometer interval is queried now (partial) or later
  - what the watermark is set to
  - how re-copied activities are de-duplicated, given that `RawMotionActivity` has no natural key

  Whether `queryActivityStarting` returns the activity already in progress at the start bound is unconfirmed (verify). Double-counted intervals distort the pedometer distance fallback.
* **Fix:** Never move the watermark past the start of the last open activity, skip activities that start before the watermark, and write pedometer rows only for closed intervals. Put these expected results in test 95.

#### M21. The HealthKit provider can't tell "not available yet" from "no samples"
* **Reviewer:** `codebase-details`
* **Location:** lines 1026, 1080; Technical Plan lines 450, 472.
* **Problem:** The non-throwing `Double?` signature turns every HealthKit error into `nil`, including "database locked" (verify). The leg then stores a fallback distance as final. Apple Watch samples can also reach the phone late (verify), and no rule re-runs the job.
* **Fix:** Use `throws(HealthDistanceError)` with an `.unavailable` case that keeps the job pending. Add a settle delay as a starting value (run Health jobs no earlier than leg end plus N hours), or re-run the job once. Test both in file 98.

#### M22. Capture's platform boundary and test seams are undefined
* **Reviewer:** `codebase-details`
* **Location:** lines 1016, 1055-1058, 1163; Technical Plan line 356.
* **Problem:** The plan doesn't say whether the whole Capture module or only its API calls sit behind `#if os(iOS)`. If the whole module is guarded, `CaptureTests` won't run under `swift test`. The plan has no fakes for the location manager, motion activity or pedometer. CoreMotion history APIs may not exist on macOS (verify).
* **Fix:** Define `MotionHistorySource` and `PedometerSource` protocols, with the CoreMotion adapters behind `#if os(iOS)`, and keep the buffer and copier logic platform-neutral. Alternatively, state that `CaptureTests` run only through the test plan on the Simulator.

#### M23. The "authoritative" import check never sees iOS-only code
* **Reviewer:** `codebase-details`
* **Location:** line 1178; Technical Plan line 356.
* **Problem:** `swift build` on macOS skips everything inside `#if os(iOS)`: all of Capture, `BackgroundTasks.swift`, `ContactPicker` and the `UIApplication` code. Dependency violations in that code pass the check.
* **Fix:** Add an iOS-SDK package build with the same flag, for example `--triple arm64-apple-ios27.0 --sdk "$(xcrun --sdk iphoneos --show-sdk-path)"` (verify). Alternatively, state that iOS-only code gets no automated boundary check.

#### M24. The city key's "region" may be the country
* **Reviewer:** `codebase-details`
* **Location:** line 1082; Technical Plan lines 457-466, 969.
* **Problem:** In the iOS 26 `MKMapItem` address APIs, "region" may mean country rather than state (verify; also raised in round 1). If so, the key repeats the country, and "region stands in for city" folds every place without a city in a country into one city. Phase 1 only identifies the fields; the plan doesn't decide what to do if no subnational field exists.
* **Fix:** Decide the fallback key now for the case where no subnational field exists, for example `placemark.administrativeArea` if it is still available (verify), or `country|city`.

### Gates, measures and verification

#### M25. The `PathReplay` and phase-gate measures are undefined, and traces lack the data the gates need
* **Reviewers:** `implementation-readiness`, `codebase-details`, `style`
* **Location:** lines 971-972, 996, 1151, 1189, 1194-1195; Technical Plan lines 336, 760.
* **Problem:**
  - No rule says when a detected visit "matches" a diary stay.
  - The formulas for timing error, mode matches and distance error aren't given, and neither is the baseline file format.
  - Raw models are SwiftData classes in Store, which `PathReplay` can't import, and no Codable trace types are assigned to a module.
  - Traces hold no HealthKit data, so replay can't check the HealthKit-first "walking within 10%" gate.
  - No step turns the diary into `expected.json` files.
* **Fix:**
  - Define the match rule, for example `overlapRatio` ≥ 0.5, and each measure's formula and baseline fields.
  - Put Codable trace types in Domain or Timeline.
  - Either add per-leg Health totals to the raw-trace export, or say that walking accuracy is measured on the device.
  - Add a step that transcribes the diary into `Fixtures/Private/`.

#### M26. Gates aren't all pass/fail, and the phase 4 rule mixes two choices
* **Reviewer:** `style`
* **Location:** lines 962, 968-972, 977, 979; Technical Plan line 479.
* **Problem:**
  - Line 962 says a failed gate stops the plan. Yet lines 971 and 977 have built-in fallbacks.
  - Line 969 lists activities ("measured", "reviewed", "checked") rather than conditions. Lines 968 and 979 record results or perform actions ("cost recorded", "schema deployed").
  - In line 972, Apple routing is listed as a third sampling-policy option, but it is a distance method. "The goal" isn't named.
* **Fix:**
  - Reword line 962: "A gate passes, names a fallback and re-tests, or stops the plan."
  - Give line 969 a decision, for example whether business names stay on.
  - Move the schema deploy out of the Gate column.
  - Split line 972 into two rules. Policy: `none` if vehicle legs over 2 km meet 10%, otherwise `driving` if its battery cost is ≤ 3% and it meets the goal. Separately: add routing if the chosen policy still misses the goal.

#### M27. The success thresholds are imprecise: distance, battery cap and coverage
* **Reviewers:** `style`, `implementation-readiness`, `codebase-details`
* **Location:** lines 968, 972, 979, 1186-1187, 1193-1195; Goals lines 63, 71.
* **Problem:**
  - **Distance:** "within 10%" doesn't say whether it applies to every leg, a share of legs or the mean. Line 1195 drops "running". The pedometer check has no pass criterion.
  - **Battery:** the phase 0 and phase 8 gates drop the "no day above 5%" cap from Goals.
  - **Coverage:** "85%" doesn't say whether it applies per file, per module or in aggregate. The `llvm-cov` command is incomplete: no binary path, `-instr-profile` path or file filter. No mechanism makes the build fail below the threshold.
* **Fix:**
  - Distance: "every walking or running leg, and every vehicle leg over 2 km, within 10%", or the share you intend. The pedometer fallback must meet the same bar. Use the same wording in line 972.
  - Battery: add the 5% cap to both gates.
  - Coverage: state the unit and the full command (profile path from `swift test --show-codecov-path`), and say how failure is enforced.

#### M28. The device checklist can't pass before every TestFlight build
* **Reviewer:** `style`
* **Location:** lines 979, 995, 1190.
* **Problem:** Line 1190 requires the full checklist before each TestFlight build. Several items need Sync, which arrives in phase 8: iCloud sign-out, account switch, backup off and on, "keep which data", and handover.
* **Fix:** "The items that apply to the build's features pass before each TestFlight build; the full list is the phase 8 gate." Alternatively, tag each item with the phase in which it starts to apply.

#### M29. "Rules and constants aren't repeated here" isn't true
* **Reviewer:** `style`
* **Location:** line 958; also lines 1039, 1064, 1079, 1092, 1098, 1113, 1115.
* **Problem:**
  - Some constants are repeated: 365 days, 30 days, 50 m and 10 s.
  - Some rules exist only in this range: the background task parameters (line 1115), the day assignment for statistics (line 1098), the Google mode table (line 1092) and the timeline data contract (line 1064).

  A reader who trusts line 958 will look for these in the Technical Plan and not find them. Round 1 flagged this drift risk.
* **Fix:** In line 958, list the four rules defined only here. Remove the repeated constants, or mark each one "(from <section>)".

#### M30. The prerequisite is still open
* **Reviewer:** `implementation-readiness`
* **Location:** lines 958, 966; Technical Plan line 137.
* **Problem:** `<prefix>` feeds `Info.plist`, the entitlements and the CloudKit container (lines 598, 1006-1007). It is permanent, and phase 0 can't start until it is chosen.
* **Fix:** The author chooses it and writes it into the document before implementation. The container name follows from it (see Nit 29).

---

## Nits

| # | Location | Problem | Fix |
| --- | --- | --- | --- |
| 1 | 1022, 323 | Domain uses CryptoKit, but line 323 says "Foundation only". | Allow CryptoKit in line 323. |
| 2 | 407, 1064 | Line 407 cites "Data contracts", but no section has that name. | Point it to file 41, or label file 41 "Data contract". |
| 3 | 1038; 584-590 | No defaults for the `UserDefaults` keys or the `capture-config.json` schema. The app state after "delete everything" isn't given. | List the defaults, and say that the app returns to onboarding. |
| 4 | 1040; 753 | The JSON export's field encoding isn't given. | Use model field names, ISO 8601 dates and raw enum strings. |
| 5 | 1181 | The simulator name is a placeholder. | Name a device, or pick one with `xcrun simctl`. |
| 6 | 1184 | `swift format lint` exits 0 on warnings (verify). | Add `--strict`. |
| 7 | 1007 | One entitlements file can't hold two `aps-environment` values. | Use a build setting or two files, or rely on re-signing at export. Say which. |
| 8 | 975; 924 | When the schema freezes, and how phase 0-6 builds are installed, is unclear. | "Frozen at the milestone A release build after phase 6." |
| 9 | 1091; 668 | Values for imported legs aren't given (`path`, visit IDs, confidence). ISO 8601 with fractional seconds isn't addressed. | State them. |
| 10 | 1106; 695 | The recap trigger's `DateComponents`, the behaviour after Sunday 19:00 and the tap's week key aren't given. | Use the full date of this ISO week's Sunday at 19:00 with no time zone. Skip scheduling if that time has passed. Add a `userInfo` week key. |
| 11 | 1083; 479 | "Too few points" for routing is undefined. | State that choosing routing needs a design update first. |
| 12 | 1078; 448 | "Resets after 20 successes" doesn't say what it resets to. | The base rate of 1 per second, with the backoff restarting at 2 seconds. |
| 13 | 1104; 689 | A friend place can have several people. | Say which name the text uses. |
| 14 | 1079 | `canImport(MapKit)` is always true on iOS and macOS. | Drop the guard, or say what it protects. |
| 15 | 1026, 1150 | A Domain `Clock` shadows the standard library's `Clock` (verify). | Rename it, for example `TimeSource`. |
| 16 | 1004 | `CKSyncEngine` may handle its own pushes (verify). | State that `AppDelegate` forwards nothing. |
| 17 | 1140; 666 | A `.json`-only importer can never return a `.zip`, so the unzip message can't appear. | Allow `[.json, .zip]` and reject zips with the message. Mention security-scoped access. |
| 18 | 989, 1006 | Xcode templates generate `Info.plist` and may default to MainActor isolation (verify). | Set `INFOPLIST_FILE`, turn generation off, and state the isolation setting. |
| 19 | 1023 | Enum display names in Domain have no strings catalog. | Add one, or move display names to `SolaPathUI`. |
| 20 | 1056 | CoreMotion has no explicit permission request. | The first query triggers the prompt. Read status with `authorizationStatus()`. |
| 21 | 1049 | The Keychain may not work under `swift test` on macOS (verify). | Put the Keychain behind a protocol. |
| 22 | 1116; 732 | `AppTransaction` may contact the App Store (verify), and that host isn't in the network list. | Add it to lines 738-743, or use another way to detect TestFlight. |
| 23 | 1080 | Predicate options aren't given. | Name the `predicateForSamples` options. Consider `HKStatisticsQueryDescriptor`. |
| 24 | 1160 | How GPX 1.1 validation is done isn't given. | A bundled XSD with `XMLDocument`, or structural checks. |
| 25 | 1155-1171 | No tests for `StoreContainer`, `AppSettings`, `TripSampler` (3-minute stop), `NotificationScheduler` or the `ContactPicker` reuse rule. | Add the test cases or test files. |
| 26 | 958, 983 | "(Create)" and "Create/Modify" are template leftovers, and the prefix sentence repeats line 966. | Rename the heading "Files to create" and drop the duplicates. |
| 27 | 966 | The container name follows from the prefix, so it isn't a separate choice. | "Choose `<prefix>`; the container is `iCloud.<prefix>.solapath`." |
| 28 | 976, 978 | Milestones B and C have no description. | Add the descriptions from line 280. |
| 29 | 968-973 | Vague phase terms: "basic `OnboardingFlow`", "settings, export, delete", "export tests", "editing" screens. | Use file and screen names. |
| 30 | 971, 1194 | One metric has three wordings ("found" / "detected", "start and end" / "both ends"). | Use the Goals wording everywhere. |
| 31 | 977 | "Under 1 second" has no device or data conditions. | "On the author's iPhone with the imported history." |
| 32 | 993 | "Spikes.md" conflicts with the round-1 rule of one term ("test"). | Rename it, or define "spike" once. |
| 33 | 995 | "Airplane mode abroad" doesn't say what it tests. | State the expected result. |
| 34 | 1010 | `SolaPath.xctestplan` sits at the repo root but is listed under the app target. | Move it to "Project, documentation and configuration". |
| 35 | 1004, 1025, 1035, 1055, 1113 | Cited section names don't match the headings ("Capture", "Effective values", "the diagram"). | Cite the exact headings. |
| 36 | 1067-1070, 1076, 1081-1082 | Entries give only a section name or step number. Step 7 (stamping) sits in `IdentityMatcher`. | Add a verb phrase, and assign stamping to `TimelineBuilder`. |
| 37 | 1036, 1047, 1049, 1098, 1104, 1106 | Vague phrases: "skipping unchanged `syncHash`", "three-case enable", "handles", "the log", "import naming pending". Line 1098 drops "own time zone" for legs. | Use precise wording and one term per concept. |
| 38 | 1092, 1165, 1167 | "Upper-cased lookup", "the right days", "the right message". | Say what is upper-cased, which days are skipped, and which message key is used. |
| 39 | 1193 | The MetricKit sentence doesn't say what decision the data supports. | "Kept for diagnosis; doesn't decide pass/fail." |
