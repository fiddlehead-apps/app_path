## egm-zoom-out findings

**Target:** `/Users/christophschneider/Documents/Code/app_path/docs/designs/sola_path.md` (lines 1-1201, revision 2)
**Stage:** 5, Initial Zoom Out (round 2)

### Reviewer status

| Reviewer | Status |
| --- | --- |
| `egm-zoom-out` | completed |
| `egm-inventive-catalyst` | completed; its report went straight to the main session and is not merged here |

**Severity breakdown:** 0 Blockers, 8 Majors, 10 Nits. Five of the Majors and seven of the Nits are round-1 items that the revision did not fully resolve.

**Resolved from round 1:** D1 (except the zone path, see R1), D2, D5, C2 (except `googlePlaceID`, see R4), C3 (except imported history, see R3), C4, M1, M3-M14 and M17-M24. The exceptions are listed under "Round-1 findings not fully resolved" below. I checked the line references for R1, R4, R5, R8, R11 and R12 against the design.

---

### Blocker

None.

---

### Major

#### Z1. v1's CloudKit backup repeats what iOS device backup already does
* **Lines:** 17, 19, 108-114, 238-246, 270, 280, 593-649, 909, 978-979; Alternative U at 852-858.
* **Problem:**
  * In v1, sync exists only for backup and restore to a new iPhone (lines 110, 595).
  * iCloud device backup and Quick Start already restore the app's container. That includes raw data, which the CloudKit restore deliberately leaves out (line 649).
  * Sync in v1 brings in a lot of machinery:
    * the `Sync` module, the recorder role and `RecorderClaim`
    * `PendingSyncChange`, `ckSystemFields` and `syncHash`
    * the three-case enable flow
    * the Keychain device ID and APNs
    * a second battery check
    * the known duplicates limitation
    * the "Ready for v1.1" schema rules
  * It also fixes a permanent CloudKit schema before the Mac's real needs are known. Line 857 rejects that same reasoning for the Mac.
* **Suggested fix:**
  * Add an alternative: "v1 relies on device backup plus JSON export; CloudKit arrives with the Mac in v1.1."
  * Either adopt it, which removes Milestone C from v1, or name what CloudKit gives that device backup doesn't. Candidates: restoring onto a phone set up as new, and continuous backup.
  * (Verify) that the SwiftData folder is included in device backups, and whether location permission survives a restore.

#### Z2. In practice, every restore lands in the "both copies exist" case
* **Lines:** 161-178 (CUJ 8), 241, 626-632, 646, 1131.
* **Problem:**
  * CUJ 8 assumes the new phone has no Sola Path data.
  * But onboarding grants "Always", starts recording and sets Home before the user can reach the backup switch. With backup off, the phone is always the recorder (line 646).
  * So a real restore always hits the "exists / exists" row (line 632). The user has to choose "Keep iCloud's data" through a warning dialog, which deletes the Home they just set.
  * `OnboardingFlow` (line 1131) has no restore step.
* **Suggested fix:** Make "Restore from iCloud backup" the first onboarding step, before recording starts. Or define "no data on this phone" as "nothing beyond onboarding". This finding goes away if Z1 is adopted.

#### Z3. The battery gate measures recording only, not the full app
* **Lines:** 63-64, 909, 968, 972, 979.
* **Problem:**
  * Phase 0 measures Capture and buffer drain only. The sampling policy is chosen in phase 4 from those numbers.
  * The finished app also builds the timeline, geocodes, plans notifications and rebuilds history on each wake.
  * The first full-app battery check is in phase 8, with backup on. That comes after the Milestone A and B TestFlight builds. If sync moves out (Z1), there is no full-app check at all.
* **Suggested fix:** Add a 7-day battery gate at the Milestone A TestFlight build: full pipeline, chosen policy, backup off. Keep the backup-on check wherever sync ends up.

---

### Nit

#### Z4. `JSONStreamScanner` is a custom parser written before the file has been seen
* **Lines:** 99, 667, 1090.
* **Problem:** The design specifies a hand-written, memory-mapped JSON scanner. Nobody knows the file's size or structure until phase 1 (line 969).
* **Suggested fix:** Record the file size in phase 1. If memory allows, use `JSONDecoder` with a type that declares only `semanticSegments` and `userLocationProfile`. Keep the scanner only if memory requires it.

#### Z5. The cost of 14 targets and 9 service protocols isn't recorded
* **Lines:** 277, 319-354.
* **Problem:** The round-1 option to merge into about 6 targets (S5-N4) isn't listed with its cost. Several protocols exist only so that `SolaPathUI` doesn't import modules directly. If sync moves out, `RecorderRoleProviding`, `BackupControlling` and the stub recorder are no longer needed.
* **Suggested fix:** Add one "Smaller choices" row that states the accepted cost: about 9 protocols plus the wiring in `AppEnvironment`.

