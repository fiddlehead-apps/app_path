# Goldfish Review Report: Stage 8 (Intermediate Zoom Out)

**Target:** `/Users/christophschneider/Documents/Code/app_path/docs/designs/sola_path.md` (lines 1-1456, full file, unchanged since Stage 5)
**Mode:** REVIEW
**Inputs given to reviewers:** the Stage 5, 6 and 7 reports; `concepts_brief.md`; `docs/context/apple_mkreversegeocodingrequest.md`; Dawarich blog post on the Google Timeline export (https://dawarich.app/blog/whats-inside-your-google-timeline-export/, not stored in the repo)
**Focus:** (1) whether the fixes proposed in Stages 6 and 7 would make the design bigger or more complex than it needs to be; (2) scope and altitude problems that Stage 5 missed. Stage 5 findings are mentioned only as context.

## Reviewer Status

| Reviewer | Status | Raw findings (Blocker / Major / Nit) |
| --- | --- | --- |
| `egm-zoom-out` (instance A) | completed | 0 / 13 / 12 |
| `egm-zoom-out` (instance B) | completed | 0 / 7 / 9 |

After merging duplicates: **0 Blockers, 10 Majors, 11 Nits.** Where the two instances gave different severities, the higher one is kept.

Spot-checked against the target: line 322 (full rebuild after an algorithm change), line 326 (stay detection from raw points), lines 461-469 (recorder role, including the "No: only displays and edits" branch at 465), lines 473-486 (import), and line 1021 (the device ID is a Keychain UUID, so Stage 7 N49 is already answered). All confirmed.

## Main conclusion

The core architecture still holds: raw, computed and edit layers; the effective-value read layer; stages that read and write saved data; and PathReplay. Stages 6 and 7 found real gaps. But roughly a third to a half of their fixes add a new record type, field, protocol or timer. Most of those gaps come from two scope choices, not from missing mechanisms:

1. **v1 carries multi-device behaviour** (a second iPhone that "only displays and edits", keeping the iCloud copy across backup off/on, and handover). This builds on Stage 5 M2.
2. **A full rebuild of all history on every algorithm change** (line 322).

Settle those two scope questions first (M1 and M2 below). About ten later-stage findings then go away or shrink to one sentence each.

## Tensions between reviewers and earlier stages

- **The 10-minute arrival rule.** Instance A says drop it, because iOS only reports a visit arrival once it has decided you are staying. Instance B says keep it, but call it best-effort ("sent at the first wake after a 10-minute stay, which can be at departure"). Both reject Stage 7 M4's timer. The author should pick one.
- **Unseen stays (line 326).** Instance A says cut the stationary-cluster rule. Instance B says keep it only for a sampling policy that actually produces points. Both reject Stage 7 M5's new motion-based detector.
- **Import keys.** Instance B would replace `externalID` and job resume with one overlap rule. Instance A keeps `externalID` but cuts the importer down to one format. These work together: one format plus the overlap rule.
- **Alternatives section.** Stage 7 M18 asks for more alternatives. Instance A wants the section shortened (N10). Instance B would add only a one-line Significant Locations / Journaling Suggestions entry. These fit together: shorten the section to a table and add that one line.
- **Stage 5's own additions.** Instance B notes that some Stage 5 fixes also add mechanisms: M3 (fencing token), M9 (encrypted pre-unlock buffer) and M12 (`RawDay` backup). M1 below replaces Stage 5 M3. M9 and M12 can reasonably wait until after v1.

## Prioritized Findings (Blockers -> Major -> Nits)

### Blockers

None.

### Major

### M1. The handover and backup fixes add v1.1 multi-device machinery to what is a one-phone backup - Severity: Major
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 198-205 (CUJ 8), 446 (merge table), 452-454 (backup off and zone deletion), 461-467 (recorder role), 757; file item 32 (lines 1015-1021); lines 838-850. Responds to Stage 6 #6 and Stage 7 M6, M7, M15. Builds on Stage 5 M2 and M3 (context only).
* **Discrepancy Description:** Stages 6 and 7 propose:
  - an owner device ID and claim number on every computed record
  - a conflict rule for `RecorderClaim`
  - closing restored open visits at handover
  - dropping queued computed changes on the device that loses the claim
  - "fetch everything, then reconcile" when backup is turned back on
  - a marker record or zone so other devices can tell "stop syncing" from "wipe"
  - a sync test for edit races between devices

  Each of these matters only when two devices are active at once. The main reason that can happen in v1 is the "No: the new device only displays and edits" branch at line 465. That branch is multi-device editing by another route.
* **Rationale & Recommendation:** Replace all of the above with three sentences:
  - (a) Remove the line 465 branch from v1. Turning on backup where an iCloud copy exists means "restore and record here". A device that learns it no longer holds the claim stops Capture and throws away its unsent computed changes. An old phone that stays offline and later reconnects can create duplicates. List that as a known limitation; the user can delete them.
  - (b) Turning backup on always replaces the iCloud copy: delete the zone, then upload everything from the phone. Stale server records then can't exist. At under 100 MB, the upload cost is small.
  - (c) A deleted zone means the same thing to every device: stop syncing and keep local data. No marker record is needed.

  Reword line 446 to "only one device records at a time, by convention". The v1 sync test (Stage 7 M15) then covers backup, restore, sign-out, off/on and handover. Edit races move to v1.1.

### M2. A full rebuild on every algorithm change causes several later-stage problems; narrow it instead of adding mechanisms - Severity: Major
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 322, 333-334, 469, 695-699 (Alternative N), 759, 1066, 1093-1098. Responds to Stage 7 M2, M3 and N43.
* **Discrepancy Description:** Line 322 rebuilds "the whole period that still has raw data" whenever the algorithm version goes up. That one choice is why edits and tags can be orphaned (Stage 7 M2), why deleted days can come back (Stage 7 M3), why the ID matcher must be so careful, and why a rebuild may scan millions of motion rows (Stage 7 N43). Stage 7's fixes add more on top: reattachment time ranges in `LegEdit` and `VisitEdit`, window extension, and a rebuild time budget. Stage 7 M2 also asks to freeze the time range of any tagged row. That is the already-rejected Alternative N: tagging a person on a visit that is still going on would freeze its departure time.
* **Rationale & Recommendation:** Choose one of these:
  - **Simplest:** in v1, algorithm changes apply only going forward (the normal 48-hour window). Add a Diagnostics action that rebuilds a chosen range.
  - **Middle:** a rebuild never touches a local day that has any user edit, tag or deletion. The accepted cost is that edited days don't get algorithm improvements.
  - **If full rebuilds stay:** add one rule. "Any visit or leg with an edit or tag keeps its ID and is not merged across. The builder may still set an open end time." This replaces the narrower fixed-boundary rule at line 334.

  In every case, define "50% overlap" as the intersection divided by the shorter interval. Drop the reattachment fields.

### M3. Deleting a range should delete its raw rows, not add a synced `DeletedRange` record - Severity: Major
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 79, 207-215 (CUJ 9), 450, 469, 981-983. Responds to Stage 7 M3.
* **Discrepancy Description:** Stage 7 proposes a new synced record type that the builder must treat as an exclusion. The real cause is that raw rows outlive the deletion, which is also the privacy gap Stage 7 points out. The design already reprocesses only ranges that have raw data on the device (lines 469, 759).
* **Rationale & Recommendation:** One sentence: "Deleting a day or range deletes the raw rows in that range and marks its computed rows deleted." With no raw data left, nothing can rebuild the day. Treat "day" as a kind of range, which removes one deletion path. Add one line each for the other cases: deleting a place deletes (or unassigns) its visits, and deleting a person marks its tags deleted.

### M4. The import fixes would turn a one-time migration into a general Google-format importer - Severity: Major
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 63-65, 108-113, 387, 471-488, 1146-1172, 1409-1411. Responds to Stage 7 M9, M10, M11, M12. Builds on Stage 5 M4, M6 and M7.
* **Discrepancy Description:** Taken together, the later fixes add:
  - detection of every structure and every coordinate encoding
  - picking several files or a folder
  - possibly a Records.json adapter
  - an `externalID` that works across formats
  - an overlap rule between imports
  - geocoded time zones, with summaries rebuilt when the real zone arrives

  Each is reasonable alone. Together they are much more importer than a one-time migration needs.
* **Rationale & Recommendation:**
  - (a) v1 imports exactly one format: the one the author's own export turns out to be in phase 1. Format detection becomes a check that the file has the expected structure. Parse only the coordinate encoding that format uses. One sentence names Records.json and the other formats as out of scope.
  - (b) Extend line 486 to "skip any imported visit or leg that overlaps an existing one, native or imported." That single rule gives zero duplicates on re-import, so a killed import can safely restart. The SHA-256 job key and byte-offset resume can go, and probably `externalID` too.
  - (c) Matching imported places against native ones uses the existing place matcher (Stage 5 M6). It needs no new logic.
  - (d) Time zones: store the export's UTC offset as a fixed-offset zone. For past events, this puts each event on the right local day. Optionally, add a `timeZoneID` to Place from the geocode the design already fetches. If statistics are computed on demand (Stage 5 M13), nothing has to be rebuilt. Caveat: legacy Takeout has no offset, which is one more reason to import a single format.

### M5. The phase 0 recorder test is growing to three to five policies, plus a second stay detector - Severity: Major
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 43, 114, 123, 306-309, 326, 792, 823-832, 1039-1044, 1080. Responds to Stage 6 #7, Stage 7 M5 and N52. Stage 5 N8 is context only.
* **Discrepancy Description:** Phase 0 already compares three sampling policies in 10-14 days. Stage 5 N8 adds a policy that turns on GPS while charging, and Stage 7 N52 adds `liveUpdates`. That leaves only a few days per policy, and daily battery use is too noisy to compare that many. Stage 7 M5 shows that the line-326 stationary-cluster rule has no data under `none`, and proposes a new motion-based detector to fix that. Stage 6 notes that the diary and distance results can't be computed until phases 3-4.
* **Rationale & Recommendation:**
  - Test at most two candidates, or test in escalating order: run `none` first, and add the next-cheapest policy only if a goal misses. If `liveUpdates` looks better, it replaces `burst` rather than joining it.
  - Write down which goal each policy is meant to fix. Ship only the winner.
  - Make the 90% visit-detection goal a go/no-go item in phase 0.
  - Either cut the line-326 rule or make it apply only to a policy that produces points (see Tensions). Don't add a motion-based detector unless the measured miss rate fails the goal.
  - Say what phase 0 records (raw traces, the hand-kept diary, battery). Say that accuracy results are filled in during phases 3-4.

### M6. The notification fixes keep adding rules; use honest wording and two suppression rules instead - Severity: Major
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 72-75, 174-188, 494-516, 503, 1190-1214, 1296-1298. Responds to Stage 7 M4, N50, N51. Stage 5 M11 is context.
* **Discrepancy Description:** Proposals so far:
  - schedule and cancel a 10-minute timer on every arrival (Stage 7 M4)
  - work out Home automatically (Stage 7 N50)
  - move nearby imported places to the front of the geocode queue before sending "first time" (Stage 5 M11)
  - repeat rules for the recap (Stage 7 N51)

  The timer doesn't help when the arrival event itself is late (brief line 45), and the city is often unknown when the arrival is processed.
* **Rationale & Recommendation:**
  - (a) Drop the timer. Either drop the 10-minute rule or make it best-effort (see Tensions). The CUJs say plainly that notifications arrive when iOS reports the visit, which can be at departure. Region monitoring stays in Future Improvements (line 776).
  - (b) "No city notifications while Home is unset or while any imported place is still unnamed." Ask for Home during onboarding. No inferred Home and no queue reordering.
  - (c) One sentence on the recap: the trigger does not repeat, each pipeline run schedules the next one, and a week with no data sends nothing.
  - (d) Instance B only: cut the automatic friend-place prompt (line 503, file items 60 and 76) from v1. The explicit "Mark as X's place" toggle is enough. The prompt also needs "asked once" state that the data model doesn't have.

### M7. Split edits and the edit-to-recompute flow should be cut or stated in one sentence, not generalised - Severity: Major
* **Reviewer Lens:** `egm-zoom-out` (A rated Major, B rated Nit)
* **Affected Scope:** Lines 158, 334, 399, 536, 1138, 1276. Responds to Stage 6 #3 and Stage 7 M16.
* **Discrepancy Description:** The suggested fixes are a `splitAtUTC` field plus a general flow from edit records to recomputed rows, "including which device does the work". The general flow is needed only because edits are modelled as if any device could make them. Once M1 is adopted, only the recording phone edits in v1.
* **Rationale & Recommendation:**
  - (a) Remove "split" from v1. Merge, retime and delete cover most corrections, and splitting also needs user-created visits, which the model lacks. CloudKit fields can be added later, so `splitAtUTC` doesn't need to exist before the first production schema deploy.
  - (b) One sentence: "In v1 the editing device is the recorder, so `StoreWriter`'s relabel action queues a `DistanceJob` directly." The cross-device flow moves to v1.1.

### M8. v1 has no minimum-scope line - Severity: Major (new; Stage 5 missed it)
* **Reviewer Lens:** `egm-zoom-out` (A)
* **Affected Scope:** Lines 37-91 (Goals), 115 (open question on release type), 790-801 (Build order).
* **Discrepancy Description:** The Goals treat everything as equal v1 scope: recording, timeline and editing, import and export, statistics, people tagging, friend-place prompts, three notification types, and opt-in sync with handover. The core problem (line 23) is a private diary that replaces Google Timeline. That needs recording, timeline, editing, import, export and delete. Line 115 (TestFlight for the author, or a public release?) is still open and decides how much of the rest is needed. Stage 5 M2 raised line 115 only for sync.
* **Rationale & Recommendation:** Draw a cut line in the build order. The first usable build for the author is phases 0-6 plus export and delete. People, notifications and statistics (phase 7) and sync (phase 8) become follow-on milestones that ship if line 115 says "public release". This is a note on the build-order table, not a redesign. It also lets the author use the core app before committing to the multi-device parts.

### M9. The Detailed Implementation Plan repeats the Technical Plan's rules and numbers, and the two copies already disagree - Severity: Major (new)
* **Reviewer Lens:** `egm-zoom-out` (A; B made a related Nit)
* **Affected Scope:** Lines 782-1456. Compare 324-336 with 1058-1067, 347 with 1116, 437-440 with 970, and 1236. Contingent items at 1039-1044, 1118-1124, 1153-1172, 1409-1411.
* **Discrepancy Description:** Rules and constants are written out twice, and the second copy adds behaviour found nowhere else:
  - a reset after 20 successful requests (line 1116)
  - an in-memory change list (line 970)
  - a coordinates toggle for diagnostics export (line 1236)

  Several Stage 6 and 7 findings are drift between the two halves (Stage 6 #5, #8, #14; Stage 7 N14). The plan also includes method-level detail that belongs in code: `effective(system:user:)`, `mergeFields(local:remote:)`, `Log.swift`, `Assets.xcassets`, `.gitignore`. It specifies whole files for code that phases 0-1 may change, such as the sampling policies, routing distance and the import adapters.
* **Rationale & Recommendation:**
  - Each file entry states its job in one or two lines and points to the Technical Plan section for the rules.
  - Constants live in one place (`TimelineConfig`), and the Technical Plan calls them starting values.
  - Drop entries that carry no design decision (assets, gitignore, README, logging).
  - Mark the items that depend on phase 0/1 results as such, and describe them at module level until those phases finish.
  - The document gets much shorter, and this kind of drift has fewer places to appear.

### M10. Car distance by routing with detour splitting is unconfirmed and the most complex rule in the design; build the simple method first - Severity: Major (new)
* **Reviewer Lens:** `egm-zoom-out` (A)
* **Affected Scope:** Lines 231, 364, 1118-1123, 1133-1138.
* **Discrepancy Description:** The automotive rule needs:
  - MKDirections calls, which compete with geocoding for the one shared rate limit
  - detour splitting (1.5 km off route, at most 5 pieces)
  - an always-split rule for round trips
  - a fallback

  The decisions table says "Brief", but the brief lists this only as "Proposed by the review, to confirm" (Stage 7 M17). The result also follows the route Apple picks, not the one actually driven. A simpler method already exists in the design and uses only local data: sampled path length × 1.2.
* **Rationale & Recommendation:** Build the path-length method first. Let the phase 4 ground-truth trips show whether it meets the 10% goal under the chosen sampling policy. Add routing only for legs where it fails, for example legs with too few samples. Mark the decision row "to be decided by phase 4".

### Nits

### N1. Keep the Risks section to pointers (Stage 7 M1) - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 106-123; risks also at 298, 311, 469, 757.
* **Discrepancy Description:** A new table of nine or more risks would repeat Open Questions and the scattered notes, and invites new mitigations. Several example risks are covered or removed by M1, or by Stage 5 M2 (clock skew in field timestamps).
* **Rationale & Recommendation:** Rename Open Questions to "Open Questions and Risks", or use about 8 rows. Each item names the risk and points to where the document already handles it. Add only the missing items: how "Always" location will be justified to App Review, losing CoreMotion history after 7 days with no wake, and CloudKit throttling on the first upload.

### N2. Preference-based rejections need one honest clause, not invented technical reasons (Stage 7 B1, Stage 6 #1) - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 28, 594-645.
* **Discrepancy Description:** Stage 7 rated this a Blocker. The zoom-out view is that an author's scope decision is a valid reason. It only needs to name the cost it accepts.
* **Rationale & Recommendation:** Don't write a "Sola rules" document just to justify Alternative A. State the deciding reason in one line ("personal project; owning the data model and roadmap is the point"). For G: "one OS version to test for a solo v1; the lost reach is accepted."

### N3. Reject or defer the smaller Stage 7 fixes that add mechanism without a measured need - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 341, 346, 356, 447, 518-529, 592-735, 1114-1116.
* **Discrepancy Description and Recommendation:**
  - **N47 (line 341), accuracy-weighted matching and moving place centres:** moving centres makes places drift and visits re-match. Tune the radius in phase 4 instead.
  - **N35 (lines 518-529), place IDs per day in `DailySummary`:** this grows a cache that Stage 5 M13 says to remove. Don't.
  - **N40 (lines 346, 1114-1116), adaptive rate limiter:** the fixed rate plus backoff already adapts. Measure the rate in phase 1.
  - **M8 (line 356), bringing back the grid-cell city cache:** each place is geocoded once, so it saves little. One sentence on why it was dropped is enough.
  - **M18 (lines 592-735), more alternatives:** add at most a one-line Significant Locations / Journaling Suggestions entry. Settle the country-boundary file in one Non-Goals line (line 98, "no bundled data").
  - **N49 (line 447), device ID source:** already answered at line 1021 (a Keychain UUID). Stage 7 did not review past line 781. Point line 447 to line 1021.

### N4. Delete `PlaceEdit.isFriendPlace` rather than adding fields (Stage 6 #4, Stage 7 M16) - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 403, 417, 501, 757.
* **Rationale & Recommendation:** Keep `PlacePerson.confirmed` as the only place this is stored. Once line 757 is corrected (Stage 5 M2), no fields need to be added early "for the schema".

### N5. Traces for PathReplay need no user setting (Stage 6 #8) - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 290, 1236, 1332, 1341.
* **Rationale & Recommendation:** In debug and TestFlight builds, the raw export in Diagnostics always includes coordinates, next to the policy picker at line 1332. Release builds don't have the export.

### N6. Settings options no goal asks for - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 516, 542, 546, 983, 1052-1054.
* **Discrepancy Description:** Raw-data retention, units, recap time and "places where nothing is recorded" are speculative. The last one alone adds a Capture filter, a gap reason, a file entry and an open question about what it covers (Stage 7 N52).
* **Rationale & Recommendation:** Fix retention at 365 days, take units from the locale, and fix the recap at 19:00. Defer excluded places, because "pause recording" covers the need in v1. Keep the notification on/off switches.

### N7. City merging may not be needed in v1 (adds to Stage 5 M8) - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out` (A)
* **Affected Scope:** Lines 356, 404-405, 1302.
* **Rationale & Recommendation:** `CityEdit`, merge chains and the merge screen exist mainly to fix duplicate keys caused by locale. With a fixed `preferredLocale`, duplicates should be rare. Defer city merging until real duplicates appear. Keep place merging.

### N8. The GPX export writes one file per day - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out` (A)
* **Affected Scope:** Lines 78, 574, 987.
* **Rationale & Recommendation:** Ten years of history means about 3,650 files in the share sheet. Write one GPX file with one track per leg instead.

### N9. `ImportInstructions.json` adds a mechanism and gains nothing - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out` (A and B)
* **Affected Scope:** Lines 473, 887-889, 1315.
* **Rationale & Recommendation:** A bundled file still needs an app update to change (Stage 7 N33). Put the steps in `Localizable.xcstrings` and delete the file entry.

### N10. The Alternatives section is long and includes small internal choices - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out` (A)
* **Affected Scope:** Lines 592-735.
* **Discrepancy Description:** There are 20 alternatives, all in the full format. Several are small internal decisions: N (lock the whole visit), P (geocode every visit), S (zip library), T (drop events before first unlock).
* **Rationale & Recommendation:** Keep full entries for the real architectural choices: existing apps, sync stack, storage, minimum OS, contact access and continuous GPS. Fold the rest into a short table like the one in `concepts_brief.md`, or into a line in the relevant section. See Tensions about Stage 7 M18.

### N11. Some Stage 5 additions can wait until after v1 - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out` (B)
* **Affected Scope:** Line 311 and lines 1046-1050 (pre-unlock buffer); line 119 (raw-data backup); lines 461-467.
* **Rationale & Recommendation:** M1 above replaces Stage 5 M3's fencing token. Stage 5 M9 (an encrypted pre-unlock buffer) and M12 (`RawDay` backup) are reasonable, but each adds a mechanism. Record them as later work unless v1 is a public release (line 115).
