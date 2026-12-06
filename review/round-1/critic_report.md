# Goldfish Review Report (Stage 7: Critic Review)

**Target:** `/Users/christophschneider/Documents/Code/app_path/docs/designs/sola_path.md` (lines 1-781; the Detailed Implementation Plan from line 782 was not reviewed)

**Standard:** `feature-spec-standard.md` (design and structural lenses); style persona criteria (style lens)

## Reviewer Status

| Reviewer | Status | Raw findings (Blocker / Major / Nit) |
| --- | --- | --- |
| `egm-design` | completed | 0 / 13 / 15 |
| `egm-structural` | completed | 1 / 7 / 10 |
| `egm-style` | completed | 0 / 12 / 27 |

After merging duplicates: **1 Blocker, 23 Major, 52 Nit.** Where reviewers gave the same issue different severities, the higher one is kept and the difference is noted.

Checked against the sources: the Apple page lists `MKReverseGeocodingRequest` as available from iOS 26.0. The Dawarich article shows phone-export coordinates as `"50.0506312°, 14.3439906°"` strings, never with a `geo:` prefix, does not split formats by iOS or Android, lists `IN_RAIL_VEHICLE` (not `IN_TRAIN`), and calls Records.json the most common Takeout file. `concepts_brief.md` lists car distance and data layers under "Proposed by the review, to confirm" (line 232), lists the country-boundary file as "Open, author to decide" (line 218), and lists continuous GPS as "Rejected in review" (line 203).

---

## Blocker

### B1. Several alternatives are rejected for preference, not for a stated trade-off
* **Reviewers:** `egm-structural` (Blocker for G, Major for A, E, F), `egm-design` (Major)
* **Lines:** 594-598 (A), 600-604 (B), 621-631 (E), 633-639 (F), 641-645 (G)
* **Problem:** The standard says each rejection must state a concrete technical or scope trade-off. These rejections only repeat the decision: "wants an app of their own", "iOS only", "chose an Apple-only stack", "chose to own the sync layer", "iOS 27 only". Alternative G is the worst case. Its own Pros (line 643) say every API the design needs exists in iOS 26, and its only Con names no actual SwiftData workaround, so nothing argues against it. Alternative A calls Arc Timeline local-first (line 596) but then cites unnamed "privacy rules". The brief asked the author to "name one thing those apps get wrong" (concepts_brief.md line 197), and the design does not answer.
* **Fix:** Give each rejection its deciding cost. For A, name the Sola privacy or design rule Arc breaks, or the loss of control over the data model and roadmap. For E and F, point to the "no third-party dependencies" requirement (line 744) and the maintenance risk. For G, name the iOS 27-only API or SwiftData fix, or state the scope trade-off plainly (for example, "one OS version to test for a solo v1; lost reach is accepted"). For B, say why Android is out of scope beyond "iOS only" (line 603 already gives the Play Services reason, so the rejection line can reference it).

---

## Major

### M1. No Risks & Mitigations section
* **Reviewers:** `egm-structural`, `egm-design`
* **Lines:** whole document. Risks are scattered across 106-123, 298, 311, 347, 452, 469, 743 and 757.
* **Problem:** The standard requires the spec to list its failure modes, security implications, scale limits and mitigations explicitly. Several "top technical risks" from the brief (concepts_brief.md lines 72-95) have no visible mitigation. Examples: App Review rejecting the "Always" location justification (brief line 134), duplicates when sync is turned off and on (brief line 88), losing CoreMotion history if the app gets no wake for 7 days, CloudKit rate limits on the first upload after a large import, and clock skew affecting `fieldTimestamps`.
* **Fix:** Add an H2 "Risks & Mitigations" between Alternatives Considered and Non-Functional Requirements. Use a table with Risk, Impact, Status (verified or assumption), Mitigation, and the test or spike that retires it. Cover at least: unmeasured battery target, unverified Google format, force-quit relaunch, the unencrypted pre-unlock buffer, CloudKit schema that can only grow, geocoder and CloudKit throttling, App Review of "Always" location, raw data not backed up, and MapKit address-field gaps.

