# Goldfish Review Report: Stage 8, Intermediate Zoom Out (round 2)

**Target:** `/Users/christophschneider/Documents/Code/app_path/docs/designs/sola_path.md` (revision 2, lines 1-1200, the full file)
**Mode:** REVIEW. **Standard:** `zoom-out-standard.md`.
**Inputs:** the Stage 5 report (`zoom_out_report.md`), the Stage 6 report (`comprehension_report.md`) and the Stage 7 report (`critic_report.md`).

## Reviewer Status

| Reviewer | Status |
| --- | --- |
| `egm-zoom-out` (instance A) | completed |
| `egm-zoom-out` (instance B) | completed |

**After removing duplicates:** 0 Blockers, 9 Majors, 11 Nits, and 12 tensions between stages.

**Scope of this stage:**
- Whether the fixes Stages 5-7 propose push scope or complexity the wrong way.
- Altitude problems that Stage 5 missed.

Stage 5 findings are not repeated. Both instances agree with Z1, Z4 and Z5, and instance B also agrees with R5 and R7.

**The main point:** Z1 decides whether CloudKit ships in v1. It is still the largest simplification available. If it is adopted, about 15 of the sync fixes from Stages 5-7 are no longer needed (see tension T1). The author should decide Z1 before revision 3 applies any sync fix.

**Checked against the text:**
- Line 1080 already uses `HKStatisticsQuery` with a cumulative sum.
- Line 1136 already offers to reuse a person after a restore.
- Line 1131 puts setting Home before the optional import.
- Line 105 promises that with backup off, the app connects only to Apple Maps.
- Nothing in the design reads `poiCategory`, `mapItemIdentifier`, `modeConfidenceRaw` or `City.latitude`/`City.longitude`.

---

## Blocker

None.

---

## Major

### 1. The day-by-day rebuild keeps growing, and the proposed fixes add more to it. Defer it, or reuse the live-window rule
- **Reviewer lens:** `egm-zoom-out` (A and B)
- **Affected scope:** lines 275, 409, 433-437, 559 (`rebuildOldestFinishedDay`), 649, 860-870, 907, 925, 1065, 1113-1114, 1165, 1171
- **Fixes concerned:**
  - Stage 7 M2: day-boundary and time-zone rules, and "a row that crosses into a skipped day counts as pinned"
  - Stage 5 IC2: two kinds of pin (anchored and fixed), and rebuild every day
  - Stage 6 #3 and #13
- **Problem:**
  - The rebuild only runs after `algorithmVersion` goes up, and v1 ships without any such change.
  - Each review round adds more to it: a watermark, skip rules, day-boundary rules, now a third reason to pin a row and a second kind of pin.
  - All of this is permanent behaviour around synced rows, written for an algorithm change that doesn't exist yet.
  - Before the App Store release the author is the only user, and `PathReplay` already covers tuning.
  - Deferring loses nothing: raw data is kept 365 days and every row carries `algorithmVersion`.
