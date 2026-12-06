# Sola Path

* **Author:** Christoph Schneider
* **Date:** 2026-11-28

## Overview

Sola Path is an iPhone app, with a companion Mac app, that replaces Google Maps Timeline without sending location history to Google or any other third party. It runs in the background and records where you stayed (visits) and how you moved between them (trips). The target cost is about 3% of battery per day. All data is stored on the device. The app adds place names, cities and countries using Apple's online geocoder, and it detects the transport modes the phone's motion sensors can tell apart. The user corrects the rest, for example by relabelling "Vehicle" as "Train". Users can import their old Google Timeline history and tag people from their Contacts on visits. The app sends three kinds of notification: a weekly recap on Sunday night, "you have been in this city X times before" on arrival, and "you were last here on <date>, N visits in total" when visiting a friend.

Sync through iCloud (CloudKit) is opt-in and uses Apple's standard encryption. In v1 it serves as a backup. In v1.1, a Mac app will use the synced data to browse and edit the same history. The app is built first for the author and will also ship on the App Store as part of the Sola app suite.

The main idea behind the design: **the app records as little as possible while you move, and works out the details afterwards.** iOS already wakes apps for visits and large location changes, and keeps 7 days of motion and step history. Sola Path saves those signals to a local log that is only ever appended to. Everything on screen is computed from three inputs: that raw log, the current version of the processing algorithm, and a separate record of the user's edits.

## Analysis

This section summarises a review by seven independent reviewers (design, technical accuracy, scope, comprehension, implementation readiness, structure, and contradiction resolution). The reviewers worked from memory, without checking Apple's documentation. Items marked **(verify)** must be checked against current iOS/macOS 26–27 documentation or on a device before they go into a design document.

### Ideal Final Result

The phone knows where you were, how you got there, how far you went and who you were with. You do nothing, and the battery cost is too small to notice. Your Google history sits in the same timeline. Notifications are prepared in advance, so firing one costs nothing. CloudKit and the Mac only carry data and never compute anything.

### Contradictions and how to resolve them

**1. Accurate distance vs. 3% battery per day.** GPS has to be on for accuracy and off for battery. The resolution is to collect only cheap signals while moving and compute distance later, using one source per transport mode:

| Mode | Distance source |
| --- | --- |
| Walk / run | CMPedometer for the trip's time window, or HealthKit |
| Car or other vehicle | Apple routing (MKDirections) between the start and end of the trip |
| Flight | Great-circle distance |
| Imported Google trips | Google's own recorded distance |

Apple routing has a known gap. It takes no intermediate stops **(verify)**, so a round trip from home back to home routes to about zero. When a significant-change location point lies more than about 1–2 km off the routed line, the trip should be split at that point and routed in pieces. A trip that starts and ends at the same place is always split.

The reviewers disagree on whether any GPS should run beyond what visit and significant-change events already give. The options range from none, to one location request per wake, to low-accuracy GPS only during long car trips. A battery test on the author's phone should settle this, not reasoning on paper.

**2. A complete Google import vs. Apple's geocoder rate limits.** Apple does not publish the geocoder limit. About one request per second is commonly reported **(verify)**. The fixes:
- Geocode once per place, not once per visit. Group visits by Google place ID, or by distance within 50–100 m. 20–30k visits typically collapse to 2–5k places, which brings the time down from hours to tens of minutes.
- Cache city and country per map grid cell, so nearby places reuse the answer without another request.
- Show imported data right away with coordinates only, and fill in names newest-first.
- Run the geocoding queue as a background task that can resume after the app is killed.

Imported places will have worse names than in Google, because Google place IDs can only be resolved by asking Google. The import instructions must say this, and renaming and merging places must be quick.

**3. Timely arrival notifications vs. late visit events.** iOS delivers visit arrivals minutes late, and sometimes only at departure. For notifications meant to be fun, that delay is probably acceptable. If it isn't, the app can monitor up to about 19 known friend places as geographic regions; iOS limits apps to about 20 monitored regions. A notification scheduled 5 minutes after entering a region, and cancelled if you leave first, avoids alerts when you only drive past. "New city" should fire only after an actual stay, never while driving through.

