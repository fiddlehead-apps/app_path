# Consolidated Review Report: Sola Path, round 2

* **Target:** [`docs/designs/sola_path.md`](../../docs/designs/sola_path.md), revision 2. The feature spec is lines 1–955; the implementation plan is lines 956–1200.
* **Date:** 2026-11-29
* **Mode:** consolidated report, all five stages run without stopping
* **Context given to reviewers:**
  * `concepts_brief.md`
  * `review/round-1/consolidated_review_report.md`
  * the Apple `MKReverseGeocodingRequest` page
  * the Dawarich article on Google export formats
* **Round 1:** the earlier design is archived at `docs/designs/archive/sola_path-2026-11-28-round1.md`, and the round-1 reports are in [`review/round-1/`](../round-1/).

## Stage reports

| Stage | Reviewers | Round 1 (B / M / N) | Round 2 (B / M / N) | Report |
| --- | --- | --- | --- | --- |
| 5. Initial Zoom Out | zoom-out, inventive-catalyst | 0 / 14 / 8 | 0 / 13 / 14, plus 13 round-1 items not fully resolved | [zoom_out_report.md](zoom_out_report.md) |
| 6. Comprehension | comprehension | 0 / 9 / 9 | 0 / 6 / 12 | [comprehension_report.md](comprehension_report.md) |
| 7. Critic (lines 1–955) | design, structural, style | 1 / 23 / 52 | 1 / 20 / 40 | [critic_report.md](critic_report.md) |
| 8. Intermediate Zoom Out | zoom-out ×2 | 0 / 10 / 11 | 0 / 9 / 11, plus 12 tensions | [intermediate_zoom_out_report.md](intermediate_zoom_out_report.md) |
| 9. Implementation Readiness (lines 956–1200) | implementation-readiness, codebase-details, style | 4 / 38 / 22 | 3 / 30 / 39 | [implementation_readiness_report.md](implementation_readiness_report.md) |

Stage 5 had a hiccup. Its synthesizer stopped on a usage limit. The zoom-out findings were then written by the resumed synthesizer, and the inventive-catalyst findings were merged in by the main session. Nothing was lost.

After merging, round 2 comes to:
* **6 decisions for the author**
* **3 Blockers**
* **24 Majors**
* about 100 Nits, summarized in groups below

## Verdict

**Still not ready to implement, but the problems are of a different kind than in round 1.**

**What round 2 confirms is fixed.** All four round-1 Blockers:
* the module graph
* `SchemaV1` completeness
* user actions with no record to store them
* the pre-unlock handling

It also confirms nearly all round-1 Majors and the D1/D2 decisions. Every section the standards require is present.

**What is left falls into three kinds:**
1. **One real data-loss defect.** The 48-hour live window can delete restored and imported history, and sync spreads the deletions to iCloud. Three stages found it independently.
2. **Two mechanical Blockers.** The package declares no library products. Geocode jobs fail permanently after about 8.5 minutes offline.
3. **Specification gaps.** An implementer would still have to decide these: service protocol signatures, the full `StoreWriter` API, permanent ID and CloudKit field formats, which visits the notification planner considers, the visit detection details, a Pipeline section, and gates that can actually pass or fail.

**Stage 8's main point.** The proposed fixes again add machinery, and much of it traces back to one scope question (A1 below). The reviewers recommend settling A1 before revision 3 applies any sync fix.

---

## Decisions for the author

### A1. Does CloudKit backup ship in v1?
* **Sources:** S5-Z1 and tension T1, which covers about 15 findings: S5-Z2, R1, R5, IC4, IC8, IC9, IC-R4, IC-R7; S6-#2, #15; S7-M5, M6, M7, M11, M19, N16, N17, N28; S9-M12.
* **The argument for leaving it out.** In v1 the CloudKit sync is only used for backup and for restoring to a new iPhone. iCloud device backup and Quick Start already restore the app's data folder, including the raw data that the CloudKit restore leaves out. Sync brings a lot with it:
  * the `Sync` module, the recorder role, `RecorderClaim`
  * `PendingSyncChange`, `ckSystemFields`, `syncHash`
  * the three-case enable flow, the Keychain device ID, APNs
  * the restore trap during onboarding
  * the known limitation about duplicates
  * a CloudKit schema that becomes permanent before the Mac's needs are known