#### Z6. It isn't clear who owns "Delete everything"
* **Lines:** 565, 576, 1034.
* **Problem:** The table routes every delete through `StoreWriter`. But "Delete everything" also removes the CloudKit zone, the buffer files, `UserDefaults` and pending notifications, which `Store` can't reach. Line 1034 assigns the same action to `SyncController`.
* **Suggested fix:** Have `AppEnvironment`, or a small use case behind a `Domain` protocol, coordinate the delete by calling `StoreWriter`, `BackupControlling` and the scheduler.

---

### Round-1 findings not fully resolved

#### R1. D1: "a deleted zone means stop syncing" applies on only one path - Major
* **Lines:** 616 vs 621.
* **Problem:** The fetch path turns backup off when the zone is deleted (line 616). The send path handles `zoneNotFound` by recreating the zone and queuing every row again (line 621). If the user deletes the iCloud data in iOS Settings and a send runs before the next fetch, everything is uploaded again. That contradicts the D1 decision.
* **Suggested fix:** Make `zoneNotFound` do what line 616 does: turn backup off, keep local data and say why. Recreate the zone only when the user turns backup on.

#### R2. D3, D4 and D5 were delegated, not decided - Major
* **Lines:** 262, 278-282, 887-890; Open Questions at 133-143.
* **Problem:**
  * Round 1 said the author must make these scope decisions.
  * The design marks import scope, notification timing, the milestone cut, vehicle distance and statistics as "Delegated". Line 262 defines that label as "still needs the author's confirmation".
  * Most of these rows don't appear in Open Questions, so a reader can't tell they are still open.
  * D4 is only half answered: the Goals (lines 58-114) don't say which milestone each goal belongs to.
* **Suggested fix:** Have the author confirm the Delegated rows and relabel them "Author", or list them in Open Questions with their defaults. Tag each Goal with its milestone.

#### R3. C3 / CUJ 9: deleted or merged imported history can come back - Major
* **Lines:** 87, 254-256, 569-575, 669.
* **Problem:** The argument that a deleted day "can't come back" (line 256) relies on its raw data being gone. Imported days never had raw data. The re-import overlap rule (line 669) doesn't say whether removed or merged-away rows count as existing. If they don't, re-importing the file brings that history back.
* **Suggested fix:** Add one sentence: "Removed and merged-away rows count as existing for the overlap rule." Add a matching test case to `ImportTests` (line 1167).

#### R4. C2: `Visit` has no `googlePlaceID` field, but import depends on it - Major
* **Lines:** 524 vs 443, 527, 563, 668, 670.
* **Problem:** Import creates a `Visit` "with `googlePlaceID` set and no place" (line 668), and `PlaceMatcher` groups imported visits by that ID (lines 443, 670). Only `Place` has the field (line 527) and its index (line 563).
* **Suggested fix:** Add `googlePlaceID: String?` to `Visit`, and say whether it is synced or local-only. State that a place created from an imported visit copies the ID.

#### R5. C1 / M22: `TestSupport` can't build the fake sync engine - Major
* **Lines:** 335, 336, 1046, 1150, 1178.
* **Problem:**
  * `TestSupport` may depend only on `Domain` (line 335), yet it must provide a fake `SyncEngineProtocol` (line 1150).
  * That protocol lives in `Sync` (line 1046) and uses CloudKit types, so it can't move into `Domain`.
  * The explicit import check (line 1178) will fail.
  * Adding a `Sync` dependency to `TestSupport` would instead pull CloudKit into `PathReplay` (line 336).
* **Suggested fix:** Move the fake sync engine into `SyncTests`, or into a separate `SyncTestSupport` target that depends on `Sync`. Keep `TestSupport` for `Domain` fakes only.

#### R6. M10: the "Drafting" attribution label is still undefined - Nit
* **Lines:** 262 vs 883.
* **Problem:** Line 262 defines "Author", "Review" and "Delegated". Row S (line 883) uses "Drafting".
* **Suggested fix:** Relabel row S, or define the term.

#### R7. M15: only partly done - Nit
* **Lines:** 60, 441-449, 525, 907, 991-992, 1009, 1065, 1115, 1125.
* **Problem:**
  * File entries with no design decision remain: `.gitignore`, `.swift-format`, `Assets.xcassets` and `Log.swift`.
  * Only the timeline constants have one home (`TimelineConfig`, line 1065). The rest are scattered through the prose:
    * place radius 75 m and points-of-interest radius 50 m
    * rate-limiter delays
    * the 12-hour city stay
    * the 500-point path cap
    * the 10-second wake budget
    * the background-task begin times, which appear only at line 1115