**4. "User edits always win" vs. improving the processing.** Locking a whole visit after any edit also blocks good updates. For example, tagging a person on a visit that is still in progress would freeze its departure time forever. All seven reviewers agreed on keeping the data in three layers:
- **Raw data:** location samples and motion history. Only ever appended to, stored on the device, never synced.
- **Derived data:** visits, trips and places computed from the raw data. Each record is stamped with the algorithm version that produced it, so it can be recomputed.
- **User overrides:** stored per field, with the time and device of the edit.

The app shows the user's value where one exists, and the system's value otherwise. When the user merges, splits or retimes a visit, those boundaries become fixed and reprocessing may not move them. Deleting a visit leaves a deletion marker, so reprocessing cannot bring it back. The user fixes the inputs: place, mode, times, people, and whether the visit exists. The system may still recompute values that follow from those inputs, such as distance after a mode change.

**5. The Mac can edit, but only the phone has sensors.** Only the iPhone writes raw and derived data. Both devices may write user overrides, people tags and deletion markers. That leaves three kinds of conflict, each with a fixed rule:
- User vs. system: the user wins.
- User vs. user: the latest edit to each field wins.
- System vs. system: cannot happen, because only one device computes.

Each account should have one designated capturing device, so an iPad or a restored second iPhone doesn't record at the same time. Moving to a new phone needs a handover step.

**6. A friend's place vs. not reading contact addresses.** Under the current rule, tagging a friend once at a restaurant makes it "their place" forever, and every later visit there triggers "visiting a friend". The fix:
- An explicit "Anna's place" toggle.
- A one-time prompt after the same person has been tagged at the same spot on two or more separate days.
- Only confirmed places trigger the notification. Other tags still count towards statistics such as "seen Anna 12 times".

**7. People on two devices vs. device-local contact IDs.** A contact's ID in Contacts is different on the iPhone and the Mac. The synced person record therefore holds its own ID and a copy of the display name, and the link to the contact card is stored separately on each device. The Mac shows the stored name and doesn't need Contacts access. Choosing people with the system contact picker needs no Contacts permission at all, which is worth considering.

**8. A fresh Sunday recap vs. no server and no guaranteed background run.** The text of a local notification is fixed when it is scheduled, and iOS doesn't guarantee when background tasks run. The fix is to keep one pending Sunday notification and rewrite its text with current totals every time the app wakes for location processing. The numbers will be at most a few hours old. The simplest fallback is a short teaser ("Your week: 14 places, 82 km") that opens a recap computed when the app opens.

**9. Detected mode vs. car and train looking the same.** Motion sensors only report "automotive". The app should show "Vehicle" until the user picks a specific mode. A flight can be inferred from a gap between visits with a straight-line speed above about 250–300 km/h over at least about 100 km. High-speed trains are an edge case.

### Top technical risks

These must be resolved before or during the first build:

1. **The sync stack can break "user edits win".** Apple's built-in Core Data/SwiftData CloudKit sync resolves conflicts per record, with the last writer winning, and offers no hook for custom rules. A phone that reprocesses while offline can overwrite a Mac edit when it uploads. The three-layer model must be decided **before the first CloudKit schema is deployed**. Production CloudKit schemas can only grow: fields can't be renamed or removed.
2. **The Google export format is unverified, and the author doesn't have a file yet.** There are at least three formats: the old Takeout format with place names, the Android on-device `Timeline.json`, and the iOS Google Maps export with place IDs but no names **(verify all)**. The importer needs one adapter per format, detection by file structure, streaming parsing so large files don't exhaust memory, and duplicate-free re-import. Takeout files come as zip archives, and iOS has no public zip API.
3. **iCloud sign-out may delete local data (verify, high impact).** Apple's built-in CloudKit sync may remove local data when the user signs out of iCloud or switches accounts. That would break the promise that data lives on the device. Test this on a device before choosing the storage stack.
4. **Background behaviour on iOS.**
   - Visit and location events reportedly relaunch the app after a force-quit, but background tasks do not **(verify)**.
   - After a reboot, before the first unlock, the app can't open an encrypted database. Events must go to a less-protected buffer file or be lost.
   - If the user grants only approximate location, coordinates are blurred by kilometres.
