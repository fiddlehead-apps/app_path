# Goldfish Review Report: Stage 9, Implementation Readiness Test (round 3)

**Target:** `/Users/christophschneider/git/app_path/docs/designs/sola_path.md`, revision 3, lines 888 to end (Detailed Implementation Plan and Verification Plan). Reviewers read lines 1-887 for the rules the plan points to. Line numbers are revision 3 lines. "Referenced" lists lines outside 888-end that a finding depends on.

## Reviewer Status

| Reviewer | Status | Raw result (Blocker / Major / Nit) |
| --- | --- | --- |
| `egm-implementation-readiness` (instance A) | completed | 2 / 22 / 15 |
| `egm-implementation-readiness` (instance B) | completed | 2 / 20 / 20 |
| `egm-codebase-details` | completed | 2 / 14 / 11 |
| `egm-style` | completed | 1 / 17 / 13 |

After merging duplicates: **2 Blockers, 25 Majors, 27 Nits.**

"(verify)" marks Apple or toolchain behaviour that no reviewer could confirm. The synthesizer checked every Blocker against the document text and against the files already in the repo.

## Verdict

**Not ready for parallel implementation.** Revision 3 cleanly fixes round-2 Blockers B2 (library product) and B3 (offline geocode jobs), and most of B1 (live window). The five author decisions (no Sync, no delete, no automatic rebuild, bundle ID, battery metric) are applied consistently in lines 888-end. No stale references remain there; the two left over are at lines 330 and 332 (Nit 2).

The main problem is new. Implementation has already started, and the code is now ahead of the plan:
- `SolaPathKit/Package.swift`, six Domain files, `Config/*` and `docs/STATUS.md` exist.
- They settle contracts the plan leaves open, and in several places they contradict it.
- A second implementer reading only the plan would code against names that don't exist (`Clock`, `init(raw:)`, `PedometerProvider`, `UUID.v5`).

The second problem is phase 0, the phase being coded now:
- It depends on files that arrive in phases 2 and 4.
- The plan's own schema rule would wipe the 14-day recording that the later gates are measured against.

Most other findings are rules still missing from the Technical Plan. Each fix is a short addition; none needs a new architecture.

---

## Prioritized Findings

### 🔴 Blockers

#### 🔴 B1. The plan and the code already in the repo disagree, and nothing says which one is the contract
* **Reviewer lens:** `codebase-details`, `implementation-readiness` (A and B)
* **Lines:** 914, 936 (file 17), 921-923 (files 2-4), 943-948 (files 19-24), 951 (file 27), 960 (file 36)
* **Problem:** Line 914 says every file is new. These already exist:
  - `Config/Config.xcconfig`, `Config/SolaPath-Info.plist` and `Config/SolaPath.entitlements`
  - `docs/STATUS.md`
  - `SolaPathKit/Package.swift`
  - `Sources/Domain/{Identifiers,Enums,Values,Providers,ServiceProtocols,Contracts}.swift`
  - placeholder files for every other target

  In the plan, the cross-module contracts are names without signatures: files 23 and 24, "with their value types". Revision 2 at least gave the provider signatures. The code fills that gap, but differently from the plan:

  | Plan says | Code has |
  | --- | --- |
  | File 19: tools version 6.2 | `swift-tools-version: 6.4`. 6.2 probably doesn't define `.iOS(.v27)` (verify) |
  | File 20: `UUID.v5(namespace:name:)` | `StableID.v5(_:namespace:)` plus `gap`, `imported`, `visitPerson`, `placePerson`. These fix the permanent name strings `gap\|<epoch s>\|<reason>`, `import\|<kind>\|<start s>\|<end s>`, `visit-person\|<UUID>\|<UUID>` and `place-person\|<UUID>\|<UUID>`, with upper-case `uuidString` and times rounded to whole seconds. The plan records none of this. |
  | File 21: `init(raw:)`, `.unknown` "where present" | `StoredEnum.init(stored:)` with a `fallback` for every enum (see Major 5). Also has `NotificationKind` and `HealthDistanceKind`, which the Data model's enum table doesn't list. |
  | File 23: `Clock`, `PedometerProvider` | `TimeSource` (renamed to avoid `Swift.Clock`), a new `NetworkStatus`, and no `PedometerProvider` |
  | File 24: `DiagnosticsProviding` | Not in the code. `RunReason` has 9 cases (no `userEdit`). `requestRun` during a pass causes "exactly one follow-up pass". `StageContext` carries a shared `deadline`. |
  | No entry | `Contracts.swift`: `RawTrace` (the trace format), `TimelineInput`/`TimelineOutput`, `ImportedVisit`/`ImportedLeg`, `FrequentPlaceHint`, the read-side `*Item` types, `StoreChange` |
  | Files 3, 42: task IDs from `$(BUNDLE_ID_PREFIX)` | Info.plist adds a `SolaBackgroundTaskPrefix` key, which answers how package code finds the IDs. The plan doesn't mention it. |

  Neither plan nor code defines the `StoreWriter` API, `CaptureEvent`, or how `changes` reaches more than one subscriber. Those are covered in Major 1.
* **Fix:**
  - State in line 914 that the files under `SolaPathKit/Sources/Domain/` are the contract of record and that the plan points to them. Mark files 2, 3, 4, 17 and 19-24 as **Modify** (or "exists").
  - Add `Contracts.swift` as a file entry.
  - Make one pass to reconcile plan and code:
    1. tools version 6.4
    2. `StableID` with all four name formats, copied into file 20 so they can't drift
    3. `StoredEnum` with each enum's fallback
    4. `TimeSource` instead of `Clock`
    5. Either add `PedometerProvider` to the code or delete it from file 23. Say whether it is Capture's CoreMotion seam or the reader of stored pedometer rows (line 466).
    6. Either add `DiagnosticsProviding` to the code or remove it from file 24.
    7. Add `NotificationKind` and `HealthDistanceKind` to the enum table.
  - Add a fixed-vector test for each `StableID` format.

