# Stage 6: Comprehension Test (round 2)

* **Target:** `docs/designs/sola_path.md`, revision 2. FeatureRange is lines 1–955; DetailedRange is lines 956–1200.
* **Reviewer:** egm-comprehension. It worked in a fresh context, read only the document, and applied no standard.
* **Result:** Both ranges could be paraphrased. 0 Blockers, 6 Majors, 12 Nits.

## What this proposes

Sola Path is an iPhone app that keeps a location diary. It is meant to replace Google Maps Timeline without depending on Google.

**How it builds the diary:**
- It records in the background from iOS visit events, significant-location-change wakes, and possibly GPS while driving. It also copies the phone's motion and step history.
- A pure "timeline builder" turns that raw data into visits, legs and gaps.
- Places and cities are named through Apple MapKit reverse geocoding.
- Each leg's distance comes from HealthKit, the pedometer, or path length.

**What sits on top:**
- Corrections are stored as separate edit records. An edit or a tag pins a row, so rebuilding never changes its ID or its times.
- Google Timeline import.
- Three notification types: weekly recap, new or returning city, and a friend's place.
- Statistics computed on demand.
- JSON and GPX export.
- An opt-in iCloud backup built on `CKSyncEngine`, in which exactly one phone holds the "recorder" role.

The Detailed Implementation Plan builds the app from an empty repo in ten phases (0–9) across four milestones:
- A: the first build for the author
- B: people, notifications and statistics
- C: sync
- D: App Store

Each phase has a pass/fail gate. The plan lists about 100 files, in modules whose dependencies the compiler enforces.

## How the existing system works, per this document

There is no code yet; the repo starts empty. The design relies on these outside pieces:
- **Google Maps Timeline.** It now stores data on the device, but Google Maps still does the recording and the export option is hard to find.
- **iOS behaviour:**
  - visit events and significant-change wakes
  - CoreMotion keeps only 7 days of history
  - files can't be read before the first unlock after a reboot
  - HealthKit doesn't reveal whether read access was denied
- **Apple services:**
  - MapKit geocoding, which throttles requests
  - `CKSyncEngine`
  - SwiftData's built-in CloudKit sync, rejected because it deletes local data on sign-out
- **The Sola app suite rules:**
  - data on the device first
  - iCloud is opt-in
  - no third-party code
  - one shared design language. Its written guidelines don't exist yet, so `SolaKit` holds placeholders.

## Findings

### Major

1. **The Pipeline has no section of its own in the Technical Plan** (lines 284–315, 332, 907; file entries 65–67)
   - **Problem:** Pipeline coordinates everything, but its rules are spread across four places: the diagram, NFR line 907, and file entries 65 and 67.
   - **What a reader can't tell:**
     - what a wake pass and a processing pass are
     - which stages run in each
     - how the job queue shares the 10-second budget
     - where import output enters the stage order
   - **Needed:** a Pipeline subsection covering the pass types, their triggers, their budgets, and the stages each runs.

2. **"Data on this phone" in "Turning backup on" is undefined, and CUJ 8's starting state may be unreachable** (lines 241, 626–632, 646; file entry 73)
   - **Problem:** Onboarding starts recording right away and has no restore step. So by the time a user can turn on backup, the phone already has data, and the user lands in "both copies exist".
   - **Needed:**
     - a definition of what counts as "data on this phone"
     - a way for a restoring user to reach the "no data" case, either a restore choice in onboarding or holding off recording until the user decides

3. **The reason rebuilds skip pinned days contradicts the builder spec** (lines 422–425, 433–436, 860–864)
   - **Problem:** Alternative V rejects rebuilding pinned days as "the hardest case for the builder". But the live window already builds around pinned rows on every pass.
   - **Needed:** name the real difference between the two cases, or restate the reason.

4. **What `ProtectedDataSignal` means is undefined** (lines 354, 366, 386, 390, 450; file entry 27)
   - **Problem:** Three modules use the signal for different things:
     - opening the store, once
     - draining the pre-unlock buffer, once
     - HealthKit jobs, on every unlock

     The underlying iOS notifications fire on every lock and unlock.
   - **Needed:** which events the signal emits, and how each consumer responds to them.

5. **"Delete" marks rows removed, and the document never says whether location data stays** (lines 102, 113, 254–256, 565–576)
   - **Problem:** Removed `Visit` and `Leg` rows keep their coordinates and paths, both locally and in iCloud. Only raw rows and "Delete everything" actually erase data.
   - **Needed:**
     - what stays after each delete action
     - whether coordinate fields are cleared
     - why the whole row is kept, when "occupied time" only needs its time range

6. **The phase 4 policy decision depends on phase 0 data that isn't specified** (lines 375–383, 968, 972)
   - **Problem:** The plan doesn't say that ground-truth drives must fall in both test weeks, or how many are needed per policy. It also doesn't say which policy applies when Apple routing gets added.
   - **Needed:** the phase 0 ground-truth split per policy, and the full decision table.

### Nit

7. **Phases with no pointer** (lines 60, 65, 139, 375, 414, 464, 479, 716, 923). Phases are mentioned throughout the first part, but nothing points to where they're defined. Add "see Milestones and phases" at line 60.
8. **Conflicting phase for the policy decision.** Line 139 says phase 0; lines 375 and 972 say phase 4.
9. **The phase 0 battery gate leaves out the 5% daily cap** from the Goals (line 968 vs 63).
10. **Terms used before they're defined.** "Processing task" and "wake pass" appear at lines 301 and 433 but are only explained at line 907.
11. **"N includes the current visit" is ambiguous.** Line 142 doesn't say whether it means the friend notification or the city notification (compare 686 and 691).
12. **"Outside that city" is undefined for city stays** (line 38). Do legs, gaps, or visits in another city count?
13. **"Local day" has no time zone** for rebuild and delete-a-day (lines 409, 433, 575). Rows that cross midnight or a time-zone change aren't covered.
14. **Raw writes vs "all writes through `StoreWriter`"** (lines 305, 369, 1036). `StoreWriter` has no API for appending raw rows.
15. **Role loss deletes pending changes for computed records only** (line 642). It doesn't say what happens to pending edit and person changes.
16. **The phase 1 geocoder probe needs `MapKitGeocoder`,** which is only built in phase 4 (line 969 vs 1079 and 1116).
17. **The privacy check assumes a proxy setup** that isn't described (line 1196).
18. **"Drafted with EGM" is never defined** (line 1200).