5. **The 3% target has no measurement plan.** Run a 10–14 day test on the author's phone, measured two ways: Settings > Battery and MetricKit daily reports. Proposed acceptance: an average of 3% or less over 7 days, with no single day above 5%.
6. **CoreMotion keeps only 7 days of history.** If the app doesn't run for a week, that motion data is lost. The app should copy it into its own log on every wake. HealthKit has no such limit and includes Apple Watch data.
7. **The geocoder API is changing.** CLGeocoder may be deprecated in iOS 26 in favour of new MapKit reverse-geocoding classes **(verify)**. The minimum OS version decides which API to use. Reverse geocoding returns addresses, not business names; names need a separate MapKit points-of-interest search. City names come back in the device's language, so the app needs a stable city key (country code + region + city) separate from the displayed name.
8. **CloudKit at scale.**
   - The first upload after a large import is tens of thousands of records, and CloudKit will rate-limit it.
   - Turning sync off and on again can create duplicates.
   - Each record is limited to about 1 MB, so a trip's path should be stored as one encoded line, not one record per point.
   - The CloudKit container ID and bundle IDs can't be changed after release.
9. **Notification rules.**
   - iOS allows at most 64 pending local notifications.
   - "Sunday night" has to follow the current time zone while travelling.
   - Imported history must never trigger notifications.
   - Only the capturing iPhone should deliver them, so the Mac doesn't duplicate them.

### Missing from the concept

A version 1 needs a decision on each of these:

**Onboarding**
- The permission sequence: location "While Using", then "Always", precise location, Motion, Contacts or the contact picker, Notifications.
- What still works when each permission is denied.

**Status view**
- A screen showing whether recording is working.
- Gaps shown as "no data" with a reason (app force-quit, permission revoked, unknown), never filled in with guesses.

**Settings**
- Pause recording.
- Places where nothing is recorded.
- Home and work.
- Units.
- A toggle for each notification type.
- Recap time.
- Sync on/off.
- How long raw data is kept.

**Export**
- Full JSON, plus GPX/GeoJSON for tracks.
- Without export, the app recreates the lock-in it replaces. With sync off, it is the only backup.

**Deletion**
- One visit, a day, a date range, a place, a person, or everything including the iCloud copy.

**Time zones**
- Every visit and trip stores its time zone.
- Day boundaries, the recap and imported data all depend on it, and it can't be cleanly added later.

**App Store**
- Privacy policy.
- Privacy label (target: "Data Not Collected").
- Privacy manifest.
- A justification of "Always" location for App Review.
- A store description saying the Mac app needs the iPhone app with sync on.

**Mac empty states**
- Sync off.
- First sync running.
- A different iCloud account.
- iCloud storage full.

### Recommended structure

**Processing pipeline**
- Stages run in sequence: capture → build visits and trips → add place names and distances → statistics → notifications.
- Each stage reads the saved output of the previous one and records how far it has got, so it can be re-run safely.
- One scheduler runs the stages when the app wakes. Stages never call each other directly.

**Modules**
- Capture is iPhone-only and makes no network calls.
- Every other module is shared between iPhone and Mac.
- Geocoding and routing sit behind interfaces with one shared rate limiter.

**Replay tool**
- A Mac command-line tool feeds recorded raw traces through the processing engine and compares the result with expected output.
- This is the main way to test: the iOS Simulator can't produce realistic visits and has no motion sensor data.

**Data model**
- Visits, trips and places use IDs that never change.
- Trips are split into legs with one mode each, so walk–train–walk is three legs.
- Places keep the Google place ID only as an import key.
- Person tags on visits are separate records, so tagging on two devices doesn't conflict.
- Transport modes are stored as text, and unknown values read back as "other".
- This leaves room to add photos and notes later as separate records linked to a visit ID.

## Goals vs. Non-Goals