### M2. Reprocessing can still orphan user edits and tags
* **Reviewer:** `egm-design`
* **Lines:** 322, 333-334, 401, 413-415 (breaks the goal at 54 and CUJ 3 at 159)
* **Problem:** An edit or tag survives only if the builder gives the row the same ID again (at least 50% time overlap and within 150 m). Fixed boundaries (line 334) cover only time, merge and split edits, not `LegEdit.mode`, `PlaceEdit` or `VisitPerson` tags. If a later run splits or shifts a relabelled "Train" leg, the relabel is silently lost, which contradicts "A relabel survives all later reprocessing". "50% overlap" does not say 50% of what. The 48-hour window cuts visits longer than 48 hours, so the cut piece gets a new ID.
* **Fix:** Treat any computed row that has an edit or tag as fixed, keeping its ID and time range. Store the time range in `LegEdit` and `VisitEdit` so an orphaned edit can be reattached. Define overlap as intersection divided by the shorter interval. Extend each window back to the start of any visit that crosses its edge. Add `PathReplay` fixtures that check edits survive an algorithm change.

### M3. Deleted days can come back, and raw coordinates are never deleted
* **Reviewer:** `egm-design`
* **Lines:** 215, 334, 375, 450 (breaks CUJ 9 and the goal at 79)
* **Problem:** Deletion is a marker on a single row ID. After an algorithm change, the builder rebuilds the whole raw-data period and can create new rows with new IDs inside the deleted day, so the day reappears. Nothing says the raw rows for that range are deleted, so the location data stays on the phone for up to 365 days and can show up in Diagnostics. What happens to visits when a place or person is deleted is not defined.
* **Fix:** Store range deletions as a synced `DeletedRange` edit (start, end) that the builder treats as a fixed exclusion, and delete the raw rows in that range when it is applied. Define the effect of deleting a place (its visits are unassigned or deleted) and a person (its `VisitPerson` and `PlacePerson` rows are marked deleted).

### M4. Arrival notifications have nothing that wakes the app at the 10-minute mark
* **Reviewer:** `egm-design`
* **Lines:** 269, 496, 501 (affects CUJ 5 at 179 and CUJ 6 at 185-187)
* **Problem:** The planner runs only when the app wakes, and fires only once a visit has lasted 10 minutes. Under the `none` or `onePerWake` policies, nothing wakes the app 10 minutes into a stay. The next wake may be the departure, hours later. The brief notes that visit events can arrive only at departure (concepts_brief.md line 45). In practice, "after the new visit is detected" means "at or after departure".
* **Fix:** When an arrival is processed, schedule a local notification with a 10-minute time-interval trigger and text computed at that point. Cancel it on departure or when a significant change shows the user has moved away. Say the 10-minute rule is best-effort, and make the delay a test criterion.

### M5. Under the default capture policies, there are no raw points to find stays iOS missed
* **Reviewer:** `egm-design`
* **Lines:** 43, 307, 309, 326
* **Problem:** Line 326 turns groups of raw points that stay within 150 m for 10 minutes into visits. Under `none`, raw points come only from visit and significant-change events, so a stationary stay produces at most one point. `burst` runs only while driving. The 90% detection goal relies on a mechanism that has no data under the likely default.
* **Fix:** Base fallback stay detection on stationary periods in the motion data, placed using the last and next known coordinates, and accept less precise locations. Or make the 90% target depend on the policy and measure it in the recorder test as a go/no-go item. State which mechanism meets the goal under each policy.

### M6. Recorder handover can create duplicates, and the merge rule's premise is false
* **Reviewers:** `egm-design`, `egm-style`
* **Lines:** 204-205, 387, 446, 462-469
* **Problem:** The old phone stops recording only "at its next sync" (line 464). Until then, both phones compute visits and legs with separate UUIDs for the same stay, which breaks CUJ 8's "No duplicates". So line 446 ("a conflict can only come from an older copy of the same device's data") is false. `RecorderClaim` is written by several devices but is missing from the merge table (444-448), so two simultaneous claims have no defined winner. A new phone that recorded before turning on backup will overlap the restored rows, including a restored visit that is still open. The spec does not say what the old phone does with computed changes still queued after it loses the claim.
* **Fix:** Add an owner device ID and a claim number to computed rows. Keep only rows from the current claim, and have a device that loses the claim drop its pending computed changes. Define how `RecorderClaim` conflicts resolve (for example, the first writer wins and the other device asks again). On handover, close any restored open visit at the claim time. Add a "duplicates after handover" device test.