* **Suggested fix:** Drop those file entries. Add one "Tunable starting values" table, and point every other mention to it.

#### R8. M16: the plan still says "spike" - Nit
* **Lines:** 60, 968, 993.
* **Problem:** The plan still names `docs/Spikes.md`, alongside "recorder test" and "geocoder probe".
* **Suggested fix:** Rename the file to `docs/TestResults.md` or similar.

#### R9. M8: the counting rule is stated two ways - Nit
* **Lines:** 142 vs 224, 686, 691.
* **Problem:** Line 142 says "N includes the current visit" as a general rule. The city message counts earlier stays ("<n> times before"); only the friend message includes the current visit.
* **Suggested fix:** State the city rule and the friend rule separately in line 142.

#### R10. M2: the v1.1 tag merge rule conflicts with v1's fixed tag IDs - Nit
* **Lines:** 543-544, 942.
* **Problem:** Tag IDs are UUIDv5 of the visit and person, so they are fixed. A re-tag after an untag can only clear `isRemoved` on the same record. Line 942 says "removal wins for people and tags", which would make a re-tag impossible to sync. Round 1 asked for re-tag behaviour to be defined, and it still isn't.
* **Suggested fix:** State that re-tagging clears `isRemoved`. Change line 942 so tags merge by timestamp, and keep "removal wins" for people only.

#### R11. M3: the fixed geocoder locale isn't checked - Nit
* **Lines:** 457, 969.
* **Problem:** The fixed `preferredLocale` is `en_US_POSIX`. That is a formatting locale, and Apple Maps may not return results in it (verify). The phase 1 gate also leaves out the round-1 check: the same coordinate must give the same key under two device languages.
* **Suggested fix:** Use `en_US` unless phase 1 shows otherwise. Add the two-language check to the phase 1 gate.

#### R12. M14: the success metric drops running - Nit
* **Lines:** 71 vs 1195.
* **Problem:** The goal covers "walking and running legs". The success metric covers "walking legs" only.
* **Suggested fix:** Make the metric match the goal.

## egm-inventive-catalyst findings

Merged by the main session; the reviewer's report went to the main session after the synthesizer stopped on a usage limit. Status: completed. 9 findings of its own and 13 round-1 items not fully resolved. Severities are the ones the reviewer proposed.

### Part 1: False compromises

| # | Severity | Lines | Problem | Suggested fix |
|---|---|---|---|---|
| IC1 | Major (close to Blocker) | 408, 418–421, 433–434, 238–246, 649, 668–670, 1064, 1114 | The live window deletes or puts a gap over restored and imported rows that have no raw data on this phone. The builder's snapshot has no `source`. After a restore or an onboarding import, the last 48 hours of unedited rows are deleted, and the deletes sync to iCloud. | Add a `rawCoverageStart` watermark, reset on restore. Limit the live window and rebuild to that point onward. Add `source` to the snapshot. Treat imported rows and rows from before coverage starts as occupied time. No gaps before coverage starts. |
| IC2 | Major | 42, 197, 422–425, 433–437, 535, 860–864, 1165 | Pinning freezes both a row's ID and its times. A relabelled ongoing leg ends up as Train followed by Vehicle. Edited days skip every rebuild. Alternative V's "hardest case" reasoning doesn't hold, because the live window already builds around pinned rows. | Split pins in two. **Anchored** (tag, relabel, place change): the ID follows the row with the most overlap. **Fixed** (time edit, merge, removal): times are frozen. Rebuild every day that has raw data. Smallest version: give legs the ongoing exception that visits have. |
| IC3 | Major | 102, 248–256, 425, 569, 573, 575 | "Remove" mixes "this is wrong" with "erase this". Removed rows keep their coordinates locally and in iCloud. A deleted day flags only rows that start in it. A removed false stop leaves a hole instead of one leg. | Two verbs. A **correction** edit ("not a stop" / "not a trip") lets the neighbours merge. **Delete** removes raw data and the computed rows, sends CloudKit deletes, and clips rows that cross the range edge. |
| IC4 | Major | 156, 246, 617–620, 637–647, 852–858, 943 | Duplicates from an old phone that was offline during a handover are accepted, and a v1.1 claim field is planned to fix them. | Put `RecorderClaim.current` in each batch, unchanged and with its stored system fields, using `atomicByZone`. A stale claim makes the batch fail; treat that as role loss. No schema change. **Verify:** `CKSyncEngine` supports `atomicByZone`. |
| IC5 | Major | 88, 206, 221, 447–449, 462, 682, 907 | City notifications are off everywhere while the import naming backlog runs. That backlog runs only while charging and takes days to weeks, during the user's first weeks with the app. | Block only while there are unnamed imported places within about 50 km. Move those jobs to the front of the queue on arrival. Optionally look up business names lazily. |
| IC6 | Nit | 155, 385–396, 891, 899–901, 946 | The pre-unlock buffer is plaintext, but encrypting it costs little. | Curve25519 key pair; public key in `capture-config.json`, private key in the Keychain; seal each line. |
| IC7 | Nit | 375–383, 760, 968, 972 | Phase 0 compares the two policies on different weeks. | Replay the `driving` week with `gps` samples filtered out to judge `none` on the same drives. Keep the `none` week for battery. |
| IC8 | Nit | 623 | A full iCloud quota is retried only when the user opens Settings, so backup can stall silently. | Retry on each processing pass with backoff; show a badge or send a one-time notice. |
| IC9 | Nit | 604–606, 619 | Deleting `PendingSyncChange` rows by record name on success can lose a change made after the batch was built. | Delete only rows created before the batch was built, or compare a version number. |

