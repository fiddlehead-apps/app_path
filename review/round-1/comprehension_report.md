# Stage 6: Comprehension Test

* **Target:** `docs/designs/sola_path.md` (FeatureRange 1–781, DetailedRange 782–1456)
* **Reviewer:** egm-comprehension (fresh context, document only, no standard applied)
* **Result:** Every section could be paraphrased. 0 Blockers, 10 Majors, 8 Nits.

## What this proposes

Sola Path is an iPhone-only v1 app that keeps a private location diary on the phone, to replace Google Maps Timeline. To save battery it does not run GPS continuously. Instead it stores cheap iOS signals in a raw log that is only ever added to: visit events, significant location changes, and copied CoreMotion and pedometer history.

A pipeline runs one stage at a time and saves how far it got (a "watermark"). It turns the raw log into:
- visits, legs and gaps
- matches between visits and places
- names, cities and distances, from Apple's MapKit and from HealthKit
- daily statistics
- three kinds of local notification: new or returning city, visiting a friend, and the Sunday recap

User edits are stored as separate records, one value per field, and always win over computed values. Screens read everything through one "effective value" layer. Optional iCloud backup uses the app's own `CKSyncEngine` layer, with per-field merging and a single "recorder" device. Google Timeline exports can be imported without creating duplicates, and data can be exported as JSON or GPX.

The Detailed Implementation Plan builds the app from an empty repo in phases 0–9.
- **Phases 0–1** are tests that settle open assumptions: a 10–14-day battery and recording test, a geocoder test, and a check of a real Google export file.
- **Later phases** build the store, timeline builder, enrichment, UI, import, people and notifications, sync, and release polish.

Everything sits in one Xcode project with a local package (`SolaPathKit`), whose modules are separate targets.

## How the existing system works, per this document

No code exists; the repo starts empty (line 784).

**What the app replaces.** Google Maps Timeline records location history inside Google Maps, tied to a Google account. Storage has moved onto the device, but the export is hard to find. The alternatives fall short:
- Self-hosted tools need a server.
- Raw GPS loggers produce no visits or statistics.
- Arc Timeline exists, but doesn't follow the "Sola" rules.

**iOS behaviour the design relies on:**
- iOS relaunches apps for visit and significant-change events.
- CoreMotion keeps only 7 days of motion history.
- The SwiftData store can't be opened before the first unlock after a reboot.
- MapKit throttles geocoding to about one request per second.
- SwiftData's built-in CloudKit sync deletes local data when the user signs out of iCloud.

## Findings

### Major

1. **"Sola suite" and its "design and privacy rules" (lines 19, 28, 287, 598, 1242).**
   - The rejection of Alternative A (using existing apps) rests entirely on "doesn't fit the Sola suite's design and privacy rules".
   - Neither those rules nor the "Sola Design Guidelines repo" (line 1242) is stated or linked.
   - So a new reader can't judge the main reason for building the app at all.
   - **Needed:** a short list of the Sola rules, or a link to them.
2. **"Trip" vs "leg" (lines 12, 48, 53, 78, 306, 574, 987).**
   - The Overview defines trips as "how you moved between visits", but the data model has only `Leg`.
   - The Goals mention a "trip leg" and "car trips longer than 2 km".
   - The export says "trips as GPX" but then "legs as tracks".
   - So it's unclear whether the 10% car-distance goal applies per leg or per trip, and the same ambiguity affects the trip sampling policy.
   - **Needed:** one definition of "trip" in terms of `Leg`, or drop the word.
3. **How edits that change computed rows are carried out (lines 158, 334, 385, 399, 1138, 1276, 464–465).** Computed rows are written only by the recorder, but edits can come from any device. Two cases have no explained path:
   - **Split.** "Split at a time" can't be expressed with `VisitEdit`'s fields, which have no split time and no new visit ID.
   - **Distance after relabelling.** CUJ 3 says distance is recomputed for the new mode, but `distanceMeters` is computed, and the recorder's watermarks track raw data, not incoming edits. Nothing says what queues a `DistanceJob`.
   - **Needed:** the flow from an edit record to recomputed or new computed rows, including which device does the work.