#### 🔴 B2. Phase 0 depends on later phases, and the plan's schema rule wipes the recording that the later gates need
* **Reviewer lens:** `implementation-readiness` (A and B), `codebase-details`
* **Lines:** 896-910 (no Phase column), 899, 900, 901, 949-953 (files 25-29), 961-962. Referenced: 102, 304, 669, 672, 854, 883.
* **Problem:**
  - Phase 0 (line 899) appends raw rows, writes `WakeLog` and the `PipelineState` watermarks, and reads `capture-config.json`. Phase 2 (line 901) is where `SchemaV1` is "completed" and where `StoreWriter`, "the only write path" (951), and `AppSettings`, the owner of `capture-config.json` (953), arrive. `StoreContainer` (950) has no phase at all.
  - The `capture-config.json` fields, defaults and missing-file behaviour are never given.
  - The phase 1 geocoder probe (900) needs `MapKitProviders`, `RateLimiter` and `CityKey` (961-962), which arrive in phase 4.
  - Phase 0 onboarding can't ask for Health (phase 4) or Notifications (phase 7). Nothing says how the author, already past `onboardingCompleted`, gets asked later.
  - The data-loss chain, all from the document's own text:
    1. Phase 0 records the 14 days of traces that the phase 1, 3 and 4 gates use.
    2. Phase 2 then changes the schema.
    3. A schema-changing build exports and wipes the store (line 854).
    4. The export leaves out raw data (line 102), and nothing can import a Sola Path export (line 883).
    5. The rescue path, the raw-trace export, sits in Diagnostics, which may be hidden in the phase 0 build (Major 25).
* **Fix:**
  - Add a Phase column to every file table.
  - Put the whole `SchemaV1` in phase 0. Lines 502-551 already define every field, so this costs nothing.
  - Move these into phase 0:
    - `StoreContainer`
    - the raw-append, `logWake` and `setState` methods of `StoreWriter`
    - the `capture-config.json` part of `AppSettings`, with its schema, for example `{"recordingPaused": false, "samplingPolicy": "none"}`, its defaults, and the rule for a missing or corrupt file
  - Move `MapKitProviders`, `RateLimiter` and `CityKey` into phase 1.
  - Replace line 854 for builds before the App Store release: "Schema changes are additive, through a lightweight `SchemaMigrationPlan` stage. The author's store is never wiped."
  - State how permissions added after onboarding are requested: on first use from the feature's screen, with a row on the Status screen.
  - State that the phone stays on one build for the 14-day recorder test, or that installing a probe build doesn't reset the battery measurement.

### 🟡 Majors

#### 🟡 M1. The `StoreWriter` API has no methods, it isn't the only write path, and `changes` reaches one subscriber
* **Lens:** all four
* **Lines:** 951 (file 27). Referenced: 304, 433, 555-572.
* **Problem:**
  - "every action in Corrections, jobs, state, logs" lists no methods.
  - The entry leaves out several writers:
    - raw appends from Capture
    - the buffer drain (959)
    - place creation by `PlaceMatcher`
    - retention deletes (954)
    - setting Home
    - creating a `Person` and its `PersonContactLink` from the contact picker, including whether picking the same contact again reuses the existing person
  - Edits have side effects nobody has decided:
    - Retiming a visit hides or clips legs but not gaps.
    - Moved tags may or may not leave `isRemoved` on the old `VisitPerson` rows.
    - Nothing calls `requestRun` after a correction, so the CUJ 3 distance recalculation waits for the next wake.
  - `changes: AsyncStream<StoreChange>` delivers each element to only one consumer.
* **Fix:**
  - List every method with the rows it touches, including:
    - `appendRaw(_:)`
    - `drainBuffer(_:)`
    - `createPlace(...)`
    - `setHome(at:)`
    - `person(forContact:displayName:) -> UUID` (find or create)
    - `deleteRawOlderThan(_:)`
  - Make the change stream `func changes() -> AsyncStream<StoreChange>`, with one continuation per subscriber, and add a two-subscriber test.
  - Apply the hide-and-clip rule to gaps too, and set `isRemoved` on moved tag rows.
  - Add `RunReason.userEdit`, requested after every correction.
  - Change line 304 to say "all writes except X go through `StoreWriter`" if any exceptions stay.

#### 🟡 M2. No path from the UI to Capture, and setting Home contradicts the place rule
* **Lens:** `implementation-readiness` (A and B), `codebase-details`
* **Lines:** 953, 956, 958, 968. Referenced: 173, 342-349, 395, 433, 563, 621, 669, 672.
* **Problem:**
  - Three UI actions must reach Capture: the Settings pause switch, the Diagnostics policy picker (both needed in phase 0), and onboarding's "I'm at home now", which needs a location fix. Pausing must also append a `RawStatusEvent`.
  - `SolaPathUI` can't import Capture, and no service protocol carries these actions.
  - Picking Home on a map creates a place before any visit exists. That contradicts "PlaceMatcher … the only code that creates places" (433). City notifications are skipped until Home is set (621), so the CUJ 6 gate depends on this.
* **Fix:**
  - Add `RecordingControlling` (`setPaused`, `setSamplingPolicy`) and `CurrentLocationProviding` to Domain, implemented by Capture and injected by `AppEnvironment`.
  - Add `StoreWriter.setHome(at:)`, which creates the `Place`, a `PlaceEdit(kind: home)` and a `GeocodeJob`.
  - Amend line 433 to name this second creator of places.