* **In-Scope Goals:**
  * Background recording of visits and trips on iPhone, at an average of 3% battery per day or less (target to be confirmed by measurement).
  * Trip distance that is correct per mode (tolerances to be set; proposed: walking within 5% of Health, driving within 10% for trips over 2 km). Visits plus rough connecting lines are enough for the map.
  * Automatic detection of walk, run, cycle, vehicle and likely flight. The user can relabel to train, bus, ferry and other modes.
  * Place names, cities and countries from Apple's geocoder, cached so each place is looked up once.
  * Google Timeline import, with in-app instructions for getting the export.
  * Tagging people from Contacts on visits, and marking a place as a friend's place.
  * Three notifications: Sunday-night weekly recap, "new city / been here X times", and "visiting a friend".
  * Statistics that are fun to browse: places, cities, countries, distance by mode, people seen.
  * Opt-in iCloud sync with standard encryption, used as a backup in v1. The data model is built for two-device editing from the start: three layers, IDs that never change, one writer per record type.
  * Export of all data and deletion of any part of it.
  * **v1.1:** A Mac app that browses and edits synced data. It is one SwiftUI project shared with the iPhone app, with the recording code left out.
* **Out-of-Scope Non-Goals:**
  * The Mac app in v1 (moved to v1.1).
  * Android, iPad-specific features, Apple Watch app.
  * Any Google or other third-party service, bundled place databases, or offline map packs.
  * Detailed, road-accurate route lines and continuous GPS tracking.
  * Automatic detection of train, bus, tram or ferry.
  * Reading postal addresses from contact cards.
  * End-to-end encryption of synced data (not required; `encryptedValues` remains an option, see Key Decisions).
  * Photos and text notes on visits (future; the data model must not prevent them).
  * A shared Sola code package (deferred until a second Sola app needs it; keep a local folder in this repo).
  * Any server run by the author.

## Alternatives Weighed

| Alternative | Outcome | Reason |
| --- | --- | --- |
| Existing apps (Arc Timeline, Dawarich, OwnTracks, Overland) | Rejected by author | Wants an app of their own that fits the Sola suite; wasn't aware of these. The reviewers suggest naming one thing those apps get wrong, to keep v1 focused. |
| Android support | Rejected by author | iOS only. On Android, saving battery depends on Google Play Services. |
| Offline map packs or a bundled place database | Rejected by author | Takes too much storage. |
| End-to-end encryption required for synced data | Rejected by author | Apple's standard iCloud encryption is acceptable. |
| Reading contacts' postal addresses to find friends' homes | Rejected by author | A place becomes a friend's place only through tagging. Geocoding addresses would also send them to Apple. |
| Road-accurate route lines | Rejected by author | Visits and rough lines are enough if distance and mode are right. |
| Continuous GPS during every trip | Rejected in review | Costs roughly 10–20% battery per day, far over the target. |
| Visit events only, with no trip data | Rejected in review | Gives no trip legs or vehicle distance, and misses short stops. |
| Locking a whole visit after any edit | Rejected in review | Blocks good updates such as an ongoing visit's departure time. Lock individual fields instead. |
| Full log of every edit, replayed to rebuild state | Rejected in review for v1 | Costs time to replay and adds records. A local undo stack is enough. |
| Mac also reprocesses raw data | Rejected in review | The Mac has no sensors, and two devices computing the same data would conflict. |
| Separate native Mac codebase | Rejected in review | Use one SwiftUI project for both platforms, with capture code excluded on the Mac. |
| Mac app in v1 | Rejected by author | Moved to v1.1. Neither the Mac app nor two-device editing is part of the success criteria, and together they roughly double the build and test work. |
| Geocoding every imported visit separately | Rejected in review | Hours of repeated requests. Geocode each place once. |
| Re-routing or re-detecting imported Google trips | Rejected in review | Google already provides distance and mode. |
| A server for the recap or geocoding | Rejected in review | Contradicts the local-only, privacy-first goal. |
| Location-triggered notifications as the main friend alert | Rejected in review as main mechanism | Fire on drive-bys and their text goes stale. Keep as a fallback. |
| Hashed phone number or email as the cross-device person key | Rejected in review | Can be reversed by trying common values. |
| iOS "Significant Locations" or the Journaling Suggestions API | Rejected in review | Significant Locations has no public API, and Journaling Suggestions only works one picked entry at a time. |
| HealthKit for walking/cycling distance | Open, weigh seriously | Has no 7-day limit, includes Apple Watch data, and can fill in history from before install. Costs one more permission. |
| Built-in Core Data/SwiftData CloudKit sync vs. local store + CKSyncEngine | Open, decide with a test | Built-in sync needs the least code but can't apply custom conflict rules. CKSyncEngine allows per-field merging and clean on/off. |
| Bundled country-boundary file for offline country lookup | Open, author to decide | Small, and not a place database, but it may go against the "no bundled data" line. |