* **The argument for keeping it.**
  * Your original requirement was "iCloud backup, opt-in, as per Sola Design Guidelines".
  * Device backup isn't something the app controls: it's all-or-nothing for the phone, and many people turn it off.
  * The v1.1 Mac needs CloudKit anyway.
  * Keeping it also covers restoring onto a phone that was set up as new.
* **Options:**
  * **(a) Keep CloudKit in v1.** Apply the sync fixes listed under T1 in the Stage 8 report.
  * **(b) Move CloudKit to v1.1.** v1 relies on device backup plus export. About 15 findings go away. Two things would need checking: whether the SwiftData folder is included in device backups, and whether location permission survives a restore. Note that the JSON export can't be imported in v1, so it isn't a backup on its own.
* **Note:** this reverses part of your D1 decision and your original requirement, so it needs your answer.

### A2. Confirm the "Delegated" decisions
* **Sources:** S5-R2 / IC-R6, S7-M20.
* **Problem:** I made five decisions on your behalf in revision 2, and nothing tracks your confirmation:
  * import only your own Google format
  * milestones A–D
  * best-effort arrival notifications with no timer
  * path length before Apple routing for vehicle distance
  * statistics computed on demand
* **Also unsettled:** the reviewers ask which milestone each Goal belongs to.
* **Options:** confirm them all, or name the ones to change.

### A3. The day-by-day rebuild: defer it, contain it, or extend it?
* **Sources:** S8-1 and tension T3; IC2; S6-#3; S7-M2; S9-M18, M19.
* **Problem:** the rebuild only runs after an algorithm version change, and v1 ships without one. Every review round adds more rules to it: watermarks, day boundaries, time zones, kinds of pin. The reviewers also found that its stated reason (Alternative V) contradicts the builder spec.
* **Options:**
  * **(a) Defer.** Build it with the first version bump after Milestone A. Until then, a Diagnostics action rebuilds a chosen range.
  * **(b) Contain.** "Run the live-window builder over older windows," which needs no new rules.
  * **(c) Extend (IC2).** Split pins into *anchored* (ID only) and *fixed* (times too), then rebuild every day.
* **Applies under every option:** give an ongoing pinned leg the same end-time exception that visits have.

### A4. What does "delete" keep?
* **Sources:** S7-M4, M5; S6-#5; IC3; S5-R3, Z6; S8-4 and tension T5.
* **Problem:** removed rows keep their coordinates, both on the phone and in iCloud.
* **Options:**
  * **(a) Tombstone (recommended by Stage 8).** Keep only the ID and times, and clear coordinates, path, place and names. No hard delete. Rows that start in a deleted range are tombstoned whole. Removed rows also count for the import overlap rule, so a re-import can't bring them back.
  * **(b) Hard delete (Stage 7 M4).** Rows are fully removed, with CloudKit deletes. The cost: a re-import brings back deleted imported history.
* **Both reviewers reject IC3's new "not a stop" correction verb** for v1, as scope creep.

### A5. Choose the bundle ID prefix
* **Sources:** S9-M30, Nit 27.
* **Why now:** it is permanent, and phase 0 can't start without it. The CloudKit container follows from it.

### A6. Battery metric
* **Source:** S7-M12.
* **Problem:** Settings → Battery shows each app's *share* of the battery used, not a percentage of full capacity **(verify)**. So "3% per day" depends on how much you used the phone that day.
* **Options:**
  * **(a)** App share × that day's total drain.
  * **(b)** A share-based target, with its own justification.

---

## Blockers

