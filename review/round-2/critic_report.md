# Critic Review Report, Round 2 (Stage 7)

**Target:** `/Users/christophschneider/Documents/Code/app_path/docs/designs/sola_path.md`, revision 2, lines 1-955 only. The Detailed Implementation Plan (line 956 onwards) was not reviewed.

**Mode:** REVIEW. **Standard:** `feature-spec-standard.md` (egm-design, egm-structural). egm-style used its own persona criteria.

## Reviewer Status

| Reviewer | Status | Raw findings (B / M / N) |
| --- | --- | --- |
| `egm-design` | completed | 1 / 13 / 12 |
| `egm-structural` | completed | 0 / 2 / 15 |
| `egm-style` | completed | 0 / 6 / 22 |

**After removing duplicates:** 1 Blocker, 20 Majors, 40 Nits.

**Round 1 status:**
- All reviewers agree that the round-1 Blockers C1-C4 and nearly all round-1 Majors are fixed in this text.
- Every section the standard requires is present, and the heading levels are sound.
- Still open from round 1:
  - duplicate people after a restore
  - Health denial can't be detected
  - "you" vs "the user"
  - bullet marker style
  - diagram widths
  - the undefined "Drafting" label

---

## Blocker

### B1. The live rebuild window doesn't say which existing rows it owns, so restored and imported history can be wiped or duplicated

- **Lens:** egm-design
- **Where:** lines 241-245, 407-408, 422-430, 649, 669
- **Problem:**
  - Every pass rebuilds the last 48 hours from the raw data on this phone. Existing unpinned rows are either matched (they keep their ID) or replaced (lines 426-430).
  - After a restore (CUJ 8), the new phone has downloaded the old phone's `native` visits and legs, but it has no raw data behind them. On the first pass, those unpinned rows inside the window either vanish (replaced by `noData`/`locationMissing` gaps) or sit beside the new phone's rows as duplicates. The spec doesn't say which.
  - With backup on, the deletions upload, so the only copy in iCloud is lost too.
  - Line 649 ("restored history is never rebuilt") protects only the day-by-day rebuild, not the live window.
  - Imported rows have the same gap. Line 669 checks overlap only visit-to-visit and leg-to-leg, so an imported visit can land on top of native legs or gaps.
- **Fix:**
  - Add a `rawCoverageStart` watermark to `PipelineState`: the earliest raw row on this phone, set on first capture and reset on restore.
  - The builder never creates, changes or deletes rows that start before `rawCoverageStart`.
  - The builder treats imported rows as occupied time, like pinned rows.
  - Import skips any element that starts at or after `rawCoverageStart`.
  - State these rules in "Timeline builder" and "Google import", and add a restore check to CUJ 8.

---

## Major

### M1. Raw data that arrives more than 48 hours late is never processed

- **Lens:** egm-design
- **Where:** lines 315, 370, 390-396, 408, 433-437, 559
- **Problem:**
  - Line 315 says every stage keeps a watermark, but the timeline stage uses a fixed 48-hour wall-clock window, and `PipelineState` has no timeline watermark.
  - Raw data can arrive later than 48 hours: the motion copy reaches back up to 7 days (line 370), and the pre-unlock buffer can hold days of events.
  - Those periods stay gaps until the next algorithm version change. The app silently loses data it did record.
- **Fix:**
  - Keep a "dirty from" watermark: the earliest time of any raw row inserted since the last pass.
  - The live window starts at whichever is earlier, now minus 48 hours or dirty-from, and is still extended to visit boundaries.
  - Clear the watermark after a successful pass.

### M2. Day-by-day rebuild has no rules for day boundaries or time zones

- **Lens:** egm-design
- **Where:** lines 409, 433-437, 575
- **Problem:**
  - "Local day" is not defined in the spec. Rows carry their own `timeZoneID`, so it's unclear which zone a travel day uses.
  - Nothing says what happens to a visit or leg that crosses midnight into a day that is skipped (pinned) or not yet rebuilt.
  - Delete-a-day removes the rows that start inside the range. An overnight visit that started the evening before keeps its row, while its raw data is deleted.