- **Suggested fix:** choose one of these.
  - **(a) Defer.** Move the rebuild to Future Improvements and build it with the first version bump after Milestone A. A smaller form is forward-only processing plus a Diagnostics action, "rebuild this range" (round 1's D2 option).
  - **(b) Contain.** Describe the rebuild as "run the live-window builder over older windows, each extended to visit boundaries as line 408 already says". That one sentence answers M2's boundary question without adding rules.
- **In either case:**
  - Reject M2's "crossing row counts as pinned" rule.
  - Reject IC2's two kinds of pin. Take only IC2's smallest version: an ongoing pinned leg gets the same end-time exception that visits have (line 424).

### 2. Three overlapping watermark proposals: merge them into one range rule
- **Reviewer lens:** `egm-zoom-out` (A and B)
- **Affected scope:** lines 315, 370, 390-396, 408, 559, 649, 669
- **Fixes concerned:**
  - Stage 7 B1 and Stage 5 IC1: `rawCoverageStart`, imported rows treated as occupied time, and `source` added to the builder's snapshot
  - Stage 7 M1: a separate "dirty-from" watermark
- **Problem:** Applied side by side, these fixes add two `PipelineState` keys and two overlapping rules that protect imported rows.
- **Suggested fix:** one rule, in one sentence.
  - The timeline stage works from the earlier of "now minus 48 hours" and "the earliest raw row inserted since the last pass". It never goes before `rawCoverageStart`, and it is extended to visit boundaries.
  - Import accepts only elements that end before `rawCoverageStart`. Imported rows then never fall inside the builder's range, so "imported rows count as occupied" and `source` in the snapshot are not needed.
  - If Z1 is adopted, there is no CloudKit restore, so `rawCoverageStart` only has to handle import.

### 3. Give imported rows fixed IDs instead of the 50% overlap rule
- **Reviewer lens:** `egm-zoom-out` (B)
- **Affected scope:** lines 87, 208, 555 (`skippedOverlap`), 669, 1089, 1167
- **Problem:** Three findings each patch the overlap rule separately:
  - Stage 5 R3: removed or merged imported rows come back on re-import
  - Stage 7 N15: "more than 50%" here, but "50% or more" in the builder
  - Stage 7 B1: imported rows against native rows
- **Suggested fix:**
  - Give each imported visit or leg a UUIDv5 ID made from its kind and its start and end times. A re-import then rewrites the same rows.
  - A removed row keeps its edit with `isRemoved` set, so it stays removed. That closes R3 without a new rule.
  - Handle overlap with native rows through the coverage cutoff in finding 2, not through geometry.
  - Drop the `skippedOverlap` counter.
  - Accepted limitation, to state: a later export whose times have shifted is not deduplicated. The goal at line 87 covers only "the same file twice".

### 4. Deleting: use one tombstone rule, and reject IC3's new verb and M4's hard delete
- **Reviewer lens:** `egm-zoom-out` (A and B; the two instances differ on hard delete, see below)
- **Affected scope:** lines 102, 129, 248-256, 565-577
- **Fixes concerned:**
  - Stage 5 IC3: a "correction" verb that lets neighbouring rows merge, plus clipping rows at range edges
  - Stage 7 M4: clear the location fields, and hard-delete rows on deleted days
  - Stage 6 #5: document what stays after a delete
- **Problem:**
  - IC3's correction verb is a new user feature that needs new builder behaviour. It sits right next to the "splitting a visit" non-goal (line 129).
  - The privacy gap can be closed without it: removed rows currently keep their coordinates.
  - Instance A would adopt all of M4, including the hard delete. Instance B notes that hard-deleting imported rows removes their tombstone, so a re-import brings them back. That reopens R3 and breaks finding 3. Instance B's point holds.
- **Suggested fix:** one rule.
  - Every remove or delete keeps the ID and times as a tombstone, and clears the coordinates, path, `placeID` and names. This is M4's first bullet only.
  - Delete-a-day also deletes the raw rows, as it already does.
  - At range edges, rows that start inside the range are tombstoned whole. No clipping.
  - CUJ 9 states what survives a delete.
  - Move the correction verb to Future Improvements, next to splitting a visit.

### 5. Stage 7 M7's third restore choice brings back merging, which the design ruled out
- **Reviewer lens:** `egm-zoom-out` (A and B)
- **Affected scope:** lines 241, 626-632 (line 632 says "There's no merging"), 852-858
- **Fix concerned:** Stage 7 M7, third bullet: "download the iCloud history and keep the newer local days".
- **Problem:** This merges two data sets. Alternative U and round-1 D1 rejected merging for v1. It also makes the real fix, restoring during onboarding, look optional.
- **Suggested fix:**
  - Take only M7's first two bullets, which match Z2: a "Restore from iCloud?" onboarding step before recording starts, and "data on this phone" defined as computed rows or edits.
  - Drop the third choice.
  - If Z1 is adopted, none of this is needed.

### 6. Stage 7 M5's fix breaks the privacy goal when backup is off
- **Reviewer lens:** `egm-zoom-out` (A and B)
- **Affected scope:** lines 102, 105, 576, 634, 742, 1196
- **Fix concerned:** Stage 7 M5: "always check for the `SolaPath` zone and delete it" when an iCloud account is available.
- **Problem:** Line 105 promises that with backup off, the app connects only to Apple Maps. The privacy proxy check at line 1196 would flag a CloudKit query.
- **Suggested fix:** either of these.
  - **Instance B's fix, the simplest:** change line 102 to "includes the iCloud copy while backup is on". When the user turns backup off and keeps the iCloud copy (line 634), tell them it can be removed in iOS Settings → iCloud → Manage Storage. No new code.
  - **Instance A's fix, if line 102 must stay as written:** store a local flag, `iCloudCopyKept`. "Delete everything" contacts CloudKit only when that flag is set.
- If Z1 is adopted, neither is needed.

### 7. Import naming backlog: shrink it before adding location-based rules
- **Reviewer lens:** `egm-zoom-out` (A and B)
- **Affected scope:** lines 88, 141, 206, 221, 447-449, 462, 682
- **Fixes concerned:**
  - Stage 7 M9: block only the cities whose nearby imported places are still unnamed
  - Stage 5 IC5: block only within about 50 km, and move those jobs to the front of the queue on arrival
- **Problem:**
  - Both fixes add a distance rule to the notification planner and an exception to the queue order.
  - The backlog is bigger than it needs to be: each imported place also gets a points-of-interest request.
- **Suggested fix:**
  - Imported places skip the points-of-interest request. Look up business names only for native places, or when a place's detail screen opens. That cuts import naming to about one request per place.
  - Keep M9's "run the queue while the app is in the foreground, and show progress".
  - While any imported place is still `pending`:
    - don't send "First time in X"
    - send "Welcome back to X" without the count
  - No radius rule and no reordering on arrival.

### 8. The Home/Work suggestion from import repeats onboarding, and the proposed fix for it adds a model
- **Reviewer lens:** `egm-zoom-out` (B)
- **Affected scope:** lines 172, 207, 505, 571, 660, 671, 1091, 1131
- **Fix concerned:** Stage 5 IC-R2, which proposes a new local model to hold imported HOME/WORK labels.
- **Problem:**
  - Onboarding sets Home (line 172) before the optional import (line 1131), so "if none is set yet" almost never applies to Home.
  - No rule uses Work; notifications use Home only.
- **Suggested fix:**
  - Cut the import suggestion: CUJ 4 line 207, import step 7 at line 671, and the `frequentPlaces` parsing at lines 660 and 1091.
  - IC-R2's model is then not needed.
  - If the author wants to keep the suggestion, store the label in the existing `ImportJob` row.

### 9. The permanent CloudKit schema gets fields and records with no current use
- **Reviewer lens:** `egm-zoom-out` (A and B)
- **Affected scope:** lines 112-114, 462, 525, 527, 528, 857, 916-921, 941-944
- **Problem:**
  - Fields can be added after the production deploy but never removed (line 916). Still, `SchemaV1` carries fields that nothing reads:
    - `Place.poiCategory` and `Place.mapItemIdentifier`
    - `Leg.modeConfidenceRaw`
    - `City.latitude` and `City.longitude`
  - Stage 7 M11 adds a permanent `SyncProtocol` / `minClientVersion` record, plus v1 client logic, to protect a Mac app that doesn't exist yet. Line 857 rejects exactly that reasoning for Alternative U.
- **Suggested fix:**
  - Drop the unused fields, and add them when a feature reads them.
  - Reject M11. v1 already ignores unknown record types (line 617), so v1.1 can put Mac editing in new record types or a new zone (for example `SolaPath2`) at no cost to v1. Add one sentence about this to "Ready for v1.1".
  - If Z1 is adopted, M11 isn't needed at all.

---

## Nit

### 10. Stage 7 M6: reuse the pause flag instead of adding a new recorder state
- **Lens:** A (instance B would allow one "Record on this phone" action)
- **Lines:** 401, 590, 640-646, 729
- **Suggested fix:**
  - On role loss, set the existing `recordingPaused` flag with the reason "moved to another iPhone". The existing Resume control restarts recording.
  - Line 646 can then stay true as written.
  - Keep M6's order for clearing the engine's state.

### 11. Stage 7 M3: choose the write-time option
- **Lens:** A
- **Lines:** 422-425, 570, 725
- **Suggested fix:**
  - Merge and retime set `isRemoved` on the legs and gaps they fully cover, in the same `StoreWriter` save.
  - Limit the time editor to the span between the neighbouring visits.
  - Don't clip inside `EffectiveTimeline`; that would put timeline logic in the read layer.

### 12. Stage 7 M14 and M15, and Stage 6 #1, would copy plan content into the spec
- **Lens:** A and B
- **Lines:** 60, 280, 284-315, 407, 907, 960-981, 1064, 1113-1115
- **Problem:** Stage 7 reviewed only lines 1-955, so the plan looked missing to it. Round-1 M15 worked to remove exactly this kind of repetition.
- **Suggested fix:**
  - Add a pointer at line 60 ("see Milestones and phases") and a Terms row for "Phase / recorder test".
  - Point line 407 to file entry 41 instead of adding a "Data contracts" block.
  - Build the Pipeline subsection by moving text from line 907 and file entries 65 and 67, then cut those to pointers. Put R7's tunables table there. Keep the background-task begin times (line 1115) out of the spec.

### 13. Three Stage 7 fixes ask for things the plan already has
- **Lens:** B
- **Lines:** 174-176, 472, 545, 1080, 1136
- **Problem:**
  - M8 (use `HKStatisticsQuery`) is already in file 52 at line 1080.
  - N39 (reuse a person after a restore) is already at line 1136.
  - N40 (Health denial can't be detected) is already handled at line 1080.
- **Suggested fix:** Correct the spec wording, for example "Sum of samples" at line 472. Add no new mechanism.

### 14. IC4, IC6 and IC8 reopen decisions or add scope
- **Lens:** A and B
- **Lines:** 15, 93-98, 155-156, 623, 646-647, 884, 891, 943, 946
- **Problem:**
  - IC4 (fencing with `atomicByZone`) reopens the duplicates limitation the author accepted.
  - IC6 (encrypting the pre-unlock buffer) reopens Alternative T and the AD deferral.
  - IC8's "one-time notice" adds a fourth notification type, where the Goals define three.
- **Suggested fix:**
  - Leave IC4 and IC6 deferred. Note IC4 in Future Improvements as a possible replacement for the claim-number field at line 943, with "(verify `atomicByZone`)".
  - For IC8, retry on each processing pass and show the state on the Status and Settings screens only.

### 15. Stage 7 N37 adds a mode for a rare user choice
- **Lens:** B
- **Lines:** 399, 441
- **Suggested fix:** State approximate-location places as an accepted limitation. The Status screen already warns.

### 16. Polish fixes that add precision without a decision
- **Lens:** B
- **Lines:** 88, 769-891, 912-913
- **Suggested fix:**
  - Stage 7 N13 (batch size): write "as they are saved".
  - Stage 7 N20 (storage figures): label them as unmeasured estimates instead of computing bytes per row.
  - Stage 7 N26 (alternative letters): add a one-line note about which letters are in the table, instead of re-lettering, which would break references in the round-1 reports.

### 17. Missing non-goals and one unstated decision
- **Lens:** A and B
- **Lines:** 101, 116-129, 720, 951, 1016
- **Suggested fix:**
  - Say whether v1 ships in English only (line 1016 sets `defaultLocalization: "en"`).
  - Add these as non-goals, or bring them into scope on purpose:
    - an all-history or "places visited" map
    - widgets, Shortcuts and Live Activities
    - sharing a timeline with others
  - Say in the Export goal (line 101) that the JSON export can't be imported in v1 (line 951), so it isn't a restore path.

### 18. Store only gaps that come from status events
- **Lens:** A
- **Lines:** 36, 419-421, 429, 526
- **Problem:** `noData` and `locationMissing` gaps are stored, synced rows. They are also one way B1/IC1 damage restored history.
- **Suggested fix:**
  - Store only the gaps that come from status events (permission revoked, recording paused).
  - Show the other holes as "No data" when a screen reads the timeline.
  - Accepted cost: restored history loses the difference between `noData` and `locationMissing`.

### 19. `syncHash` optimizes before there is a measured need
- **Lens:** B
- **Lines:** 492, 908, 1033, 1036, 1158
- **Suggested fix:** `StoreWriter` already holds both the draft and the existing row, so compare their fields instead of storing a SHA-256 on every model.

### 20. Battery gates: apply Z3, Stage 7 M12 and Stage 6 #9 / IC-R13 as one edit
- **Lens:** A
- **Lines:** 63, 906, 909, 968, 979, 1193
- **Problem:** These fixes don't conflict. Applied one at a time, they rewrite the gate three times.
- **Suggested fix:** one gate definition.
  - The metric (M12): either the app's share multiplied by that day's total drain, or a share figure with a stated justification.
  - The target: 3% or less on average over 7 days, and no day above 5%.
  - When it is checked: phase 0 (recording only), the Milestone A build (full app, backup off), and milestone C if sync stays.
- Related: R7's tunables table can replace the *(starting value)* marker (Stage 7 N1).

---

## Tensions between stages

| # | Conflict | Recommended resolution |
| --- | --- | --- |
| T1 | **Stage 5 Z1 (no CloudKit in v1) against about 15 sync fixes:** Z2, R1, R5, R10, IC4, IC8, IC9, IC-R4 and IC-R7; Stage 6 #2 and #15; Stage 7 M5, M6, M7, M11, M19, N16, N17, N28 and the restore half of B1. | The author decides Z1 first, and none of these fixes is applied until then. If CloudKit leaves v1, all of them go away, along with the recorder-role protocols (Z5). Don't present the JSON export as the backup, because it can't be re-imported in v1 (line 951); rely on device backup and mark it (verify). If CloudKit stays, apply R1, R5, R10/IC-R4, IC9, N28, N17 (register for push only when backup is on), M7's first two bullets (finding 5), M6 through the pause flag (finding 10) and finding 6. Skip M11, IC4 and M7's third choice. |
| T2 | **Restore:** Z2, Stage 7 M7, Stage 6 #2 and IC-R3 all describe the same defect. | One onboarding step, "Restore from iCloud?", before recording starts. "Data on this phone" means computed rows or edits. No merge choice (finding 5). For IC-R3, let `StoreWriter.setHome` create the `Place`, and name it as the one exception at line 441, rather than keeping Home in settings. |
| T3 | **Rebuild:** IC2 (two kinds of pin, rebuild every day) against the author's Alternative V, Stage 6 #3 and Stage 7 M2. | Keep the author's decision on what a rebuild covers. Defer the rebuild or contain it (finding 1). Take only IC2's ongoing-leg exception. Rewrite Alternative V's reason honestly: rebuilding edited days changes synced rows the user has already seen, for little gain. |
| T4 | **Watermarks:** Stage 7 B1, IC1 and Stage 7 M1. | One range rule; import limited to before `rawCoverageStart` (finding 2). |
| T5 | **Delete:** IC3, Stage 7 M4 and Stage 6 #5. M4's hard delete also conflicts with R3. | One tombstone rule that clears location fields, no hard delete, and the correction verb deferred (finding 4). |
| T6 | **Import backlog:** Stage 7 M9 (block per city) against IC5 (50 km radius, reorder the queue). | No points-of-interest requests for imported places, run the queue in the foreground, and suppress "First time" and the count while imports are pending (finding 7). |
| T7 | **Stage 7 M5 against the privacy goal at line 105**, which Stage 7 N17 supports. | No CloudKit call while backup is off (finding 6). |
| T8 | **Stage 7 M11 against line 857's own reasoning, and against Z1.** | No v1 change; v1.1 uses new record types or a new zone (finding 9). |
| T9 | **Stage 7 M6 (new recorder state) against the existing pause mechanism and line 646.** | Role loss sets `recordingPaused` (finding 10). |
| T10 | **Stage 7 M14/M15 (copy content into the spec) against Stage 6 #7, round-1 M15 and Stage 5 R7 (pointers, no repetition).** The same goes for Stage 6 #1 (a Pipeline section). | Pointers only. The Pipeline section is built by moving text, not adding it (finding 12). |
| T11 | **Phase 0 test design:** Stage 6 #6 (ground-truth split per policy plus a full decision table) against IC7 (replay the `driving` week with GPS points removed). | Adopt IC7: both policies are judged on the same drives. Add one sentence for the routing case (`none` plus Apple routing). Keep the `none` week for battery only. |
| T12 | **Stage 5 R5 (move the fake sync engine into `SyncTests` or a `SyncTestSupport` target) against IC-R1 (let `TestSupport` depend on `Sync`).** | R5. IC-R1 would pull CloudKit into `PathReplay`. Not needed if Z1 is adopted. |

Two smaller conflicts are resolved inside findings rather than in this table:
- Stage 5 IC-R2's new model for imported Home/Work labels, against cutting that feature: see finding 8.
- The three separate battery-gate edits (Z3, Stage 7 M12, Stage 6 #9 / IC-R13): see finding 20.
