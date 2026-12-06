# Consolidated Review Report: Sola Path

* **Target:** [`docs/designs/sola_path.md`](docs/designs/sola_path.md). The feature spec is lines 1–781; the implementation plan is lines 782–1456.
* **Date:** 2026-11-28
* **Mode:** Consolidated report, all five stages run without stopping
* **Context given to reviewers:**
  * `concepts_brief.md`
  * `docs/context/apple_mkreversegeocodingrequest.md`
  * Dawarich blog post on the Google Timeline export (https://dawarich.app/blog/whats-inside-your-google-timeline-export/, not stored in the repo)
* **Context left out:** three Apple Developer Forum threads. Apple's site served a "Security Verification" page instead of the threads.

## Stage reports

| Stage | Reviewers | Raw result (Blocker / Major / Nit) | Report |
| --- | --- | --- | --- |
| 5. Initial Zoom Out | zoom-out, inventive-catalyst | 0 / 14 / 8 | [zoom_out_report.md](zoom_out_report.md) |
| 6. Comprehension Test | comprehension | 0 / 9 / 9 (the reviewer's own count says 10 / 8) | [comprehension_report.md](comprehension_report.md) |
| 7. Critic Review (lines 1–781) | design, structural, style | 1 / 23 / 52 | [critic_report.md](critic_report.md) |
| 8. Intermediate Zoom Out | zoom-out (×2) | 0 / 10 / 11 | [intermediate_zoom_out_report.md](intermediate_zoom_out_report.md) |
| 9. Implementation Readiness (lines 782–1456) | implementation-readiness, codebase-details, style | 4 / 38 / 22 | [implementation_readiness_report.md](implementation_readiness_report.md) |

There are about 200 raw findings. After merging duplicates they come down to **5 scope decisions, 4 Blockers, 24 Majors and 6 groups of Nits** (listed below).

## Verdict

**The design is not ready to implement.** The reviewers agree that the core architecture holds up:
- three data layers (raw, computed, user edits)
- one effective-value read layer
- stages that read and write saved data
- one writer for computed data
- the `PathReplay` test tool

What fails is the layer around that core. The module graph won't compile. The data model is too incomplete to write `SchemaV1`. Several user actions have nowhere to be stored. The check for "before first unlock" is wrong.

**The main lesson is about scope, not missing pieces.** Stages 6, 7 and 9 propose many new mechanisms: fencing tokens, `DeletedRange` records, reattachment fields, marker zones, a 10-minute timer, a multi-format importer. Stage 8 traced most of them back to two scope choices:
- v1 behaves as if two devices can be active at once
- every algorithm change rebuilds all history

Decide the scope questions D1–D5 **before** fixing anything else. Roughly a third of the Majors then go away or shrink to one sentence each.

**One factual error spread through several findings.** Line 757 says every CloudKit field must exist before the first production deploy, because "production schemas can only grow". The rule actually runs the other way. Fields and record types **can** be added later; only renaming, removing or retyping them is blocked. So many fields don't have to be added to v1 just to "freeze the schema".

---

## Scope decisions for the author (resolve first)

These decisions are yours, and each one changes how many of the findings below need fixing. Each lists the options the reviewers proposed, without a recommendation.

### D1. Is v1 a one-phone backup, or does it already support two active devices?
* **Decision (2026-11-28):** One phone at a time, now in the design.
  * Turning backup on follows three cases: upload; download and claim the role; or ask which data to keep, with no merging.
  * A phone that loses the claim stops recording, discards unsent computed changes and turns backup off.
  * A zone deleted from another device means "stop syncing".
  * Conflicts: the local version wins.
  * Duplicates from an offline old phone are a known limitation.
  * Per-field merging and fencing move to v1.1.
  * Line 757 was corrected: fields can be added after the first deploy.
* **Resolved by this decision:** S5-M2, S5-M3, S6-#6, S7-M6, S7-M7, S8-M1, and the merge part of S9-M5. S9-M4 is now partly resolved: the role-loss path is defined. S5-M12 (raw backup) is listed under Future Improvements.
* **Sources:** S5-M2, S5-M3, S5-M12, S6-#6, S7-M6, S7-M7, S7-M15, S8-M1, S8-N11, S9-M4, S9-M28
* **Problem:** In v1, iCloud is "only a backup", yet several features assume two devices are active at once:
  * the "No: this device only displays and edits" branch (line 465)
  * recorder handover while the old phone is still recording
  * keeping the iCloud copy when backup is turned off and on again
  * per-field merging with device tie-breaks

  These are the source of the duplicate-visit, stale-record and handover-conflict findings.
* **Options:**
  * **One-phone backup.** Remove the line 465 branch. Turning backup on where an iCloud copy exists means "restore and record here". A device that loses the claim stops Capture and drops its unsent computed changes. Turning backup on replaces the iCloud copy (delete the zone, then upload everything). A deleted zone always means "stop syncing, keep local data". Per-field merging, edit races and `RawDay` raw backup move to v1.1. Known limitation: an old phone that stays offline and later reconnects can create duplicates.
  * **Keep two devices in v1.** Add a recorder epoch (fencing token) on every computed record, a conflict rule for `RecorderClaim`, a reconcile step when backup comes back on, a marker for "wipe" vs "stop syncing", and a v1 sync test for edit races.

### D2. What does an algorithm change rebuild?
* **Decision (2026-11-28):** Pinned rows plus a day-by-day rebuild, now in the design.
  * Any visit or leg with an edit or tag is pinned in every run, including the 48-hour window. It keeps its ID and times; only an ongoing visit's end time may still be set.
  * Rebuilds run one day at a time, newest first, and skip days with a pinned row or with no raw data.
  * Overlap means the overlapping time divided by the shorter interval.
  * Deleting a day or range deletes its raw rows.
  * `algorithmVersion` was added to `Leg` and `Gap`.
* **Resolved by this decision:** S7-M2, S7-M3 (the reappearing-day part), S7-N43, S8-M2, S8-M3, and the identity part of S9-M14.
* **Sources:** S7-M2, S7-M3, S7-N43, S8-M2, S9-M14
* **Problem:** Line 322 rebuilds all history that still has raw data whenever `algorithmVersion` goes up. That is why edits and tags can be orphaned, why deleted days can come back, why the ID matcher has to be so careful, and why a rebuild may scan millions of motion rows.
* **Options:**
  * **Forward only.** Algorithm changes apply only to new data (the normal 48-hour window). A Diagnostics action rebuilds a chosen range.
  * **Skip edited days.** A rebuild never touches a local day that has an edit, tag or deletion. Edited days miss algorithm improvements.
  * **Full rebuild plus one rule.** Any visit or leg with an edit or tag keeps its ID and is never merged across, though the builder may still set an open end time. This replaces the narrower fixed-boundary rule at line 334.
* **Applies under all options:** "50% overlap" means the overlapping time divided by the shorter interval.

### D3. How big is the importer?
* **Sources:** S5-M4, S5-M5, S5-M6, S5-M7, S5-N7, S6-#13, S7-M9, S7-M10, S7-M11, S7-M12, S7-N28, S8-M4, S9-M21 to S9-M26
* **Problem:** The importer's format assumptions contradict the supplied article:
  * There is no iOS/Android split.
  * Coordinates appear as degree strings, not `geo:` strings.
  * Legacy Takeout comes as monthly files in year folders.
  * Records.json isn't mentioned.

  Fixing every finding would turn a one-time migration into a general Google-format importer.
* **Options:**
  * **One format.** v1 imports exactly the format of your own export, as confirmed in phase 1. One sentence names the other formats as out of scope. One overlap rule ("skip any imported visit or leg that overlaps an existing one, native or imported") replaces the `externalID` hashing, SHA-256 job keys and byte-offset resume. The existing place matcher handles imported places. A file's UTC offset is stored as a fixed-offset time zone.
  * **General importer.** Detect by structural keys (`semanticSegments`, `rawSignals`, `userLocationProfile`, `timelineObjects`, `visit.topCandidate`), parse every coordinate encoding, accept several files or a folder with one `ImportJob` per file, reject Records.json with a clear message, use a SHA-256 `externalID` that doesn't depend on format, and resolve time zones through geocoding.
* **Optional either way (S5-M5):** use the place names and HOME/WORK labels already in the file instead of geocoding every imported place.

### D4. Where is the v1 scope cut?
* **Sources:** S8-M8, S5-M2 (line 115)
* **Problem:** The Goals treat recording, timeline, editing, import, export, statistics, people, friend prompts, three notification types and opt-in sync with handover as equal v1 scope. Open question line 115 (TestFlight for you, or a public release) is still open, and it decides how much of that is needed.
* **Options:**
  * **First usable build = phases 0–6 plus export and delete.** People, notifications and statistics (phase 7) and sync (phase 8) become follow-on milestones.
  * **Keep everything in v1** as written.

### D5. The 10-minute arrival rule for notifications
* **Sources:** S7-M4, S8-M6 (reviewer tension)
* **Problem:** Nothing wakes the app 10 minutes into a stay, so under the cheap capture policies, "after a 10-minute stay" often means "at departure".
* **Options:**
  * **Drop the rule.** Notify when iOS reports the visit.
  * **Keep it as best effort.** "Sent at the first wake after a 10-minute stay, which can be at departure."
  * **Add a timer.** Schedule a 10-minute local notification on arrival and cancel it on departure. Both Stage 8 reviewers argue against this, because the arrival event itself is often late and the city is often unknown when the arrival is processed.

---

## Blockers

### C1. The module dependency graph won't compile
* **Status (2026-11-28):** Resolved in the design. The author chose dependency boundaries the compiler enforces over merging targets. The fix adds service protocols in `Domain`, wiring in `AppEnvironment`, Capture publishing events, Pipeline taking external stages, and Import writing only visits and legs. It also adds an `--explicit-target-dependency-import-check error` build step. The S5-N4 option to merge targets was not taken.
* **Sources:** S5-M1, S5-N4, S6-#9, S7-N45, S9-B1 (all three Stage 9 reviewers found it on their own)
* **Problem:** The plan breaks the module rules it sets for itself, and line 273 says the compiler enforces those rules. SwiftPM will reject the package.
  * **Capture** reads `RecorderRole` (in Sync) and triggers `PipelineRunner`. Pipeline depends on Capture, which makes a cycle.
  * **Notifications** reads `RecorderRole`.
  * **Import** creates places and geocode jobs, which is Enrichment's job.
  * **`SolaPathUI`** uses Pipeline, Import, Sync, Capture, Enrichment and Notifications, but is allowed only Domain, Store, Stats and SolaKit.
  * **Phase 0** builds Capture, but `RecorderRole` only arrives with Sync in phase 8.
* **Fix:**
  * Define small protocols in `Domain`: `RecorderRoleProviding`, `PipelineTriggering`, `ImportControlling`, `BackupControlling`, `PermissionRequesting`, `DiagnosticsProviding`, and a query for friend-place candidates. `AppEnvironment` injects the concrete types.
  * Capture publishes events through a closure or `AsyncStream`, and the app target forwards them to Pipeline. That removes the cycle.
  * Phases 0–7 use a stub recorder role that always returns `true`.
  * Fix the Code layout table and line 905 to match.
  * Optionally (S5-N4), merge the 12 targets into about 6.

### C2. The data model is too incomplete to write `SchemaV1`
* **Sources:** S6-#4, S7-M16, S8-N4, S9-B2
* **Problem:**
  * Fields are listed by name only, with no Swift types, optionality, defaults or CloudKit types.
  * These have no defined cases or encoding: `DistanceMethod`, `GapReason`, `confidence`, `poiCategory`, `path`, `fieldTimestamps`.
  * These models have no fields: the job models, `NotificationLog`, `WakeLog`, `DailySummary`, `SyncState`, the watermark rows, MetricKit rows, excluded places.
  * `algorithmVersion` is missing from `Leg` and `Gap`.
  * People and tag records are merged field by field but have no `fieldTimestamps`.
  * Friend-place status is stored twice: `PlaceEdit.isFriendPlace` and `PlacePerson.confirmed`.
* **Fix:**
  * Add a table per model: property, Swift type, optional or not, default, index, CloudKit key, and synced or local.
  * List every enum's cases.
  * Keep `PlacePerson.confirmed` as the only friend-place field and delete `PlaceEdit.isFriendPlace`.
  * Correct line 757 (see Verdict). Fields can still be added after the first deploy, but SwiftData needs a complete `SchemaV1` before phase 2.

### C3. Several user actions have no record to store them
* **Sources:** S6-#3, S7-M3, S8-M3, S8-M7, S9-B3
* **Problem:**
  * **Split** has no edit field, and nothing says who creates the second visit.
  * **Deleting a place** has no field to record it.
  * **Deleting a day or range** only marks existing IDs. A rebuild that produces new IDs brings the day back, which breaks CUJ 9.
  * **The raw rows** of a deleted range stay on the phone.
  * **Declining the friend prompt**, and "not yet asked", aren't stored.
  * **Merging** has no defined effect on times and tags.
  * **The delete options in Settings** aren't listed.
* **Fix (the simpler version, from Stage 8):**
  * Deleting a day or range deletes its raw rows and marks its computed rows deleted. With no raw data left, nothing can rebuild it, so no `DeletedRange` record is needed.
  * Add `PlaceEdit.isDeleted`. Define what happens to a deleted place's visits and a deleted person's tags.
  * Drop split from v1.
  * Either drop the automatic friend prompt (the explicit toggle remains) or store its answer.
  * Spell out what merging does.
  * List each delete scope with its `StoreWriter` method.

### C4. The pre-unlock check is wrong, and the store is opened before the first unlock
* **Sources:** S9-B4, S9-M10, S5-M9, S8-N11, S7-N24
* **Problem:**
  * "Protected data isn't available" (`isProtectedDataAvailable`) is false every time the phone locks, not only before the first unlock. Taken literally, most background wakes would write plaintext coordinates to the buffer.
  * `AppEnvironment` builds the `ModelContainer` at launch, which fails before the first unlock.
  * `ModelConfiguration` has no file-protection setting **(verify)**.
  * Buffer lines have no IDs, so a crash during drain duplicates rows.
  * "A few hours" understates how long coordinates can sit there: a phone can stay locked for days after a reboot.
* **Fix:**
  * Detect "before first unlock" by trying to open the store, or by reading a sentinel file with class C protection.
  * Create the container lazily and retry on `protectedDataDidBecomeAvailable`. Until then, write only to the buffer and make pipeline runs do nothing.
  * Set the folder's protection class with `FileAttributeKey.protectionKey` and pass the URL to `ModelConfiguration(url:)`.
  * Give each buffer line a UUID that becomes the raw row's `id`, and insert-or-ignore on drain.
  * Optional (S5-M9): encrypt buffer lines with a public key, so no plaintext coordinates are ever written to disk. Stage 8 rates this as fine to defer.

---

## Major

**Sync and data integrity**

### M1. Sync change tracking and CloudKit mapping
* **Sources:** S5-N5, S6-#5, S9-M1, S9-M2, S9-M3
* **Problem:**
  * Pending changes sit in an in-memory list that is drained after the save, so a kill loses them. Line 440 promises they survive.
  * Three descriptions of how changes reach sync disagree (lines 278, 437–440, 970).
  * Record names are bare UUIDs, so the engine can't tell which model to load.
  * No CloudKit system fields are stored, so every update after the first gets `serverRecordChanged`.
  * Edit record IDs aren't tied to their target, and tag IDs aren't deterministic.
  * Several engine events and per-record errors have no defined action.
* **Fix:**
  * Choose one path that survives a kill: add pending changes to the engine state right after the save, store a `PendingSyncChange` row in the same save, or use SwiftData history.
  * Use record names of the form `<Type>.<uuid>`.
  * Store `ckSystemFields` on each synced model, locally only.
  * Set `VisitEdit.id = visitID`, and use UUIDv5 of (visitID, personID) for tags.
  * Define an action for every engine event and error.
  * Add an `origin: .local | .remote` flag to writes.
  * Optional (S5-M10): compare a content hash so an unchanged upsert creates no pending change.

### M2. The merge rule contradicts itself
* **Sources:** S9-M5, S7-N48
* **Problem:**
  * Line 933 makes `isDeleted == true` win for every record, so nothing can ever be restored.
  * The tests and the Technical Plan imply a timestamp rule instead.
  * "Higher DeviceID" isn't defined.
  * A stored `isDeleted` may clash with SwiftData's `PersistentModel.isDeleted`.
* **Fix:**
  * Make deletes sticky only for people and tags. Edits merge by timestamp.
  * Compare device IDs by `uuidString`.
  * Rename the field to `isRemoved`.
  * Define re-tagging after an untag as creating a new record.

### M3. City keys change with the device language
* **Sources:** S5-M8, S7-M8, S8-N7, S9-M19 (found in four separate reviews)
* **Problem:**
  * Keys are built from names in the device language. After a language change, or during a later import, one city ends up with several keys, which breaks "been here X times".
  * `regionName` may mean the country rather than a state or region **(verify)**.
* **Fix:**
  * Set one fixed `preferredLocale` (documented in the supplied Apple page) on the request that builds the key. Take display names from a request in the device locale.
  * Add a check to the phase 1 geocoder test: the same coordinate must give the same key under two device languages.
  * Defer city merging until real duplicates show up.

### M4. Time zones for imported and native rows
* **Sources:** S7-M12, S9-M20
* **Problem:** `timeZoneID` is required on visits and legs, but:
  * Google exports carry a UTC offset or nothing.
  * `CLVisit` carries no time zone at all.
* **Fix:**
  * Imported rows: a fixed-offset time zone from the export.
  * Native rows: the device's time zone at capture.
  * Optionally, use `MKMapItem.timeZone` from the geocode result.
  * If statistics are computed on demand (M10), nothing needs rebuilding when the zone changes.

**Capture, recorder test and accuracy**

### M5. Capture mechanics that won't work on iOS as written
* **Sources:** S9-M4, S9-M6, S9-M8
* **Problem:**
  * Burst sampling ("60 s every 5 min") isn't possible: iOS doesn't wake a suspended app on a timer.
  * `allowsBackgroundLocationUpdates` isn't set, and no `beginBackgroundTask` is planned.
  * Losing the recorder role never stops visit or significant-change monitoring. Both keep running across launches.
  * The Precise Location step has no API path and no `NSLocationTemporaryUsageDescriptionDictionary` key.
* **Fix:**
  * Redefine burst as continuous low-accuracy updates with a large distance filter while motion says automotive, or use `CLLocationUpdate.liveUpdates` with `CLBackgroundActivitySession`.
  * Set the background flags, and wrap each wake in `beginBackgroundTask`.
  * Call `stopMonitoringVisits()` and `stopMonitoringSignificantLocationChanges()` when the role is lost.
  * Add the Info.plist key, or drop the separate precise-location step.

### M6. The recorder test (phase 0) measures the wrong things and is growing
* **Sources:** S5-M10, S5-N2, S5-N8, S6-#7, S7-M5, S7-N52, S8-M5, S9-M29, S9-M30
* **Problem:**
  * MetricKit doesn't report battery percentage per day **(verify)**, but the phase 0 exit and the battery metric rely on it.
  * Visit miss rate and distance error need code from phases 3–4.
  * The hand-kept diary and the ground-truth trips aren't listed as phase 0 work.
  * Reviewers have proposed adding up to five sampling policies, which leaves too few days per policy to compare.
  * Under the likely `none` policy, the stationary-cluster rule (line 326) has no data, so the 90% visit-detection goal rests on a mechanism with no input.
  * Sync's battery cost is never measured.
* **Fix:**
  * Take battery % from Settings > Battery, logged daily, and treat MetricKit as a proxy.
  * Phase 0 records raw traces, a hand-kept diary and battery. Accuracy is filled in during phases 3–4.
  * Test policies in escalating order (`none` first, adding the next one only if a goal misses), at most two, and ship only the winner.
  * Either limit line 326 to policies that produce points, or cut it.
  * Make the 90% goal a go/no-go item.
  * Run a second battery check with backup on before TestFlight.

### M7. Car distance: build the simple method first
* **Sources:** S8-M10, S7-M17 (attribution)
* **Problem:** Routing with detour splitting is the most complex rule in the design, and it's unconfirmed:
  * MKDirections calls compete with geocoding for the one shared rate limit.
  * The result follows Apple's chosen route, not the one actually driven.
  * The decisions table attributes it to the "Brief", but the brief lists it only as "to confirm".
* **Fix:**
  * Build sampled path length × 1.2 first.
  * Let the phase 4 ground-truth trips decide whether routing is needed, and only for legs that fail.
  * Mark the decisions row "decided by phase 4".

### M8. Notification rules are ambiguous or wrong
* **Sources:** S5-M11, S6-#16, S7-M20, S7-N16, S7-N50, S7-N51, S8-M6, S9-M27
* **Problem:**
  * "Once per visit" fires "Welcome back" at every café during one city stay.
  * Whether N includes the current visit differs between line 502 and CUJ 5.
  * Without Home set, every return home fires a notification.
  * While imported places are still unnamed, "First time in <city>" can be false.
  * The recap's repeat behaviour and empty weeks are undefined.
  * The "6-hour wait" reads like a delay but is meant as a retry window.
* **Fix:**
  * Key the log on (cityID, stay start).
  * Define N as including the current visit, and make lines 74, 179 and 502 agree.
  * Send no city notifications while Home is unset or any imported place is still unnamed, and ask for Home during onboarding.
  * The recap trigger doesn't repeat. Each pipeline run schedules the next one, and a week with no data sends nothing.
  * Reword to "retries an unresolved city for up to 6 hours, then drops it".
  * See also D5.

**Statistics and screens**

### M9. Statistics: the cache isn't needed yet, and screens have no refresh path
* **Sources:** S5-M13, S5-M14, S7-N35
* **Problem:**
  * `DailySummary` adds a pipeline stage and a second copy of the data for a performance problem nobody has measured. The hard queries skip it anyway.
  * Screens read plain structs, so SwiftData's `@Query` observation is lost, and nothing says how a screen updates.
* **Fix:**
  * In v1, compute statistics on demand from `EffectiveTimeline` on a background actor.
  * Add a "range changed" signal that view models observe.
  * Update the Alternative E rationale to reflect what SwiftData still provides.

**Document quality (feature spec)**

### M10. Alternatives: give each rejection its real cost
* **Sources:** S7-B1 (rated Blocker there), S6-#1, S6-#11, S7-M17, S7-M18, S8-N2, S8-N10
* **Problem:**
  * A, B, E, F and G are rejected by restating the decision ("iOS 27 only", "wants an app of their own").
  * G's own Pros undercut it: every API the design needs exists in iOS 26.
  * Attribution labels ("by author", "in review", "in drafting", "Brief") are undefined and sometimes wrong. For example, continuous GPS was rejected in review, not by the author.
  * Alternatives from the brief were dropped silently: Significant Locations / Journaling Suggestions, the country-boundary file, the hashed person key.
* **Severity:** Stage 8 rates this Nit and Stage 7 rates it Blocker. This report treats it as Major: a scope preference is a valid reason, as long as it names the cost it accepts.
* **Fix:**
  * Give each rejection one honest line. For A: "personal project; owning the data model and roadmap is the point". For G: "one OS version to test for a solo v1; the lost reach is accepted".
  * Link `concepts_brief.md` and define the attribution labels once.
  * Add a one-line Significant Locations entry, and settle the country-boundary file in Non-Goals.
  * Fold the small internal alternatives (N, P, S, T) into a table.

### M11. Collect the risks in one place
* **Sources:** S7-M1, S8-N1
* **Problem:** Risks are scattered through the document. These have no mitigation:
  * App Review of "Always" location
  * losing CoreMotion history after 7 days with no wake
  * CloudKit throttling on the first upload
* **Fix:** Rename Open Questions to "Open Questions and Risks". Each item points to where the document already handles it. Add only the missing items.

### M12. The privacy and network claims disagree
* **Sources:** S5-N6, S6-#10, S7-M19, S7-N17, S9-M37
* **Problem:**
  * "All data stays on the phone" contradicts sending coordinates to Apple's geocoder and routing service.
  * HealthKit is listed as a network call.
  * Map tiles, the points-of-interest search and push notifications are missing from the list.
  * The proxy check can't attribute system daemon traffic to the app.
* **Fix:**
  * Keep one list: Apple Maps services (tiles, geocoding, points-of-interest search when on, routing), plus CloudKit and push when backup is on. Point to it from lines 35 and 82.
  * Reword line 17.
  * Call it a "target" privacy label.
  * Reword the proxy check as an allowlist check covering a recorded day, one import and one export.

### M13. Terms are undefined or inconsistent
* **Sources:** S6-#2, S6-#18, S7-M21, S7-M22, S7-N21, S7-N25
* **Problem:**
  * "Trip" is used throughout, but only `Leg` exists in the data model.
  * The UI label "Vehicle" is never mapped to `automotive`.
  * `slc` is never explained.
  * "Gap" is used in its everyday sense and as the entity name.
  * Photos and notes are called v1.1 in one place and future work in others.
* **Fix:**
  * Define "a trip is the sequence of legs between two visits; each leg has one mode", and use "leg" wherever one mode is meant.
  * Add one sentence mapping "Vehicle" to `automotive`.
  * Rename the heading to "Room for future features".

### M14. Goals and success metrics don't measure what they claim
* **Sources:** S7-M13, S7-M23, S9-M36
* **Problem:**
  * "Walking within 5% of Health" compares HealthKit with itself.
  * "Every visit is assigned a city" is stated as absolute, but geocoding can fail.
  * The three descriptions of the export disagree.
  * The success metrics drop the goals' conditions ("any 7-day period", "longer than 2 km").
* **Fix:**
  * Compare per-leg walking distance with ground truth, and check the pedometer fallback with Health turned off.
  * Reword the absolute goals to what the design can guarantee.
  * Restate each metric so it matches its goal exactly.

### M15. The Detailed Implementation Plan repeats the Technical Plan, and the copies disagree
* **Sources:** S8-M9, S5-N1, S5-N3
* **Problem:** Rules and constants are written twice, and the second copy adds behaviour found nowhere else:
  * a reset after 20 successful requests
  * an in-memory change list
  * a coordinates toggle in the diagnostics export

  Several findings are just this drift. The plan also specifies whole files for code that phases 0–1 may change.
* **Fix:**
  * Each file entry gives its job in one or two lines and points to the Technical Plan for the rules.
  * Constants live only in `TimelineConfig`, labelled as starting values.
  * Drop entries that carry no design decision (assets, `.gitignore`, logging).
  * Mark entries that depend on phase 0/1 results, such as business names, and describe them only at module level for now.

### M16. The schema deploy gate and the encryption note point at things that don't exist
* **Sources:** S6-#12, S7-M14, S7-M15, S9-M30
* **Problem:**
  * Line 757 gates the production deploy on a "sync spike" that isn't defined anywhere, and line 800 names a different gate.
  * Line 102 says encrypted fields "remain an option", but the decisions table says they were rejected.
* **Fix:**
  * Use one name for the tests ("test", not "spike").
  * Define the sync test, scoped by D1, and use one deploy gate in both places.
  * Change line 102 to point to Alternative I.

**Implementation plan details**

### M17. Settings and status events have nowhere to be stored
* **Sources:** S6-#14, S6-#15, S7-N46, S8-N6, S9-M12, S9-M13
* **Problem:**
  * No settings have storage, keys or defaults.
  * Pause, permission loss and entering excluded places aren't recorded anywhere.
  * A force-quit (motion continues, location stops) never produces a gap.
  * Several settings serve no stated goal.
* **Fix:**
  * Add an `AppSettings` type backed by `UserDefaults`, not synced, with a copy readable before the first unlock for the keys Capture needs.
  * Add a raw `RawStatusEvent` model for pause, resume and permission changes, and include it in the timeline input.
  * Add a gap reason for "location missing while motion is present".
  * Fix retention at 365 days, take units from the locale, fix the recap at 19:00, and defer excluded places ("pause recording" covers the need).

### M18. Timeline builder and provider contracts are undefined
* **Sources:** S9-M14, S9-M15, S9-M16
* **Problem:**
  * `TimelineInput` and `TimelineOutput` have no fields.
  * Legs have no centre, so "within 150 m" doesn't apply to them, and gap IDs aren't stable.
  * Pedometer queries return one total per call, so hours-long rows can't be split across legs.
  * The provider protocols have no Swift signatures or error types.
* **Fix:**
  * Write out the structs.
  * Leg identity: same from/to visits plus time overlap. Gap identity: UUIDv5 of start and reason.
  * Query the pedometer per motion interval, with the first watermark 7 days back.
  * Give full `async throws(...)` signatures.

### M19. Job queue, background tasks and pipeline concurrency are underspecified
* **Sources:** S7-N44, S9-M17, S9-M18, S9-M28
* **Problem:**
  * Jobs have no retry limit or terminal state, so an empty geocode result retries forever.
  * Nobody is named as creating `DistanceJob`.
  * `requiresExternalPower` is a Bool, not a preference.
  * There's no expiration handler, no `setTaskCompleted`, and no rule for triggers that arrive during a run.
* **Fix:**
  * Add `maxAttempts`, a `failedPermanently` status and a "no address" result.
  * Name who creates each job type.
  * Give explicit task parameters.
  * Use one write actor, with one follow-up pass if a trigger arrives mid-run.

### M20. App startup order is wrong, and notification setup is missing
* **Sources:** S9-M7
* **Problem:**
  * "Start LocationCapture before anything else" can't work: it needs the store and the role.
  * `registerForRemoteNotifications()` is never called, so `CKSyncEngine` pushes don't arrive.
  * There's no `UNUserNotificationCenterDelegate`, so tapping the recap does nothing.
* **Fix:** State the order: build the environment, start capture, register background tasks, set the notification delegate, register for remote notifications.

### M21. Package platform and build details
* **Sources:** S9-M9, S9-M11, S9-M35
* **Problem:**
  * iOS-only APIs (`BGTaskScheduler`, `UIApplication` notifications, the contact picker) aren't guarded, so `swift build` on macOS fails.
  * Codable enums stored directly in `@Model` don't filter reliably in `#Predicate`.
  * There's no case for "no mode" (shown as "Moving").
  * Package code can't reach the app target's strings and resources, so plural rules won't apply ("1 times").
* **Fix:**
  * Add `#if os(iOS)` guards.
  * Store enums as raw strings with computed accessors, and add `.unknown`.
  * Give each package target its own localization with `Bundle.module`, and make SolaKit the single source for colours.

### M22. Test infrastructure and verification are incomplete
* **Sources:** S6-#8, S6-#17, S8-N5, S9-M31 to S9-M34, S9-M38
* **Problem:**
  * The PathReplay trace format and the meaning of "regression" are undefined.
  * The Diagnostics export contains no raw rows.
  * `CKSyncEngine` is a final class, so a fake engine needs a protocol wrapper.
  * Some test targets have no files.
  * Many components have no tests.
  * The coverage and lint commands are incomplete.
  * The fixture policy contradicts itself.
* **Fix:**
  * Document the trace and expected-output schemas.
  * In Debug and TestFlight builds, Diagnostics exports raw rows with coordinates.
  * Add a `TestSupport` target with the fakes and a `SyncEngineProtocol`.
  * Add the missing test files and complete the commands.
  * Allow only synthetic fixtures in the repo.

### M23. The phase plan needs pass/fail gates
* **Sources:** S9-M30, S9-N15, S9-N16
* **Problem:**
  * Phase exits are lists of things to collect, not pass/fail conditions.
  * The bundle prefix is needed in phase 0, not "before TestFlight".
  * Phase 0's schema is replaced in phase 2.
  * No file holds the geocoder test results.
  * `OnboardingFlow` has no phase.
* **Fix:**
  * Give each phase a pass/fail gate.
  * Decide the prefix before phase 0, or add the iCloud capability only in phase 8.
  * Export phase 0 traces, then wipe the store, until `SchemaV1` is frozen.
  * Name the geocoder test file, and assign onboarding to a phase.

### M24. Device ID, Keychain and recorder edge cases
* **Sources:** S7-N49 (answered at line 1021), S9-M4, S9-N20
* **Problem:**
  * The Keychain accessibility class for the device ID isn't given.
  * Nothing defines what happens on the first enable when no claim exists.
  * Keychain items surviving a reinstall is observed behaviour, not documented by Apple.
* **Fix:**
  * Use `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
  * Claim automatically when no claim exists, using a fixed record name.
  * Write "normally survives", and add a reinstall check to `DeviceTests.md`.
  * Line 447 points to line 1021.
  * The rest depends on D1.

---

## Nits (grouped)

| Group | Content | Sources |
| --- | --- | --- |
| **Wording and claims** | Vague or rhetorical phrases ("buried in settings", "the rule that holds the design together"), unsourced figures ("several GB", "about 20 regions"), and wrong claims: "API forced by iOS 27" (the API exists from iOS 26), "makes the history permanent" (it's deleted after 365 days). | S7-N1, N11, N12, N22, N23, N41; S9-N14 |
| **Structure and format** | H3 vs H2 headings, list marker style, diagram widths, field lists in prose, Problem section containing the solution, CUJ steps in the wrong order, links to `concepts_brief.md`, `docs/` capitalisation, "you" vs "the user". | S7-N2 to N10, N37 |
| **Consistency between two places** | Recap example vs contents, "geocoded once" vs refresh, test boundaries at exactly 250 km/h and 3 h, "four helpers" (only three), day assignment vs its test, the sampling picker's screen and build type, tests in files named for other subjects. | S7-N14, N16, N20, N26, N31, N32; S9-N1 to N4, N21 |
| **Small technical gaps** | `TimelineItem` leaves out gaps; a restored phone duplicates `Person` when picking a contact; the simulator name; entitlement values and required-reason codes; "delete everything" scope; address-field deadline; navigation entry points; Xcode project creation; recap time zone rescheduling may be unnecessary; HealthKit can't reveal read denial; rate limiter backoff factor; the `.other` enum also being a user choice; path size cap; fixture comparison metric; storage estimate leaving out motion rows. | S7-N29, N30, N33, N34, N36, N39, N40, N42, N43; S9-N5 to N13, N17 to N19, N22 |
| **Simplifications** | One GPX file instead of one per day; strings in `Localizable.xcstrings` instead of `ImportInstructions.json`; drop the "author first chose this option" history. | S8-N8, N9; S7-N38 |
| **Proposed and rejected by Stage 8** | Accuracy-weighted place matching with moving centres, place IDs per day in `DailySummary`, an adaptive rate limiter, bringing back the grid-cell city cache, and more full-format alternatives. Record each as "not doing" in one line, or ignore. | S7-N47, S7-N35, S7-N40, S7-M8 (grid part), S7-M18; S8-N3 |

---

## Traceability matrix

Every raw finding maps to one consolidated item. "Nits" means the grouped Nits table above.

| Stage | Raw finding → consolidated item |
| --- | --- |
| **S5** | M1→C1 · M2→D1 · M3→D1 · M4→D3 · M5→D3 · M6→D3 · M7→D3 · M8→M3 · M9→C4 · M10→M6 (sync cost), M1 (hash) · M11→M8 · M12→D1 (v1.1) · M13→M9 · M14→M9 · N1→M15 · N2→M6 · N3→M15 · N4→C1 · N5→M1 · N6→M12 · N7→D3 · N8→M6 |
| **S6** | #1→M10 · #2→M13 · #3→C3 · #4→C2 · #5→M1 · #6→D1 · #7→M6 · #8→M22 · #9→C1 · #10→M12 · #11→M10 · #12→M16 · #13→D3 · #14→M17 · #15→M17 · #16→M8 · #17→M22 · #18→M13 |
| **S7** | B1→M10 · M1→M11 · M2→D2 · M3→C3, D2 · M4→D5 · M5→M6 · M6→D1 · M7→D1 · M8→M3 · M9→D3 · M10→D3 · M11→D3 · M12→M4 · M13→M14 · M14→M16 · M15→M16 · M16→C2 · M17→M10, M7 · M18→M10 · M19→M12 · M20→M8 · M21→M13 · M22→M13 · M23→M14 · N1–N12→Nits · N13→M14 · N14→Nits · N15→M8 · N16→M8 · N17→M12 · N18→M11 · N19→M3 · N20→Nits · N21→M13 · N22, N23→Nits · N24→C4 · N25→M13 · N26→Nits · N27→M15 · N28→D3 · N29–N34→Nits · N35→M9, Nits · N36→Nits · N37→Nits · N38→Nits · N39→Nits · N40→Nits · N41–N43→Nits (N43 also D2) · N44→M19 · N45→C1 · N46→M17 · N47→Nits · N48→M2 · N49→M24 · N50→M8 · N51→M8 · N52→M6 |
| **S8** | M1→D1 · M2→D2 · M3→C3 · M4→D3 · M5→M6 · M6→M8, D5 · M7→C3 · M8→D4 · M9→M15 · M10→M7 · N1→M11 · N2→M10 · N3→Nits · N4→C2 · N5→M22 · N6→M17 · N7→M3 · N8→Nits · N9→Nits · N10→M10 · N11→D1, C4 |
| **S9** | B1→C1 · B2→C2 · B3→C3 · B4→C4 · M1→M1 · M2→M1 · M3→M1 · M4→M5, M24, D1 · M5→M2 · M6→M5 · M7→M20 · M8→M5 · M9→M21 · M10→C4 · M11→M21 · M12→M17 · M13→M17 · M14→M18, D2 · M15→M18 · M16→M18 · M17→M19 · M18→M19 · M19→M3 · M20→M4 · M21–M26→D3 · M27→M8 · M28→M19, D1 · M29→M6 · M30→M23, M16 · M31→M22 · M32→M22 · M33→M22 · M34→M22 · M35→M21 · M36→M14 · M37→M12 · M38→M22 · N1–N14→Nits · N15→M23 · N16→M23 · N17–N19→Nits · N20→M24 · N21→Nits · N22→Nits |

## Suggested order of work

1. Decide D1–D5. Each one removes or simplifies a set of later items.
2. Fix the Blockers C1–C4, using the simpler fixes that your D1–D3 answers allow.
3. Correct line 757: CloudKit fields can be added later.
4. Fix the sync and data-integrity Majors (M1–M4), then the capture and recorder-test Majors (M5–M8).
5. Fix the document-quality Majors (M10–M16), then the implementation-plan Majors (M17–M24).
6. Re-run Stage 9 (the implementation readiness check) once on the revised plan.