### Part 2: Round-1 findings not fully resolved

| # | Severity | Item | Problem | Suggested fix |
|---|---|---|---|---|
| IC-R1 | Major | C1 (lines 335, 759, 1046, 1150, 1178) | `TestSupport` may depend only on Domain, but its fake `SyncEngineProtocol` needs Sync and CloudKit. The import check fails. | Move the fake into `SyncTests`, or let `TestSupport` depend on Sync. |
| IC-R2 | Major | C2 (lines 443, 524, 555, 668–671, 207) | `Visit` has no `googlePlaceID`. The HOME/WORK labels from the import aren't stored anywhere until places exist. | Add `Visit.googlePlaceID`. Add a local model for imported labels. |
| IC-R3 | Major | C3 / M8 (lines 172, 441, 571, 631–632, 681, 1131) | Setting Home in onboarding needs a `Place`, but only `PlaceMatcher` creates places. Onboarding creates data, so a restore always hits "both copies exist". | Let `StoreWriter` create a user place, or keep the Home coordinate in settings. Offer restore during onboarding, or rewrite CUJ 8. |
| IC-R4 | Major | M2 (lines 543–544, 916–918, 942) | Tag record names are fixed (UUIDv5), and v1.1 plans "removal wins" for tags. An untagged person could then never be tagged on that visit again, and record names are permanent. | Re-tagging sets `isRemoved = false` with a newer `modifiedAt`. In v1.1 the last writer wins for tags; keep removal-wins for `Person` only. |
| IC-R5 | Major | M3 (lines 140, 457, 969) | The phase 1 gate has no check that two device languages give the same city key. The behaviour of `en_US_POSIX` with MapKit isn't marked as unverified. | Add the check. Consider `en_US`. Mark it **(verify)**. |
| IC-R6 | Major | D3 / D4 / D5 (lines 135–143, 262, 278–283, 887–890) | These decisions are marked "Delegated" but aren't in the Open Questions table, so nothing tracks the author's confirmation. | Add one Open Questions row for each, or record the author's confirmation. |
| IC-R7 | Nit | M1 (lines 300, 349, 603–606, 1047) | Two descriptions of how pending rows reach the engine: "after each save" and a pipeline "hand-off" stage. | Pick one. |
| IC-R8 | Nit | M8 (lines 142, 224, 686) | "N includes the current visit" sits in a row that also covers city stays. | State the city and friend counting rules separately. |
| IC-R9 | Nit | M14 (lines 71, 101, 753, 1195) | The Goals say the export includes "edits", but it contains effective values only. The walking metric leaves out running. | Align the Goals and the metric. |
| IC-R10 | Nit | M16 (lines 60, 968, 993) | `docs/Spikes.md` still uses the old word. | Rename it, for example `docs/TestResults.md`. |
| IC-R11 | Nit | M10 (line 883) | "Drafting" isn't one of the defined attribution labels. | Define it or replace it. |
| IC-R12 | Nit | M21 (lines 333, 1070–1071) | The `SolaKit` views have no string catalog. | Add one with `Bundle.module`. |
| IC-R13 | Nit | M23 (lines 63, 924, 967–979) | Where `SchemaV1` freezes is ambiguous, and the battery gates leave out the 5%-per-day cap. | Name the build where it freezes; add the cap to the gates. |

The reviewer checked these items and found them resolved: D1, D2, C4, M4, M5, M6, M7, M9, M11, M12, M13, M15, M17–M20, M22, M24, and most of the grouped Nits.