### M7. Turning backup off and on leaves stale server records, and zone deletion is ambiguous on other devices
* **Reviewer:** `egm-design`
* **Lines:** 439, 450, 452, 454
* **Problem:** While backup is off, nothing is queued, including the recorder's deletions of replaced computed rows. When backup comes back on, local rows upload, but server rows deleted locally in the meantime are never removed. They download again as phantom visits. The brief flagged this (concepts_brief.md line 88). Also, "Delete everything" and "backup off, delete iCloud copy" both delete the zone. A second device sees the same event for two different intents (wipe locally, or just stop syncing), and its response is not specified.
* **Fix:** When backup is turned back on, fetch everything first. Delete server computed records that no longer exist locally, and merge edit records field by field. Before deleting the zone, write a marker record (or use a separate marker zone) so other devices can tell the two intents apart, and specify what they do in each case.

### M8. City keys built from localized geocoder output are not stable
* **Reviewer:** `egm-design`
* **Lines:** 122, 356, 497-498
* **Problem:** The key is country code plus region plus city name, but geocoder output follows the device language. After a language change, or when the import backlog is geocoded later, the same city gets a different key ("München", "Munich", "Monaco di Baviera"). Removing accents does not fix this, and non-Latin scripts make it worse. The result is duplicate cities and wrong "First time in" and "X times before" notifications (goal at 73). The supplied Apple page documents `MKReverseGeocodingRequest.preferredLocale`, which can pin the language. The brief's grid-cell city cache (concepts_brief.md line 39) was dropped without a reason.
* **Fix:** Use a fixed `preferredLocale` for the key fields, and the device locale for display names. Or build the key from ISO codes plus a coordinate tie-break. Add a geocoder-spike check that the same coordinate gives the same key under two device languages. Say why the grid-cell cache was dropped, or restore it.

### M9. Import format detection and parsing contradict the cited source
* **Reviewers:** `egm-design`, `egm-style`, `egm-structural` (cross-reference note)
* **Lines:** 109-110, 475-476, 480
* **Problem:** The Dawarich article (cited at line 769) ties the `semanticSegments` structure to the phone export path that line 473 uses. It does not split formats into iOS (array) and Android (object) as lines 109-110 and 475-476 do. The article shows coordinates as `"50.0506312°, 14.3439906°"` strings and never mentions `"geo:"`, so detecting the array format by `"geo:"` strings (line 476) could reject real files. Line 480 says the scanner "walks the top-level array", but two of the three formats are objects whose arrays sit under `semanticSegments` or `timelineObjects`.
* **Fix:** Detect formats by structural keys, as the article does: `visit.topCandidate` or `activity.start` for the array variant, `semanticSegments` or `rawSignals` for the object variant, `timelineObjects` for legacy. Drop the platform labels until a real file is checked. Parse all coordinate encodings (E7 integers, degree-sign strings, and `geo:` only if confirmed). Reword line 480 to "walks the main element array (top-level, or under `semanticSegments` / `timelineObjects`)". Line 113 already blocks the importer until a real file is checked, which is why this is Major and not Blocker.

### M10. Which Google formats and files are in scope is unclear
* **Reviewers:** `egm-design`, `egm-style`, `egm-structural` (cross-reference note)
* **Lines:** 108-111, 164-165, 473
* **Problem:** The article says Takeout's web export usually gives Records.json and Semantic Location History, and calls Records.json the most common format. The design leaves Records.json out without saying so. Legacy Semantic Location History comes as monthly files in year folders, but the flow assumes the user picks a single file.
* **Fix:** State "Records.json (raw points) is not imported in v1" with the reason, or add an adapter for it. Allow picking several files or a folder, with one `ImportJob` per file.

### M11. Import keys and place matching create duplicates across formats and against native places
* **Reviewer:** `egm-design`
* **Lines:** 63, 341-343, 482-486
* **Problem:** `externalID` includes the format. A user who imports both a legacy file and a phone export covering the same months (common, according to the article) gets every overlapping visit twice. Line 486 removes overlaps only against native data, not between imports. Imported visits are grouped only with each other (line 485). Nothing says they are matched against existing native places, so "Home" can exist twice and friend and city counts split between the copies.
* **Fix:** Drop the format from `externalID` and use rounded start time plus place ID or rounded coordinates. Apply the "skip overlapping ranges" rule between imports too. Run the line-341 place matcher for imported visits against all places, and use `googlePlaceID` only as an extra grouping signal.