#### 🟡 M3. The live window's start can't be computed, and the restore rule contradicts CUJ 8
* **Lens:** `implementation-readiness` (A and B)
* **Lines:** 972. Referenced: 246, 401, 551, 587.
* **Problem:**
  - Line 401 widens the window to "the earliest raw row inserted since the last pass". No raw model records when it was inserted, and no `PipelineState` key tracks it. Late motion copies carry old `start` times, so comparing with `lastTimelinePass` doesn't work.
  - CUJ 8 (246) says the builder doesn't touch anything before the new phone's first raw event. Line 587 says `rawCoverageStart` keeps the backup's value. The restore test in line 972 can't tell which rule to assert.
  - Nothing says who sets `rawCoverageStart`, or when.
* **Fix:**
  - Add a `PipelineState` key `dirtyRawFrom`. Every raw append, including the drain, lowers it to the earliest event time it wrote. The timeline stage clears it after a successful save.
  - The first raw append sets `rawCoverageStart` if it is empty.
  - Keep one restore rule (line 587 is the one consistent with device backup), and correct line 246.

#### 🟡 M4. Retention plus the Diagnostics range rebuild deletes history, and the rebuild has no owner
* **Lens:** `implementation-readiness` (A and B), `style`
* **Lines:** 954, 966. Referenced: 402-405, 672.
* **Problem:**
  - Retention deletes raw rows older than 365 days, but `rawCoverageStart` stays put.
  - A range rebuild over that period gets no raw input, so it deletes every unpinned native row in the range. They are native, so they are deletion candidates (404).
  - The range rebuild, v1's only rebuild tool (A3), has no file, no API and no window size. The document calls it by three names.
* **Fix:**
  - Retention writes a `rawRetainedFrom` key. Every builder window starts no earlier than the later of `rawCoverageStart` and `rawRetainedFrom`.
  - Add `rebuild(range:)` to `DiagnosticsProviding`, implemented in `Diagnostics.swift`, running one 48-hour window at a time.
  - Use one name, "range rebuild".
  - Add a test.

#### 🟡 M5. Enum fallbacks are undecided in the plan, and the code's choice for `DataSource` puts imported rows at risk
* **Lens:** `codebase-details`, `style`, `implementation-readiness` A
* **Lines:** 945 (file 21). Referenced: 404, 482.
* **Problem:**
  - Line 945 doesn't say what enums without `.unknown` do with an unrecognised value.
  - The code chose a fallback for each. `DataSource` falls back to `.native`, so an unreadable `sourceRaw` turns an imported row into a deletion candidate, which defeats the B1 fix.
* **Fix:**
  - List each enum's fallback in file 21.
  - For `DataSource`, treat an unknown value as "not native": add an `.unknown` case, or make the builder skip rows whose raw source isn't exactly `native`.

#### 🟡 M6. The Google mode table the import section points to doesn't exist
* **Lens:** `style` (rated Blocker), `implementation-readiness` (A and B)
* **Lines:** 963 (file 39). Referenced: 607.
* **Problem:**
  - Line 607 says modes come from "the table in `GoogleModeMapping` (see the Detailed Implementation Plan)". File 39 only points back to "Google import", so the reference is circular.
  - Revision 2 had the table. Revision 3 dropped it.
  - The mapping sets imported legs' modes, and with them their statistics.
  - Rated Major rather than Blocker because import is phase 6, and the author's file is checked in phase 1.
* **Fix:**
  - Put the table back under file 39, to be checked against the author's file in phase 1. For example (verify):
    - `WALKING` → `walk`
    - `RUNNING` → `run`
    - `CYCLING` → `cycle`
    - `IN_PASSENGER_VEHICLE`, `IN_VEHICLE`, `MOTORCYCLING` → `automotive`
    - `IN_BUS` → `bus`
    - `IN_TRAIN` → `train`
    - `IN_SUBWAY` → `subway`
    - `IN_TRAM` → `tram`
    - `IN_FERRY` → `ferry`
    - `FLYING` → `flight`
    - anything else → `unknown`
  - Match on the upper-cased string.
  - Change line 607 to "see file 39".

#### 🟡 M7. Import leaves the Home/Work suggestion, the imported leg values and re-import behaviour undefined
* **Lens:** `implementation-readiness` (A and B)
* **Lines:** 963, 968. Referenced: 547, 605-611.
* **Problem:**
  - The code's `ImportReport` carries `homeSuggestion` and `workSuggestion` coordinates. The plan stores nothing, shows the suggestion on no screen, and has no `StoreWriter` call that accepts it. CUJ 4 is the phase 6 gate.
  - Imported legs have no stated `path`, `fromVisitID`/`toVisitID`, `modeConfidenceRaw` or `distanceMethodRaw`.
  - A re-import "upserts" visits with "no place", which would clear a `placeID` that `PlaceMatcher` has already set.
  - `skippedInvalid` has no definition.
  - A `.json`-only picker can't show the unzip message for a `.zip`.
* **Fix:**
  - Record the suggestion in `ImportReport` and show it on the import report screen. Accept it through `setHome` or `setWork`.
  - Imported legs: path = [start, end], neighbouring imported visits in file order, confidence `high`, method `google`.
  - The upsert keeps `placeID` and the user's edits.
  - Define "invalid".
  - Allow `[.json, .zip]` in the picker and reject a zip with the message. Mention security-scoped access.

#### 🟡 M8. "Newest first" for imported geocoding has no field to sort by
* **Lens:** `implementation-readiness` B
* **Lines:** 961. Referenced: 207, 439, 545.
* **Problem:** `GeocodeJob` has only `priority` and `createdAt`. All imported places are created in one or a few passes, so `createdAt` doesn't reflect the history's dates. CUJ 4's "newest first" is part of the phase 6 gate.
* **Fix:** Add `GeocodeJob.sortTime: Date`, set to the latest visit start at the place. Order by `priority` ascending, then `sortTime` descending.