## Key Decisions & Staging for Next Steps

### Decided by the author
- iOS-only in v1. The companion Mac app moves to v1.1 and requires sync to be on.
- Drafting goes ahead without a real Google export file or battery measurements. Both stay as stated assumptions, to be checked before the importer and the location recorder are built.
- Apple geocoding and Apple routing are acceptable network calls; nothing else leaves the device apart from opt-in CloudKit.
- iCloud sync is opt-in with standard encryption.
- The Mac can browse and edit. User edits win over reprocessing.
- People come from Contacts; a friend's place is defined by tagging, never by contact addresses.
- Transport modes are auto-detected only where the sensors allow; the user relabels the rest.
- The three notifications listed in Overview.

### Proposed by the review, to confirm
- Three-layer data model (raw, derived, user overrides) with one writer per record type. Decide this before deploying any CloudKit schema.
- One distance source per mode, computed after the trip.
- Geocode once per place, with a resumable background queue.
- Explicit "X's place" marker or confirmation prompt before friend notifications fire.
- A Sunday notification whose text is rewritten on every wake.

### Open questions, in priority order
1. **Google data:** The design assumes the iOS Google Maps export, which has place IDs but no names, plus the Android and legacy Takeout formats. A real file must confirm this before the importer is built.
2. **Release:** Is v1 a TestFlight build for you, or an App Store release?
3. **Minimum OS:** iOS/macOS 26 or 27? This decides the geocoding API, several location APIs, and how mature SwiftData is.
4. **Sync stack:** Built-in SwiftData/Core Data CloudKit sync, or a local store with CKSyncEngine? Are third-party libraries (for example GRDB or a zip library) allowed?
5. **Distance and battery:** What error is acceptable for each mode? Is 3% an average or a cap? Is any extra GPS acceptable beyond visit and significant-change events? Is HealthKit access acceptable?
6. **Definitions:**
   - What counts as one "time" in "been here X times"?
   - Do imported visits count?
   - Is the home city excluded?
   - What does the weekly recap contain?
   - Which time zone defines Sunday night while travelling?
7. **Raw data:** How long are raw samples kept? Is it acceptable that history can't be reprocessed after a lost phone, since raw data doesn't sync?
8. **Encryption option:** Store coordinates in CloudKit `encryptedValues` anyway? It costs little, but it can't be changed after the schema is deployed.
9. **Identifiers:** Bundle ID and CloudKit container naming under "Sola", per app or shared across the suite. Both are permanent once shipped.
10. **Place names:** Is MapKit's points-of-interest search allowed for business names?

### Suggested first steps (before writing app code)
1. **Recorder test app** on the author's iPhone for 10–14 days. It measures battery, visit accuracy against a hand-kept diary, and the trip-distance strategies.
2. **Sync race test:** Mac edits while the phone is offline and reprocesses, and the iCloud sign-out behaviour, for both sync stacks.
3. **Google export:** obtain a real file and identify its format.
4. **Geocoder test:** which API, how fast before throttling, and whether business names are available.

Then build v1 in this order: data model and local store with export, capture, processing engine with replay tests, place names, iPhone UI and editing, import, people, statistics and notifications, opt-in sync, App Store preparation. The Mac app follows in v1.1.