### M12. Imported rows have no source for their time zone
* **Reviewer:** `egm-design`
* **Lines:** 387, 389, 420, 506-507, 520
* **Problem:** `timeZoneID` is required on `Visit` and `Leg`, and daily summaries and the weekly recap use local days. The phone export gives only a UTC offset, and the legacy format gives UTC timestamps with no zone. An offset is not a zone ID, and a bundled time-zone database is ruled out (line 98). Imported days, especially from travel, will land on the wrong local day.
* **Fix:** Say where the zone comes from. For example, use `MKMapItem.timeZone` from the geocode result, a fixed-offset zone from the export until then, and rebuild affected daily summaries when the real zone arrives.

### M13. The walking-distance goal either compares HealthKit with itself or cannot be met
* **Reviewers:** `egm-design`, `egm-style`
* **Lines:** 47, 362
* **Problem:** Walking leg distance comes from HealthKit `distanceWalkingRunning`. If "daily walking distance" is the sum of legs, it leaves out walking inside visits and will regularly miss the 5% target. If it is Health's daily total, the goal compares HealthKit with itself and proves nothing.
* **Fix:** Decide what the goal measures. Either compare per-leg walking distance with the hand-measured ground truth (line 582), apply the 5% target to the `CMPedometer` fallback, or define the statistic as HealthKit's daily total and drop the 5% target.

### M14. Encryption cross-reference is broken and contradicts a recorded decision
* **Reviewer:** `egm-structural`
* **Lines:** 102 (against 227 and 656-663)
* **Problem:** Line 102 says encrypted CloudKit fields "remain an option (see Open Questions)". Open Questions has no such entry, the decisions table says "Standard fields only" (decided by the author), and Alternative I rejects encrypted fields.
* **Fix:** Change line 102 to "Encrypted CloudKit fields were considered and rejected (see Alternative I)". If the question really is still open, add it to Open Questions and mark the decisions-table row as open.

### M15. The production schema gate depends on an undefined "sync spike"
* **Reviewers:** `egm-structural`, `egm-style`
* **Lines:** 122, 757 (also 114, 123, 306, 581)
* **Problem:** Line 757 allows the production CloudKit schema deploy only after "the sync spike passes", but no sync spike is defined in lines 1-781. Line 122 says "geocoder spike" while the rest of the document says "test". The brief's "sync race test" (concepts_brief.md line 258) was not carried over. Because the schema can only grow once deployed, this gate matters.
* **Fix:** Use one term ("test" or "spike") throughout. Define the sync test, including what it checks (edit races between devices, sign-out, account switch, handover) and its pass criteria, in Open Questions or Testing approach. Point line 757 at it.

### M16. Data model is missing fields that the prose and the schema-freeze rule require
* **Reviewer:** `egm-structural`
* **Lines:** 334, 336, 385-405, 417, 501, 757
* **Problem:** Line 336 stamps every builder output with `algorithmVersion`, but only `Visit` lists it, not `Leg` or `Gap`. Line 334 (and the Visit detail screen at 536) supports user splits, but `VisitEdit` has no way to record one. Friend-place status is stored twice (`PlaceEdit.isFriendPlace?` and `PlacePerson.confirmed`), and line 501 uses only the second. Line 757 says every field must exist before the first production deploy, so these gaps become permanent.
* **Fix:** Add `algorithmVersion` to `Leg` and `Gap` (or narrow line 336). Add a split field to `VisitEdit` (for example `splitAtUTC?`). Keep one source of truth for friend places, or explain how the two fields differ.

### M17. Decision attribution is overstated and inconsistent
* **Reviewers:** `egm-structural`, `egm-style`, `egm-design` (optional note)
* **Lines:** 231-232, 598-735 (especially 687 and 729)
* **Problem:** The decisions table marks car distance and data layers as decided by "Brief", but the brief lists both as "Proposed by the review, to confirm" (concepts_brief.md line 232). Alternatives use four attribution labels ("by author", "in review", "in drafting", and "Brief" in the table), and none are defined or linked. Line 687 says continuous GPS was "Rejected by author", but the brief records it as "Rejected in review" (brief line 203).
* **Fix:** Mark the two rows "Proposed in brief, author to confirm" or move them to Open Questions. Define the labels once (for example, "review" means the concepts_brief.md analysis) and link the brief. Correct line 687.