#### 🟡 M9. Capture tests are promised and ruled out at the same time, and the motion copier's rules are missing
* **Lens:** all four
* **Lines:** 943, 957, 959, 989. Referenced: 323, 364-365, 697.
* **Problem:**
  - Line 697 promises unit tests for the buffer and the motion copier "with fakes". Line 959 calls the buffer "shared, so it is testable on macOS".
  - Line 957 marks the copier iOS-only, and line 989 says Capture code has no unit tests.
  - Neither file 19 nor the existing `Package.swift` has a `CaptureTests` target.
  - The copier rules are still unset (round-2 M20):
    - what `motionCopiedUntil` is set to
    - how the still-open activity is handled
    - how re-copied activities are de-duplicated (`RawMotionActivity` has no natural key)
    - when a walking interval counts as "new" for the pedometer query

    Double-counted rows would corrupt the phase 0 traces.
* **Fix:**
  - Add `MotionHistorySource` and `PedometerSource` seams to Domain. Put only the CoreMotion adapters behind `#if os(iOS)`, and keep the buffer and copier logic platform-neutral.
  - Add `CaptureTests` (Domain, Store, Capture, TestSupport).
  - State the rules: the watermark never moves past the start of the last open activity; activities that start before the watermark are skipped; pedometer rows are written only for closed intervals.
  - Make lines 697, 957, 959 and 989 say the same thing.

#### 🟡 M10. The localization mechanism is contradictory and doesn't work across modules
* **Lens:** all four
* **Lines:** 943, 967 (file 43), 969 (file 45). Referenced: 604, 645.
* **Problem:**
  - Lines 604 and 645 say "strings catalog" (`.xcstrings`). File 45 and the repo use `.strings`/`.stringsdict`.
  - Sola Tracker generates its `.strings` files with `scripts/gen-strings.js`, and the plan doesn't say whether Path does the same.
  - A `tr(_:)` in SolaKit that uses `Bundle.module` finds only SolaKit's strings.
  - Import (the rejection message) and Pipeline (the Status texts) have user-facing text but no resources. The existing `Package.swift` declares resources only for Notifications, SolaKit and SolaPathUI.
* **Fix:**
  - Pick one format and say how the files are produced: by hand, or by Tracker's script.
  - Give `tr` the signature `tr(_ key: String.LocalizationValue, bundle: Bundle)`, with a one-line wrapper per module.
  - Name the modules that own text and give each `.process("Resources")`, or route Import and Pipeline texts through SolaPathUI.
  - Use one term throughout.

#### 🟡 M11. How a pipeline pass runs is underspecified
* **Lens:** all four
* **Lines:** 922, 966. Referenced: 296-300, 362, 845.
* **Problem:**
  - "Every stage shares the 10-second budget" reserves nothing. At one geocode per second, the job queue can use all 10 seconds, so notifications never run.
  - The order of a processing pass is not stated (where retention goes), and neither is when it ends.
  - Nothing keeps the app awake after Capture's `beginBackgroundTask` ends, and Pipeline can't call `UIApplication`.
  - The refresh task's `earliestBeginDate`, when each task is submitted, and the expiration handler aren't given. Neither is `requiresNetworkConnectivity` for processing.
  - How code gets the task IDs is answered only in the repo (`SolaBackgroundTaskPrefix`), not in the plan.
* **Fix:**
  - The job queue starts no new job when less than 2 seconds remain (a starting value).
  - Processing order: drain, timeline, `PlaceMatcher`, job queue, notifications, retention last. The pass ends when the queues are empty or the task expires.
  - Add a `BackgroundExecution` protocol to Domain, implemented by the app target and held by `PipelineRunner` for each wake pass.
  - Give the BGTask parameters.
  - Record the `SolaBackgroundTaskPrefix` mechanism in files 3 and 42.

#### 🟡 M12. The geocode error classification and the HealthKit fallback trigger are missing
* **Lens:** `implementation-readiness` (A and B)
* **Lines:** 947, 962. Referenced: 440-444, 466.
* **Problem:**
  - The B3 fix depends on knowing which errors are `.network`, `.throttled` or `.other`. No mapping from `MKError` or `URLError` is given.
  - The code's `HealthDistanceProvider` returns `Double?` and can't tell "denied" from "no samples". So `DistanceCalculator` has no rule for falling back to the pedometer.
  - Apple Watch samples can arrive late (verify), and nothing re-runs the job.
* **Fix:**
  - Add a mapping table: `MKError.loadingThrottled` → `.throttled`; `URLError` connectivity codes → `.network`; everything else → `.other` (verify).
  - Fall back to the pedometer when the Health sum is 0 and pedometer steps are greater than 0.
  - Run Health distance jobs no earlier than the leg's end plus a settle delay (a starting value).

#### 🟡 M13. Notification candidates have no lookback, and the city-stay rule is ambiguous
* **Lens:** `implementation-readiness` (A and B)
* **Lines:** 965 (file 41). Referenced: 38, 617, 622-631.
* **Problem:**
  - Candidates are "native visits that have lasted at least 10 minutes", with no lookback. Marking a friend's place, setting Home, or clearing the imported-geocoding hold makes every earlier unlogged visit eligible, so a burst of notifications fires.
  - "More than 12 hours outside the city" can mean wall-clock time or time spent in visits elsewhere. Visits with no city aren't covered.
  - The log key's `<stay start>` can change when a visit is retimed or merged, which allows a duplicate.
  - Which name a friend notification uses when the place has several people isn't stated.
* **Fix:**
  - Candidates: native visits that started within the last 6 hours or are still ongoing, minus those already logged.
  - Choose one 12-hour definition, and ignore visits with no city.
  - Key the city log by city ID plus the ID of the stay's first visit.
  - Name the friend rule.
  - Add boundary tests, including exactly 12 hours.

