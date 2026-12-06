# Sola Path

*   **Author:** Christoph Schneider
*   **Status:** Proposed
*   **Date:** 2026-11-28

--------------------------------------------------------------------------------

## Overview

Sola Path is an iPhone app that keeps a private, on-device diary of where you go. It replaces Google Maps Timeline:
- It records in the background where you stayed (visits) and how you moved between them (trips).
- It adds place names, cities and countries using Apple's geocoder.
- It detects the transport modes the phone's motion sensors can tell apart.
- You can correct the record, tag people from your Contacts on visits, and import your old Google Timeline history.
- It sends three notifications: a Sunday-night weekly recap, a "new city / been here before" alert on arrival, and a "visiting a friend" alert.
- All data stays on the phone unless you turn on iCloud backup.

Version 1 is iPhone-only. A Mac app that browses and edits the synced data follows in version 1.1, and the v1 data model is built so that version 1.1 needs no migration. The app is built first for the author and will ship on the App Store as part of the Sola app suite.

## The Problem

**Google Timeline is the privacy cost people pay for a location diary.** Many people want a record of where they have been: trips, cities, countries, how often they saw a friend, how far they walked. The most common tool for this is Google Maps Timeline. It requires Google location services on the phone, and Google receives location signals in the process. Google moved Timeline storage onto the device in 2024–25, but the app that records it is still Google Maps, connected to a Google account, and the export path is buried in settings.

**The alternatives each fall short for this author:**
- Self-hosted tools (Dawarich, OwnTracks, Overland) need a server.
- Raw GPS loggers record tracks but don't produce visits, places, or statistics.
- Arc Timeline covers much of the same ground on iOS. The author wants an app of their own that follows the Sola suite's design and privacy rules.

**The proposed solution: record cheap signals now, work out the details later.** Continuous GPS would make an accurate diary easy, but it drains the battery. Sola Path avoids it by relying on signals iOS already produces cheaply:
- visit events
- significant location changes
- the motion and step history iOS keeps on the device

The app stores these in a raw log that is only ever appended to. Visits, trips, distances and places are computed from that log afterwards. Your corrections are stored separately, so recomputing never overwrites them. The only network calls are to Apple's geocoder and routing service, and to iCloud if you opt in.

## Goals

**Battery**
*   Recording costs an average of **3% of battery per day or less** over any 7-day period on the author's iPhone, and no single day goes above 5%. This target is an assumption until measured (see Open Questions).

**Visits**
*   At least **90% of stays of 10 minutes or longer** are detected.
*   For at least **80% of visits**, arrival and departure times are within 10 minutes of a hand-kept diary.

**Distance**
*   Daily walking distance is within **5%** of the Health app's daily walking and running distance.
*   Car trips longer than 2 km are within **10%** of the real driven distance.
*   Flights use great-circle distance.

**Transport modes**
*   Walk, run, cycle, vehicle and likely flight are detected automatically.
*   You can relabel any trip leg to a more specific mode (train, bus, tram, subway, ferry, other) in **two taps or fewer**.
*   A relabel survives all later reprocessing.

**Places and statistics**
*   Every visit is assigned a place, a city and a country.
*   Each place is geocoded **once**, and the result is cached.
*   A statistics screen shows places, cities, countries, distance by mode, and people seen. It can be filtered by week, month, year, or all time.

**Google import**
*   You can import a Google Timeline export file, following instructions inside the app.
*   Importing the same file twice creates **zero duplicates**.
*   Imported visits appear on the timeline straight away. Place names fill in afterwards.
*   The place-naming step continues after the app is killed, resuming where it stopped.

**People**
*   You can tag people from your Contacts on any visit.
*   You can mark a place as a friend's place.

**Notifications** (each type can be turned off)
*   A weekly recap on Sunday evening, local time.
*   On arriving in a city after a real stay begins: "first time in <city>" or "you have been here X times before".
*   On arriving at a friend's place: "you were last here on <date>, N visits in total". This fires at most once per visit.
*   Imported history never triggers a notification.

**Your data**
*   Export everything as JSON, and trips as GPX.
*   Delete any visit, day, date range, place, person, or everything. "Everything" includes the iCloud copy.

**Privacy**
*   With iCloud backup off, the app contacts only Apple's geocoding and routing services.
*   With backup on, CloudKit is added.
*   The App Store privacy label is "Data Not Collected".

**Backup**
*   iCloud backup is **opt-in** and uses Apple's standard iCloud encryption.
*   Restoring on a new iPhone brings back all visits, trips, places, people and edits.

**Ready for version 1.1**
*   The v1 data model keeps the choices that are hard to change after the first CloudKit deploy: UUID record names, edits and tags as separate records, and deletion markers.
*   v1.1 adds editing from a second device (the Mac) by adding fields, such as per-field timestamps. No existing field is renamed, removed or retyped.

## Non-Goals

*   **The Mac app.** Moved to version 1.1.
*   **Two active devices.** v1 supports one phone at a time. Using two iPhones at the same time, or editing from a second device, isn't supported until v1.1.
*   **Other platforms.** No Android, no iPad-specific layout, no Apple Watch app.
*   **Third-party services.** No Google or other third-party location, mapping or analytics services, and no server run by the author.
*   **Bundled map data.** No offline map packs and no bundled place database.
*   **Detailed routes.** No road-accurate route lines and no continuous GPS tracking. The map shows visits joined by rough lines.
*   **Automatic detection of specific vehicles.** Train, bus, tram and ferry are not detected automatically; the user relabels them.
*   **Contact addresses.** The app never reads postal addresses from contact cards.
*   **End-to-end encryption as a requirement.** Encrypted CloudKit fields remain an option (see Open Questions).
*   **Photos and text notes on visits.** These are future work. The data model must not prevent adding them.
*   **A shared Sola code package.** Shared Sola code lives in a local folder in this repo until a second Sola app needs it.

## Open Questions

*   **Google export format (assumption).** The design assumes the importer will meet three formats:
    *   the iOS Google Maps export (place IDs but no names)
    *   the Android on-device `Timeline.json`
    *   the legacy Takeout Semantic Location History

    No real file has been checked. The importer must not be built until the author has produced an export and confirmed its format.
*   **Battery target (assumption).** The 3% average and 5% cap are not measured. A 10–14-day recorder test on the author's iPhone must confirm them before the location recorder is finalised. The same test decides whether any GPS beyond visit and significant-change events fits in the budget.
*   **v1 release type.** Is v1 a TestFlight build for the author or a public App Store release? This decides whether onboarding polish and App Store preparation are in the v1 build or follow it.
*   **Notification rules (defaults chosen, author to confirm).**
    *   "Been here X times" counts separate city stays. Imported visits count, and the home city is excluded. See "Notifications" in the Technical Plan.
    *   The weekly recap is sent Sunday at 19:00 local time, with the contents listed there.
*   **Raw data retention (default chosen, author to confirm).** Raw samples are kept on the phone for 365 days and are not backed up. After a phone is lost, restored history can't be reprocessed.
*   **Identifiers.** The bundle ID and CloudKit container naming under "Sola", and whether the container is per app or shared across the suite. Both are permanent once shipped.
*   **Business names.** Is MapKit's points-of-interest search allowed for place names? It is an Apple service, under the same privacy line as the geocoder. The design includes it behind a setting that is off until the author decides. While it is off, places are named by street address.
*   **Exact MapKit address fields (verify).** The iOS 26+ reverse-geocoding result (`MKMapItem` with its address representations) must provide a city name, a region and an ISO country code. Developer forum posts report gaps in the replacements for `CLPlacemark` fields. Check this in the geocoder spike.
*   **Battery-driven GPS policy.** The recorder test decides the default trip sampling policy (see "Capture").

## Critical User Journeys (CUJs)

### CUJ 1: First launch and permissions

*   **Given**: The app has just been installed, and no permissions have been granted.
*   **When**: The user opens the app and follows onboarding.
*   **Then**:
    *   The app explains each permission before iOS asks for it, in this order:
        1. Location "While Using"
        2. Location "Always"
        3. Precise Location
        4. Motion & Fitness
        5. Health (read walking, running and cycling distance)
        6. Notifications
    *   No Contacts permission is requested. People are picked with the system contact picker.
    *   If a permission is denied, the app records that, shows what no longer works (for example, no transport modes without Motion; pedometer instead of Health for walking distance), and offers a link to Settings.
    *   A status screen shows whether recording is active.

### CUJ 2: A normal day is recorded

*   **Given**: All permissions are granted, and the user goes about their day without opening the app: home → walk → café → drive → office → drive → home.
*   **When**: The user opens the timeline that evening.
*   **Then**:
    *   The timeline shows four visits (home, café, office, home) joined by legs labelled walk, vehicle and vehicle.
    *   Each leg shows its distance.
    *   Each visit shows its place name, city and country.
    *   Any period with no data appears as a gap with a reason, not as an invented visit.

### CUJ 3: Correcting the record

*   **Given**: The phone labelled a commute leg as "Vehicle" and named the café after the shop next door.
*   **When**: The user relabels the leg as "Train" and renames the place.
*   **Then**:
    *   The changes are saved as user edits, and the distance is recomputed for the new mode.
    *   Later reprocessing keeps the user's mode and name.
    *   Future visits to the same place show the new name.

### CUJ 4: Importing Google Timeline history

*   **Given**: The user has exported their Timeline from Google Maps and saved the file to the Files app.
*   **When**: The user follows the in-app instructions and picks the file.
*   **Then**:
    *   The app detects the format and imports visits and trips, showing progress.
    *   Imported history appears on the timeline right away with coordinates.
    *   Place names fill in over the following minutes to hours, newest first.
    *   Importing the same file again adds nothing.
    *   No notifications fire for imported history.
    *   The import screen explains that place names come from Apple and may differ from Google's.

### CUJ 5: Tagging a friend and the friend notification

*   **Given**: The user visited Anna at her flat on two separate days.
*   **When**: The user tags Anna on those visits and confirms "Anna's place" when the app asks. Next week they visit again.
*   **Then**:
    *   After the new visit is detected, one notification says: "You were last at Anna's place on 14 Nov. 3 visits in total."
    *   Tagging Anna at a restaurant without confirming it as her place never triggers this notification.

### CUJ 6: Arriving in a city

*   **Given**: The user travels to Porto, where they have stayed twice before.
*   **When**: A visit is detected in Porto. Driving through a city without stopping does not count.
*   **Then**:
    *   One notification says: "Welcome back to Porto. You have been here 2 times before."
    *   On a first visit to a city, the notification says "First time in <city>" instead.

### CUJ 7: Sunday weekly recap

*   **Given**: The user has recorded at least one day in the current week (Monday to Sunday, local time).
*   **When**: Sunday evening arrives.
*   **Then**:
    *   One notification summarises the week, for example "14 places, 2 new cities, 82 km, 3 friends seen".
    *   Tapping it opens a recap screen with the full statistics.

### CUJ 8: Backup and restore to a new iPhone

*   **Given**: The user turned on iCloud backup in Settings, and their old iPhone has synced.
*   **When**: The user installs Sola Path on a new iPhone, which has no Sola Path data yet and is signed in to the same iCloud account, and turns on iCloud backup.
*   **Then**:
    *   All visits, trips, places, people, tags and edits download.
    *   The new phone becomes the recording device.
    *   If the old phone is still in use, the next time it is online it stops recording, turns its backup off, and shows "Recording moved to another iPhone".
    *   No duplicates appear, as long as the old phone was online when or after the new phone took over.
    *   Known limitation: an old phone that keeps recording while offline and reconnects later can upload duplicate visits, which the user deletes by hand.

### CUJ 9: Export and delete

*   **Given**: The user has months of history.
*   **When**: The user exports all data, and then deletes a single day.
*   **Then**:
    *   The export produces a JSON file with every record, and GPX files for trips.
    *   The deleted day disappears from the timeline and statistics.
    *   If backup is on, the day is also deleted from iCloud.
    *   Reprocessing does not bring the day back.

## Technical Plan (Architecture)

### Decisions this plan is built on

| Decision | Choice | Decided by |
| --- | --- | --- |
| Platforms | iPhone in v1; Mac in v1.1 from the same SwiftUI project | Author |
| Minimum OS | iOS 27 / macOS 27 | Author |
| Local storage | SwiftData | Author |
| Sync | The app's own sync layer on top of `CKSyncEngine`, using the CloudKit private database. Not SwiftData's built-in CloudKit sync, because that deletes local data on iCloud sign-out and offers no control over conflicts. | Author |
| CloudKit encryption | Standard fields only, no `encryptedValues` | Author |
| Walking, running and cycling distance | HealthKit first, CoreMotion pedometer (`CMPedometer`) as fallback | Author |
| People | System contact picker; no Contacts permission | Author |
| Geocoding | MapKit `MKReverseGeocodingRequest` (replaces the deprecated `CLGeocoder`) | Author (Apple-only network calls); API forced by iOS 27 |
| Car distance | MapKit `MKDirections` between trip endpoints, split at detours | Brief |
| Data layers | Raw data (stored on this phone only), computed data (rebuilt when processing changes), user edits (synced, always win) | Brief |