### B1. The live window deletes or duplicates restored and imported history
* **Sources:** S5-IC1, S7-B1, S9-B1 (three independent finds), plus S7-M1, which is related.
* **Problem:**
  * Every pass rebuilds the last 48 hours from this phone's raw data, and deletes unpinned rows it doesn't reproduce.
  * After a restore, or an import covering recent days, those rows have no raw data behind them. They get deleted or covered by a gap, and with backup on the deletions upload to iCloud.
  * Related: raw data that arrives more than 48 hours late (motion copy, pre-unlock buffer) is never processed.
* **Proposed fix (Stage 8 findings 2 and 3), one rule:**
  * The timeline stage covers the earlier of "now minus 48 hours" and "the earliest raw row inserted since the last pass".
  * It never reaches back before `rawCoverageStart`, the first raw event on this phone, which is reset on restore.
  * It is extended to visit boundaries.
  * Import accepts only elements that end before `rawCoverageStart`.
  * Imported rows get UUIDv5 IDs made from kind, start and end. A re-import rewrites the same rows, and removed ones stay removed.
* **What this removes:** the 50% overlap rule for imports and the `skippedOverlap` counter. `source` doesn't need to be in the builder's snapshot.

### B2. The package declares no library products
* **Source:** S9-B2.
* **Problem:** without library products, the app target can't link any module.
* **Fix:** declare `.library(name: "SolaPathKit", targets: [...])` with every module the app imports, and none for `TestSupport`.

### B3. Geocode jobs fail permanently after a few minutes offline
* **Source:** S9-B3.
* **Problem:** eight attempts with a delay that doubles from 2 seconds add up to about 510 seconds. After one flight, places stay "Unnamed place" for good.
* **Fix:**
  * `.network` and `.throttled` errors don't count as attempts.
  * The queue pauses while offline (`NWPathMonitor`).
  * Processing passes skip network jobs while offline.

---

## Major

Some findings depend on a decision above, and their fixes change with it. Each such finding says which.

### Data and behaviour rules

| # | Finding | Sources | Proposed fix |
| --- | --- | --- | --- |
| M1 | **Sync enable sequence is broken** (depends on A1). A new phone fetches the old phone's `RecorderClaim` and loses its own role. A `zoneNotFound` error re-uploads everything after the user deleted the iCloud copy. Turning backup off leaves stale sync metadata behind. Deleting `PendingSyncChange` rows can race with new changes. | S9-M12, S5-R1, S7-M6, S7-N28, IC9, S6-#15 | Write the enable sequence out step by step, and ignore claims fetched while taking the role. Treat `zoneNotFound` the same as a deleted zone. Reset the metadata on disable. Role loss sets `recordingPaused` (S8-10). Add a `RecorderClaim` mapping in which the server copy wins. Delete pending rows only up to when the batch was built. |
| M2 | **Restore is a trap** (depends on A1). Onboarding starts recording, so a restore always lands in the "both copies exist" case. | S5-Z2, S6-#2, S7-M7, IC-R3 | Add a "Restore from iCloud?" step to onboarding before recording starts. "Data on this phone" means computed rows or edits. No third "merge" choice (S8-5). |
| M3 | **Merging or retiming leaves legs inside visits.** Nothing triggers a pass after an edit. | S7-M3, S9-M7 | `StoreWriter` sets `isRemoved` on the legs and gaps a merge or retime covers, in the same save. The time editor is limited to the span between the neighbouring visits. Add `RunReason.userEdit`. |
| M4 | **Missing fields and owners.** `Visit.googlePlaceID` doesn't exist. Onboarding sets Home before any `Place` exists. "I'm at home now" needs a location fix that the UI can't get. | S5-R4, IC-R2, IC-R3, S7-M10, S9-M8, M9 | Add `Visit.googlePlaceID`. Add `StoreWriter.setHome(at:)`, which creates the place, as the one exception to "only `PlaceMatcher` creates places". Add a `CurrentLocationProviding` protocol, implemented by Capture. Cut the Home/Work suggestion from import (S8-8). |
| M5 | **Notification rules are underspecified.** These are unclear: which visits the planner considers (a restore or a new friend place could trigger notifications for old visits), what "outside the city" means, and whether the log key stays stable. City notifications are off for days while imported places are named. Re-tagging conflicts with a "removal wins" rule planned for v1.1. | S9-M10, M11, S7-M13, M9, M17, IC5, IC-R4, IC-R8, S6-#11, #12 | Candidates are native visits that started within the last 6 hours or are still ongoing, minus those already logged. City stays are measured between visits that have a city; visits without a city are ignored. Key the log on the city stay's first visit. While imports are pending, send no "First time" and drop the count from "Welcome back" (S8-7). Imported places get no points-of-interest lookups. Run the naming queue while the app is open. Re-tagging sets `isRemoved = false`. State the city and friend counting rules separately. |
| M6 | **HealthKit details.** "Not available yet" looks the same as "no samples". Apple Watch samples arrive late. The spec says "sum of samples" when it means statistics. | S9-M21, S7-M8 | Throw `.unavailable` and keep the job pending. Wait N hours after a leg ends before computing its distance. Reword the spec to say `HKStatisticsQuery` with cumulative sum. |
| M7 | **City key.** "Region" may mean the country. `en_US_POSIX` with MapKit is untested. Nothing checks that two device languages give the same key. | S9-M24, IC-R5 | Decide the fallback key now (`country\|city`). Add the two-language check to the phase 1 gate. Mark the locale choice **(verify)**. |
| M8 | **Battery gates** (depends on A6). Only recording is measured before phase 8. The 5% cap is missing from the gates. | S5-Z3, S7-M12, S6-#9, S9-M27, IC-R13 | One gate definition (S8-20): the chosen metric, a 3% average and a 5% cap, checked at phase 0, at the Milestone A build with the full pipeline, and in phase 8 if sync stays. |
| M9 | **The phase 0 policy comparison is unsound.** The two policies are measured in different weeks. | S6-#6, IC7, S9-M26 | Replay the `driving` week with the GPS samples filtered out, to judge `none` on the same drives. Keep the `none` week for battery only. Separate the policy choice from the routing choice. |
| M10 | **The permanent schema carries unused fields.** A proposed v1.1 compatibility record would add more. | S8-9, S7-M11 | Drop `Place.poiCategory`, `Place.mapItemIdentifier`, `Leg.modeConfidenceRaw` and the `City` coordinates. Reject S7-M11: v1 ignores unknown record types, so v1.1 can use new record types or a new zone. |