#### 🟡 M14. The visit detection rules and the order of pinned handling are still open
* **Lens:** `implementation-readiness` (A and B)
* **Lines:** 960 (file 36), 902. Referenced: 408-421.
* **Problem:** These rules decide the phase 3 gate, but the plan doesn't give:
  - how an open-arrival `CLVisit` pairs with the later complete event
  - how a point-cluster visit merges with an event visit for the same stay
  - how a visit's centre is chosen
  - the window for motion refinement
  - whether a `locationMissing` gap and motion-derived legs over the same interval both appear

  Pinned rows are step 5, but steps 1-4 must already respect them. The phase 3 failure branch ("add a motion-based stay detector") is undesigned.
* **Fix:**
  - Put the pairing tolerance, the cluster-overlap rule, the centre rule (for example an accuracy-weighted mean) and the refinement window (for example ±10 minutes) in `TimelineConfig`.
  - Cut pinned intervals, including merged-away ones, out of the input before step 1.
  - State that the stay detector needs a design update before it is coded.

#### 🟡 M15. `PathReplay`'s measures, match rule and diary input are undefined
* **Lens:** all four
* **Lines:** 971, 973, 996, 902-903. Referenced: 698-700.
* **Problem:**
  - No rule says when a detected visit "matches" a diary stay.
  - The formulas for timing error, mode matches and distance error aren't given, and neither is the baseline file format.
  - "No regressions" (996) has no exit code.
  - No step turns the diary into expected-result files.
  - Traces hold no HealthKit data, so replay can't check the HealthKit-first walking gate.
  - The trace format exists only in code (`RawTrace` in `Contracts.swift`).
* **Fix:**
  - Match: `overlapRatio` ≥ 0.5.
  - Give each formula and the baseline fields. The tool exits non-zero when a measure is worse than baseline.
  - Point file 47 at `RawTrace`.
  - Add a step that transcribes the diary into `Fixtures/Private/`.
  - State that the walking-distance gate is measured on the device, or add per-leg Health totals to the trace export.

#### 🟡 M16. Gates and success metrics drift from Goals, and some aren't pass/fail
* **Lens:** all four
* **Lines:** 894, 899, 900, 902, 903, 907, 910, 1002. Referenced: 63, 72, 410, 473.
* **Problem:**
  - Line 899 drops "no day above 5%", which lines 63 and 1000 include.
  - Lines 903 and 1002 drop running.
  - "Within 10%" doesn't say whether it applies to every leg, a share of legs or the mean.
  - Line 903 offers routing as a third sampling policy, but routing is a distance method (473), and "fits the budget" is undefined.
  - Line 473 says routing "is listed as a conditional file", but no such entry exists.
  - Line 894 ("a failed gate stops the release") conflicts with the built-in fallbacks at 902, 903 and 907, which are themselves undesigned.
  - The pedometer check (1002) has no pass criterion.
  - Lines 900 ("throttle rate measured") and 910 ("App submitted") describe activities, not conditions.
* **Fix:**
  - Copy the Goals thresholds into each gate: the 5% cap, "walking and running", "every qualifying leg".
  - Split line 903 into two rules:
    - Policy: `none` if vehicle legs over 2 km meet 10%; otherwise `driving` if its 7-day average is ≤ 3% with no day above 5%.
    - Routing: added only if the chosen policy still misses, and only after a design update.
  - Add the conditional `MKDirections` file entry, or delete the claim in line 473.
  - Reword line 894: "A gate passes, or runs its named fallback and is tested again. A gate with no fallback left stops the release."
  - Give the pedometer the same 10% bar.

#### 🟡 M17. The test plan has collapsed to a glob, and the B1 test describes the wrong rule
* **Lens:** all four
* **Lines:** 901, 972 (file 48)
* **Problem:**
  - `Tests/**` points to "the rules named in Testing approach", but lines 695-701 name modules, not rules. Only three cases are specific.
  - The B1 case says "rows outside the window". The defect was imported rows *inside* the window (line 404).
  - The phase 2 gate, "`swift test` green for Domain and Store", passes with zero tests.
* **Fix:** List the test files with their cases. At minimum:
  - imported rows inside the window are neither deleted, reused nor retimed
  - the window clamps to `rawCoverageStart`
  - pinned and merged-away rows keep their IDs and times
  - ID reuse at exactly 50% overlap and 150 m
  - `StableID` fixed vectors
  - city-key normalisation vectors
  - geocode error classification
  - the city-stay boundary at 12 hours
  - the notification candidate set
  - two `changes()` subscribers
  - `capture-config.json` defaults
  - buffer drain after a crash at each step

  Make each phase gate cite its test files.

#### 🟡 M18. The coverage gate can't be run as written
* **Lens:** all four
* **Lines:** 993-994
* **Problem:**
  - Line 993 mixes modules, files and one type.
  - "85%" doesn't say whether it applies per file or in aggregate.
  - `xcrun llvm-cov report` has no binary path and no `-instr-profile`.
  - Nothing fails below the threshold.
  - The test framework (XCTest or Swift Testing) isn't chosen.
* **Fix:**
  - Say "each listed file ≥ 85%", and list the files by path.
  - Give the full command, with the profile from `swift test --show-codecov-path` and the `.xctest` binary (verify the path).
  - Add a script that exits 1 below the threshold, run by the `beta` lane.
  - Choose the framework.

#### 🟡 M19. The device checklist is a gate with no contents
* **Lens:** all four
* **Lines:** 910, 936 (file 17), 989, 997
* **Problem:**
  - `docs/DeviceTests.md` is the only coverage for iOS-only code, a gate before every TestFlight build, and part of the phase 8 gate.
  - No item is defined. The "(verify)" items at lines 152, 245, 375, 635 and 836 are the obvious candidates.
* **Fix:**
  - List the items, each with its expected result and the phase in which it starts to apply:
    - force-quit relaunch
    - reboot before first unlock, then buffer drain
    - "Always" revoked or restored, producing a gap
    - pause and resume
    - airplane mode, then geocoding resumes with no `failedPermanently`
    - `driving` started from a background wake
    - CUJ 8 restore
    - the recap fires at 19:00 after a time-zone change
    - the pedometer fallback with Health off
  - Line 997: "applicable items before each TestFlight build; the full list at phase 8".