- **Fix:**
  - Define a row's day as the day it starts on, in its own time zone.
  - Extend the input for day D to the visit boundaries on both sides.
  - Treat a row that crosses into a skipped day as pinned.
  - State whether delete-a-day clips rows at the range edges or removes them whole.

### M3. Merging or retiming visits leaves overlapping legs and gaps that are never repaired

- **Lens:** egm-design
- **Where:** lines 422-425, 434-436, 570, 725
- **Problem:**
  - Merging A and B sets the survivor to run from A's start to B's end. The legs and gaps between A and B stay, now inside the merged visit.
  - Older days never rerun: the rebuild skips days that contain pinned rows. So the timeline shows a leg inside a visit, the distance statistics count it, and `Leg.fromVisitID`/`toVisitID` can point at a visit that was merged away.
  - Retiming a visit over a neighbouring leg has the same problem.
- **Fix:**
  - Either `EffectiveTimeline` hides unpinned legs and gaps that a pinned visit's effective time range fully covers, and clips partial overlaps,
  - or merge and retime set `isRemoved` on the covered legs in the same `StoreWriter` save.
  - Add the chosen rule to the removal/merging table.

### M4. "Delete" keeps the location data on the phone and in iCloud

- **Lens:** egm-design
- **Where:** lines 101-102, 254-256, 569-576
- **Problem:**
  - Removing a visit, a leg, a day or a range only sets `isRemoved` on an edit record.
  - The computed rows keep their coordinates, times, path and `placeID`, and with backup on they stay in iCloud.
  - Removed places keep their coordinates and address, and removed people keep their name.
  - For a privacy-first app, this falls short of what a user expects when they tap Delete.
- **Fix:**
  - On removal, `StoreWriter` clears the location fields and keeps only the ID and times needed to pin the row.
  - Rows on deleted days that have no raw data left are hard-deleted, with CloudKit deletes.
  - CUJ 9 states what data survives a delete.

### M5. "Delete everything" skips the iCloud copy when backup is off

- **Lens:** egm-design
- **Where:** lines 102, 576, 634
- **Problem:**
  - Line 102 promises that "Everything" includes the iCloud copy, but line 576 deletes the zone only if backup is on.
  - Line 634 lets the user turn backup off and keep the iCloud copy, so a copy can exist while backup is off.
- **Fix:**
  - When an iCloud account is available, always check for the `SolaPath` zone and delete it.
  - If iCloud is unreachable, tell the user and offer to retry.

### M6. The recorder-role rules contradict each other, and losing the role doesn't stop queued uploads

- **Lens:** egm-design
- **Where:** lines 244, 604-607, 640-646
- **Problem:**
  - On role loss, the phone sets `isRecorder = false` and turns backup off. But line 646 says "with backup off, the phone is always the recorder".
    - Read literally, the old phone starts recording again straight away.
    - Read the other way, it can never record again, and the spec doesn't say how to restart recording.
  - Step 2 deletes `PendingSyncChange` rows, but `CKSyncEngine` saves its own copy of the pending changes (line 605) and can still send them.
- **Fix:**
  - Define the states explicitly: `isRecorder = false` persists until the user taps "Record on this phone".
  - Change line 646 to match.
  - Role loss happens in this order: stop the engine, remove the pending changes from its state, then delete the rows.

### M7. Restore is a trap, because a new phone records from onboarding onwards

- **Lens:** egm-design
- **Where:** lines 161-178, 241, 626-632
- **Problem:**
  - CUJ 8 assumes a new phone with no Sola Path data. But CUJ 1 starts recording at onboarding and never offers a restore.
  - By the time the user turns backup on, the phone has data, so they land in the "exists/exists" case. There, "Keep this phone's data" deletes the whole iCloud history to keep a few hours of local data.
  - The spec doesn't say whether raw-only data counts as "data on this phone".