### Specification completeness (implementation plan)

| # | Finding | Sources | Proposed fix |
| --- | --- | --- | --- |
| M11 | **Service protocols have no signatures.** The `StoreWriter` API is incomplete, and no writer for raw rows is named. | S9-M1, M2, S6-#14 | Write Swift signatures for every service protocol and its value types. List every `StoreWriter` method, including `appendRaw…`. |
| M12 | **No file-to-phase mapping.** Phase 0 needs code assigned to phases 2 and 4. | S9-M3, S6-#16 | Add a Phase column to each file table. Name the placeholder files phase 0 needs. The phase 1 probe brings its geocoder dependencies forward. |
| M13 | **Paths and missing files.** Package paths aren't repo-relative. No notification stage adapter. No `SolaKit` strings. No resource declarations. A glob is used for fixtures. | S9-M4, IC-R12 | Prefix paths with `SolaPathKit/`. Add `NotificationStage.swift` and the `SolaKit` strings catalog. Declare `.process("Resources")` and `.copy("Fixtures")`. Name the fixture files. |
| M14 | **Module rules still broken in two places,** and testing isn't covered. The `TestSupport` fake engine needs `Sync`. iOS-only code escapes the import check. Capture has no test seams. | S5-R5, IC-R1, S9-M5, M22, M23 | Move the fake engine into `SyncTests`. Add an iOS-SDK boundary build **(verify)**. Put Capture's sources behind `MotionHistorySource` and `PedometerSource` protocols. |
| M15 | **The change stream can't broadcast.** An `AsyncStream` has one consumer. | S9-M6, S7-N34 | `func changes() -> AsyncStream<StoreChange>`, with one continuation per subscriber. |
| M16 | **Permanent formats aren't pinned down:** the CloudKit field types, the UUIDv5 namespace and the name strings. | S9-M13, M14 | Add a field-type table. Write the namespace literal and the exact name strings into the plan. Add a fixed-vector test. |
| M17 | **No Pipeline section.** Stages don't share the wake budget. Nothing keeps the app awake during a pass. `ProtectedDataSignal` semantics are undefined. | S6-#1, #4, #10, S9-M15, M16 | Add a Pipeline subsection, moving text from the NFRs and file entries 65 and 67 into it. Reserve 2 seconds of each wake for the later stages. Add a `BackgroundExecution` protocol. Define the signal's events and what each consumer does on them. |
| M18 | **Timeline details.** These are missing: visit-event pairing, merging cluster visits with event visits, how a centre is chosen, and the motion refinement window. Pinned rows must be cut out before detection, not after. The motion copier's watermark has no rule. Some tests sit in the wrong module. The "Data contracts" reference is broken. | S9-M17, M18, M19, M20, S7-M15, M2, S6-#13 | Add the rules and their constants to `TimelineConfig`. Remove pinned intervals from the input before step 1. Never move the watermark past an open activity. Add `TimelineStageTests`. Fix the cross-reference. |
| M19 | **Gates and verification can't be judged.** Missing: the `PathReplay` match rule and formulas, Health data in traces, a precise distance threshold, the coverage unit and command, and a checklist for each build. | S9-M25–M29, S6-#7, #8 | Define the match rule (overlap ≥ 0.5) and each formula. Say that walking accuracy is measured on the device. Write "every leg within 10%" (or a stated share). Give the full `llvm-cov` command. Tag device-test items with the phase they apply from. Make each gate pass/fail or name its fallback. |