#### 🟡 M20. The "authoritative" boundary check never sees iOS-only code
* **Lens:** all four
* **Lines:** 986
* **Problem:**
  - `swift build` on macOS skips everything inside `#if os(iOS)`: Capture, `BackgroundTasks` and the contact picker.
  - "It runs before every TestFlight build" doesn't say what runs it.
* **Fix:**
  - Add an iOS-SDK package build with the same flag (verify the invocation), or state that iOS-only code has no automated boundary check.
  - Run the check as the first step of the `beta` lane.

#### 🟡 M21. The privacy check can't produce the evidence it claims
* **Lens:** `codebase-details`, `style`, `implementation-readiness` (A and B)
* **Lines:** 1003. Referenced: 672, 676-681.
* **Problem:**
  - A proxy on the Mac sees hosts, not processes. MapKit traffic may go through system daemons (verify).
  - "Covers the app process only" can't be measured this way.
  - `AppTransaction` (Diagnostics) may contact the App Store (verify), and that isn't in the network list.
* **Fix:**
  - Use iOS's App Privacy Report (Settings → Privacy & Security → App Privacy Report). Pass when the app's network activity lists only domains on an allowlist written into `docs/DeviceTests.md`.
  - Add `AppTransaction` to the network list, or drop it.

#### 🟡 M22. The file list can't serve as a write allowlist
* **Lens:** all four
* **Lines:** 890, 932, 935, 944-973, 996
* **Problem:**
  - Line 890 says paths are relative to the repo root. Entries 20-48 are relative to `SolaPathKit/`.
  - Whether `Fixtures/` lives at the root (line 996) or in the package (its heading) is ambiguous. If it sits in the package, the `.gitignore` line `Fixtures/Private/`, anchored to the root, doesn't ignore the real coordinate traces.
  - Five hand-written sets are globs: `appstore/metadata/**/*.txt`, `Sources/SolaPathUI/**`, `Sources/*/Resources/...`, `Tests/**`, `Fixtures/Replay/*.json`. `OnboardingFlow` and `WeeklyRecapView` appear only in file 5.
  - File 13 leaves out Tracker's top-level metadata files (`copyright.txt`, `primary_category.txt`, `secondary_category.txt`) and `appstore/screenshots/`.
* **Fix:**
  - Prefix entries 20-48 with `SolaPathKit/`.
  - Pin the location of `Fixtures/`, and use `**/Fixtures/Private/` in `.gitignore`.
  - Name every SolaPathUI, resource, test and fixture file.
  - Copy Tracker's metadata file list.

#### 🟡 M23. "Based on the Sola Tracker project" carries over settings that are wrong here, and the Info.plist keys aren't listed
* **Lens:** `codebase-details`, with nits from the others
* **Lines:** 920-923 (files 1-4)
* **Problem:**
  - Tracker has `TARGETED_DEVICE_FAMILY = "1,2"`. Copied as is, Path supports iPad and needs iPad screenshots, which contradicts "iPhone only".
  - Tracker sets `CODE_SIGN_ENTITLEMENTS = $(SOLA_APP_ENTITLEMENTS)`, switched by `SOLA_ICLOUD`, and the author's `~/git/sola-local.xcconfig` sets `SOLA_ICLOUD = YES`. Copying that pattern points at an iCloud entitlements file that doesn't exist.
  - Tracker has no local package reference to copy.
  - The usage-description keys aren't listed, and a missing key crashes on the first permission request. The repo's `SolaPath-Info.plist` has none yet.
  - Not stated: `GENERATE_INFOPLIST_FILE` alongside `INFOPLIST_FILE`, the default actor isolation, `PRODUCT_NAME`, the orientation, and where `PRODUCT_BUNDLE_IDENTIFIER` is set.
* **Fix:** In file 1, state:
  - `TARGETED_DEVICE_FAMILY = 1`
  - `CODE_SIGN_ENTITLEMENTS = Config/SolaPath.entitlements` (no switch)
  - the `XCLocalSwiftPackageReference` to `SolaPathKit`
  - `GENERATE_INFOPLIST_FILE = YES` with `INFOPLIST_FILE = Config/SolaPath-Info.plist`
  - the actor isolation setting, `PRODUCT_NAME`, portrait only
  - the bundle ID set in one place only

  In file 3, list `NSLocationWhenInUseUsageDescription`, `NSLocationAlwaysAndWhenInUseUsageDescription`, `NSMotionUsageDescription` and `NSHealthShareUsageDescription`, with their English texts.

#### 🟡 M24. The `beta` lane has no precedent and no specification
* **Lens:** `codebase-details`; nits from `implementation-readiness` (A and B) and `style`
* **Lines:** 931 (file 12)
* **Problem:**
  - Tracker's Fastfile says "Nothing here uploads a build", so the `beta` lane is new.
  - Not given:
    - the build-number scheme (TestFlight rejects duplicates)
    - the `build_app` arguments
    - the `-allowProvisioningUpdates` and `-authenticationKey*` xcargs for cloud signing
    - the `upload_to_testflight` options
    - the `Appfile` `app_identifier`
  - Tracker's `metadata` lane also needs `ASC_REVIEW_PHONE`, which the entry doesn't list.
  - It is unconfirmed whether the existing API key's role can use cloud-managed signing.
* **Fix:**
  - Build number: `yyyyMMddHHmm`, as Tracker's manual uploads did, or `latest_testflight_build_number + 1`.
  - Write out the `build_app` and `upload_to_testflight(distribute_external: false)` calls.
  - Use `app_identifier("eu.fiddlehead.sola.path")` in the Appfile.
  - Add `ASC_REVIEW_PHONE` to the environment list.
  - Name the API key role the lane needs.