- **Fix:**
  - Add an onboarding step, "Restore from iCloud?", shown before recording starts when an iCloud copy exists.
  - Define "data on this phone" as computed rows or edits.
  - When the local data starts after the newest iCloud record, offer a third choice that downloads the iCloud history and keeps the newer local days.

### M8. Summing HealthKit samples double-counts iPhone and Apple Watch

- **Lens:** egm-design
- **Where:** lines 472-473, against the goal at line 71
- **Problem:**
  - Summing raw `distanceWalkingRunning` samples adds up the overlapping samples that iPhone and Watch both write.
  - A Watch wearer's walks come out roughly doubled, which breaks the 10% walking goal.
  - Samples that only partly overlap a leg are not prorated.
- **Fix:** use `HKStatisticsQuery` with `.cumulativeSum` over the leg's interval, which removes overlaps between sources. Do the same for `distanceCycling`.

### M9. Naming imported places takes far longer than promised, and city notifications stay off until it finishes

- **Lens:** egm-design
- **Where:** lines 88, 206, 447-449, 682, 907
- **Problem:**
  - CUJ 4 promises names "over the following minutes to hours". The limits allow much less:
    - wake passes last 10 seconds, at 1 request per second
    - the backlog runs only in a `BGProcessingTask` that needs external power
    - each place can need up to 3 requests
    - native jobs go first
  - 2,000-5,000 imported places can therefore take days.
  - Line 682 blocks every city notification while any imported place is "waiting", and "waiting" is not defined.
- **Fix:**
  - Run the queue continuously while the app is in the foreground, and show progress on the Import screen.
  - State an estimate: places × requests ÷ rate.
  - Define "waiting" as `pending` only.
  - Block only the cities whose nearby imported places are still unnamed.

### M10. `Visit` has no `googlePlaceID` field, but import and place matching depend on it

- **Lens:** egm-design (confirmed against the text)
- **Where:** lines 524-527, 563, 668, 670
- **Problem:**
  - Line 668 sets `googlePlaceID` on imported visits, and line 670 groups them by it.
  - Only `Place` has the field (line 527), and the index at line 563 is on `Place`.
  - This grouping is the main defence against geocoder rate limits.
- **Fix:** add `googlePlaceID: String?` to `Visit`, decide whether it syncs, and index it.

### M11. "Ready for v1.1" overlooks v1 apps that are already installed

- **Lens:** egm-design
- **Where:** lines 112-114, 617, 620, 941-944
- **Problem:**
  - A v1 iPhone app that hasn't been updated resolves conflicts with local wins (line 620) and skips fetched records that have a pending local change (line 617).
  - Once v1.1 adds Mac editing, those old apps will overwrite the Mac edits.
  - That back-off behaviour can't be added to v1 later; it has to ship in v1.
- **Fix:**
  - Add a small `SyncProtocol` record (for example `minClientVersion`) to the v1 zone.
  - A v1 app that sees a higher value stops sending and asks the user to update.
  - Add the record to the schema items at lines 916-921 that the first deploy must get right.

### M12. The battery metric may measure the wrong thing

- **Lens:** egm-design
- **Where:** lines 63, 906
- **Problem:**
  - Settings → Battery shows each app's share of the battery used, not a percentage of full capacity **(verify)**.
  - Read from that screen, "3% per day" depends on how much the phone was used overall. A heavy-use day makes the app look cheap, and an idle day makes it look expensive.
- **Fix:**
  - Either define the metric as the app's share multiplied by that day's total drain, or say the target is a share figure and justify the 3%.
  - Phase 0 logs both numbers.

### M13. The city notification log key can change, which sends duplicate notifications