### Document consistency

| # | Finding | Sources | Proposed fix |
| --- | --- | --- | --- |
| M20 | **Phases are used throughout the spec but defined only in the plan.** The policy decision date conflicts between the two. | S7-M14, M16, S6-#7, #8 | Add a pointer and a "Phase" row to the Terms table. Fix the open-questions row. Don't copy the plan into the spec (S8-12). |
| M21 | **The data-loss claim that justifies the custom sync layer isn't verified.** | S7-M19 | Attribute it to the forum threads and add a Risks row **(verify)**, or record a device test. |
| M22 | **Wording overclaims.** The contact-field claim says more than the design does. The Goals say the export includes "edits", but it holds effective values only. | S7-M18, IC-R9 | Correct the wording. |
| M23 | **The rebuild's stated reason contradicts the builder spec.** | S6-#3, S8-1 | Settled by A3. |
| M24 | **"Delete everything" has no owner.** | S5-Z6 | `AppEnvironment` coordinates it, calling `StoreWriter`, `BackupControlling` and the scheduler. |

---

## Nits (grouped)

| Group | Content | Sources |
| --- | --- | --- |
| Wording and sources | Unsourced claims (Timeline history, the `CLGeocoder` deprecation, the export menu path, "gigabytes"), filler phrasing, "you" vs "the user", "Drafting" label, `Spikes.md` name, inconsistent metric wording | S7-N3–N6, N14, N15, N18, N23; S5-R6; IC-R10, IC-R11; S9-N30, N32, N37, N38 |
| Structure | Table cell consistency, cross-references that aren't links, bullet markers, pseudo-headings, alternative letter order, section order, horizontal rules, diagram widths | S7-N7, N8, N22, N24–N26, N29, N31, N32 |
| Small rule gaps | Pinned-row term exception, CUJ 3 naming, CUJ 5 layout, batch size, reinstall consequence, APNs registered while backup is off, storage figures, `PersonContactLink` placement, the in-progress walking interval, the `driving` stop rule, approximate location, Google `distanceMeters` source | S7-N1, N2, N9–N13, N16, N17, N19–N21, N27, N33, N35–N38 |
| Plan details | CryptoKit in Domain, settings defaults, export encoding, simulator name, `--strict` lint, entitlement variants, schema freeze build, imported leg values, recap trigger components, rate limiter reset, `canImport` guard, `Clock` name clash, `.zip` picker, Info.plist generation, enum display strings, CoreMotion prompt, Keychain under `swift test`, `AppTransaction` network call, GPX validation, untested files, heading leftovers, milestone descriptions, vague phase terms | S9-N1–N29, N31, N33–N36, N39 |
| Proposed and rejected by Stage 8 | IC4 fencing with `atomicByZone` (deferred, noted for v1.1), IC6 buffer encryption (stays deferred), IC8 one-time notice (use the Status screen instead), S7-N37 approximate-location mode, S7-N13/N20/N26 polish, `syncHash` (compare fields instead), storing only status-event gaps | S8-13–S8-19 |
| Already in the plan | `HKStatisticsQuery`, reusing a person after a restore, Health denial can't be detected; only the spec wording needs fixing | S7-N39, N40; S8-13 |
| Missing non-goals | English-only v1, an all-history map, widgets/Shortcuts/Live Activities, sharing, the export isn't a restore path | S8-17 |