4. **Two ways to mark a friend's place (lines 403, 417, 501, 1278, 1298).**
   - `PlaceEdit.isFriendPlace?` and `PlacePerson.confirmed` both seem to mean "this is X's place".
   - The notification rule uses `PlacePerson.confirmed`. The visit-detail toggle and the prompt card don't say which one they write.
   - **Needed:** which field is authoritative, or remove one.
5. **How changes reach sync is described three different ways (lines 278, 437–440, 970, 1221).**
   - Line 278 describes a "change log that feeds sync".
   - Lines 437–440 say `StoreWriter` adds pending changes to `CKSyncEngine` directly.
   - Line 970 says changes go into an in-memory list that `Sync` drains after the save. That list is lost if the app is killed between the save and the drain.
   - The pipeline also has a separate "sync hand-off" step.
   - **Needed:** one mechanism, and whether it survives a kill.
6. **The conflict rule for computed records doesn't cover recorder handover (lines 446, 463–464).**
   - The merge table says a conflict on a computed record can only come from the same device.
   - During a handover, the old phone records "until its next sync" while the new phone also computes.
   - For that window, two devices write computed records, and each one wins locally.
   - **Needed:** an explanation of how the handover window avoids or resolves this.
7. **Phase 0 must collect data that isn't listed, and some results depend on later phases (lines 44, 582, 792, 795–796, 825–828).**
   - The phase 3 and 4 exit conditions need a hand-kept visit diary and about 30 ground-truth trips. Phase 0 doesn't list collecting either.
   - `Docs/Spikes.md` is said to record visit miss rate and distance error from phases 0–1. But the timeline builder (phase 3) and distance calculation (phase 4) don't exist yet at that point.
   - It's unclear how three sampling policies are compared within one test.
   - **Needed:** what the author records in phase 0, and which result is filled in at which phase.
8. **Getting raw traces out of the phone for `PathReplay` (lines 290, 1236, 1341, 1432).**
   - `PathReplay` loads "the export format of raw rows from Diagnostics".
   - But the Diagnostics export contains no coordinates unless a setting turns them on, and that setting and the raw-row format appear in no screen or file entry.
   - **Needed:** the toggle, where it lives, and the trace file format.
9. **`SolaPathUI` dependencies don't fit its screens (line 288 vs 1312–1333).**
   - `SolaPathUI` may depend only on Domain, Store, Stats and SolaKit.
   - Yet its screens start imports, show sync progress and the handover prompt, show capture state, run the pipeline, and show diagnostics.
   - `Pipeline` is shared but depends on the iPhone-only `Capture`.
   - **Needed:** the rule for how UI and shared modules reach other modules (for example, protocols in `Domain` injected by `AppEnvironment`), or a corrected table.

### Nit

10. **Statements about network calls don't agree (lines 82, 550–553, 1452).** The Privacy section counts HealthKit, which stays on the device, as one of "three kinds" of network call. Points-of-interest requests are only implied.
11. **"Brief", "in review", "in drafting" (lines 231–232, 693–729, 765).** These labels refer to `concepts_brief.md` and earlier review rounds, which have no path or link.
12. **"Sync spike" (line 757) and "geocoder spike" (line 122).** No phases have these names. Use the phase names.
13. **"Walks the top-level array" (line 480).** Two of the three formats have a top-level object, not an array. Progress as "elements read / file size" mixes units.
14. **Where the trip sampling policy can be changed (lines 306, 1044, 1332, 542).** It's called "a setting", but it isn't in the Settings list. If v1 is a TestFlight release, users will see the picker.
15. **Where settings are stored (lines 542, 546, 1054).** Settings appear in no data model, and whether they sync isn't stated. The excluded-place rule differs: "when a visit starts inside" vs "samples inside them".
16. **Recap contents (lines 507–512, 1186).** "Distance by top mode" and "new cities" aren't defined.
17. **iOS-framework test target (line 1441).** `xcodebuild test -scheme SolaPath` is listed, but no app test target appears in the file list.
18. **Smaller terms.** `slc` (line 377) and "Vehicle" as the display name for `automotive` are explained only late, or not at all.