- **Lens:** egm-design
- **Where:** line 685 (see lines 415, 390-396)
- **Problem:**
  - The key `city|<cityID>|<stay start>` changes when motion data refines a visit's start, or when an earlier visit in the same city arrives late.
  - A new key sends a second "Welcome back" for the same stay.
- **Fix:** before sending, check for any `city|<cityID>|…` log whose `sentAt` falls inside the current stay, or key the log on the stay's first visit ID.

### M14. Phases and the "recorder test" are used throughout the spec but never defined in it

- **Lens:** egm-structural, egm-style
- **Where:** lines 60, 64, 137-143, 149, 153, 375, 383, 414, 464, 468, 479, 716, 762, 850, 888, 923
- **Problem:**
  - The spec relies on phases 0, 1, 3, 4, 7 and 8 for its gates, decision dates and starting values, for example "phase 8's gate" at line 923.
  - The phases are listed only at line 960, which is outside the spec.
  - Within lines 1-955, only the milestones A-D are defined (line 280), and nothing links phases to milestones.
- **Fix:**
  - Add a short table near line 280 with each phase's number, its one-line content, its milestone and its gate.
  - Or add "Phase" and "Recorder test" rows to the Terms table, pointing to the plan's gate table.

### M15. Broken cross-reference to "Data contracts"

- **Lens:** egm-structural
- **Where:** line 407
- **Problem:**
  - Line 407 says the builder's types are in "Data contracts", but no heading or label with that name exists.
  - `TimelineInput` and `TimelineOutput` appear only in the out-of-scope plan (line 1064).
  - Round-1 M18 asked for these types to be written out.
- **Fix:** add a short "Data contracts" sub-block under "Timeline builder" that lists their fields, or point line 407 to the plan entry.

### M16. The open-questions table gives two different dates for choosing the sampling policy

- **Lens:** egm-style
- **Where:** line 139, against lines 375 and 383
- **Problem:** line 139 says the shipping sampling policy is decided in Phase 0. Lines 375 and 383 say phase 4 picks it.
- **Fix:** split row 139 in two: "whether the battery target holds" (Phase 0) and "which sampling policy ships" (Phase 4).

### M17. The notification-count question mixes two different rules

- **Lens:** egm-style
- **Where:** line 142, against lines 224, 686, 691
- **Problem:**
  - Line 142 says "N includes the current visit".
  - That is true only for the friend count. The city count (lines 224, 686) counts earlier stays only.
  - The author is asked to confirm a rule that is worded wrongly.
- **Fix:** reword it as: "City: imported stays count, the home city is excluded, and n counts earlier stays only. Friend: n counts all visits to the place, including the current one and imported ones."

### M18. The privacy claim about contact fields is broader than the design

- **Lens:** egm-style
- **Where:** line 126, against line 545
- **Problem:** line 126 says the app reads nothing from a contact card beyond the name, but `PersonContactLink` stores `contactIdentifier`.
- **Fix:** "The app reads only the name and the contact identifier of a picked contact."

### M19. The data-loss claim that justifies the custom sync layer is stated as verified fact

- **Lens:** egm-style
- **Where:** lines 269, 794
- **Problem:**
  - Line 794 states that SwiftData CloudKit sync deletes the local store, and that Apple engineers call this intentional.
  - Round 1 could not retrieve the cited forum threads, and the concept brief marked the claim "(verify, high impact)".
  - The design's most expensive decision, writing its own sync layer, rests on this claim.
- **Fix:**
  - Attribute the claim to the forum threads.
  - Then either record a device test that confirmed it, or mark it **(verify)** and add it to the Risks table.

### M20. "Delegated" decisions need confirmation, but nothing tracks it

- **Lens:** egm-style
- **Where:** line 262; rows at lines 278-282; rows Z-AC at lines 887-890
- **Problem:** line 262 says delegated choices still need the author's confirmation, but none of them is in the Open Questions table.
- **Fix:** add one Open Questions row that lists the delegated decisions, with a "Decided when" value. If the author has already confirmed them, relabel them "Author".