#### 🟡 M25. Diagnostics may be hidden in the build that phase 0 depends on
* **Lens:** `implementation-readiness` B
* **Lines:** 899, 930. Referenced: 669, 672.
* **Problem:**
  - The recorder test needs the policy picker (for the 7 `driving` days) and the raw-trace export, both in Diagnostics.
  - Diagnostics shows only in "Debug and TestFlight builds", detected through `AppTransaction`. `build.sh` builds Release for the device by default.
  - Whether `AppTransaction` reports a usable environment for a development-signed build is unknown (verify).
* **Fix:** Show Diagnostics when `#if DEBUG`, when a `SOLA_DIAGNOSTICS` compilation condition is set (which device builds from `build.sh` set), or when the environment is `.sandbox`. Hide it only on `.production`.

### 🟢 Nits

| # | Lines | Problem | Fix |
| --- | --- | --- | --- |
| 1 | 943 | "(no `Sync`)" reads like a leftover. Product targets are unquoted, while the executable's are quoted. | Drop the parenthetical, and quote every target name. |
| 2 | 330, 332 (inherited by 943's "exactly as in Code layout") | SolaKit still has an "iCloud opt-in view" and TestSupport "a fake sync engine". These are the only stale A1 references left. | Delete both phrases. |
| 3 | 890 | "Rules and constants aren't repeated here" isn't true: 365 and 30 days (954), 10 s (966). The namespace UUID (944) and the 85% threshold exist only here. | Mark each repeat "(from <section>)", and list the values defined only here. |
| 4 | 890, 921 | The two `sola-local.xcconfig` paths are both correct (repo-relative and `Config/`-relative), but neither line says its base. | 890: "in the folder that holds the repos". 921: give the literal `#include? "../../sola-local.xcconfig"` as the last line, and note that `SOLA_ICLOUD` is ignored, as the repo's file already says. |
| 5 | 944 vs 321 | Domain uses CryptoKit, but line 321 says "Foundation only". | Allow CryptoKit in line 321. |
| 6 | 924, 925 | Notification taps arrive in `AppDelegate`, but `SolaPathApp` routes them, and the hand-off isn't named. City and friend taps have no destination. "WeeklyRecapView" is a third name for the recap screen. | Name the hand-off (for example a `pendingRoute` on `AppEnvironment`), give each kind a destination, and use one screen name. |
| 7 | 925, 951, 960 | Cited sections don't match the headings: "Capture" is "Capture (iPhone)" → "Startup". | Cite exact headings. |
| 8 | 926 | `-demoData` seeds the real store, and v1 has no delete. The exact flag form isn't given (Tracker uses `-demoData YES`). | Seed an in-memory or separate store, and give the flag form. |
| 9 | 935 | Every entry this adds is already in the repo's `.gitignore`. Tracker also ignores `*.p8`. | "Adds `*.p8`" (plus the `**/` fix from Major 22). |
| 10 | 930, 937 | `build-sola-apps.sh` needs four edits (`case`, `APPS`, `config()` with `DIR`/`SCHEME`/`APPFILE`/`NAME`, and the German help text). `build.sh` needs `APP_KEY=path` and no `--icloud`. | List them. |
| 11 | 946 | No thinning algorithm for paths over 500 points. Distance computed on the thinned path comes out shorter. | Compute distance before thinning, or name the algorithm and its tolerance. |
| 12 | 954 | No retention for `MetricDay`, `NotificationLog` or finished jobs. | State the periods. |
| 13 | 955 vs 102, 691 | Goals says the export includes edits, but the Export section exports effective values only. The JSON field encoding isn't given. | Pick one, and use model field names, ISO 8601 and raw enum strings. |
| 14 | 959 | The buffer line format isn't given, and nothing says whether motion copying is skipped before the first unlock (the watermark lives in the locked store). | Give the line schema, and skip the copy until the drain. |
| 15 | 961 → 464-471 | The distance table has no row for `unknown` ("Moving"), and doesn't say which method a relabelled imported leg uses. | Add both. |
| 16 | 961 | `CityKey` normalisation (folding options, punctuation, whitespace) isn't exact. | Add test vectors such as `pt\|porto` and `us\|cupertino ca`. |
| 17 | 962 | `canImport` guards nothing: MapKit, HealthKit and Network exist on both platforms. A `nil` from `MKReverseGeocodingRequest(location:)` (a failable initializer) has no mapping. | Drop the guard, or use `#if os(iOS)`. Map `nil` to `.other`. |
| 18 | 967 | `SolaKit` exists only as a placeholder target in this repo (`SolaPathKit/Sources/SolaKit/`). No shared SolaKit package exists elsewhere, and the plan doesn't name where the design tokens come from. | "New, local to this package; tokens from Tracker's `Palette` and AccentColor." |
| 19 | 968 | The contact picker isn't named or platform-guarded. | `CNContactPickerViewController` behind `#if os(iOS)`. |
| 20 | 991 | `analyze` with `generic/platform=iOS` tries to sign the build. It also has no pass criterion and no shared scheme file. | Add `CODE_SIGNING_ALLOWED=NO`, "zero analyzer warnings", and `xcshareddata/xcschemes/SolaPath.xcscheme`. |
| 21 | 1000 | The MetricKit sentence names no decision. "Logged daily" doesn't say where. | "Kept for diagnosis; doesn't decide pass/fail." "The author records each day's share, drain and result in `docs/Spikes.md`." |
| 22 | 899, 903, 1002 | "No crash" has no data source. "Ground-truth trips" conflicts with the Terms definition of a trip; the goals are per leg. "About 30" isn't a minimum. | Name the data source (MetricKit crash diagnostics), say "legs", and use "at least 15 walks and 15 drives". |
| 23 | 902, 904, 906, 907, 1001 | Wording drifts ("found" and "detected", "both ends"). Phase terms are vague ("detail", "editing"). Milestone B has no description. "Under 1 second" has no conditions. | Use the Goals wording, screen names and "people, notifications, statistics". Add "on the author's iPhone with the imported history". |
| 24 | 377 | "The unused policy is deleted after phase 4" has no step or file entry. | Add it to phase 4. |
| 25 | 900, 451-454 | The probe depends on `address.shortAddress`, `cityWithContext(.short)` and `region?.identifier`. The context doc covers only `MKReverseGeocodingRequest`. | Mark these (verify), or add the `MKAddressRepresentations` and `MKAddress` pages to `docs/context/`. |
| 26 | 923 | Tracker keeps its entitlements signable by a free Personal Team. HealthKit may need a paid team (verify). | State that Path needs a paid `SOLA_TEAM`. |
| 27 | 82 vs 460 (outside the range) | Goals says "a city (or a region)", but line 460 says no city means country only. | Align Goals with line 460. |

---

## Round-2 carry-over

The round-2 report had 3 Blockers and 30 Majors.

| Result | Count |
| --- | --- |
| Fixed | 4 |
| Obsolete under the revision 3 decisions | 2 |
| Partially fixed | 15 |
| Remaining | 12 |

| Round-2 item | Status | Evidence in revision 3 | Now |
| --- | --- | --- | --- |
| B1 live window deletes restored/imported rows | Partially fixed | 400-404 (clamp to `rawCoverageStart`, native-only deletion), 608 (import skips recent). The window start can't be computed, the restore rule contradicts CUJ 8, and the test wording misses inside-the-window rows. | M3, M5, M17 |
| B2 no library product | Fixed | 317, 943; app links it at 920 | — |
| B3 geocode jobs fail offline | Fixed | 441-442, 962 (`NetworkMonitor`), test at 972 | Error mapping: M12 |
| M1 service protocols unsigned | Remaining (plan regressed) | 947-948 dropped even the provider signatures. The code now defines most of them. | B1 |
| M2 `StoreWriter` API | Partially fixed | 951 lists action groups, but no methods and no raw path. The "delete everything" part is moot (A4). | M1, B2 |
| M3 no file-to-phase mapping | Remaining | 896-910 | B2 |
| M4 paths, missing files | Partially fixed | `NotificationStage` added (966). Path prefix, globs and resources still open. | M22, M10 |
| M5 fake sync engine | Partially fixed | Gone from file 46, still at line 332 | Nit 2 |
| M6 single-consumer change stream | Remaining | 572, 951 | M1 |
| M7 edit side effects | Partially fixed | 559, 561 hide legs and move tags. Gaps, old tag rows and the run trigger still open. | M1 |
| M8 Home has no owner | Remaining | 173, 433, 563 | M2 |
| M9 import schema and suggestion | Partially fixed | `Visit.googlePlaceID` at 516. Suggestion storage and UI still open (the code has `ImportReport.homeSuggestion`). | M7 |
| M10 notification candidates | Partially fixed | The restore case is moot (`NotificationLog` is in the device backup). Lookback still open. | M13 |
| M11 city-stay rule | Remaining | 38 | M13 |
| M12 sync enable sequence | Obsolete (A1) | 266, 585-588 | — |
| M13 CloudKit field types | Obsolete (A1) | 484 | — |
| M14 UUIDv5 formats | Partially fixed | Namespace at 944. The name strings exist only in code. | B1 |
| M15 wake budget | Partially fixed | 845, 966 share the budget but reserve nothing | M11 |
| M16 nothing keeps the app awake | Remaining | 362 | M11 |
| M17 visit detection rules | Remaining | 408-421 | M14 |
| M18 pinned rows handled last | Remaining | 418-421, 960 | M14 |
| M19 rebuild/window tests in the wrong module | Partially fixed | Rebuild parts moot (A3). The window test is named at 972 with no owning file. | M17 |
| M20 motion copier watermark | Remaining | 364-365 | M9 |
| M21 HealthKit "not yet" vs "no samples" | Partially fixed | 444 waits for protected data. The fallback trigger and late samples are still open. | M12 |
| M22 Capture platform boundary | Remaining (now self-contradictory) | 697 vs 943, 957, 989 | M9 |
| M23 boundary check misses iOS code | Remaining | 986 | M20 |
| M24 city key "region" | Fixed (decided) | 140, 460 | Nit 27 |
| M25 `PathReplay` measures | Remaining | 698, 971, 996 | M15 |
| M26 gates not pass/fail | Partially fixed | 894 reworded, 900 now pass/fail. 903 still mixes policy and routing. | M16 |
| M27 thresholds imprecise | Partially fixed | 1000 adds the 5% cap. 899 lacks it, running is dropped, coverage is unenforced. | M16, M18 |
| M28 device checklist vs Sync | Partially fixed | The Sync items are moot, but the checklist is still empty | M19 |
| M29 "rules aren't repeated" | Partially fixed | Still claimed at 890. The Google mode table was dropped. | Nit 3, M6 |
| M30 prefix undecided | Fixed | 145, 264, 890, 921 | — |

---

## Stale-reference sweep for the revision 3 decisions (lines 888-end)

All four reviewers checked for leftovers from the five decisions.

| Decision | Result |
| --- | --- |
| No Sync in v1 (A1) | Clean. File 4 has no iCloud or push, and files 43 and 46 drop the sync pieces. The only leftovers are at lines 330 and 332, outside the range (Nit 2). |
| No delete actions (A4) | Clean. The deletes at 954 (retention) and 972 (the builder) are system housekeeping, not user actions. |
| Automatic rebuild deferred (A3) | Clean. No rebuild watermark or trigger remains. The manual range rebuild has no owner (M4). |
| Bundle ID `eu.fiddlehead.sola.path` (A5) | Consistent at 890, 921 and 922, with the repo's `Config/Config.xcconfig`, and with Tracker's pattern |
| Battery metric, share × total drain (A6) | Correct at 899 and 1000. Line 899 drops the 5% daily cap (M16). |