---

## Traceability

Every round-2 raw finding maps to an item above. "Nits" means the grouped table.

| Stage | Raw finding → consolidated item |
| --- | --- |
| **S5 zoom-out** | Z1→A1 · Z2→M2 · Z3→M8 · Z4→Nits (plan details) · Z5→Nits (Stage 8 group) · Z6→M24 · R1→M1 · R2→A2 · R3→A4 · R4→M4 · R5→M14 · R6→Nits |
| **S5 inventive-catalyst** | IC1→B1 · IC2→A3 · IC3→A4 · IC4→Nits (Stage 8 group) · IC5→M5 · IC6→Nits · IC7→M9 · IC8→Nits · IC9→M1 · IC-R1→M14 · IC-R2→M4 · IC-R3→M2, M4 · IC-R4→M5 · IC-R5→M7 · IC-R6→A2 · IC-R7→M1 · IC-R8→M5 · IC-R9→M22 · IC-R10, R11→Nits · IC-R12→M13 · IC-R13→M8 |
| **S6** | #1→M17 · #2→M2 · #3→A3, M23 · #4→M17 · #5→A4 · #6→M9 · #7, #8→M20 · #9→M8 · #10→M17 · #11, #12→M5 · #13→M18 · #14→M11 · #15→M1 · #16→M12 · #17, #18→Nits |
| **S7** | B1→B1 · M1→B1 · M2→A3, M18 · M3→M3 · M4, M5→A4 · M6→M1 · M7→M2 · M8→M6 · M9→M5 · M10→M4 · M11→M10 · M12→A6, M8 · M13→M5 · M14→M20 · M15→M18 · M16→M20 · M17→M5 · M18→M22 · M19→M21 · M20→A2 · N1–N40→Nits (N34→M15, N28→M1) |
| **S8** | 1→A3 · 2, 3→B1 · 4→A4 · 5→M2 · 6→A4 (iCloud copy) · 7→M5 · 8→M4 · 9→M10 · 10→M1 · 11→M3 · 12→M20, M17 · 13–19→Nits · 20→M8 · T1→A1 · T2→M2 · T3→A3 · T4→B1 · T5→A4 · T6→M5 · T7→A4 · T8→M10 · T9→M1 · T10→M20 · T11→M9 · T12→M14 |
| **S9** | B1→B1 · B2→B2 · B3→B3 · M1, M2→M11 · M3→M12 · M4→M13 · M5→M14 · M6→M15 · M7→M3 · M8, M9→M4 · M10, M11→M5 · M12→M1 · M13, M14→M16 · M15, M16→M17 · M17–M20→M18 · M21→M6 · M22, M23→M14 · M24→M7 · M25–M29→M19 · M30→A5 · N1–N39→Nits |

## Suggested next step

1. Answer A1–A6. A1 matters most: it decides whether about 15 findings need fixing at all.
2. Revision 3 then applies the Blockers and Majors that fit those answers, using Stage 8's simpler fixes wherever it rejected an earlier proposal.
3. After that, a focused re-check of Stage 9 alone should be enough, rather than all five stages again.