---

## Nits

| # | Lines | Lens | Problem | Suggested fix |
| --- | --- | --- | --- | --- |
| N1 | 60 | style | The *(starting value)* marker is promised in Goals but only used in the Technical Plan. | Move the sentence to the start of the Technical Plan, or drop it. |
| N2 | 42, 197 vs 424 | style | "Pinned row" never changes its times, but an ongoing visit's end time can still be set. | Add that exception to the Terms entry and to CUJ 3. |
| N3 | 49, 51 | style | "Most common tool" and "moved on-device in 2024-25" have no source. "Several menus deep" is a usability complaint under a privacy heading. | Cite sources or drop the claims. Keep the menu path and drop "several menus deep". |
| N4 | 51, 665 | style | The Google export menu path is not in any supplied context. | Mark it **(verify)**, or note the Maps version it was read from. |
| N5 | 276 | style | "`CLGeocoder` is deprecated from iOS 26" has no source. | Link Apple's deprecation note, or mark it **(verify)**. |
| N6 | 140 | style | "Developer forum posts report gaps…" cites nothing. | Link the thread or drop the sentence. |
| N7 | 135-157 | style, structural | The tables have inconsistent cells. "Decided when" mixes phases and owners. "Default" mixes "none; …", "`none`" and "—". Status uses five ad hoc labels, one of them free text (line 153). Line 137 is redundant. | Split out a "Decided by" column, use "—" for no default, use a fixed set of status labels, and drop "(a prerequisite)". |
| N8 | 17, 157, 323, 361 | structural, style | Cross-references don't match the target names ("Network calls" vs "Network calls and privacy", "Rollout" vs "Rollout and rollback") and are plain text, not links. | Use the exact names as Markdown anchor links. |
| N9 | 174-177 | style | The "Denied permissions" heading also covers approximate location, which is a reduced grant, not a denial. | Rename it "Denied or reduced permissions". |
| N10 | 198 | style | CUJ 3 says only future visits show a new name. Past visits do too. | "All visits to that place, past and future, show the new name." |
| N11 | 97, 217, 677 | style, structural | The late-arrival caveat is repeated in CUJ 5 but not in CUJ 6. CUJ 5 also packs its "Then" outcomes into one paragraph. | Drop the repeat from CUJ 5 and split its outcomes into sub-bullets. |
| N12 | 245-246 | style | Two bullets state the same duplicates fact. | Merge them into one "Known limitation" bullet. |
| N13 | 88, 205 | style | "Batch" is never defined. | Define a batch size in the import steps, or say "as they are saved". |
| N14 | 883, 262 | style, structural | The "Drafting" attribution label is undefined (left over from round 1). | Relabel row S or define "Drafting". |
| N15 | 437, 632, 668, 669, 677 | style | Vague or filler phrasing: "in plain words", "simply", "by now", "Skipped rows", and "the element's offset" (two offsets exist). The "more than 50%" at 669 conflicts with "50% or more" in the builder. | Tighten each phrase, name the offset field, and align the overlap threshold. |
| N16 | 639 | style | "Normally survives a reinstall" gives no consequence when it doesn't. | State the outcome (the role is lost) and what the user does about it. |
| N17 | 105, 365, 732, 736-745 | style, design | The "complete list" of network calls misses APNs registration at startup (it runs even with backup off) and possibly `AppTransaction`. | Register for push only when backup is on, list `AppTransaction`, or soften "complete list". |
| N18 | 781, 787, 812, 849 | style | Unsourced or undated figures: "used most", "gigabytes", "still changing", "estimated at 10-20%". | Cite sources, calibrate the wording, add "as of November 2026", and say who made the estimate. |
| N19 | 767, 860-870, table rows M, P, Q, S, Y | design, structural, style | W states no accepted cost. V's con describes something the chosen design already does. Several table rows give a drawback instead of an accepted cost. | Rewrite V and W, and fill in the table rows or rename the column to "Decision and reason". |
| N20 | 912, 913, 945 | style | The storage numbers disagree (under 1 MB/day vs about 300 MB/year), and the compression assumed at line 945 is unstated. | Compute the figures from bytes per row, or label them as unmeasured estimates. |
| N21 | 113, 466, 479, 582, 900 | style | Small consistency gaps: the 113 list omits items from 916-921. 466 relies on `preferredLocale` without a check. 479 assumes the reader knows the plan. 582 says "a few hours behind". 900 omits `prebuffer-draining.jsonl`. | Align each one as described in the style report. |
| N22 | 304-308 | structural, style | The Store box in the diagram has a ragged right edge (79-81 characters). | Pad the box borders or trim the text lines. |
| N23 | 12-14, 76, 86, 91 | structural, style | "You" vs "the user" is still mixed (round-1 Nit). | Pick one form for the spec. |
| N24 | throughout | structural | Bullet markers are mixed (`*` and `-`), even within the Overview (round-1 Nit). | Use one marker throughout. |
| N25 | 62, 360, 441, 494, 597, 897 | structural | Bold pseudo-headings use three punctuation styles and can't be linked. | Use H4 headings in the long Technical Plan sections, and one style elsewhere. |
| N26 | 769-891 | structural | Alternative letters are split between H3s and the table, out of order. | Re-letter them, or add a note saying which letters are in the table. |
| N27 | 538-545 | structural | `PersonContactLink` sits in the "People (synced)" table but is local-only, and it has no `id`. | Move it to "Local working data". |
| N28 | 485-563, 617, 620, 637 | structural, design | `RecorderClaim` is missing from the Data model, and under the general local-wins rule two phones can overwrite each other's claim. | Add a CloudKit-only records table. Exempt `RecorderClaim` so the server copy wins. |
| N29 | 131-157 | structural | Open Questions and Risks comes before the terms it refers to. | Move it after Non-Functional Requirements, or add a note that it points forward. |
| N30 | 145-157 | structural, design | The Risks table is missing raw storage growth (about 300 MB), a full iCloud quota, SwiftData performance at about 1M motion rows a year, and the planner's all-time count cost. | Add these rows, pointing to the existing sections. |
| N31 | 7, 893, 927, 938, 954 | structural | Horizontal rules are used inconsistently, and Future Improvements comes after Additional Resources. | Keep rules only at the spec/plan boundary, and swap the two sections. |
| N32 | 934, 936 | structural | The local context copies are named as code paths, not links. | Make them relative links. |
| N33 | 563 vs 514-518 | design | The index is named `startUTC` on the raw models, but their fields are `time`, `arrival` and `start`. | Name the index per model. |
| N34 | 581 | design | An `AsyncStream` delivers each element to only one consumer, but several view models observe `changes`. | Use a broadcaster or `@Observable` change tokens. |
| N35 | 371 | design | A walking interval that is still in progress is queried once and never again. | Query only finished intervals. |
| N36 | 377-381 | design | The `driving` policy's stop rule ("non-automotive for 3 minutes") has no data source. | State whether it uses live motion updates or a check on each location callback. |
| N37 | 399, 441 | design | Approximate location creates wrong places and wastes geocodes. | Skip place creation while accuracy is reduced, or mark those places as approximate. |
| N38 | 657 | design | Google `distanceMeters` appears only in the legacy format in the Dawarich source. | Mark it as an assumption checked in phase 1. |
| N39 | 173, 243, 545 | design | Restore duplicates people, because `PersonContactLink` is local-only (round-1 N9, still open). | On a pick with no link, offer to match an existing person by name. |
| N40 | 174-176 | design | iOS doesn't tell apps that Health read access was denied (round-1 N10, still open). | Trigger the fallback on "no samples". |