### M18. Alternatives from the brief were dropped without explanation
* **Reviewer:** `egm-structural`
* **Lines:** 592-735, 98
* **Problem:** The brief's alternatives table (concepts_brief.md lines 193-218) includes options that appear nowhere here: iOS "Significant Locations" and the Journaling Suggestions API (the obvious "why not use what iOS already has" question), a replayed edit log, a separate native Mac codebase, re-routing imported Google trips, and a hashed phone number or email as the person key. The bundled country-boundary file was "Open, author to decide" (brief line 218) and is neither decided nor listed in Open Questions. Non-goal line 98 bans only a "place database".
* **Fix:** Add at least the Significant Locations / Journaling Suggestions option, the country-boundary file, and the person-key option as alternatives. Or settle the country-boundary file in Non-Goals or Open Questions.

### M19. Privacy and network-call claims disagree with each other and with the design
* **Reviewers:** `egm-style`, `egm-design` (Nit)
* **Lines:** 17, 35, 82, 550-553 (against 352-354, 364, 535, 558)
* **Problem:** "All data stays on the phone unless you turn on iCloud backup" (line 17) is contradicted by coordinates sent to Apple's geocoder and routing service. Line 553 lists HealthKit as a network call "which stays on the device", which contradicts itself. Line 82 leaves out the points-of-interest search (line 354), map tiles for the timeline map (line 535), and the push notifications `CKSyncEngine` relies on (line 558).
* **Fix:** Keep one list of network calls: MapKit (reverse geocoding, points-of-interest search when enabled, directions, map display), plus CloudKit and push notifications when backup is on. Reference it from lines 35 and 82. Reword line 17 to something like "Location history is stored only on the phone. Coordinates are sent to Apple's services to name places and measure drives. iCloud backup is opt-in."

### M20. The friend-notification visit count contradicts its own rule
* **Reviewers:** `egm-style` (Major), `egm-design` (Nit)
* **Lines:** 74, 179, 502
* **Problem:** In CUJ 5 the user has two earlier visits, and the notification says "3 visits in total". Line 502 says N counts earlier visits only, which gives 2. Line 74 suggests the current visit is included.
* **Fix:** Pick one definition and make lines 74, 179 and 502 agree (for example, "N counts all visits to that place, including the current one").

### M21. Photos and notes are labelled v1.1 work in one place and future work elsewhere
* **Reviewer:** `egm-style`
* **Lines:** 428 (against 19, 95, 103, 773-774)
* **Problem:** The heading "Room for v1.1 features" puts photos and notes in v1.1, but v1.1 is defined as the Mac app only, and lines 103 and 774 call photos and notes future work.
* **Fix:** Rename the heading to "Room for future features".

### M22. "Trip" and "leg" are never defined
* **Reviewer:** `egm-style`
* **Lines:** 12, 48, 53, 78, 212, 231, 322-334, 389, 574
* **Problem:** Goals and CUJs say "trip", while the data model has only `Leg` and no trip entity. Line 78 exports "trips as GPX", but line 574 exports "legs as tracks".
* **Fix:** Define the terms once in the Overview (for example, "a trip is the sequence of legs between two visits; each leg has one mode"), then use "leg" wherever a single mode is meant.

### M23. Absolute goals overstate what the design guarantees
* **Reviewer:** `egm-style`
* **Lines:** 57 (against 64, 122, 356, 496); 78 (against 212, 574)
* **Problem:** "Every visit is assigned a place, a city and a country" is stated as absolute, but the design allows geocoding to fail or arrive late: MapKit fields are unverified, there is a region fallback, notifications give up after 6 hours, and imported visits wait for names. "Export everything" (line 78), "every record" (line 212) and "every effective record" (line 574) describe three different exports. The last one leaves out raw samples, deleted rows and edit history.
* **Fix:** Reword line 57 to "Every visit is assigned a place. Every place with a successful geocode has a city (or region fallback) and a country code." Reword line 78 to say exactly what is exported, and say whether raw samples are included.

---

## Nit