### How the pieces fit together

```text
 iPhone only                                      shared code (iPhone now, Mac in v1.1)
┌──────────────────────────────┐
│ Capture                      │   iOS wakes the app for: visit events,
│  CLLocationManager           │   significant location changes,
│  (visits, significant        │   background refresh, app opened
│   changes, optional GPS)     │
│  CoreMotion history copy     │
└──────────────┬───────────────┘
               │ append only
               ▼
┌──────────────────────────────┐     ┌──────────────────────────────────────────┐
│ Raw log (SwiftData,          │     │ Pipeline runner (one at a time)           │
│ never synced, kept 365 days) │────▶│  1 Timeline builder → visits, legs, gaps  │
└──────────────────────────────┘     │  2 Place matcher    → places              │
                                     │  3 Enrichment queue → names, cities,      │
  Google export file ──▶ Import ────▶│                       distances (network) │
                                     │  4 Daily summaries  → statistics          │
                                     │  5 Notification planner                   │
                                     └───────────────┬──────────────────────────┘
                                                     ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│ Store (SwiftData)                                                             │
│  computed: Visit, Leg, Place, City, Gap        user edits: VisitEdit, LegEdit,│
│  people: Person, VisitPerson, PlacePerson                  PlaceEdit          │
│  local only: Raw*, DailySummary, jobs, logs                                   │
└──────────────┬──────────────────────────────────────────┬────────────────────┘
               │ read through "effective value" layer     │ pending changes
               ▼                                          ▼
        SwiftUI screens                          Sync (CKSyncEngine) ⇄ iCloud private DB
                                                  (only when backup is turned on)
```

The rule that holds the design together: **each stage reads saved data and writes saved data.** No stage calls another directly. Every stage records how far it has got (a "watermark"), so it can be run again after a crash, a kill, or an algorithm change without creating duplicates. The pipeline runner runs the stages in order whenever the app wakes, and never runs two passes at once.

### Code layout

The repo is one Xcode project with a local Swift package, `SolaPathKit`. Each module below is a separate target, so the compiler enforces which module may depend on which.

| Module | Platform | What it does | May depend on |
| --- | --- | --- | --- |
| `Domain` | shared | Value types (IDs, transport modes, time ranges, coordinates), rules for combining computed values with user edits, protocols for providers, and the **service protocols** that other modules use to reach each other (see "Wiring rule" below). Uses Foundation only, no SwiftData. | — |
| `Store` | shared | SwiftData models, schema versions and migrations, the effective-value read layer, and the change log that feeds sync. | Domain |
| `Sync` | shared | `CKSyncEngine` delegate, converting records to and from CloudKit, merging, account handling, recorder role. Implements `RecorderRoleProviding` and `BackupControlling`, and provides the sync hand-off `PipelineStage`. | Domain, Store |
| `Capture` | iPhone | Location manager, motion and pedometer history copy, raw buffer that works before the first unlock. Makes no network calls. Publishes `CaptureEvent`s, provides the buffer-drain `PipelineStage`, and handles the location and motion permission requests. | Domain, Store |
| `Timeline` | shared | Pure functions: raw samples plus pinned rows in, visits, legs and gaps out. | Domain |
| `Enrichment` | shared | Geocoding, place-name, routing and HealthKit providers behind protocols; place matching; persistent job queue; rate limiter. Handles the Health permission request. | Domain, Store |
| `Import` | shared | Detects the Google export format, reads it in a stream, one adapter per format. Writes visits and legs only. Implements `ImportControlling`. | Domain, Store |
| `Stats` | shared | Daily summaries and the queries behind the statistics screens. | Domain, Store |
| `Notifications` | shared rules, iPhone delivery | Pure rules that decide what to send; a scheduler adapter for `UNUserNotificationCenter`. Implements `FriendPlaceSuggesting` and handles the notification permission request. | Domain, Store |
| `Pipeline` | shared | Runs the stages in order, including the adapter that feeds Store rows to `Timeline`; background tasks; MetricKit diagnostics. Implements `PipelineTriggering`, `StatusProviding` and `DiagnosticsProviding`. | Domain, Store, Timeline, Enrichment, Stats, Notifications |
| `SolaKit` | shared | Sola design tokens, permission explainer screens, iCloud opt-in screen, logging. It will move to its own repo when a second Sola app needs it. | — |
| `SolaPathUI` | shared | SwiftUI screens. Reaches capture, sync, import, pipeline, enrichment and notification behaviour only through service protocols. | Domain, Store, Stats, SolaKit |

**Wiring rule.** No module imports a module that isn't listed in its "May depend on" column. In particular, only the app target imports `Capture`, `Sync` or `Import`. When a module needs behaviour from a module it can't import, the rule is:
- The needing module uses a protocol declared in `Domain`.
- The providing module implements that protocol.
- `AppEnvironment` creates the concrete type and injects it.
- Events that flow upward, such as a new location event that should start a pipeline run, travel as an `AsyncStream`. The app target listens and forwards them.

The service protocols are:

| Protocol | Used by | Implemented by |
| --- | --- | --- |
| `RecorderRoleProviding` | Capture, Notifications, Import, SolaPathUI | Sync. Phases 0–7 use a stub that always returns `true`. |
| `PipelineTriggering` | SolaPathUI, app target | Pipeline |
| `PipelineStage` | Pipeline | Capture (buffer drain), Sync (hand-off) |
| `ImportControlling` | SolaPathUI | Import |
| `BackupControlling` | SolaPathUI | Sync |
| `PermissionRequesting` | SolaPathUI | `AppEnvironment` combines the requests from Capture, Enrichment and Notifications into one value |
| `StatusProviding`, `DiagnosticsProviding` | SolaPathUI | Pipeline, with capture and sync state injected by `AppEnvironment` |
| `FriendPlaceSuggesting` | SolaPathUI | Notifications |

The app target (`SolaPath`) only wires the modules together. A command-line tool, `PathReplay` (macOS), feeds recorded raw traces through `Timeline` and `Enrichment` (with fake providers) and compares the result with expected output. This is the main way to test, because the Simulator can't produce realistic visit events or motion history.

### Capture (iPhone)

**What runs.** The location manager is created in `application(_:didFinishLaunchingWithOptions:)` through a `UIApplicationDelegateAdaptor`, because iOS relaunches the app in the background for location events. At launch the app:
- holds a `CLServiceSession` that asks for "Always" authorisation.
- starts visit monitoring (`startMonitoringVisits`) and significant location change monitoring.

These two event types relaunch the app even after it was terminated. Whether that also holds after a force-quit must be checked on a device.

**On every wake** (visit event, significant change, background refresh, or app opened), Capture does four things:
1. Appends the event as a `RawLocationSample` or `RawVisitEvent`. Visit events can have open ends, with `arrivalDate == .distantPast` or `departureDate == .distantFuture`; these are stored as "unknown".
2. Queries `CMMotionActivityManager` for all activity since its last watermark and appends `RawMotionActivity` rows. iOS keeps only 7 days of motion history, so copying on every wake is what makes the history permanent.
3. Queries `CMPedometer` the same way, giving `RawPedometerInterval` rows for the fallback path.
4. Applies the trip sampling policy below.

**Trip sampling policy.** The recorder test settles the battery question, so the policy is a setting with three values, and the default is set from the test results:
- `none`: use only the coordinates from visit and significant-change events.
- `onePerWake`: one `requestLocation()` call with `kCLLocationAccuracyHundredMeters` on each significant-change wake, while motion says automotive.
- `burst`: low-accuracy updates for up to 60 seconds every 5 minutes, only while motion says automotive and the leg is already longer than 10 minutes.

**Before the first unlock after a reboot**, the SwiftData store can't be opened, because its file protection class needs the phone to have been unlocked once. Capture then writes events as lines to a small buffer file with no file protection, in the app's container. The buffer holds only events since the reboot and is moved into the store and deleted after the first unlock. The trade-off: a few hours of coordinates may sit unencrypted on disk until the first unlock.

**Permissions.**
- The app reads `accuracyAuthorization`. With approximate location, recording continues, but the status screen warns that places will be blurred.
- With Motion denied, legs have no mode and show as "Moving".
- If "Always" is downgraded, the status screen shows that recording stopped. A `Gap` with reason `permissionRevoked` is written for the missing time.

**Recorder role.** Only the device holding the recorder role runs Capture (see "Sync").

### Timeline builder

The builder is a pure function. On normal wakes it runs over the last 48 hours of raw data. That window is extended back to the start of any visit that crosses its edge, so a long visit is never cut in two. After an algorithm version change, it rebuilds day by day (see "Rebuilding after an algorithm change" below).

Its inputs are raw samples, motion activity, the existing visits and legs (with IDs), and which of them are pinned. Its outputs are visits, legs and gaps.

1. **Visits.**
   - Visit events give arrival and departure times.
   - Groups of raw points that stay within 150 m for at least 10 minutes, while motion says stationary, become visits too. This catches stays iOS missed.
   - When start or end times disagree, motion data is trusted over visit-event timestamps, because visit events are often minutes late.
2. **Legs.**
   - The time between two visits is split into legs where the motion activity changes (walk, run, cycle, automotive) and the new activity lasts at least 2 minutes with medium or high confidence.
   - Consecutive legs with the same mode are merged.
3. **Likely flight.** A gap between two visits whose straight-line speed is above 250 km/h over at least 100 km becomes one leg labelled `flight`.
4. **Gaps.** A period longer than 3 hours with no location or motion data, outside a visit, becomes a `Gap` with a reason: `noData`, `permissionRevoked`, or `recordingPaused`.
5. **Pinned rows.** A visit or leg is **pinned** if it has an edit record (`VisitEdit` or `LegEdit`, including one marked deleted) or at least one `VisitPerson` tag. Pinned rows apply in every run, the normal 48-hour window included:
   - A pinned row keeps its ID, start time and end time.
   - The builder doesn't merge across it, split it, or delete it, and builds the other rows around it.
   - A pinned visit that is still ongoing (`endUTC` empty) is the one exception: the builder may set its end time.
   - A visit or leg the user deleted stays pinned with its deletion marker. Its time counts as occupied, so the builder never creates a new row in that time from the same raw data.
6. **Keeping IDs stable for unpinned rows.** "Overlap" means the overlapping time divided by the shorter of the two intervals, with an open end treated as "now".
   - A new visit reuses an existing unpinned visit's ID if they overlap by at least 50% and are within 150 m of each other.
   - A new leg reuses an existing unpinned leg's ID if it runs between the same two visits and they overlap by at least 50%.
   - Otherwise the row gets a new ID.

Each output row (`Visit`, `Leg`, `Gap`) is stamped with `algorithmVersion`, an integer constant in `Timeline`.

**Rebuilding after an algorithm change.** When the stored `algorithmVersion` is lower than the constant in `Timeline`, the processing background task rebuilds history one local day at a time, newest first. It skips two kinds of day:
- **Days with no raw data on this phone.** This covers days older than the retention period, history restored from iCloud, and deleted days, whose raw rows are removed when they are deleted.
- **Days that contain any pinned row.** The accepted cost is that days you've edited or tagged keep the output of the older algorithm.

A watermark records the oldest finished day, so the rebuild resumes after the task is stopped. Rebuilt rows get the new `algorithmVersion`. Skipped rows keep the old one, so you can always tell which logic produced a row.

### Places, cities and enrichment

**Matching a visit to a place.**
- A visit is assigned to an existing `Place` if its centre is within that place's radius (default 75 m, at most 150 m).
- If several places match, the closest wins.
- Otherwise a new `Place` is created, and a geocoding job is queued.

**Geocoding.** A persistent queue of `GeocodeJob` rows runs through one rate limiter:
- Requests go out at most once per second.
- When MapKit reports throttling (`MKError.loadingThrottled`), the queue backs off exponentially from 2 seconds up to 10 minutes.
- Jobs run in this order: places from native recording first, then imported places, newest first.
- The queue runs during wakes, in a `BGProcessingTask` that prefers external power, and while the app is open.

Each job does three things:
1. Calls `MKReverseGeocodingRequest` for the place's centre.
2. Stores the street address as the place's system name, plus the city name, region and ISO country code.
3. If the business-name setting is on, also calls `MKLocalPointsOfInterestRequest` with a 50 m radius. The closest result becomes the system name, and its `MKMapItem.Identifier` is stored so the name can be refreshed later.

**City keys.** A `City` is identified by a key built from country code, region and city name, normalised to lowercase without accents. The key is stored once, at first lookup, and is not geocoded again when the device language changes. A place with no city in the result uses the region as its city. Users can merge two cities. The merge is stored as a user edit, and any `Place` pointing at the merged-away city follows it.

**Distance per leg.** Each leg stores `distanceMeters` and `distanceMethod`:

| Mode | Method | Fallback |
| --- | --- | --- |
| walk, run | Sum of HealthKit `distanceWalkingRunning` samples in the leg's time window | `CMPedometer` distance from the raw log |
| cycle | Sum of HealthKit `distanceCycling` samples | Length of the sampled path × 1.1 |
| automotive | `MKDirections` automobile route between leg start and end. When a sampled point lies more than 1.5 km from the route line, the leg is split at that point and routed in pieces (at most 5 pieces). A leg that starts and ends within 500 m of the same place is always split at its farthest sampled point. | Length of the sampled path × 1.2, marked "estimated" |
| flight | Great-circle distance | — |
| train, bus, tram, subway, ferry, other (set by the user) | Length of the sampled path × 1.1 | Great-circle distance × 1.2 |
| imported | Google's `distanceMeters` | Great-circle distance |

HealthKit can't be read while the phone is locked. Distance jobs that need it wait in the queue until protected data becomes available again (`UIApplication.protectedDataDidBecomeAvailableNotification`), then run.

### Store and data model

All models are SwiftData `@Model` classes in `Store`. Every model has an `id: UUID` that never changes. Enums are stored as strings, and an unknown value reads back as `.other`.

**Raw data (stored on this phone only, never synced, deleted after 365 days):**
- `RawLocationSample`
  - fields: time, latitude, longitude, horizontal accuracy, speed, source (`visit`, `slc`, `gps`)
- `RawVisitEvent`
  - fields: arrival or unknown, departure or unknown, coordinate
- `RawMotionActivity`
  - fields: start time, activity type, confidence
- `RawPedometerInterval`
  - fields: start, end, steps, distance

**Computed data (synced; written only by the recorder device):**
- `Visit`
  - fields: id, `startUTC`, `endUTC` (empty while ongoing), `timeZoneID`, `placeID`, `source` (`native`, `import`), `externalID` (import key), `algorithmVersion`, `confidence`
- `Leg`
  - fields: id, `startUTC`, `endUTC`, `timeZoneID`, `fromVisitID`, `toVisitID`, `mode`, `modeConfidence`, `distanceMeters`, `distanceMethod`, `path` (an encoded polyline of the sampled points, kept small enough for one CloudKit record), `source`, `externalID`, `algorithmVersion`
- `Place`
  - fields: id, centre, `radiusMeters`, `systemName`, `poiCategory`, `mapItemIdentifier`, `cityID`, `countryCode`, `googlePlaceID` (import key only)
- `City`
  - fields: id, `key`, `displayName`, `countryCode`, centre
- `Gap`
  - fields: id, start, end, reason, `algorithmVersion`

**User edits (synced; in v1 written only by the recording phone):**
- `VisitEdit`
  - fields: `visitID`, `startUTC?`, `endUTC?`, `placeID?`, `isDeleted`, `mergedIntoVisitID?`
- `LegEdit`
  - fields: `legID`, `mode?`, `isDeleted`
- `PlaceEdit`
  - fields: `placeID`, `name?`, `kind?` (home, work, other), `mergedIntoPlaceID?`, `isFriendPlace?`
- `CityEdit`
  - fields: `cityID`, `mergedIntoCityID?`, `displayName?`
- Each edit record uses its target's ID as its own ID (`VisitEdit.id == visitID`, and likewise for the others), so there is never more than one edit record per visit, leg, place or city.
- Per-field timestamps for merging edits from a second device are **not** in v1. v1.1 adds them as new fields, and records without them are treated as oldest.

**People (synced):**
- `Person`
  - fields: id, `displayName` (stored copy), `isDeleted`
- `PersonContactLink` (stored on this phone only, never synced)
  - fields: `personID`, the device-local `CNContact.identifier` from the picker
- `VisitPerson`
  - fields: id, `visitID`, `personID`, `isDeleted`
  - one record per tag, so tags made on two devices never collide
- `PlacePerson`
  - fields: id, `placeID`, `personID`, `confirmed` (`true` after the user confirms "Anna's place"), `isDeleted`

**Local working data (never synced):**
- `DailySummary` (one per local calendar day; rebuilt from computed data)
- `GeocodeJob`, `DistanceJob`, `ImportJob`
- `NotificationLog`
- `WakeLog`
- `SyncState` (the saved `CKSyncEngine` state)

**Effective values.** Screens never read computed rows directly. They read through `EffectiveTimeline`, which joins each computed row with its edit record and returns one value per field: the user's value if set, otherwise the system's. Deleted and merged-away rows are left out. Statistics, notifications and export all use the same layer, so they always agree with what the screen shows.

**Room for v1.1 features.** Photos and notes will be new record types (`VisitAttachment`, `VisitNote`) that point at a visit ID, so adding them needs no change to existing records.

### Sync (opt-in iCloud backup for one phone; the Mac in v1.1)

In v1, sync is a backup for **one phone at a time**. That phone records, computes and edits. iCloud holds a copy that can be restored to a new phone. Editing from a second device, which needs per-field merging, comes in v1.1 with the Mac.

**Setup.**
- Everything lives in one custom zone, `SolaPath`, in the user's CloudKit private database, in the container `iCloud.<bundle prefix>.solapath`. The final prefix is an open question.
- Each synced model maps to one CloudKit record type with the same name. The record name is the model's UUID.

**Tracking local changes.**
- `Store` saves through one write path, `StoreWriter`.
- Each time a synced row is inserted, updated or deleted, the writer adds a pending change to `CKSyncEngine` (`state.add(pendingRecordZoneChanges:)`).
- While backup is off, nothing is added.
- The engine's state is saved to `SyncState` whenever the engine reports a state update, so pending changes survive a restart.

**Conflicts** (`serverRecordChanged`). Only one phone writes. A conflict therefore means the server holds an older copy of this phone's own data, for example after a retry. For every record type, **the local version wins**: copy the local fields onto the server record and send it again. Only one device records at a time; this is kept true by the recorder role below, not enforced by CloudKit.

**User deletions.**
- **Single visits, legs, places, people and tags** are never CloudKit deletes. They set `isDeleted` on an edit or tag record. That record syncs like any other change, and as a pinned row (see "Timeline builder") it stops reprocessing from bringing the row back.
- **Deleting a day or a date range** does two things: it deletes the raw rows in that range from the phone, and it marks every visit and leg in the range deleted. With no raw data left, nothing can rebuild the range, and the location data is gone from the phone as well.
- **Removing computed rows.** Only the recorder deletes computed rows from CloudKit, when reprocessing replaces them.
- **"Delete everything"** deletes the whole `SolaPath` zone and then the local store.

**Turning backup on.** There are three cases:

| iCloud copy | Data on this phone | What happens |
| --- | --- | --- |
| none | any | Upload everything. Every synced row is added as a pending change. `CKSyncEngine` uploads in batches and backs off when CloudKit throttles. Settings shows the progress (rows sent / rows total). |
| exists | none (new or restored phone) | Download everything. This phone takes the recorder role. |
| exists | exists | Ask once: "Keep this phone's data" (delete the zone, then upload everything) or "Keep iCloud's data" (delete local data, download, then take the recorder role). There is no merging. |

**Turning backup off.** The app stops the engine and keeps all local data. It asks whether to also delete the iCloud copy; deleting it means deleting the zone.

