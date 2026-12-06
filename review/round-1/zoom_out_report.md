# Goldfish Review Report: Stage 5 (Initial Zoom Out)

**Target:** `/Users/christophschneider/Documents/Code/app_path/docs/designs/sola_path.md` (lines 1-1456, full file)
**Mode:** REVIEW
**Context given to reviewers:** `concepts_brief.md`, `docs/context/apple_mkreversegeocodingrequest.md`, Dawarich blog post on the Google Timeline export (https://dawarich.app/blog/whats-inside-your-google-timeline-export/, not stored in the repo)

## Reviewer Status

| Reviewer | Status | Findings reported |
| --- | --- | --- |
| `egm-zoom-out` | completed | 0 Blocker, 8 Major, 7 Nit (its summary line says "7 Majors, 6 Nits", but it lists 8 and 7) |
| `egm-inventive-catalyst` | completed | 0 Blocker, 6 Major, 2 Nit, plus one note outside its lens |

After merging duplicates there are **0 Blockers, 14 Majors and 8 Nits**.

Merged duplicates:
- City key language (zoom-out Major 7 and inventive-catalyst Nit 7) became Major M8.
- Import file formats and multi-file Takeout (zoom-out Major 5, inventive-catalyst Major 5b and its note outside its lens) became Major M4.

Both reviewers agree that the core architecture holds up: three data layers (raw, computed, user edits), the effective-value layer, a single writer for computed data, stages that read and write saved data, and the PathReplay test tool.

## Tensions between reviewers

- **More sync, or less sync in v1?** Zoom-out (M2) wants v1 sync cut to one writer and most of the multi-device machinery moved to v1.1. Inventive-catalyst wants to add things that need schema fields before the production deploy: a `recorderEpoch` on every computed record (M3), a `nameSource` field (M5) and a `RawDay` record type (M12). These fit together once line 757 is corrected. Fields and record types can be added to a production CloudKit schema later. Only renaming, removing or retyping them is blocked. So the inventive-catalyst additions don't have to be in v1 just because of the schema. Each should be judged on whether v1 needs it.
- **Trip sampling policies.** Zoom-out (N2) wants the unused sampling policies deleted after the recorder test. Inventive-catalyst (N8) wants a fourth policy that depends on conditions (charging in the car). If N8 is taken up, N2 still applies to whichever policies lose.
- **Number of modules.** Zoom-out N4 suggests fewer package targets. M1 needs dependency fixes either way, and merging targets would make some of them unnecessary.

## Prioritized Findings (Blockers -> Major -> Nits)

### Blockers

None from either reviewer.

### Major

### M1. Capture and Notifications break the module dependency rules (Capture to Pipeline is a cycle) - Severity: Major
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Lines 271-289 (Code layout table, especially 280, 285, 286); line 1029 and line 1032 (file item 33, Capture); line 1214 (file item 61, Notifications); file item 32 at line 1015 (`Sync/RecorderRole.swift`).
* **Discrepancy Description:** The table says `Capture` and `Notifications` may depend only on Domain and Store. But Capture checks `RecorderRole.isRecorder` (in Sync) and "Triggers `PipelineRunner`" (in Pipeline, which depends on Capture). Notifications also reads `RecorderRole`. Line 273 says the compiler enforces these rules, so the plan won't build as written.
* **Rationale & Recommendation:** Put the "is this device the recorder" state behind a Domain protocol or a flag held in Store, and let Sync write it. Have Capture publish events (a callback or an async stream). The app target or Pipeline listens and starts the run, so Capture never imports Pipeline.

### M2. v1 builds the v1.1 two-device sync feature, based on a misreading of CloudKit's schema rule - Severity: Major
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Lines 90-91 (Goals, "Ready for version 1.1"); lines 406, 442-448, 461-467 (Sync); line 757 (Non-Functional Requirements, "CloudKit schema"); file items 20, 31, 32; Open Question at line 115.
* **Discrepancy Description:** In v1, iCloud is only a backup for one phone. Even so, v1 ships multi-device editing: per-field `fieldTimestamps` with device IDs, field-by-field merging, device-ID tie-breaks and a `RecorderClaim` handover. Line 757 justifies this with "Production schemas can only grow, so every field ... must exist before the first production deploy". That gets the rule backwards. A schema that can only grow lets you add fields later. You can't rename, remove or retype them. The brief (concepts_brief.md, around line 209) moved two-device editing to v1.1 because it "roughly doubles the build and test work". The release-type question (TestFlight for the author, or a public release?) at line 115 decides whether backup is needed in v1 at all, and it is still open.
* **Rationale & Recommendation:** Keep the parts of the data model that really are hard to change later: UUID record names, edits as separate records, tags as separate records, and `isDeleted` markers. Make v1 sync one writer, with the local copy winning on conflict. Move per-field timestamps, field merging and most of the recorder-claim logic to v1.1. A missing timestamp can later be read as "oldest". For CUJ 8, a simple "this phone now records" flag is enough. Rewrite line 757. Settle the line 115 question before phase 8 is committed.

### M3. The recorder role has no fencing, so a handover can create duplicate visits - Severity: Major
* **Reviewer Lens:** `egm-inventive-catalyst`
* **Affected Scope:** Line 446 (merge table, computed row); lines 461-467 (Recorder role); lines 198-205 (CUJ 8, "No duplicates appear"); line 1015 onward (file item 32, `RecorderRole.swift`).
* **Discrepancy Description:** Line 446 says a conflict on computed records can only come from an older copy of the same device's data. That holds only while one device records. The old phone stops recording "at its next sync". If it stays offline (in a drawer, or in airplane mode abroad), it keeps building visits and legs with new IDs. When it reconnects, those upload next to the new phone's records for the same hours. Different IDs mean CloudKit sees no conflict, so the user just gets duplicates. The single-writer rule is enforced only by convention. This problem remains even with the simpler v1 sync in M2.
* **Rationale & Recommendation:** Add a fencing token. Store a `recorderEpoch` on `RecorderClaim` and on every computed record, and raise it in `claim()`. On fetch, ignore computed records from an older epoch for times after the claim moved. Once the demoted device learns of the new claim, it deletes its own records from after the handover. Optionally, it first offers them to fill the new recorder's Gaps. Add an "old phone offline during handover" device test. Cost: one more field per computed record, and the old phone's data from after the handover is lost unless the gap-fill path is built. If M2 is accepted, a simpler fix may be enough. For example, a device that isn't the recorder never uploads computed records with timestamps after its last known claim.

### M4. The importer's format and file assumptions conflict with the supplied export-format article - Severity: Major
* **Reviewer Lens:** `egm-zoom-out`, `egm-inventive-catalyst`
* **Affected Scope:** Lines 108-113 (Open Questions); lines 473-479 (Google import, steps 1-2, detection rules); lines 1149-1155 (file item 51, `ImportJob` keyed by one file's hash, and the detection rules); line 1316 (file item 80, single `.json` picker).
* **Discrepancy Description:** The supplied article raises three problems:
  - **Legacy Takeout comes as many files.** Semantic Location History comes as monthly JSON files in year folders (for example `Semantic Location History/2024/2024_MARCH.json`), and formats can differ between months. The design assumes the user picks one `.json` file and gets one `ImportJob` per file hash. A user with ten years of history would have to import over a hundred files one by one.
  - **The phone-export detection rules differ from the article.** The article describes the phone export (the path at line 473) as `semanticSegments`, with degree-sign coordinate strings such as "50.05°, 14.34°". It identifies the top-level-array variant by `visit.topCandidate` or `activity.start`. It gives no support for line 476's rule of "a top-level array ... with `"geo:"` coordinate strings: iOS format".
  - **Records.json is never mentioned.** The article calls it the oldest and most common Takeout format, and the design neither accepts nor rejects it.
* **Rationale & Recommendation:** Either drop legacy Takeout from v1, if the author's own data is a phone export, or let the picker accept a folder or several files. In that case, one `ImportJob` covers the batch, with one entry per file. In Open Questions, say that the iOS-versus-Android split and the `"geo:"` rule aren't confirmed by the supplied source. Name Records.json as accepted or out of scope. Phase 1 already blocks the importer until a real file is checked, so this mostly changes the import screen, the picker and the job model.

### M5. The import ignores place names and Home/Work labels that are already in the file - Severity: Major
* **Reviewer Lens:** `egm-inventive-catalyst`
* **Affected Scope:** CUJ 4 (lines 162-172, "place names come from Apple"); lines 471-488 (Google import); line 391 (Place fields).
* **Discrepancy Description:** According to the supplied article, legacy `placeVisit` entries include `name`, `address` and `semanticType`. The phone export's `userLocationProfile` labels HOME and WORK. The design still sends every imported place to Apple to be named.
* **Rationale & Recommendation:** When the file has a name or address, store it as the system name with a new `nameSource` field (`google`, `apple` or `user`). Geocode only for city, region and country, at lower priority. Use the HOME and WORK labels to suggest Home and Work, which also sets the home city used at line 495. Cost: names from two sources in one list may look inconsistent, and the privacy text should mention that Google-made names are stored. See Tensions on whether `nameSource` must exist before the production deploy.

### M6. Import has its own copy of place matching - Severity: Major
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Line 485 (Google import, step 5); line 1151 (file item 51); compare lines 340-343 and file item 44 (`PlaceMatcher`, which already matches by `googlePlaceID`).
* **Discrepancy Description:** The importer groups visits into places (same Google place ID, or within 75 m) and creates geocode jobs, which is what the pipeline's place matcher already does. Two copies of one rule will drift apart. Import also ends up writing data that belongs to Enrichment, against the design's rule that each stage reads and writes saved data.
* **Rationale & Recommendation:** Import writes only visits and legs, with `googlePlaceID` attached. The existing place-matcher stage assigns places and queues geocoding for imported rows too, at the lower import priority.

### M7. Making the import parse resumable is unnecessary, because re-import already creates no duplicates - Severity: Major
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Line 480 (Reading the file); lines 1149-1151 (file item 51); line 1160 (file item 53, `JSONArrayScanner`, "resume from a byte offset"); Goals line 65.
* **Discrepancy Description:** Re-import is keyed on `externalID` and creates zero duplicates, so a killed import can just start over. The design still adds a SHA-256 job key, a progress save every 500 elements, byte-offset resume and a hand-written scanner that tracks brackets and escapes. Parsing takes seconds to minutes. The step that takes hours is geocoding, and that queue is already resumable. Also, lines 480 and 1160 describe walking a "top-level array", but two of the three assumed formats are top-level objects (`semanticSegments` and `timelineObjects`, lines 475 and 477).
* **Rationale & Recommendation:** Make import restartable: re-run the whole file after a kill and rely on `externalID`. Decide whether streaming is needed only after phase 1 measures the real file size. If it is, describe the scanner as streaming "the elements of a named array".

### M8. City keys depend on the device language, but the geocoding API can fix the locale - Severity: Major
* **Reviewer Lens:** `egm-zoom-out` (Major), `egm-inventive-catalyst` (Nit). Kept at the higher severity because both reviewers found it independently.
* **Affected Scope:** Line 356 (City keys); file item 47 at line 1121 (`MapKitGeocoder`); file item 50 at lines 1140-1142 (`CityKey`).
* **Discrepancy Description:** The key is fixed in whatever language the first lookup returned, then lowercased and stripped of accents. After a language change, or during a later import, a new place in a known city gets a key in another language ("münchen" next to "munich", "bayern" next to "bavaria"). That creates a duplicate `City`, makes city counts and notifications wrong, and forces manual merges. The supplied Apple page documents `MKReverseGeocodingRequest.preferredLocale`.
* **Rationale & Recommendation:** Make every geocode request with one fixed `preferredLocale` and build the key only from that answer. For display, either use the same answer or do one lookup per City in the device language (hundreds of requests, not one per place). City merging then becomes a correction tool rather than the main fix. Add "does a fixed locale stabilise city and region strings?" to the phase 1 geocoder spike.

### M9. The buffer used before first unlock doesn't need to store plaintext coordinates - Severity: Major
* **Reviewer Lens:** `egm-inventive-catalyst`
* **Affected Scope:** Line 311 (Capture, "Before the first unlock"); lines 731-735 (Alternative T); lines 742-743 (Non-Functional Requirements, Security); lines 1046-1050 (file item 36, `PreUnlockBuffer.swift`).
* **Discrepancy Description:** The design treats this as a choice between losing location events before the first unlock and storing coordinates unencrypted, and it picks unencrypted.
* **Rationale & Recommendation:** Separate writing from reading with public-key encryption. Create a key pair on first launch (CryptoKit HPKE, or P-256 key agreement plus AES-GCM). Keep the public key in an unprotected file and the private key in the Keychain with access set to after first unlock, this device only. Before the first unlock, Capture encrypts each buffer line with the public key. After unlock, `drain()` decrypts. No events are lost and no plaintext coordinates are written to disk. Alternative T and the NFR wording can then go. Cost: a little crypto code and CPU. If the Keychain item is lost, only those few hours of buffered events become unreadable. The "reboot before first unlock" device test must also check decryption.

### M10. The phase 0 battery test excludes sync, and per-wake upserts would trigger uploads on almost every wake - Severity: Major
* **Reviewer Lens:** `egm-inventive-catalyst`
* **Affected Scope:** Line 322 and line 1074 (the builder re-emits a 48-hour window on every wake); lines 436-440 (Tracking local changes); line 40 and lines 747-750 (battery goal); lines 790-801 (Build order: battery is checked in phase 0, Sync comes in phase 8).
* **Discrepancy Description:** The phase 0 recorder test settles the battery question without sync, HealthKit or geocoding running. With backup on, every wake rewrites the last 48 hours of visits and legs, including path blobs. Each rewrite becomes a pending change, so `CKSyncEngine` uploads on almost every wake. That cost is never measured against the 3% target.
* **Rationale & Recommendation:** (a) Before writing, `StoreWriter` compares a content hash of the synced fields, so an unchanged upsert creates no write, no `modifiedAt` bump and no pending change. (b) Send user edits at once, but upload computed rows when the app comes to the foreground or in a processing task that prefers external power. (c) Add a second battery check after phase 8, with backup on, before TestFlight. Cost: one hash function per record type, and the iCloud copy of computed data lags by up to about a day.

### M11. "First time in <city>" can be wrong while imported places are still being named - Severity: Major
* **Reviewer Lens:** `egm-inventive-catalyst`
* **Affected Scope:** Lines 494-498 (Notifications, counting rule); line 348 and line 485 (imported places are geocoded after native ones); lines 1198-1200 (file item 59, `CityStayCounter.swift`); CUJ 6 (lines 182-188).
* **Discrepancy Description:** City counts include imported stays, but an imported place only gets a city when the geocoding backlog reaches it, which the design says can take hours. If the user arrives in Porto the day after an import, before Porto's imported places are named, the app sends a false "First time in Porto". The design treats "names fill in later" as harmless, but the notifications depend on those names.
* **Rationale & Recommendation:** Before sending a city notification, move unnamed imported places near the visit (say within 30 km) to the front of the geocode queue. Wait for them, within the existing 6-hour window. If the window runs out, send neutral wording ("Welcome to Porto"). Apply the same rule to friend-place visit counts. Cost: a burst of geocoding on arrival, which may be throttled, and later notifications.

### M12. Raw data expires and isn't backed up, which limits the design's main idea of recomputing later - Severity: Major
* **Reviewer Lens:** `egm-inventive-catalyst`
* **Affected Scope:** Lines 30-35 (The Problem, the core idea); line 119 (Open Questions, raw data retention); line 469 (Restoring on a new phone); line 759 (Algorithm changes).
* **Discrepancy Description:** The core idea is to keep cheap raw signals and recompute later. But raw data is deleted after 365 days and never backed up, so algorithm fixes never reach older history or history restored to a new phone. The design treats this as a fixed limit. Raw data is only ever appended, by one device, and never edited, which makes it the easiest kind of data to sync without conflicts. Line 119 already lists this as an open question.
* **Rationale & Recommendation:** With backup on, pack each closed day's raw rows into one compressed asset that is written once (for example a `RawDay` record holding a `CKAsset`). Upload it in a processing task on external power, and never merge it. A restored phone downloads these when it needs to reprocess. The 365-day local limit stays. Cost: about 10-50 MB of iCloud storage a year, more location detail held in iCloud, and range deletion must also delete matching `RawDay` records. This adds sync scope, so weigh it against M2. It could reasonably be a v1.1 item, as long as line 119 records the decision.

### M13. The `DailySummary` cache is premature, and the hard queries skip it anyway - Severity: Major
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Line 254 (pipeline stage 4); line 420; lines 518-529 (Statistics); file items 56 (line 1176) and 94 (line 1423).
* **Discrepancy Description:** A stored per-day summary, kept up to date with watermarks and per-day time-zone rules, gets its own pipeline stage and tests. The reason given is that SwiftData handles aggregate queries poorly, but no slow query has been measured. Ten years of history is tens of thousands of rows, which a background actor can total in memory quickly. Distinct places, cities and countries, and "most visited" lists, need a separate query over `EffectiveTimeline` anyway. The weekly recap screen already computes its numbers when it opens (line 514).
* **Rationale & Recommendation:** In v1, compute statistics on demand from `EffectiveTimeline` on a background actor. Add a cache only if a screen is measured to be slow. That removes a pipeline stage, a stored model and a second source of truth.

### M14. Screens have no defined way to refresh, which undercuts the reason SwiftData was chosen - Severity: Major
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Line 225 (Decisions table); line 426 (Effective values); file item 26; Alternative E (lines 621-631).
* **Discrepancy Description:** Screens read plain structs from `EffectiveTimeline` instead of SwiftData models, so `@Query` observation is lost. The design never says how a screen updates when the pipeline or sync writes new data. Alternative E rejected GRDB partly for "More code to observe changes in SwiftUI", but this design has that cost with SwiftData too. With the custom sync and the aggregate workaround (M13) as well, SwiftData's stated advantages mostly disappear.
* **Rationale & Recommendation:** Add an architectural line for refresh (for example, the store or pipeline emits a "range changed" signal that view models observe). Update the Alternative E rationale to reflect what SwiftData actually provides here. The stack choice remains the author's.

### Nits

### N1. Tuning numbers are presented as fixed design facts - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Lines 306-309, 324-336, 345-348, 358-367 (Technical Plan); file items 38, 46 ("resets after 20 successful requests in a row") and 53.
* **Discrepancy Description:** Values that the recorder test and PathReplay fixtures will decide are stated as fixed: 150 m, 2 min, 1.5 km off-route, at most 5 pieces, the ×1.1 and ×1.2 path factors, and the backoff reset count.
* **Rationale & Recommendation:** Keep the rules, but label the numbers as starting values to be tuned in phases 3-4 and recorded in `Docs/Spikes.md`. Move rate-limiter internals out of the Technical Plan.

### N2. Three trip sampling policies remain in the shipped code after the test picks one - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Lines 306-309; file items 35 and 83.
* **Discrepancy Description:** The switch between policies is only needed for the phase 0 recorder test.
* **Rationale & Recommendation:** Once the default is chosen, delete the unused policies rather than shipping dead code paths. See Tensions for how this interacts with N8.

### N3. The business-name lookup is built before the decision to use it - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Line 121 (Open Questions); line 354; file item 47 (`MapKitPlaceNames`).
* **Discrepancy Description:** The provider, the setting and the related fields are always shipped (switched off), even though phase 1 decides whether they are wanted.
* **Rationale & Recommendation:** State that they are built only if phase 1 says yes.

### N4. Twelve package targets is a lot for a one-person new app - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Lines 271-289 (Code layout).
* **Discrepancy Description:** Twelve library targets plus twelve test targets is extra work at this stage, and M1 shows the boundaries are already hard to follow. Only PathReplay strictly needs `Timeline` and `Enrichment` to build on macOS.
* **Rationale & Recommendation:** Consider fewer targets: a pure core (Domain and Timeline), Store and Sync, Capture (iOS), Services (Enrichment, Import, notification rules, Pipeline), SolaKit, and UI. Split further when a real dependency problem appears.

### N5. Two different descriptions of how changes reach sync - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Line 438 compared with file item 25 (around line 970).
* **Discrepancy Description:** Line 438 says the writer adds pending changes to `CKSyncEngine` directly. Item 25 says Sync drains an in-memory list after the save. With the in-memory list, a crash between saving and draining can lose a change. The list exists only because Store can't depend on Sync.
* **Rationale & Recommendation:** Pick one path. The simplest is to store pending changes in Store, or have Sync read a saved change marker. This also helps the change filtering proposed in M10.

### N6. The privacy and network list is slightly inaccurate - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** Lines 81-82 and 550-553 (Privacy and App Store); file item 71 (map views); line 1452 (verification).
* **Discrepancy Description:** HealthKit is listed as a network call, but it stays on the device. The map views load Apple map tiles, which isn't covered by "only Apple's geocoding and routing services".
* **Rationale & Recommendation:** Remove HealthKit from the network list, and describe the allowed traffic as "Apple Maps services (tiles, geocoding, routing)", which matches line 1452.

### N7. The import fixture list doesn't match the format rule - Severity: Nit
* **Reviewer Lens:** `egm-zoom-out`
* **Affected Scope:** File item 92 compared with file item 54 and phase 6.
* **Discrepancy Description:** Item 92 promises fixtures for all three formats, but item 54 says formats that aren't confirmed are left out.
* **Rationale & Recommendation:** Limit item 92 to the formats confirmed in phase 1 (see M4).

### N8. Car-trip GPS could depend on whether the phone is charging, instead of one fixed setting - Severity: Nit
* **Reviewer Lens:** `egm-inventive-catalyst`
* **Affected Scope:** Lines 306-309 (Trip sampling policy); line 364 (automotive distance and detour splitting); lines 683-687 (Alternative L).
* **Discrepancy Description:** The trade-off between accuracy and battery is settled by one fixed setting. But GPS costs nothing against the battery budget while the phone charges, which is common in cars.
* **Rationale & Recommendation:** Add a condition: during an automotive leg while charging, use full GPS sampling and take distance from the recorded path, skipping the MKDirections detour logic. Otherwise, use the setting the test picks. Check that an app woken in the background can start continuous updates (`CLBackgroundActivitySession` or equivalent). Cost: path quality varies from trip to trip, and `path` fields get larger, within the record size cap at line 389.