| # | Lines | Problem | Suggested fix | Reviewers |
| --- | --- | --- | --- | --- |
| N1 | 230 | "API forced by iOS 27" is wrong. The Apple page lists `MKReverseGeocodingRequest` from iOS 26.0, and line 643 agrees. | "API chosen because `CLGeocoder` is deprecated from iOS 26." | design, structural, style |
| N2 | 763-778 | "Additional Resources" and "Future Improvements" are H3s, so they become subsections of Non-Functional Requirements. | Make both H2. | structural |
| N3 | 247-262 | The diagram's right borders are off by one column, line 259 runs into the border, and the Store box leaves out `CityEdit` and `PersonContactLink`. | Fix the widths and add the missing models. | structural |
| N4 | 408-411 | `PersonContactLink` (never synced) sits under the heading "People (synced)". | Move it under "Local working data", or retitle the group. | structural |
| N5 | 7, 12-17, 40, 737, 761, 780 | List markers switch between "-" and "*", and horizontal rules separate some sections but not others. | Use one marker style, and use rules consistently. | structural |
| N6 | 30-35, 106-123 | The Problem section contains the solution. Open Questions comes before the sections it refers forward to (117, 123). | Move 30-35 to the Overview or the start of the Technical Plan. Move Open Questions after the NFRs. | structural |
| N7 | 177, 185, 204 | CUJ steps are mis-sorted. The "drive-through does not count" rule (185) belongs in Then. CUJ 5's When holds two separate events. CUJ 8 assumes the user answers "Yes" to the recorder prompt without saying so. | Move the rule to Then, split CUJ 5's setup from its trigger, and state the "Yes" answer in CUJ 8's When. | structural, style |
| N8 | 616, 765, 766 | `concepts_brief.md` is not a link, the same forum threads use different link text, and "multi-lens review" is jargon. | Use a relative link and one link-text pattern, and write "review by seven reviewers". | structural, style |
| N9 | 376-417 | Some fields are code identifiers and others are prose ("time, latitude", "centre"). | List every field as a code identifier. | structural |
| N10 | 11-90 vs 127-215 | The text switches between "you" and "the user". | Pick one. | style |
| N11 | 23, 602, 610 | Unsourced or subjective claims: "buried in settings", "most common tool", "where Google Timeline is most widely used", "several GB". The bold heading on 23 is rhetorical. | Cite them, mark them as estimates, or drop them. State the problem plainly. | style |
| N12 | 30 | "would make an accurate diary easy" and "cheaply" are not quantified. | Use the 10-20% estimate (line 686) and the 3% target. | style |
| N13 | 49 | "Flights use great-circle distance" is a method, not a goal. | Move it to the distance table. | style |
| N14 | 58 vs 354 | "Geocoded once" conflicts with storing an identifier "so the name can be refreshed later". | Say when a refresh happens, or drop the phrase. | style |
| N15 | 64, 73 | "straight away" and "a real stay" are vague. | "As each batch is imported", and "after a stay of at least 10 minutes". | style |
| N16 | 16, 72, 74, 118, 502, 506 | Notification wording varies: "Sunday-night" vs 19:00, and "last here" vs "last at <name>'s place". | Use one wording for each. | style |
| N17 | 84 vs 571 | The privacy label is stated as fact, but line 571 says it still needs checking. | Call it the "target label". | style |
| N18 | 114, 123 | The GPS-policy open question repeats the end of line 114. | Merge or drop line 123. | style |
| N19 | 122 | "Developer forum posts report gaps" has no citation. | Add the thread, or mark it as unsourced. | style |
| N20 | 195 vs 508-512 | The recap example leaves out "distance by top mode" and says "friends" instead of "people". | Align the example with the contents list. | style |
| N21 | 52, 148, 155 vs 329, 364, 484 | The UI label "Vehicle" is never mapped to the internal `automotive`, and capitalisation varies. | Add one sentence mapping them, and use one capitalisation. | style |
| N22 | 269 | "The rule that holds the design together" is a flourish. | "Design rule:". | style |
| N23 | 302 | "Makes the history permanent" conflicts with deletion after 365 days. | "Keeps motion history beyond iOS's 7-day window". | style |
| N24 | 311 vs 743 | "A few hours of coordinates" understates the risk, since a phone can stay locked after a reboot for days. | Use line 743's bound: "events since the last reboot". | style |
| N25 | 331 | "A gap between two visits" reuses the name of the `Gap` entity. | "The interval between two visits". | style |
| N26 | 348 | It is unclear whether "newest first" applies to both groups. | Say so explicitly. | style |
| N27 | 364 | A three-sentence splitting algorithm sits inside a table cell. | Move it to prose under the table. | style |
| N28 | 367, 484 | Google's distance field differs by format, and `IN_TRAIN` does not appear in the source (it lists `IN_RAIL_VEHICLE`). | "Google's recorded distance (field depends on format)", and use an activity type the source documents. | style |
| N29 | 373 | "Unknown value reads back as `.other`" assumes every enum has `.other`. For transport mode, `.other` is also a user choice, so the two cases look the same. | Say which enums this applies to, and use a separate unknown value for mode. | style |
| N30 | 389 | "Small enough for one CloudKit record" gives no limit. | State a size cap or a maximum point count. | style |
| N31 | 426 vs 514 | "Always agree with what the screen shows" conflicts with notification text that can lag. | "Use the same layer; notification text may lag." | style |
| N32 | 450 | "User deletions are never CloudKit deletes" is contradicted by "Delete everything" deleting the zone. | "Deleting individual items never...". | style |
| N33 | 473 | "Updated without code changes": a bundled file still needs an app update. | Name the update path. | style |
| N34 | 480 | The progress measure mixes units (elements read / file size). | Use bytes read / file size. | style |
| N35 | 527-529 | "SwiftData does not support well" and "fast" are vague. Distinct cities, countries and people could be combined from the per-day ID sets already stored. | Name the missing capability (grouped sum or count queries). Store place IDs per day so only "most visited" needs a query. | style, design |
| N36 | 581 | "Make any fixture worse" has no metric. | Define the comparison metric. | style |
| N37 | 583 | `Docs/DeviceTests.md` vs the repo's lowercase `docs/`. | Use `docs/`. | style |
| N38 | 619 | "The author first chose this option, then switched" is history the reader does not need. | Drop it. | style |
| N39 | 625-626 | "Predictable performance" for GRDB is unsupported, and "migrations written by hand" reads like a con. | Back up the claim or reword, and move the migration point to Cons. | style |
| N40 | 346, 710 | The one-request-per-second rate is unverified (the brief marks it "verify"). | Cite forum 795522, measure the rate in the geocoder spike, and make the limiter adapt. | style, design |
| N41 | 722, 776 | "About 20" and "about 19" regions are vague. | State the exact iOS region-monitoring limit. | style |
| N42 | 744, 748 | Line 744's two sentences say the same thing. Line 748 repeats line 40 but drops "over any 7-day period". | Keep one sentence, and refer back to line 40. | style |
| N43 | 753 | "A few hundred samples a day, under 50 MB" leaves out motion-activity rows, which can number in the thousands per day. A full rebuild would have to scan millions of rows. | Estimate per row type, and give a time budget for a full rebuild. | style, design |
| N44 | 349, 749 | `BGProcessingTask` does not "prefer" external power. `requiresExternalPower` is either on or off. | Say which. If it is on, the import naming estimate (line 488) should reflect that naming may take days. | design |
| N45 | 283-288 | The dependency table does not match the screens. The UI needs Import, Enrichment, Sync and Notifications state (541-544). | Fix the "May depend on" column, or route this state through protocols in `Domain`. | design |
| N46 | 332 | A gap needs both location and motion to be missing, so a force-quit (motion continues) never produces one. The brief's "app force-quit" reason is gone. | Add a reason for "location missing while motion is present". | design |
| N47 | 341 | A fixed 75 m place radius ignores visit accuracy, which is often worse indoors, so too many places get created. | Weight matching by `horizontalAccuracy`, and update a place's centre as visits accumulate. | design |
| N48 | 399-417, 448 | A stored `isDeleted` may clash with SwiftData's `PersistentModel.isDeleted`. Because "deleted wins" in merges, re-tagging after an untag must create a new record. | Rename the field (for example `isRemoved`), and state the re-tag rule. | design |
| N49 | 447, 462 | "Device ID" has no defined source. `identifierForVendor` changes on reinstall, so the same phone would look like a different device. | Define a persisted device ID, for example one stored in the keychain. | design |
| N50 | 495-497 | With no Home set, every return home after 12 hours away fires "Welcome back". Imported stays are geocoded late, so early notifications may wrongly say "First time". | Infer Home or hold city notifications until it is set. Delay first-time notifications while import geocoding is pending. | design |
| N51 | 192, 506-514 | It is not said whether the recap trigger repeats (if it does, stale numbers can fire; if not, a missed week sends nothing), or whether a week with no data sends a recap. | Specify both. | design |
| N52 | 306-309, 546 | `CLLocationUpdate.liveUpdates` with `CLBackgroundActivitySession` (auto-pauses when stationary) is missing as a trip-sampling candidate. For "places where nothing is recorded", it is unclear whether the filter applies to every sample, including the visit event, and whether motion and pedometer data are dropped too. | Add it as a fourth policy to the recorder test. Say that the filter applies to every sample's coordinate, and say what happens to motion and pedometer rows. | design |