**iCloud account changes** (the engine's account-change event):
- Signed out: stop the engine, keep all local data, and show "Backup paused: not signed in to iCloud".
- Switched to another account: stop the engine and keep local data. If the user turns backup on again, the three cases above apply to the new account.
- **Local data is never deleted because of an account change.**

**iCloud copy deleted from another device** (the engine reports the zone deleted): this always means "stop syncing, keep the data on this phone". Backup turns off and Settings says why.

**Recorder role.**
- A singleton CloudKit record `RecorderClaim` holds the device ID of the phone allowed to run Capture and the pipeline's computing stages.
- A phone takes the claim when it turns on backup and uploads (first case above), or when it restores from iCloud (second and third cases). There is no "display and edit only" option in v1.
- When a phone learns that another device holds the claim, it does three things:
  1. stops Capture (`stopMonitoringVisits()`, `stopMonitoringSignificantLocationChanges()`)
  2. discards its unsent computed changes
  3. turns its backup off and shows "Recording moved to another iPhone"

  Its local data stays.
- With backup off, the phone is always the recorder.
- **Known limitation:** a phone that keeps recording while offline, after another phone has taken the claim, uploads its rows when it reconnects, before it learns about the claim. Those rows have new IDs, so they appear as duplicates, and the user deletes them by hand. A fencing mechanism, such as a claim number on every computed record, is deferred to v1.1.
- The v1.1 Mac never takes the claim.

**Restoring on a new phone.** Raw data isn't backed up, so a restored phone has computed data but no raw data for the past. The pipeline only reprocesses days that have raw data on the current phone. Restored history is never rebuilt, and it keeps its algorithm version.

### Google import

1. **Getting the file.** The import screen shows step-by-step instructions for exporting from Google Maps on iPhone (Settings → Personal Content → Export Timeline data) and on Android. The steps are kept in a local file so they can be updated without code changes. If the user picks a `.zip`, the app asks them to unzip it in the Files app first. That avoids adding a zip library.
2. **Detecting the format.** The app reads the first 64 KB and checks the JSON structure, not the file name:
   - a top-level object with `semanticSegments`: Android on-device format
   - a top-level array whose elements contain `visit` or `activity` objects with `"geo:"` coordinate strings: iOS format
   - an object with `timelineObjects`: legacy Takeout format

   Any other structure is rejected with a message naming the formats that are supported. All three structures must be confirmed against real files before the importer is built (see Open Questions).
3. **Reading the file.** The file is memory-mapped. A small scanner in `Import` walks the top-level array and decodes one element at a time with `JSONDecoder`, so a file of several hundred MB never sits fully in memory. Progress (elements read / file size) is saved in `ImportJob` every 500 elements, so a killed import resumes where it stopped.
4. **Mapping.** Each adapter turns elements into visits and legs with `source = .import`.
   - `externalID` = hash of format, start time and Google place ID (or coordinates).
   - Re-importing updates existing records by `externalID` and creates no duplicates.
   - Google activity types map to Sola modes through one table in `Import`; for example `IN_PASSENGER_VEHICLE` maps to automotive and `IN_TRAIN` to train.
5. **Places.** Import writes only visits and legs, with `googlePlaceID` attached. The pipeline's place matcher assigns places to them like any other visit, also grouping by `googlePlaceID`, and queues one geocoding job per new place at lower priority than native places. Import doesn't create places or jobs itself.
6. **Overlap with native recording.** Native recording wins. Imported visits and legs that overlap a time range with native data are skipped, and the import report counts them.
7. **No notifications.** The notification planner ignores rows with `source = .import`.
8. **Import report.** When the import finishes, the app shows elements read, visits and legs created, rows skipped (and why), places queued for naming, and estimated time to finish naming.

### Notifications

The planner runs as the last pipeline stage, on the recorder device only. `NotificationLog` stores every notification sent, by kind and subject ID, so a notification is never sent twice.

**New city / been here before.**
- Fires when a native visit has lasted at least 10 minutes and its place has a resolved city, and that city isn't the home city. The home city is the city of the place marked Home.
- If the city isn't known yet (geocoding still queued), the planner tries again on later wakes for up to 6 hours, then gives up for that visit.
- **Counting rule (default):** a "city stay" is an unbroken run of visits in one city. A stay ends when the user spends more than 12 hours outside that city. "X times before" is the number of earlier city stays, imported ones included.
- When X is 0, the text is "First time in <city>". Otherwise: "Welcome back to <city>. You have been here X times before."

**Visiting a friend.**
- Fires when a native visit has lasted at least 10 minutes at a place with a confirmed `PlacePerson`.
- Text: "You were last at <name>'s place on <date>. N visits in total." N counts all earlier visits to that place, imported ones included.
- The app suggests confirming a friend place after the same person has been tagged at the same place on 2 or more different days, and the place isn't marked home or work. It shows an in-app prompt, not a notification, and asks only once per person and place.

**Weekly recap.**
- One pending notification with the fixed ID `weekly-recap`, using a `UNCalendarNotificationTrigger` for Sunday 19:00 in the device's current time zone.
- Every pipeline run replaces its content with fresh numbers for Monday 00:00 up to now:
  - places visited
  - new cities
  - total distance
  - distance by top mode
  - people seen
- When the device time zone changes, the trigger is rescheduled.
- Tapping the notification opens the recap screen, which computes the full numbers on the spot. The notification text can be a few hours out of date; the screen is not.

**Each kind can be turned off in Settings.** The recap time can be changed there too.

### Statistics

`DailySummary` rows are rebuilt by the pipeline for every day touched by a change. Each row holds:
- distance per mode
- visit count
- distinct places
- city and country IDs
- person IDs

The statistics screens add up `DailySummary` rows for the chosen range: week, month, year, or all time. This keeps the screens fast without SQL-style aggregate queries, which SwiftData does not support well. Some numbers can't be added up from daily rows and need a separate query over the effective timeline:
- distinct places, cities and countries over a long range
- "most visited" lists

### Screens

| Screen | Purpose |
| --- | --- |
| Timeline (day) | List of visits and legs for one day plus a map; flights drawn as geodesic lines, legs as straight lines between their sampled points. |
| Visit detail | Rename place, change times, merge or split, delete, tag people (contact picker), mark as friend's place. |
| Leg detail | Change mode (two taps), delete; shows distance and how it was measured. |
| Places, Cities, Countries | Lists with visit counts; rename, merge. |
| People | List of tagged people with visit counts; remove. |
| Statistics and Weekly recap | Totals, filters by range, recap view. |
| Import | Instructions, file picker, progress, report. |
| Settings | Recording pause, places where nothing is recorded, home and work, units, notification toggles and recap time, iCloud backup on/off and upload progress, raw data retention, business-name setting, export, delete. |
| Status | Whether recording works, current permissions, last wake, gaps today; opens Diagnostics. |
| Diagnostics | Wake log, MetricKit daily battery reports, geocode queue size and errors, sync events, import reports; can be exported as a file. |

**Places where nothing is recorded.** When a visit starts inside one of these places, Capture drops its samples and the builder writes a `Gap` with reason `recordingPaused`.

### Privacy and App Store

**Network calls.** The app makes only three kinds:
- MapKit geocoding, place names and routing
- CloudKit, when backup is on
- HealthKit, which stays on the device

There is no analytics SDK, no crash-reporting service and no server. Crash and battery data comes from MetricKit, on the device.

**Info.plist and entitlements.**
- `UIBackgroundModes`: `location`, `fetch`, `processing`, `remote-notification`. `CKSyncEngine` uses silent pushes.
- Usage descriptions:
  - `NSLocationWhenInUseUsageDescription`
  - `NSLocationAlwaysAndWhenInUseUsageDescription`
  - `NSMotionUsageDescription`
  - `NSHealthShareUsageDescription`
- `BGTaskSchedulerPermittedIdentifiers`
- HealthKit (read only)
- iCloud (CloudKit)
- Push notifications

**Privacy manifest.** `PrivacyInfo.xcprivacy` declares no tracking and no collected data, plus the required-reason APIs used (file timestamps, `UserDefaults`).

**App Store privacy label.** "Data Not Collected". Data stored in the user's own iCloud private database doesn't count as collected by the developer **(verify against Apple's current label guidance)**.

**Export.**
- One JSON file with every effective record and schema version, plus one GPX file per day with legs as tracks.
- Export runs on the device and goes to the share sheet.
- Importing a Sola Path JSON export is not in v1.

### Testing approach

- **Unit tests** cover `Timeline`, distance rules, the effective-value layer, sync merge rules (with a fake engine), import adapters (with synthetic fixtures only, never real location history) and notification rules.
- **`PathReplay` fixtures:** recorded raw traces from the recorder test, each with an expected timeline. A change to `Timeline` must not make any fixture worse without a recorded reason.
- **Ground truth:** about 30 real trips with hand-noted times, modes and distances, used to check the Goals' accuracy numbers.
- **Device tests** (manual, checklist in `Docs/DeviceTests.md`):
  - force-quit
  - reboot before first unlock
  - permission downgrade
  - airplane mode abroad
  - iCloud sign-out
  - backup off and on again
  - recorder handover

## Alternatives Considered

### Alternative A: Use an existing app (Arc Timeline, Dawarich, OwnTracks, Overland)

*   **Pros**: No development; Arc Timeline already does local-first visit detection and transport classification on iOS.
*   **Cons**: Doesn't fit the Sola suite's design and privacy rules; self-hosted options need a server.
*   **Reason for Rejection**: Rejected by author: wants an app of their own as part of the Sola suite.

### Alternative B: Android support

*   **Pros**: Reaches Android users, who are where Google Timeline is most widely used.
*   **Cons**: On Android, low-battery location and activity detection depend on Google Play Services. That brings back the dependency the app exists to remove.
*   **Reason for Rejection**: Rejected by author: iOS only.

### Alternative C: Offline map packs or a bundled place database

*   **Pros**: No network calls for place names.
*   **Cons**: Several GB of storage for worldwide place data, and the data goes stale.
*   **Reason for Rejection**: Rejected by author: takes too much space. Apple's geocoder is an acceptable network call.

### Alternative D: SwiftData's built-in CloudKit sync

*   **Pros**: Least code: no record mapping or change tracking.
*   **Cons**:
    *   Turning off iCloud for the app, signing out of iCloud, or a false "iCloud unavailable" signal deletes the synced store from the phone, and edits not yet uploaded are lost. Apple engineers describe this as intentional, with no setting to turn it off ([forum 761189](https://developer.apple.com/forums/thread/761189), [forum 811294](https://developer.apple.com/forums/thread/811294)).
    *   Conflicts are resolved per record with no hook to change that ([forum 751480](https://developer.apple.com/forums/thread/751480)).
    *   Unique constraints aren't allowed.
*   **Reason for Rejection**: Rejected by author: deleting local data on sign-out contradicts the goal that data lives on the phone and iCloud is only a backup. The author first chose this option, then switched once the deletion behaviour was confirmed.

### Alternative E: GRDB (SQLite) with the app's own CKSyncEngine layer

*   **Pros**:
    *   Plain SQL for statistics.
    *   Predictable performance on large imports.
    *   Migrations written by hand.
*   **Cons**:
    *   A third-party dependency.
    *   More code to observe changes in SwiftUI.
    *   The same amount of sync code as the chosen option.
*   **Reason for Rejection**: Rejected by author: chose an Apple-only stack (SwiftData) for the same sync approach.

### Alternative F: SQLiteData (Point-Free) with built-in CKSyncEngine sync

*   **Pros**: The sync layer is already written, with field-wise "last edit wins" merging, which matches the per-field rule in this design.
*   **Cons**:
    *   Depends on a third-party library whose merge model is still changing, with open edge-case issues ([tracking repo](https://github.com/structuredpath/sqlite-data-conflict-resolution)).
    *   Ties the schema to the library's rules.
*   **Reason for Rejection**: Rejected by author: chose to own the sync layer on an Apple-only stack.

### Alternative G: Minimum iOS 26

*   **Pros**: Reaches more App Store users, and every API this design needs exists in iOS 26.
*   **Cons**: Two OS versions to test, and any SwiftData workarounds needed on 26 stay in the code.
*   **Reason for Rejection**: Rejected by author: iOS 27 only.

### Alternative H: CoreMotion pedometer only for walking and cycling distance

*   **Pros**: No Health permission or HealthKit entitlement.
*   **Cons**:
    *   Only 7 days of history.
    *   Misses steps when the phone is left behind but an Apple Watch is worn.
    *   No cycling distance.
*   **Reason for Rejection**: Rejected by author: HealthKit has no 7-day limit and includes Watch data. The pedometer stays as the fallback.

### Alternative I: CloudKit encrypted fields for location data

*   **Pros**: Coordinates and names stored so Apple can't read them, at little extra code cost with `CKSyncEngine`.
*   **Cons**:
    *   If the user's iCloud Keychain is reset, the encrypted backup can't be read.
    *   Encrypted fields can't be indexed on the server.
    *   The choice can't be reversed per field after deploy.
*   **Reason for Rejection**: Rejected by author: Apple's standard iCloud encryption is enough. Switching later would need new field names and a full data copy.

### Alternative J: Full Contacts permission with a searchable list

*   **Pros**:
    *   Type-ahead search in the tagging screen.
    *   Names refresh when contact cards change.
    *   The Mac can match people locally.
*   **Cons**: One more permission prompt, App Review justification, and handling of limited or denied access.
*   **Reason for Rejection**: Rejected by author: the system contact picker needs no permission. The cost: names are copied when picked and not refreshed afterwards.

### Alternative K: Reading postal addresses from contact cards to find friends' homes

*   **Pros**: Friend places recognised without any tagging.
*   **Cons**:
    *   Needs Contacts permission.
    *   Sends friends' addresses to Apple for geocoding.
    *   Addresses go stale.
*   **Reason for Rejection**: Rejected by author: a place becomes a friend's place only through tagging and confirmation.

### Alternative L: Continuous GPS during every trip, or road-accurate route lines

*   **Pros**: Exact routes and exact distances.
*   **Cons**: Estimated at roughly 10–20% battery per day, far over the 3% target.
*   **Reason for Rejection**: Rejected by author: visits and rough lines are enough when distance and mode are right. Distance comes from per-mode methods instead.

### Alternative M: Visit events only, with no trip data

*   **Pros**: Lowest battery use.
*   **Cons**: No legs, no transport modes, no car distance; misses short stops.
*   **Reason for Rejection**: Rejected in review: can't meet the distance and mode goals.

### Alternative N: Lock a whole visit once the user edits anything

*   **Pros**: Simple rule.
*   **Cons**: Blocks useful updates. For example, tagging a person on an ongoing visit would freeze its departure time forever.
*   **Reason for Rejection**: Rejected in review: replaced by pinned rows: only rows with an edit or tag keep their ID and times, and an ongoing pinned visit may still get its end time.

### Alternative O: The Mac reprocesses raw data as a full peer (v1.1)

*   **Pros**: The Mac could rebuild timelines on its own.
*   **Cons**: The Mac has no sensors, and two devices computing the same records would conflict.
*   **Reason for Rejection**: Rejected in review: only the device with the recorder role computes.

### Alternative P: Geocoding every imported visit separately

*   **Pros**: Simple to implement.
*   **Cons**: Tens of thousands of requests under a rate limit of about one per second take hours.
*   **Reason for Rejection**: Rejected in review: visits are grouped into places first and each place is geocoded once.

### Alternative Q: A server for the recap, geocoding or sync

*   **Pros**: Notifications on an exact schedule; one shared geocoding cache.
*   **Cons**: The author would hold users' location data, which contradicts the purpose of the app.
*   **Reason for Rejection**: Rejected in review: local-only design.

### Alternative R: Location-triggered notifications (`UNLocationNotificationTrigger`) as the main friend alert

*   **Pros**: Fire on arrival with no app processing.
*   **Cons**: Fire on drive-bys; the text is fixed when scheduled, so visit counts go stale; limited to about 20 regions.
*   **Reason for Rejection**: Rejected in review: the planner fires after a 10-minute stay instead. Region monitoring stays a possible later fix if notifications arrive too late.

### Alternative S: A zip library for Google Takeout archives

*   **Pros**: The user picks the downloaded file directly.
*   **Cons**: A third-party dependency for a one-time step.
*   **Reason for Rejection**: Rejected in drafting: the Files app can already unzip, and the import screen asks the user to do that.

### Alternative T: Drop location events that arrive before the first unlock after a reboot

*   **Pros**: Coordinates are never stored without encryption.
*   **Cons**: A reboot overnight or while travelling leaves a gap, and visits in that window are lost.
*   **Reason for Rejection**: Rejected by author: an unencrypted buffer, deleted after the first unlock, is an acceptable trade-off to avoid losing data.

### Alternative U: Support two active devices in v1

*   **Pros**:
    *   A second iPhone could display and edit.
    *   Handover between phones would have no duplicate risk.
    *   The v1.1 Mac would reuse a finished merge layer.
*   **Cons**: It needs a lot of extra machinery:
    *   per-field timestamps and merging
    *   a claim number on every computed record (fencing)
    *   a conflict rule for `RecorderClaim`
    *   a reconcile step when backup is turned back on
    *   a way to tell "wipe" from "stop syncing" on other devices
    *   a test for edit races between devices

    The only real second device, the Mac, arrives in v1.1, so all of this would be designed without it.
*   **Reason for Rejection**: Rejected by author: v1 is a backup for one phone. CloudKit fields can be added after the first deploy, so moving the merge layer to v1.1 costs little rework. The accepted cost is the duplicate risk from an old phone that stays offline (see "Recorder role").

### Alternative V: Rebuild all history on every algorithm change

*   **Pros**: Every day with raw data gets the latest logic.
*   **Cons**:
    *   A rebuild produces new IDs inside edited days, so edits and tags can be orphaned and deleted rows can reappear.
    *   Avoiding that requires rebuilding around pinned rows inside a rebuilt day, which is the hardest case for the builder.
    *   A full rebuild scans millions of motion rows in one pass.
*   **Reason for Rejection**: Rejected by author: rebuild day by day and skip days that contain a pinned row. Edited days keep the older logic.

### Alternative W: Apply algorithm changes only to new data, with a manual rebuild

*   **Pros**: The simplest option; no automatic rebuild at all.
*   **Cons**: Past days never get improvements unless the user rebuilds them by hand. That gives up the main reason raw data is kept for 365 days.
*   **Reason for Rejection**: Rejected by author: automatic rebuilds of unedited days keep "record cheap signals now, recompute later" working. This matters most while phases 3–4 tune the logic.

--------------------------------------------------------------------------------

## Non-Functional Requirements

**Security and privacy**
*   Location history is the most sensitive data in the app. The SwiftData store uses file protection `completeUntilFirstUserAuthentication`, so background wakes can write while the phone is locked.
*   The pre-unlock buffer file has no protection. It holds at most the events since the last reboot and is deleted after the first unlock.
*   No third-party dependencies. Every framework the app uses is Apple's.
*   Exports and diagnostic files contain location history. They are written only to a temporary folder and handed to the share sheet, never stored elsewhere.

**Battery**
*   The goal is an average of 3% or less, and no day above 5%.
*   Each wake must finish within 10 seconds of CPU time. Heavy work (reprocessing, import, geocoding backlog) runs in `BGProcessingTask`, which prefers external power.
*   MetricKit daily reports are stored in Diagnostics, so the goal can be checked on real devices.

**Storage**
*   Raw samples are kept for 365 days. At a few hundred samples a day, this stays under 50 MB.
*   Computed and edit records for 10 years of history, including imports, are estimated at under 100 MB locally and in iCloud.

**Rollout and rollback**
*   **CloudKit schema.** After the first production deploy, fields and record types can still be **added**. Existing fields can't be renamed, removed or have their type changed. So the deploy has to get right what can't change later:
    *   record type names
    *   record names (UUIDs)
    *   edits and tags as separate records
    *   the `isDeleted` deletion markers
    *   the type of every existing field

    v1.1 additions, such as per-field timestamps, come later as new fields. The production deploy happens only after phase 8's exit condition passes: CUJ 8 and the device test checklist.
*   **SwiftData schema.** It is versioned (`SchemaV1`) with a migration plan from the first release.
*   **Algorithm changes.** A change to the timeline algorithm raises `algorithmVersion`. The day-by-day rebuild in "Timeline builder" then runs only in the processing background task. It touches only days that have raw data on the phone and no pinned rows.

--------------------------------------------------------------------------------

### Additional Resources

*   `concepts_brief.md`: brainstorm output and multi-lens review this design is based on.
*   Apple Developer Forums on SwiftData/Core Data CloudKit sync deleting local data on sign-out: [761189](https://developer.apple.com/forums/thread/761189), [811294](https://developer.apple.com/forums/thread/811294); on SwiftData conflict resolution: [751480](https://developer.apple.com/forums/thread/751480).
*   [`MKReverseGeocodingRequest`](https://developer.apple.com/documentation/mapkit/mkreversegeocodingrequest) and its throttling behaviour ([forum 795522](https://developer.apple.com/forums/thread/795522)).
*   [CKSyncEngine questions and answers](https://christianselig.com/2026/01/cksyncengine/) (community write-up).
*   [What's inside your Google Timeline export](https://dawarich.app/blog/whats-inside-your-google-timeline-export/) (community write-up on export formats).

### Future Improvements

*   **Mac app (v1.1).** Same SwiftUI project, Capture left out, never takes the recorder role, reads and edits through sync.
*   **Editing from a second device (v1.1, with the Mac).** Comes as new CloudKit fields. Includes:
    *   per-field timestamps on edit, person and tag records
    *   field-by-field merging, with "deleted wins" for people and tags only
    *   a claim number on computed records, so an old phone that reconnects can't upload duplicates
    *   a sync test for edit races between devices
*   **Raw data backup.** One compressed record per closed day, written once, so a restored phone can reprocess its history. This adds about 10–50 MB of iCloud storage per year.
*   **Photos and short notes on visits.** New `VisitAttachment` (photos stored as CloudKit assets) and `VisitNote` record types that point at visit IDs.
*   **Suggested transport modes.** Suggest "train" when the user has relabelled the same pair of start and end places as train before.
*   **Region monitoring for friend places.** If friend notifications arrive too late, monitor up to about 19 confirmed friend places with `CLMonitor`.
*   **Importing a Sola Path JSON export.** Turns the export into a full backup format.
*   **A shared Sola package.** Move `SolaKit` to its own repo once a second Sola app needs it.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

The repo starts empty, so every file below is new (Create). Paths are relative to the repo root. `<prefix>` stands for the bundle identifier prefix, which is still an open question. It must be fixed before the first TestFlight build, because the bundle ID and the CloudKit container can't be renamed afterwards.

### Build order

Each phase ends with its tests passing. Phases 0 and 1 settle the assumptions in Open Questions before the code that depends on them is written.

| Phase | Content | Exit condition |
| --- | --- | --- |
| 0 | Project setup, `Domain` (including the service protocols), `Store` raw models, `Capture` with the stub `RecorderRoleProviding`, `Pipeline` wake logging, Status and Diagnostics screens. Installed on the author's iPhone as the **recorder test**. | 10–14 days of data; battery from MetricKit and Settings; trip sampling policy default chosen and written to `Docs/Spikes.md`. |
| 1 | Geocoder test (MapKit fields, throttling rate, business names) and Google export check (author produces a real file). | Results in `Docs/Spikes.md` and `Docs/GoogleExportFormats.md`; Open Questions updated. |
| 2 | Computed, edit and people models; `StoreWriter`; `EffectiveTimeline`; export. | Store tests pass. |
| 3 | `Timeline` builder and `PathReplay` with fixtures recorded in phase 0. | Replay fixtures meet the visit accuracy goals. |
| 4 | `Enrichment`: place matching, geocode queue, distances. | Distance goals met on the ground-truth trips. |
| 5 | Timeline, visit, leg, places and settings screens; editing. | CUJ 2 and CUJ 3 pass on a device. |
| 6 | `Import` (only the formats confirmed in phase 1). | CUJ 4 passes with the author's own file. |
| 7 | People, friend places, `Stats`, `Notifications`. | CUJ 5, 6 and 7 pass. |
| 8 | `Sync` with recorder role; CloudKit schema deployed to production only after this phase. | CUJ 8 passes; device test checklist passes. |
| 9 | Onboarding polish, App Store metadata, privacy label. | CUJ 1 and CUJ 9 pass; TestFlight build. |

### Target Files to Create/Modify

#### Project and documentation

##### 1. `SolaPath.xcodeproj` (Create)
*   **Type / Scope**: Xcode project.
*   **Proposed Changes**:
    *   One iOS app target, `SolaPath`, with deployment target iOS 27.
    *   A local package dependency on `./SolaPathKit`.
    *   Capabilities: Background Modes (location, fetch, processing, remote notifications), HealthKit, iCloud (CloudKit, container `iCloud.<prefix>.solapath`), Push Notifications.
    *   A macOS target is **not** added in v1.

##### 2. `README.md` (Create)
*   **Type / Scope**: Documentation.
*   **Proposed Changes**: What the app is, how to build, module map (from the Technical Plan), how to run `PathReplay`, links to `Docs/`.

##### 3. `.gitignore` (Create)
*   **Type / Scope**: Repo config.
*   **Proposed Changes**: Xcode user data, `DerivedData`, `.build`, and `Fixtures/Private/`. Real location traces never get committed.

##### 4. `Docs/Spikes.md` (Create)
*   **Type / Scope**: Documentation.
*   **Proposed Changes**: Results of the phase 0–1 tests:
    *   battery per day, by sampling policy
    *   visit miss rate and timing error against the diary
    *   distance error per mode
    *   MapKit address fields available
    *   observed throttling rate

    Each result records the decision taken.

##### 5. `Docs/GoogleExportFormats.md` (Create)
*   **Type / Scope**: Documentation.
*   **Proposed Changes**: The confirmed structure of each supported Google format: top-level shape, coordinate encoding, time fields, place ID field, activity types. Described from redacted samples only.

##### 6. `Docs/DeviceTests.md` (Create)
*   **Type / Scope**: Manual test checklist.
*   **Proposed Changes**: A step-by-step check, with expected results, for:
    *   force-quit
    *   reboot before first unlock
    *   permission downgrade
    *   approximate location
    *   airplane mode abroad
    *   iCloud sign-out
    *   account switch
    *   backup off and on again
    *   recorder handover
    *   delete everything

#### App target `SolaPath/`

##### 7. `SolaPath/SolaPathApp.swift` (Create)
*   **Type / Scope**: SwiftUI app entry.
*   **Proposed Changes**:
    *   Creates `AppEnvironment` once and injects it into the SwiftUI environment.
    *   Shows `OnboardingFlow` until onboarding is complete, then the main tab view: Timeline, Places, Stats, Settings.

##### 8. `SolaPath/AppDelegate.swift` (Create)
*   **Type / Scope**: UIKit app delegate via `UIApplicationDelegateAdaptor`.
*   **Proposed Changes**: In `didFinishLaunching`, starts `LocationCapture` before anything else, registers background tasks, and starts `SyncController` if backup is on. It also receives remote notifications for `CKSyncEngine`.

##### 9. `SolaPath/AppEnvironment.swift` (Create)
*   **Type / Scope**: Dependency wiring.
*   **Proposed Changes**:
    *   **Builds and holds** the `ModelContainer`, `StoreWriter`, providers (MapKit, HealthKit), `PipelineRunner`, `SyncController` and `NotificationScheduler` for the app's lifetime. This is the only place that creates concrete types. Tests and previews use fakes.
    *   **Injects** each concrete type as the service protocol listed in the "Wiring rule" table.
    *   **Recorder role.** Uses the always-`true` stub in phases 0–7, and Sync's `RecorderRole` from phase 8.
    *   **Pipeline stages.** Builds the external stage list: Capture's buffer drain, plus Sync's hand-off from phase 8. Passes it to `PipelineRunner`.
    *   **Capture events.** Subscribes to `LocationCapture.events` and calls `PipelineTriggering.requestRun(reason:)` for each one.
    *   **Permissions.** Combines the permission requests from Capture, Enrichment and Notifications into one `PermissionRequesting` value for onboarding.

##### 10. `SolaPath/Info.plist` (Create)
*   **Type / Scope**: App configuration.
*   **Proposed Changes**:
    *   Usage descriptions:
        *   `NSLocationWhenInUseUsageDescription`
        *   `NSLocationAlwaysAndWhenInUseUsageDescription`
        *   `NSMotionUsageDescription`
        *   `NSHealthShareUsageDescription`
    *   `UIBackgroundModes`: `location`, `fetch`, `processing`, `remote-notification`.
    *   `BGTaskSchedulerPermittedIdentifiers`: `<prefix>.solapath.refresh`, `<prefix>.solapath.processing`.

##### 11. `SolaPath/SolaPath.entitlements` (Create)
*   **Type / Scope**: Entitlements.
*   **Proposed Changes**: HealthKit (read only, no clinical records), the iCloud container `iCloud.<prefix>.solapath` with CloudKit, and the push environment.

##### 12. `SolaPath/PrivacyInfo.xcprivacy` (Create)
*   **Type / Scope**: Privacy manifest.
*   **Proposed Changes**: Declares tracking = false, no tracking domains and no collected data types, plus reasons for the required-reason APIs used (file timestamp, `UserDefaults`).

##### 13. `SolaPath/Resources/ImportInstructions.json` (Create)
*   **Type / Scope**: Content.
*   **Proposed Changes**: Ordered steps for exporting Google Timeline on iPhone and Android, plus the unzip note for Takeout archives. Kept outside code so the steps can change when Google moves the menu.

##### 14. `SolaPath/Resources/Localizable.xcstrings` (Create)
*   **Type / Scope**: Strings catalog.
*   **Proposed Changes**: All user-facing text, including notification texts with plural rules ("1 time" vs "X times"). English in v1.

##### 15. `SolaPath/Assets.xcassets` (Create)
*   **Type / Scope**: Assets.
*   **Proposed Changes**: App icon and the colours from `SolaKit` design tokens.

#### Package `SolaPathKit/`

##### 16. `SolaPathKit/Package.swift` (Create)
*   **Type / Scope**: Swift package manifest.
*   **Proposed Changes**:
    *   Platforms `.iOS(.v27)`, `.macOS(.v27)`.
    *   Library targets and allowed dependencies exactly as in the "Code layout" table. No target lists `Capture`, `Sync` or `Import` as a dependency; only the app target links them.
    *   An executable target `PathReplay`.
    *   One test target per library target.
    *   No external package dependencies.

#### `Domain`

##### 17. `SolaPathKit/Sources/Domain/Identifiers.swift` (Create)
*   **Type / Scope**: Value types.
*   **Proposed Changes**: Typed ID wrappers around `UUID` (`VisitID`, `LegID`, `PlaceID`, `CityID`, `PersonID`, `DeviceID`), so IDs of different kinds can't be mixed up.

##### 18. `SolaPathKit/Sources/Domain/TransportMode.swift` (Create)
*   **Type / Scope**: Enum.
*   **Proposed Changes**:
    *   `TransportMode` is a `String` raw-value enum: `walk`, `run`, `cycle`, `automotive`, `flight`, `train`, `bus`, `tram`, `subway`, `ferry`, `other`.
    *   An unknown raw value decodes to `.other`.
    *   A property tells whether a mode can be detected automatically.
    *   Its display name is "Vehicle" for `automotive`.

##### 19. `SolaPathKit/Sources/Domain/TimelineValues.swift` (Create)
*   **Type / Scope**: Value types.
*   **Proposed Changes**: `TimeRange` (UTC start, optional end), `Coordinate`, `GapReason`, `DistanceMethod`, `DataSource` (`native`, `import`), `PlaceKind` (home, work, other), `TripSamplingPolicy` (`none`, `onePerWake`, `burst`). It is declared here so Diagnostics can show it without importing Capture. All are `Codable` and `Sendable`.

##### 20. `SolaPathKit/Sources/Domain/EditMerge.swift` (Create)
*   **Type / Scope**: Pure logic.
*   **Proposed Changes**:
    *   `effective(system:user:)`: returns the user's value when set, otherwise the system's.
    *   `isPinned(visit:edits:tags:)` and `isPinned(leg:edits:)`: the pinned-row rule from "Timeline builder", used by `Timeline` and the rebuild's day filter.
    *   Field merging between devices is not in v1 (see Future Improvements).

##### 21. `SolaPathKit/Sources/Domain/Providers.swift` (Create)
*   **Type / Scope**: Protocols.
*   **Proposed Changes**:
    *   `ReverseGeocoder`: coordinate → address, city name, region, country code. It throws `.throttled` or `.failed`.
    *   `PlaceNameProvider`: coordinate and radius → name, category, map-item ID.
    *   `RouteProvider`: start and end coordinates → driving distance and route polyline.
    *   `HealthDistanceProvider`: time range and kind → metres or `nil`.
    *   `Clock`, so tests can control time.

##### 21a. `SolaPathKit/Sources/Domain/ServiceProtocols.swift` (Create)
*   **Type / Scope**: Protocols (the wiring rule).
*   **Proposed Changes**: Declares the service protocols from the "Wiring rule" table, all `Sendable`:
    *   **`RecorderRoleProviding`**: `isRecorder: Bool` and `changes: AsyncStream<Bool>`.
    *   **`PipelineTriggering`**: `requestRun(reason: RunReason)`, where `RunReason` is `.locationEvent`, `.userRefresh`, `.appRefreshTask`, `.processingTask` or `.importFinished`.
    *   **`PipelineStage`**: `name`, and `run(budget: Duration) async throws`.
    *   **`ImportControlling`**: start an import from file URLs, `progress: AsyncStream<ImportProgress>`, and the last report.
    *   **`BackupControlling`**: enable, disable(deleteCloudCopy:), upload progress, and the "keep which data" choice when both the phone and iCloud have data.
    *   **`PermissionRequesting`**: the current state of each permission, and `request(_ kind: PermissionKind) async`, where `PermissionKind` is location while-using, location always, motion, health or notifications.
    *   **`StatusProviding`**: recording state and reason, last wake, today's gaps, backup state, queue size.
    *   **`DiagnosticsProviding`**: wake log, MetricKit days, errors, the export, and get/set `TripSamplingPolicy` in Debug and TestFlight builds.
    *   **`FriendPlaceSuggesting`**: the current friend-place candidates, plus confirm and decline actions.

    Value types used by these protocols (`ImportProgress`, `ImportReport`, `PermissionKind`, `RunReason`) are declared in the same file.

#### `Store`

##### 22. `SolaPathKit/Sources/Store/SchemaV1.swift` (Create)
*   **Type / Scope**: SwiftData models.
*   **Proposed Changes**:
    *   Every `@Model` listed under "Store and data model", grouped in a `VersionedSchema` named `SchemaV1`.
    *   Computed, edit and people models carry `id` and `modifiedAt`. Edit models use their target's ID as `id`.
    *   Indexes on `startUTC` for `Visit`, `Leg` and `Gap`; on `externalID`; on `googlePlaceID`; and on `City.key`.

##### 23. `SolaPathKit/Sources/Store/MigrationPlan.swift` (Create)
*   **Type / Scope**: SwiftData migration plan.
*   **Proposed Changes**: A `SchemaMigrationPlan` containing only `SchemaV1`, so later versions can add stages.

##### 24. `SolaPathKit/Sources/Store/StoreContainer.swift` (Create)
*   **Type / Scope**: Container setup.
*   **Proposed Changes**:
    *   Creates the `ModelContainer` in the app's Application Support folder with file protection `completeUntilFirstUserAuthentication`.
    *   CloudKit integration is explicitly turned off (`cloudKitDatabase: .none`).
    *   Exposes a background `ModelActor` used by the pipeline.

##### 25. `SolaPathKit/Sources/Store/StoreWriter.swift` (Create)
*   **Type / Scope**: Write path.
*   **Proposed Changes**:
    *   The only API that inserts, updates or deletes synced models.
    *   It sets `modifiedAt`.
    *   It records each change in an in-memory list that `Sync` drains after the save succeeds.
    *   User actions (rename, relabel, tag, delete, merge, split, confirm friend place) are methods here, so their rules live in one place. Two examples:
        *   Deleting a visit sets `VisitEdit.isDeleted` and doesn't remove the `Visit` row.
        *   `deleteRange(_:)`, which "delete day" also uses, deletes the raw rows in the range and marks every visit and leg in it deleted, in one save.

##### 26. `SolaPathKit/Sources/Store/EffectiveTimeline.swift` (Create)
*   **Type / Scope**: Read layer.
*   **Proposed Changes**:
    *   Returns `TimelineItem` structs: visits and legs for a time range, with every field resolved through `EditMerge.effective`.
    *   Leaves out deleted and merged-away rows.
    *   Places and cities are resolved through their merge chains.
    *   Used by the UI, `Stats`, `Notifications` and `Export`.

##### 27. `SolaPathKit/Sources/Store/Retention.swift` (Create)
*   **Type / Scope**: Maintenance.
*   **Proposed Changes**: Deletes raw rows older than the retention setting (default 365 days) and `WakeLog` rows older than 30 days. Runs once a day in the processing task.

##### 28. `SolaPathKit/Sources/Store/ExportService.swift` (Create)
*   **Type / Scope**: Export.
*   **Proposed Changes**: Writes one JSON file (schema version, every effective record) and one GPX 1.1 file per day (legs as tracks, visits as waypoints) to a temporary folder, and returns the URLs for the share sheet.

#### `Sync`

##### 29. `SolaPathKit/Sources/Sync/SyncController.swift` (Create)
*   **Type / Scope**: `CKSyncEngine` owner and delegate.
*   **Proposed Changes**:
    *   Creates the engine with the saved state from `SyncState`.
    *   Creates the zone `SolaPath` on first start.
    *   `enable()`: checks for an iCloud copy and follows the three-case table in "Sync": upload, download and claim, or ask which data to keep.
    *   `disable(deleteCloudCopy:)`: stops the engine and keeps local data; optionally deletes the zone.
    *   `deleteEverything()`: deletes the zone, then the store.
    *   Handles the engine events:
        *   state update: save the state
        *   account change: pause, never delete local data
        *   zone deleted remotely: turn backup off, keep local data
        *   fetched changes: apply through `StoreWriter` without adding pending changes
        *   sent changes: on conflict, apply the local-wins rule through `ConflictResolver` and send again
    *   When `RecorderRole` reports that another device holds the claim, it discards unsent computed changes and turns backup off.
    *   Publishes progress for Settings.

##### 30. `SolaPathKit/Sources/Sync/RecordMapping.swift` (Create)
*   **Type / Scope**: Model ↔ `CKRecord` conversion.
*   **Proposed Changes**:
    *   One mapping per synced model.
    *   Record type = model name; record name = UUID string.
    *   Paths are stored as data fields.
    *   No `encryptedValues`.
    *   Unknown fields from newer app versions are ignored.

##### 31. `SolaPathKit/Sources/Sync/ConflictResolver.swift` (Create)
*   **Type / Scope**: Pure merge logic.
*   **Proposed Changes**: Applies the v1 rule from "Sync": for every record type, copy the local fields onto the server record, so the local version wins, and return it to send again. v1.1 replaces this with field merging for edit, person and tag records.

##### 32. `SolaPathKit/Sources/Sync/RecorderRole.swift` (Create)
*   **Type / Scope**: Recorder claim.
*   **Proposed Changes**:
    *   Implements `RecorderRoleProviding`.
    *   Reads and writes the singleton `RecorderClaim` record.
    *   `isRecorder` is true when backup is off, or when the claim holds this device's ID. Each change is published on `changes`.
    *   `claim()` is called by `SyncController` when this phone uploads or restores (the three-case table in "Sync"). There is no "display and edit only" path.
    *   The device ID is a UUID created once and kept in the Keychain (this device only), so it survives a reinstall.

#### `Capture`

##### 33. `SolaPathKit/Sources/Capture/LocationCapture.swift` (Create)
*   **Type / Scope**: Location manager owner (iOS only, `#if os(iOS)`).
*   **Proposed Changes**:
    *   Holds a `CLServiceSession` for "Always" authorisation.
    *   Receives a `RecorderRoleProviding` in its initialiser. Starts visit and significant-change monitoring only while `isRecorder` is true. It observes `changes`, and calls `stopMonitoringVisits()` and `stopMonitoringSignificantLocationChanges()` when the role is lost.
    *   Writes events to `Store`, or to `PreUnlockBuffer` when protected data isn't available.
    *   Applies `TripSamplingPolicy` and `ExcludedPlaces`.
    *   After writing each event, publishes it on `events: AsyncStream<CaptureEvent>`. It doesn't import or call `Pipeline`. The app target forwards events to `PipelineTriggering`.
    *   Provides the location and motion parts of `PermissionRequesting`, and publishes authorisation and accuracy state for `StatusProviding`.

##### 34. `SolaPathKit/Sources/Capture/MotionHistoryCopier.swift` (Create)
*   **Type / Scope**: CoreMotion copy.
*   **Proposed Changes**: Queries `CMMotionActivityManager` and `CMPedometer` from the stored watermark up to now, at most 7 days back, and appends `RawMotionActivity` and `RawPedometerInterval` rows. Then it moves the watermark forward.

##### 35. `SolaPathKit/Sources/Capture/TripSamplingPolicy.swift` (Create)
*   **Type / Scope**: Policy.
*   **Proposed Changes**:
    *   The behaviour for each `TripSamplingPolicy` value (the enum is declared in `Domain`), as defined in "Capture".
    *   The default is set from `Docs/Spikes.md`.
    *   Can be changed in Diagnostics during the recorder test, and is hidden from Settings in release builds.

##### 36. `SolaPathKit/Sources/Capture/PreUnlockBuffer.swift` (Create)
*   **Type / Scope**: Fallback storage.
*   **Proposed Changes**:
    *   An append-only file of JSON lines with file protection `none`.
    *   `drain()` moves its lines into `Store` and deletes the file. It is called on `protectedDataDidBecomeAvailable`.
    *   It is also wrapped as a `PipelineStage` named `drainBuffer`. `AppEnvironment` puts it first in the pipeline's stage list, so `Pipeline` never imports `Capture`.

##### 37. `SolaPathKit/Sources/Capture/ExcludedPlaces.swift` (Create)
*   **Type / Scope**: Filter.
*   **Proposed Changes**: Holds the "places where nothing is recorded" (centre and radius). Samples inside them are dropped and the time is marked for a `recordingPaused` gap.

#### `Timeline`

##### 38. `SolaPathKit/Sources/Timeline/TimelineConfig.swift` (Create)
*   **Type / Scope**: Constants.
*   **Proposed Changes**:
    *   `algorithmVersion = 1`.
    *   Visit radius 150 m and minimum stay 10 minutes.
    *   Leg minimum 2 minutes at medium or high confidence.
    *   Flight thresholds 250 km/h and 100 km.
    *   Gap threshold 3 hours.
    *   Identity overlap 50% within 150 m.
    *   Normal window 48 hours.

##### 39. `SolaPathKit/Sources/Timeline/TimelineBuilder.swift` (Create)
*   **Type / Scope**: Pure function.
*   **Proposed Changes**:
    *   `build(input: TimelineInput) -> TimelineOutput`.
    *   The input holds raw samples, motion and visit events for a window, plus the existing visits and legs (with IDs), with each one marked pinned or not.
    *   The output holds visits, legs and gaps to upsert, and IDs to delete. It never deletes or changes a pinned row, except to set an ongoing pinned visit's end time.
    *   The pipeline's timeline stage calls it in two modes:
        *   the normal 48-hour window, extended back to the start of any visit that crosses the window edge
        *   one local day at a time during a rebuild, skipping days with no raw data or with any pinned row
    *   It calls the four helpers below in order, then `IdentityMatcher`.

##### 40. `SolaPathKit/Sources/Timeline/VisitDetector.swift` (Create)
*   **Type / Scope**: Pure logic.
*   **Proposed Changes**:
    *   Turns visit events and stationary clusters into visits.
    *   Treats open visit-event ends as unknown.
    *   When motion data gives a start or end time, uses it instead of the visit-event timestamp.
    *   Never moves, merges across or drops a pinned visit.

##### 41. `SolaPathKit/Sources/Timeline/LegSegmenter.swift` (Create)
*   **Type / Scope**: Pure logic.
*   **Proposed Changes**: Splits the time between visits into legs by motion activity changes, using the thresholds in `TimelineConfig`. Merges consecutive legs that have the same mode. Attaches the sampled points as each leg's path.

##### 42. `SolaPathKit/Sources/Timeline/FlightAndGapRules.swift` (Create)
*   **Type / Scope**: Pure logic.
*   **Proposed Changes**: Applies the flight rule to legs between visits, and creates gaps for periods with no data, after permission loss, or inside excluded places.

##### 43. `SolaPathKit/Sources/Timeline/IdentityMatcher.swift` (Create)
*   **Type / Scope**: Pure logic.
*   **Proposed Changes**:
    *   Pinned rows are passed through unchanged, and they count as occupied time.
    *   For unpinned rows, overlap is the overlapping time divided by the shorter interval, with an open end treated as "now".
        *   Visits reuse an existing ID at 50% or more overlap within 150 m.
        *   Legs reuse an existing ID when they run between the same two visits and overlap by 50% or more.

#### `Enrichment`

##### 44. `SolaPathKit/Sources/Enrichment/PlaceMatcher.swift` (Create)
*   **Type / Scope**: Logic over the store.
*   **Proposed Changes**: Assigns each visit without a place, native or imported, to the nearest place whose radius contains it, or creates a `Place` and a `GeocodeJob`. Imported visits are also grouped by `googlePlaceID`, and their jobs get import priority. This is the only code that creates places and geocode jobs.

##### 45. `SolaPathKit/Sources/Enrichment/JobQueue.swift` (Create)
*   **Type / Scope**: Persistent queue.
*   **Proposed Changes**:
    *   Runs `GeocodeJob` and `DistanceJob` rows in priority order: native first, then imported, newest first.
    *   Each job records attempts, last error and next attempt time.
    *   A job that needs HealthKit waits until protected data is available.
    *   The queue stops when the background task's time runs out and continues on the next run.

##### 46. `SolaPathKit/Sources/Enrichment/RateLimiter.swift` (Create)
*   **Type / Scope**: Shared limiter.
*   **Proposed Changes**: One request per second shared by all MapKit calls. On `.throttled`, backs off exponentially from 2 seconds to at most 10 minutes, and resets after 20 successful requests in a row.

##### 47. `SolaPathKit/Sources/Enrichment/MapKitProviders.swift` (Create)
*   **Type / Scope**: Concrete providers.
*   **Proposed Changes**:
    *   `MapKitGeocoder` wraps `MKReverseGeocodingRequest` and maps `MKError.loadingThrottled` to `.throttled`.
    *   `MapKitPlaceNames` wraps `MKLocalPointsOfInterestRequest` (50 m radius). It is only called when the business-name setting is on.
    *   `MapKitRouter` wraps `MKDirections` with transport type automobile.
    *   Exact address field names are taken from the phase 1 results.

##### 48. `SolaPathKit/Sources/Enrichment/HealthKitDistance.swift` (Create)
*   **Type / Scope**: Concrete provider.
*   **Proposed Changes**:
    *   Requests read access for `distanceWalkingRunning` and `distanceCycling` during onboarding.
    *   Sums the samples in a leg's time range with a statistics query.
    *   Returns `nil` when access is denied or there are no samples. The caller then uses the pedometer fallback.

##### 49. `SolaPathKit/Sources/Enrichment/DistanceCalculator.swift` (Create)
*   **Type / Scope**: Logic.
*   **Proposed Changes**:
    *   Applies the per-mode distance table: the detour splitting rule (1.5 km off route, at most 5 pieces), the always-split rule for legs that start and end at the same place, and the path-length factors.
    *   Sets `distanceMethod`.
    *   Runs again when the user changes a leg's mode.

##### 50. `SolaPathKit/Sources/Enrichment/CityKey.swift` (Create)
*   **Type / Scope**: Pure logic.
*   **Proposed Changes**: Builds the normalised key from country code, region and city: lowercase, accents removed, whitespace collapsed. Falls back to region when the city is missing.

#### `Import`

##### 51. `SolaPathKit/Sources/Import/ImportService.swift` (Create)
*   **Type / Scope**: Orchestration.
*   **Proposed Changes**:
    *   Implements `ImportControlling`. It refuses to start unless the injected `RecorderRoleProviding` says this device is the recorder, because imported rows are computed rows.
    *   Creates or resumes an `ImportJob` (keyed by the file's SHA-256 hash).
    *   Runs format detection, then the matching adapter, while writing visits and legs (with `googlePlaceID`) through `StoreWriter`. It creates no places or geocode jobs; `PlaceMatcher` does that on the next pipeline run.
    *   Skips anything that overlaps native data, saves progress every 500 elements, and builds the report.
    *   When the import finishes, it publishes a completion event on its progress stream. The app target turns that into `requestRun(reason: .importFinished)`.

##### 52. `SolaPathKit/Sources/Import/FormatDetector.swift` (Create)
*   **Type / Scope**: Pure logic.
*   **Proposed Changes**: Reads the first 64 KB and returns `.iosTimeline`, `.androidTimeline`, `.takeoutSemantic`, or `.unsupported`, using the structure rules in the Technical Plan. These are adjusted to phase 1 findings.

##### 53. `SolaPathKit/Sources/Import/JSONArrayScanner.swift` (Create)
*   **Type / Scope**: Streaming reader.
*   **Proposed Changes**:
    *   Walks a memory-mapped file and finds where each element of a given top-level array starts and ends, tracking bracket depth and string escapes.
    *   Hands each element's bytes to `JSONDecoder`.
    *   Can resume from a byte offset.

##### 54. `SolaPathKit/Sources/Import/Adapters.swift` (Create)
*   **Type / Scope**: Format adapters.
*   **Proposed Changes**:
    *   One adapter for each format confirmed in phase 1: `IOSTimelineAdapter`, `AndroidTimelineAdapter`, `TakeoutSemanticAdapter`. Each turns a decoded element into an `ImportedVisit` or `ImportedLeg` with an external ID.
    *   Formats not confirmed in phase 1 are left out of v1.

##### 55. `SolaPathKit/Sources/Import/GoogleModeMapping.swift` (Create)
*   **Type / Scope**: Table.
*   **Proposed Changes**: Maps Google activity type strings to `TransportMode`, for example `WALKING`→walk, `CYCLING`→cycle, `IN_PASSENGER_VEHICLE`→automotive, `IN_BUS`→bus, `IN_TRAIN`→train, `IN_SUBWAY`→subway, `IN_TRAM`→tram, `FLYING`→flight, `IN_FERRY`→ferry. Unknown types map to other.

#### `Stats`

##### 56. `SolaPathKit/Sources/Stats/DailySummaryBuilder.swift` (Create)
*   **Type / Scope**: Pipeline stage.
*   **Proposed Changes**: Rebuilds `DailySummary` for every local day touched by changes since its watermark, reading from `EffectiveTimeline`. Each visit's or leg's own time zone decides which day it belongs to.

##### 57. `SolaPathKit/Sources/Stats/StatsQueries.swift` (Create)
*   **Type / Scope**: Queries.
*   **Proposed Changes**:
    *   Range totals from `DailySummary`.
    *   Counts of distinct places, cities and countries over a range.
    *   Most-visited lists.
    *   Weekly recap numbers (Monday 00:00 local time up to now).

#### `Notifications`

##### 58. `SolaPathKit/Sources/Notifications/NotificationPlanner.swift` (Create)
*   **Type / Scope**: Pure rules.
*   **Proposed Changes**:
    *   Takes visits changed since the last run, the home city, the friend places, the `NotificationLog` and the settings, and returns a list of notifications to send now plus the recap content.
    *   Applies the 10-minute stay rule and the 6-hour wait for a city.
    *   Ignores rows with source = import.
    *   Never repeats a notification already in the log.

##### 59. `SolaPathKit/Sources/Notifications/CityStayCounter.swift` (Create)
*   **Type / Scope**: Pure logic.
*   **Proposed Changes**: Counts earlier city stays for a city. A stay ends after more than 12 hours outside the city, and imported visits are included.

##### 60. `SolaPathKit/Sources/Notifications/FriendPlaceRules.swift` (Create)
*   **Type / Scope**: Pure logic.
*   **Proposed Changes**:
    *   Finds person-and-place pairs tagged on 2 or more different days, at places not marked home or work and not yet asked about, so the in-app prompt can be shown.
    *   Computes "last visit date" and "N visits" for the friend notification.

##### 61. `SolaPathKit/Sources/Notifications/NotificationScheduler.swift` (Create)
*   **Type / Scope**: `UNUserNotificationCenter` adapter.
*   **Proposed Changes**:
    *   Sends immediate notifications and writes them to `NotificationLog`.
    *   Replaces the `weekly-recap` request's content on every run.
    *   Reschedules the recap when the time zone changes.
    *   Does nothing unless the injected `RecorderRoleProviding` reports `isRecorder`.
    *   Provides the notification part of `PermissionRequesting`. `FriendPlaceRules` (item 60) is exposed to the UI through `FriendPlaceSuggesting`.

#### `Pipeline`

##### 62. `SolaPathKit/Sources/Pipeline/PipelineRunner.swift` (Create)
*   **Type / Scope**: Stage runner (actor).
*   **Proposed Changes**:
    *   Implements `PipelineTriggering`.
    *   Receives a list of external `PipelineStage`s in its initialiser and doesn't import `Capture` or `Sync`. The list holds the buffer drain and, from phase 8, the sync hand-off.
    *   Runs one pass at a time: the external drain stage, then its own stages (the timeline stage, place matcher, job queue within the time budget, daily summaries, notification planner, retention once a day), then the external sync hand-off stage.
    *   The timeline stage is an adapter in this module. It loads raw rows, existing rows and their pinned state from `Store`, calls `TimelineBuilder.build`, and writes the output through `StoreWriter`. `Timeline` itself stays pure.
    *   Has a 10-second limit for wakes and a long limit for processing tasks.
    *   Records each run in `WakeLog`.

##### 63. `SolaPathKit/Sources/Pipeline/BackgroundTasks.swift` (Create)
*   **Type / Scope**: `BGTaskScheduler` integration.
*   **Proposed Changes**:
    *   Registers `<prefix>.solapath.refresh` (app refresh, normal pass) and `<prefix>.solapath.processing` (processing task that prefers external power; reprocessing, import, geocode backlog).
    *   Reschedules both at the end of each run.

##### 64. `SolaPathKit/Sources/Pipeline/Diagnostics.swift` (Create)
*   **Type / Scope**: Diagnostics.
*   **Proposed Changes**:
    *   A MetricKit subscriber that stores daily payloads (battery, CPU, location time) as local rows.
    *   Gap and wake statistics for the Status screen.
    *   An export of all diagnostics as one JSON file. It contains no coordinates unless the user turns that on.

#### `SolaKit`

##### 65. `SolaPathKit/Sources/SolaKit/DesignTokens.swift` (Create)
*   **Type / Scope**: Design system placeholder.
*   **Proposed Changes**: Colours, type styles and spacing used by all screens. These are placeholders until the Sola Design Guidelines repo exists, and are replaced from it then.

##### 66. `SolaPathKit/Sources/SolaKit/PermissionExplainerView.swift` (Create)
*   **Type / Scope**: Reusable SwiftUI view.
*   **Proposed Changes**: A screen explaining one permission before the system prompt: icon, why it is needed, what doesn't work without it. Used by onboarding.

##### 67. `SolaPathKit/Sources/SolaKit/ICloudOptInView.swift` (Create)
*   **Type / Scope**: Reusable SwiftUI view.
*   **Proposed Changes**: The opt-in screen for iCloud backup. It explains what is stored, that raw data is not backed up, and what turning backup off does.

##### 68. `SolaPathKit/Sources/SolaKit/Log.swift` (Create)
*   **Type / Scope**: Logging.
*   **Proposed Changes**: `os.Logger` categories per module. Coordinates are logged only at `.debug` level, with the privacy marker `.private`.

#### `SolaPathUI`

##### 69. `SolaPathKit/Sources/SolaPathUI/Onboarding/OnboardingFlow.swift` (Create)
*   **Type / Scope**: SwiftUI.
*   **Proposed Changes**: The CUJ 1 sequence (location "While Using", "Always", precise, Motion, Health, Notifications), with every request made through `PermissionRequesting`. Then an optional prompt to import Google history.

##### 70. `SolaPathKit/Sources/SolaPathUI/Timeline/DayTimelineView.swift` (Create)
*   **Type / Scope**: SwiftUI.
*   **Proposed Changes**:
    *   Day picker.
    *   List of `TimelineItem`s: visits with place, city and time; legs with mode, distance and a "measured how" marker; gaps with reason.
    *   Pull to refresh calls `PipelineTriggering.requestRun(reason: .userRefresh)`.

##### 71. `SolaPathKit/Sources/SolaPathUI/Timeline/DayMapView.swift` (Create)
*   **Type / Scope**: SwiftUI MapKit.
*   **Proposed Changes**: Visit markers; `MapPolyline` per leg through its sampled points. Flights are drawn with a geodesic contour.

##### 72. `SolaPathKit/Sources/SolaPathUI/Detail/VisitDetailView.swift` (Create)
*   **Type / Scope**: SwiftUI.
*   **Proposed Changes**:
    *   Edits: rename place, change times, change place, merge with previous or next visit, split at a time, delete.
    *   Shows tagged people, with add and remove through `ContactPicker`.
    *   "Mark as <name>'s place" toggle.
    *   All edits go through `StoreWriter`.

##### 73. `SolaPathKit/Sources/SolaPathUI/Detail/LegDetailView.swift` (Create)
*   **Type / Scope**: SwiftUI.
*   **Proposed Changes**: A mode picker reachable in two taps (leg row → mode). Shows distance and method, and a delete action.

##### 74. `SolaPathKit/Sources/SolaPathUI/People/ContactPicker.swift` (Create)
*   **Type / Scope**: UIKit wrapper.
*   **Proposed Changes**:
    *   Wraps `CNContactPickerViewController` in SwiftUI.
    *   On selection, creates a `Person` (or finds the existing one through `PersonContactLink`) with a copied display name, and stores the contact identifier locally.
    *   Requests no Contacts permission.

##### 75. `SolaPathKit/Sources/SolaPathUI/People/PeopleView.swift` (Create)
*   **Type / Scope**: SwiftUI.
*   **Proposed Changes**: Lists people with visit counts and last-seen date; rename the stored name; delete a person (marks them deleted, removes their tags).

##### 76. `SolaPathKit/Sources/SolaPathUI/People/FriendPlacePrompt.swift` (Create)
*   **Type / Scope**: SwiftUI.
*   **Proposed Changes**: The in-app "Is this <name>'s place?" card shown on the timeline when `FriendPlaceSuggesting` returns a candidate. Yes confirms the place; no records the answer so the card isn't shown again.

##### 77. `SolaPathKit/Sources/SolaPathUI/Places/PlacesView.swift` (Create)
*   **Type / Scope**: SwiftUI.
*   **Proposed Changes**: Tabs for places, cities and countries, with visit counts. Places can be renamed, merged, and marked home or work. Cities can be merged.

##### 78. `SolaPathKit/Sources/SolaPathUI/Stats/StatsView.swift` (Create)
*   **Type / Scope**: SwiftUI with Swift Charts.
*   **Proposed Changes**: A range picker (week, month, year, all), totals, distance by mode chart, new cities and countries, people seen, most visited places.

##### 79. `SolaPathKit/Sources/SolaPathUI/Stats/WeeklyRecapView.swift` (Create)
*   **Type / Scope**: SwiftUI.
*   **Proposed Changes**: The recap for the current or a past week, opened from the notification. Numbers are computed when the screen opens.

##### 80. `SolaPathKit/Sources/SolaPathUI/Import/ImportView.swift` (Create)
*   **Type / Scope**: SwiftUI.
*   **Proposed Changes**:
    *   Instructions from `ImportInstructions.json`.
    *   A file importer for `.json` files, which hands the URLs to `ImportControlling`.
    *   A progress view driven by `ImportControlling.progress`, and the report.
    *   A note that place names come from Apple and may differ from Google's.

##### 81. `SolaPathKit/Sources/SolaPathUI/Settings/SettingsView.swift` (Create)
*   **Type / Scope**: SwiftUI.
*   **Proposed Changes**: All settings listed under "Screens", including backup on/off through `ICloudOptInView`, upload progress and the "keep which data" choice (all through `BackupControlling`), export, and the delete options with confirmation.

##### 82. `SolaPathKit/Sources/SolaPathUI/Status/StatusView.swift` (Create)
*   **Type / Scope**: SwiftUI.
*   **Proposed Changes**: Recording on or off and why, permission states, last wake, today's gaps, backup state, geocode queue size, and a link to Diagnostics. All of it is read from `StatusProviding`.

##### 83. `SolaPathKit/Sources/SolaPathUI/Status/DiagnosticsView.swift` (Create)
*   **Type / Scope**: SwiftUI.
*   **Proposed Changes**:
    *   Wake log, MetricKit daily battery, job queue errors, sync events, import reports.
    *   A trip sampling policy picker, in debug and TestFlight builds only.
    *   Diagnostics export.
    *   All of it comes through `DiagnosticsProviding`, so the screen never imports `Pipeline` or `Capture`.

#### `PathReplay`

##### 84. `SolaPathKit/Sources/PathReplay/main.swift` (Create)
*   **Type / Scope**: macOS command-line tool.
*   **Proposed Changes**:
    *   `path-replay <trace.json> [--expected <expected.json>]`.
    *   Loads a raw trace (the export format of raw rows from Diagnostics) and runs `TimelineBuilder` and `DistanceCalculator` with fake providers.
    *   Prints the timeline, and with `--expected`, a comparison: missed or extra visits, time errors, mode mismatches, distance error.
    *   Exits with a non-zero code on a regression.

#### Tests

##### 85. `SolaPathKit/Tests/DomainTests/EditMergeTests.swift` (Create)
*   **Type / Scope**: Unit tests.
*   **Proposed Changes**:
    *   The user value wins over the system value.
    *   A visit with a `VisitEdit` (including a deleted one) or a `VisitPerson` tag is pinned. A leg with a `LegEdit` is pinned. Rows with neither are not.
    *   Unknown transport mode strings decode to `.other`.

##### 86. `SolaPathKit/Tests/StoreTests/EffectiveTimelineTests.swift` (Create)
*   **Type / Scope**: Unit tests (in-memory container).
*   **Proposed Changes**:
    *   Deleted and merged-away rows are hidden.
    *   Place and city merge chains resolve.
    *   An edited mode shows in place of the detected mode.
    *   `StoreWriter` records pending changes only for synced models.

##### 87. `SolaPathKit/Tests/SyncTests/ConflictResolverTests.swift` (Create)
*   **Type / Scope**: Unit tests.
*   **Proposed Changes**:
    *   For every record type, a conflict returns the server record with the local fields copied onto it.
    *   Record mapping round-trips every synced model.
    *   An edit record's record name equals its target's ID.

##### 88. `SolaPathKit/Tests/SyncTests/SyncControllerTests.swift` (Create)
*   **Type / Scope**: Unit tests with a fake engine.
*   **Proposed Changes**:
    *   Sign-out and account switch never delete local rows.
    *   `enable()` with no iCloud copy queues every synced row.
    *   `enable()` with an iCloud copy and an empty store downloads everything and claims the role.
    *   `enable()` with both asks once; "keep this phone" deletes the zone before uploading.
    *   `disable(deleteCloudCopy: false)` keeps the zone.
    *   A remote zone deletion turns backup off and keeps local rows.
    *   Losing the claim stops capture, discards unsent computed changes and turns backup off.

##### 89. `SolaPathKit/Tests/TimelineTests/TimelineBuilderTests.swift` (Create)
*   **Type / Scope**: Unit tests with synthetic traces.
*   **Proposed Changes**:
    *   The CUJ 2 day produces 4 visits and 3 legs.
    *   A stationary cluster without a visit event becomes a visit.
    *   An open visit-event end is handled.
    *   The flight rule fires at 250 km/h over 100 km and not at 200 km/h.
    *   A 3-hour data gap becomes a gap.
    *   IDs of unpinned rows are stable across two runs.
    *   A relabelled leg and a tagged visit keep their ID and times when the same window runs again with changed raw data.
    *   A deleted visit is not recreated from the same raw data.
    *   An ongoing pinned visit gets its end time set.
    *   A visit that crosses the 48-hour window edge isn't cut in two.
    *   Rebuild mode skips days with a pinned row and days with no raw data, and it resumes from its watermark.

##### 90. `SolaPathKit/Tests/EnrichmentTests/DistanceAndQueueTests.swift` (Create)
*   **Type / Scope**: Unit tests with fake providers.
*   **Proposed Changes**:
    *   Per-mode distance selection and fallbacks.
    *   Detour splitting and the round-trip split.
    *   The rate limiter backs off on `.throttled` and resets.
    *   The job queue resumes after being stopped.
    *   City keys normalise accents and case.
    *   The place matcher picks the nearest place within its radius.

##### 91. `SolaPathKit/Tests/ImportTests/ImportTests.swift` (Create)
*   **Type / Scope**: Unit tests.
*   **Proposed Changes**:
    *   Format detection for each synthetic fixture, including rejection of unsupported structures.
    *   The scanner handles nested arrays, escaped quotes and resuming from an offset.
    *   Each adapter maps fixture elements to the expected visits and legs.
    *   Re-import creates zero duplicates.
    *   Overlap with native data is skipped.

##### 92. `SolaPathKit/Tests/ImportTests/Fixtures/` (Create)
*   **Type / Scope**: Synthetic test data.
*   **Proposed Changes**: `ios_timeline_small.json`, `android_timeline_small.json`, `takeout_semantic_small.json`, `unsupported.json`. These are hand-written with invented coordinates and shaped like the structures confirmed in phase 1. No real location history.

##### 93. `SolaPathKit/Tests/NotificationsTests/NotificationRulesTests.swift` (Create)
*   **Type / Scope**: Unit tests.
*   **Proposed Changes**:
    *   City stay counting with the 12-hour rule, imports included, and the home city excluded.
    *   "First time" wording when the count is 0.
    *   No notification for imported visits or for stays under 10 minutes.
    *   Each notification fires only once per visit.
    *   The friend place prompt appears after tags on 2 days and not at home or work.
    *   The recap content covers Monday 00:00 to now in the current time zone.

##### 94. `SolaPathKit/Tests/StatsTests/DailySummaryTests.swift` (Create)
*   **Type / Scope**: Unit tests.
*   **Proposed Changes**:
    *   A visit across midnight belongs to the right days in its own time zone.
    *   Totals for a range match the sum of the daily rows.
    *   A user edit to a mode updates the affected day.

##### 95. `Fixtures/Replay/` (Create)
*   **Type / Scope**: Replay test data.
*   **Proposed Changes**: Raw traces and expected timelines for `PathReplay`. Committed traces must be synthetic or have shifted coordinates. Real traces from the recorder test live in `Fixtures/Private/`, which is ignored by git.

### Verification Plan

*   **Compilation/Build**:
    *   `xcodebuild -project SolaPath.xcodeproj -scheme SolaPath -destination 'generic/platform=iOS' build`
    *   `swift build --package-path SolaPathKit` (builds the shared modules and `PathReplay` on macOS)
*   **Unit Tests**:
    *   `swift test --package-path SolaPathKit` for all pure-logic modules.
    *   `xcodebuild test -scheme SolaPath -destination 'platform=iOS Simulator,name=iPhone 17'` for tests that need iOS frameworks.
*   **Dependency boundaries**:
    *   `swift build --package-path SolaPathKit --explicit-target-dependency-import-check error` must pass. It fails if any target imports a module that isn't declared as its dependency.
    *   Xcode can compile such an import when the other module happens to be built first, so this command is the authoritative check. It runs before every TestFlight build.
*   **Static Analysis & Linting**: `xcodebuild analyze`; `swift format lint --recursive SolaPathKit SolaPath` (the formatter that ships with the Xcode toolchain); Swift 6 language mode with strict concurrency checking turned on.
*   **Test Coverage Requirement**: At least 85% line coverage for `Domain`, `Timeline`, `Enrichment` (`DistanceCalculator`, `RateLimiter`, `CityKey`, `PlaceMatcher`), `Import`, `Sync` (`ConflictResolver`, `RecordMapping`), `Notifications` rules and `Stats`. UI code isn't measured.
*   **E2E/Integration**:
    *   `swift run --package-path SolaPathKit path-replay` over every fixture in `Fixtures/Replay/` with no regressions.
    *   The checklist in `Docs/DeviceTests.md` passes on the author's iPhone before each TestFlight build.
    *   CUJs 1–9 walked through on a device.
*   **Success metrics** (checked against the Goals):
    *   **Battery:** at most 3% average over 7 days and no day above 5%, from MetricKit and Settings > Battery.
    *   **Visits:** at least 90% detection and at least 80% timing accuracy against the diary.
    *   **Distance:** walking within 5% of Health; driving within 10% on the ground-truth trips.
    *   **Privacy:** checked with a proxy (for example, Proxyman on the Mac) during one recorded day. With backup off, the only traffic goes to Apple Maps endpoints; with backup on, CloudKit is added.

--------------------------------------------------------------------------------

*Drafted with EGM*
