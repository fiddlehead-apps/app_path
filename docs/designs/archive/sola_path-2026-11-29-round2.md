# Sola Path

*   **Author:** Christoph Schneider
*   **Status:** Proposed (revision 2, after review round 1)
*   **Date:** 2026-11-28

--------------------------------------------------------------------------------

## Overview

Sola Path is an iPhone app that keeps a location diary and replaces Google Maps Timeline.
*   **Recording.** The app records in the background where you stayed (visits) and how you moved between them (legs and trips).
*   **Enrichment.** It names places and cities using Apple Maps services, and detects the transport modes the phone's motion sensors can tell apart.
*   **Editing.** You correct the record, tag people from your Contacts on visits, and import your old Google Timeline history.
*   **Notifications.** It sends three kinds: a Sunday weekly recap, a "new city / been here before" message, and a "visiting a friend" message.

**Where data goes.** Location history is stored on the phone. To name places and measure distances, coordinates are sent to Apple Maps services (see "Network calls"). iCloud backup is opt-in.

**Scope.** Version 1 is iPhone-only and supports one phone at a time. A Mac app that browses and edits the synced data follows in version 1.1. The app is built first for the author and ships on the App Store as part of the author's Sola app suite. All Sola apps follow these rules:
- Data is stored on the device first.
- iCloud is opt-in.
- No third-party services or SDKs.
- They share one visual design language.

The written Sola Design Guidelines don't exist yet; `SolaKit` holds placeholders until they do.

This design was developed from [`concepts_brief.md`](../../concepts_brief.md). It was revised after a five-stage review; the reports are in [`review/round-1/`](../../review/round-1/).

### Terms

| Term | Meaning |
| --- | --- |
| **Visit** | A stay at one place, with a start and (once it is over) an end time. |
| **Leg** | Continuous movement with one transport mode, for example a walk or a drive. |
| **Trip** | All legs between two visits. Walk, train, walk is one trip of three legs. The data model stores legs only; a trip is computed when needed. |
| **Gap** | A period with no usable data, shown with a reason instead of being filled in with guesses. |
| **Place** | A location the user visits, with a centre and a radius. Many visits share one place. |
| **City stay** | An unbroken run of visits in one city. It ends when the user spends more than 12 hours outside that city. |
| **Raw data** | The signals the phone records: location events, motion activity, step counts. Kept on the phone only. |
| **Computed data** | Visits, legs, gaps, places and cities built from raw data. It can be rebuilt. |
| **Edit** | A change the user made, stored separately from computed data. Edits always win. |
| **Pinned row** | A visit or leg that has an edit or a tag. Rebuilding never changes its ID or its times. |
| **Recorder** | The one phone allowed to record and compute. |
| **Significant location change (SLC)** | An iOS service that wakes the app when the phone has moved roughly 500 m or more, based on cell towers and Wi-Fi. |
| **Vehicle** | The label shown for the motion state iOS calls `automotive`: car, bus, train or tram, which the phone can't tell apart. |

## The Problem

Many people want a record of where they have been: trips, cities, countries, how often they saw a friend, how far they walked. The most common tool for this is Google Maps Timeline.

**The privacy cost.** Timeline requires Google location services on the phone and a Google account. Google moved Timeline storage onto the device in 2024–25. But the app that records it is still Google Maps, and the export option is several menus deep, under Settings → Personal content.

**The alternatives each fall short for this author:**
- **Self-hosted tools** (Dawarich, OwnTracks, Overland) need a server.
- **Raw GPS loggers** record tracks but don't produce visits, places or statistics.
- **Arc Timeline** covers much of the same ground on iOS. But it is a closed product whose data model, sync and roadmap the author doesn't control, and it isn't part of the Sola suite.

## Goals

Numbers marked *(starting value)* are tuned during the build phases and recorded in `docs/Spikes.md`.

**Battery**
*   Recording costs an average of **3% of battery per day or less** over any 7-day period on the author's iPhone, and no single day goes above 5%. This is measured from Settings → Battery.
*   This target is an assumption until the recorder test in phase 0 confirms it.

**Visits**
*   At least **90% of stays of 10 minutes or longer** are detected, measured against a hand-kept diary.
*   For at least 80% of detected visits, both the arrival and the departure time are within 10 minutes of the diary.

**Distance**
*   Walking and running legs are within **10%** of the distance measured on a map, for the ground-truth walks.
*   Vehicle legs longer than 2 km are within **10%** of the driven distance measured on a map, for the ground-truth drives.

**Transport modes**
*   Walk, run, cycle, vehicle and likely flight are detected automatically.
*   You can relabel any leg to a specific mode (train, bus, tram, subway, ferry, other) in **two taps or fewer**.
*   A relabel survives all later reprocessing.

**Places and statistics**
*   Every visit is assigned a place.
*   Every place whose geocoding succeeds has a city (or a region, when Apple returns no city) and a country code.
*   Each place is geocoded once, and the result is stored.
*   A statistics screen shows places, cities, countries, distance by mode and people seen. It can be filtered by week, month, year or all time.

**Google import**
*   You can import your Google Timeline export, following instructions inside the app.
*   Importing the same file twice creates no duplicates.
*   Imported visits appear as each batch is imported. Place names fill in afterwards.

**People**
*   You can tag people from your Contacts on any visit, and mark a place as a friend's place.

**Notifications** (each type can be turned off)
*   **Weekly recap:** Sunday at 19:00 local time.
*   **New city / been here before:** sent when the app learns about a stay of at least 10 minutes in a city.
*   **Visiting a friend:** sent when the app learns about a stay of at least 10 minutes at a friend's place.
*   **Timing:** both arrival notifications are best effort. iOS sometimes reports a visit late, occasionally only at departure, so the notification can arrive late too.
*   **Imported history** never triggers a notification.

**Your data**
*   **Export:** all visits, legs, places, cities, people, tags and edits as one JSON file, and all legs as one GPX file. Raw data isn't exported.
*   **Delete:** any visit, place, person, day or date range, or everything. "Everything" includes the iCloud copy.

**Privacy**
*   With backup off, the app connects only to Apple Maps services. With backup on, CloudKit and Apple push notifications are added.
*   The target App Store privacy label is "Data Not Collected".

**Backup**
*   iCloud backup is opt-in and uses Apple's standard iCloud encryption.
*   Restoring on a new iPhone brings back all visits, legs, places, people, tags and edits.

**Ready for version 1.1**
*   The v1 data model keeps the choices that are hard to change after the first CloudKit deploy: record names, edits and tags as separate records, and removal markers.
*   v1.1 adds editing from a second device (the Mac) by adding fields. No existing field is renamed, removed or retyped.

## Non-Goals

*   **Platforms.** No Mac app in v1 (moved to v1.1). No Android, no iPad-specific layout, no Apple Watch app.
*   **Two active devices.** v1 supports one phone at a time. Using two iPhones at once, or editing from a second device, waits for v1.1.
*   **Services and bundled data.**
    *   No Google or other third-party services, SDKs or analytics.
    *   No server run by the author.
    *   No bundled data: no offline map packs, no place database, no country-boundary file.
*   **Detailed routes.** No road-accurate route lines and no continuous GPS tracking. The map shows legs as lines through the few points recorded.
*   **Automatic detection of specific vehicles.** Train, bus, tram and ferry are set by the user.
*   **Contact addresses.** The app never reads postal addresses or any other field beyond the name from contact cards.
*   **Import scope.** Only one Google export format is imported: the one the author's own export uses (see "Google import").
*   **Encryption.** No CloudKit encrypted fields (see Alternative I).
*   **Later features.** These come after v1: photos and notes on visits, splitting a visit, automatic friend-place suggestions, places where nothing is recorded, and city merging.

## Open Questions and Risks

### Open questions

| Question | Decided when | Default until then |
| --- | --- | --- |
| **Bundle ID prefix and CloudKit container name.** Both are permanent once shipped. | Before phase 0 (a prerequisite) | none; the build can't start without it |
| **Which Google export structure the author's file uses.** | Phase 1 | The `semanticSegments` structure described in the community article ([Dawarich](https://dawarich.app/blog/whats-inside-your-google-timeline-export/)) |
| **Whether the battery target holds, and which sampling policy ships.** | Phase 0 | `none` |
| **Which `MKMapItem` address fields hold city, region and country code under a fixed locale.** Developer forum posts report gaps in the `CLPlacemark` replacements. | Phase 1 | — |
| **Business names from MapKit's points-of-interest search.** It's an Apple service, under the same privacy line as the geocoder. | Author to confirm | On, with a Settings switch |
| **Notification counting rules.** City stays count imported visits; the home city is excluded; N includes the current visit. | Author to confirm | As written in "Notifications" |
| **Raw data retention.** Raw data is kept 365 days and not backed up, so a restored phone can't reprocess old history. | Author to confirm | 365 days, not backed up |

### Risks

| Risk | Where it is handled | Status |
| --- | --- | --- |
| The 3% battery target is not met. | Phase 0 gate; sampling policy; second battery check in milestone C | Assumption |
| iOS behaviour after a force-quit (whether visit and SLC events still relaunch the app). | Device test checklist | Assumption |
| App Review rejects the "Always" location justification. | Onboarding explains the purpose before the prompt; the review notes describe the diary feature and the opt-in iCloud backup | Open |
| The app gets no wake for 7 days, so CoreMotion history is lost. | Gap with reason `noData`; Status screen shows the last wake | Accepted |
| MapKit throttles geocoding. | One-request-per-second limiter with backoff; persistent queue | Rate unverified; measured in phase 1 |
| CloudKit throttles the first upload after a large import. | `CKSyncEngine` batching and backoff; progress in Settings | Accepted |
| Coordinates sit unencrypted in the pre-unlock buffer until the first unlock. | Author decision (Alternative T); buffer deleted after drain | Accepted |
| An old phone that records while offline uploads duplicates after a handover. | Known limitation; fencing in v1.1 | Accepted |
| CloudKit schema choices are permanent after the first deploy. | "Rollout" in Non-Functional Requirements | Handled by gate |

## Critical User Journeys (CUJs)

### CUJ 1: First launch and permissions

*   **Given**: The app has just been installed. No permissions are granted.
*   **When**: The user opens the app and follows onboarding.
*   **Then**:
    *   The app explains each permission before iOS asks for it, in this order:
        1. Location "While Using", including iOS's Precise switch
        2. Location "Always"
        3. Motion & Fitness
        4. Health (read walking, running and cycling distance)
        5. Notifications
    *   **Home:** the app asks the user to set Home by picking it on a map or choosing "I'm at home now".
    *   **Contacts:** no Contacts permission is requested. People are picked with the system contact picker.
    *   **Denied permissions:** the app shows what no longer works and offers a link to Settings. Examples:
        *   without Motion, legs show as "Moving"
        *   without Health, walking distance comes from the pedometer
        *   with approximate location, places are blurred
    *   **Status screen:** shows whether recording is active.

### CUJ 2: A normal day is recorded

*   **Given**: All permissions are granted, and the user goes about their day without opening the app: home → walk → café → drive → office → drive → home.
*   **When**: The user opens the timeline that evening.
*   **Then**:
    *   The timeline shows four visits (home, café, office, home) and three legs (Walk, Vehicle, Vehicle).
    *   Each leg shows its distance and how it was measured.
    *   Each visit shows its place name and city.
    *   A period with no data shows as a gap with its reason.

### CUJ 3: Correcting the record

*   **Given**: The phone labelled a commute leg "Vehicle" and named the café after the shop next door.
*   **When**: The user relabels the leg "Train" and renames the place.
*   **Then**:
    *   Both changes are saved as edits.
    *   The leg's distance is recalculated for the new mode.
    *   The leg is now pinned: later reprocessing keeps its mode, ID and times.
    *   Future visits to the same place show the new name.

### CUJ 4: Importing Google Timeline history

*   **Given**: The user has exported their Timeline from Google Maps on their phone and saved the file to the Files app.
*   **When**: The user follows the in-app instructions and picks the file.
*   **Then**:
    *   **If the file has the supported structure:** the app imports visits and legs, showing progress. They appear on the timeline as each batch is saved.
    *   **Place names** fill in over the following minutes to hours, newest first.
    *   **Home and Work:** if the file labels a Home or Work place and none is set yet, the app suggests it.
    *   **Re-importing** the same file adds nothing.
    *   **Notifications:** none fire for imported history.
    *   **Place names** come from Apple and may differ from Google's. The import screen says so.
    *   **If the file has a different structure:** the app rejects it and explains which export it accepts.

### CUJ 5: Marking a friend's place and the friend notification

*   **Given**: The user visited Anna at her flat and tagged Anna on that visit. On the visit's detail screen they turned on "Mark as Anna's place".
*   **When**: A week later the phone records another visit there of at least 10 minutes.
*   **Then**: One notification says "You're at Anna's place again. Last time: 14 Nov. Visit 3 in total." The count includes the current visit. It may arrive late or at departure, as stated in the Goals.

### CUJ 6: Arriving in a city

*   **Given**: Home is set. The user travels to Porto, where they have had two earlier city stays, and no imported place is still waiting to be named.
*   **When**: The app learns about a stay of at least 10 minutes in Porto.
*   **Then**:
    *   One notification says "Welcome back to Porto. You've been here 2 times before."
    *   A first stay in a city says "First time in Porto" instead.
    *   Driving through a city without stopping sends nothing.
    *   Another visit during the same city stay sends nothing.

### CUJ 7: Sunday weekly recap

*   **Given**: The user has recorded at least one visit in the current week (Monday 00:00 to Sunday 23:59, local time).
*   **When**: Sunday 19:00 arrives.
*   **Then**:
    *   One notification summarises the week, for example "14 places · 2 new cities · 82 km, mostly by vehicle · 3 people".
    *   Tapping it opens the recap screen with the full numbers, computed when the screen opens.
    *   A week with no visits sends nothing.

### CUJ 8: Backup and restore to a new iPhone

*   **Given**: The old iPhone has iCloud backup on and has synced.
*   **When**: The user installs Sola Path on a new iPhone that has no Sola Path data, signed in to the same iCloud account, and turns on iCloud backup.
*   **Then**:
    *   All visits, legs, places, people, tags and edits download, and the new phone becomes the recorder.
    *   **If the old phone is still in use:** the next time it's online, it stops recording, turns its backup off, and shows "Recording moved to another iPhone".
    *   **Duplicates:** none appear, as long as the old phone was online when or after the new phone took over.
    *   **Known limitation:** an old phone that keeps recording while offline can upload duplicates when it reconnects. The user deletes them by hand.

### CUJ 9: Export and delete

*   **Given**: The user has months of history.
*   **When**: The user exports their data, then deletes one day.
*   **Then**:
    *   The export produces one JSON file and one GPX file.
    *   The deleted day disappears from the timeline and statistics, and its raw data is deleted from the phone.
    *   If backup is on, the day's records are marked removed in iCloud too.
    *   Reprocessing can't bring the day back, because its raw data is gone.

## Technical Plan (Architecture)

### Decisions this plan is built on

"Author" means the author decided. "Review" means it came from the review of `concepts_brief.md` or from review round 1, and the author accepted it. "Delegated" means the author asked Claude to choose; these still need the author's confirmation.

| Decision | Choice | Decided by |
| --- | --- | --- |
| Platforms | iPhone in v1; the Mac in v1.1, from the same SwiftUI project | Author |
| Minimum OS | iOS 27 / macOS 27 | Author |
| Local storage | SwiftData | Author |
| Sync | The app's own layer on `CKSyncEngine`, in the CloudKit private database. SwiftData's built-in CloudKit sync deletes local data when the user signs out of iCloud, and doesn't let the app control conflicts. | Author |
| Devices | One phone at a time. Backup and restore in v1; editing from a second device in v1.1. | Author |
| CloudKit encryption | Standard fields, no `encryptedValues` | Author |
| Walking, running and cycling distance | HealthKit first, CoreMotion pedometer as fallback | Author |
| People | System contact picker; no Contacts permission | Author |
| Pre-unlock events | Unencrypted buffer file, drained and deleted after the first unlock | Author |
| Rebuild after an algorithm change | Day by day; days with pinned rows are skipped | Author |
| Geocoding | MapKit `MKReverseGeocodingRequest` with a fixed locale for keys. Chosen because `CLGeocoder` is deprecated from iOS 26. | Author (Apple-only); API from review |
| Module boundaries | Separate targets, enforced by the compiler | Author |
| Import scope | One Google export structure, the one the author's file uses | Delegated |
| Notification timing | Best effort; no timer | Delegated |
| Build milestones | A: first build for the author; B: people, notifications, statistics; C: sync; D: App Store | Delegated |
| Vehicle distance | Path length first; Apple routing only if phase 4 shows path length misses the goal | Delegated |
| Statistics | Computed on demand; no stored summaries | Delegated |

### How the pieces fit together

```text
 iPhone only                                     shared code (iPhone now, Mac in v1.1)
┌─────────────────────────────┐
│ Capture                     │  woken by: visit events, significant location
│  location events, optional  │  changes, background refresh, app opened
│  GPS while driving, motion  │
│  and step history copy      │──── CaptureEvent stream ───▶ app target ──▶ Pipeline
└──────────────┬──────────────┘
               │ append only (or pre-unlock buffer)
               ▼
┌─────────────────────────────┐    ┌─────────────────────────────────────────────┐
│ Raw data (SwiftData,        │    │ Pipeline (one pass at a time)               │
│ this phone only, 365 days)  │───▶│  drain buffer → timeline → places →         │
└─────────────────────────────┘    │  job queue (names, cities, distances) →     │
                                   │  notifications → sync hand-off              │
  Google export ──▶ Import ───────▶│  (processing task adds: rebuild, retention) │
                                   └──────────────────┬──────────────────────────┘
                                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│ Store (SwiftData), all writes through StoreWriter                            │
│  computed: Visit, Leg, Gap, Place, City   edits: VisitEdit, LegEdit, PlaceEdit│
│  people: Person, VisitPerson, PlacePerson   local: raw, jobs, logs, state     │
└───────────────┬────────────────────────────────────────┬────────────────────┘
                │ EffectiveTimeline + change stream      │ PendingSyncChange rows
                ▼                                        ▼
         SwiftUI screens                        Sync (CKSyncEngine) ⇄ iCloud
                                                (only when backup is on)
```

**Design rule.** Each stage reads saved data and writes saved data. No stage calls another directly. Each stage records how far it got (a watermark), so it can run again after a crash, a kill or an algorithm change without creating duplicates.

### Code layout

The repo is one Xcode project and one local Swift package, `SolaPathKit`. Each module is its own target, so the compiler enforces which module may depend on which.

| Module | Platform | What it does | May depend on |
| --- | --- | --- | --- |
| `Domain` | shared | Value types, enums, ID helpers, the pinning rule, provider protocols, and the service protocols that let modules reach each other (see "Wiring rule"). Foundation only. | — |
| `Store` | shared | SwiftData models, `StoreWriter`, `EffectiveTimeline`, the change stream, settings, export, retention. | Domain |
| `Sync` | shared | `CKSyncEngine` wrapper and delegate, record mapping, the recorder role. Implements `RecorderRoleProviding` and `BackupControlling`; provides the sync hand-off stage. | Domain, Store |
| `Capture` | iPhone | Location manager, trip sampling, copying motion and step history, the pre-unlock buffer, and the location and motion permission requests. Publishes `CaptureEvent`s; provides the buffer-drain stage. | Domain, Store |
| `Timeline` | shared | Pure functions: raw data and existing rows in; visits, legs and gaps out. | Domain |
| `Enrichment` | shared | Place matching, the job queue, the rate limiter, MapKit and HealthKit providers, and the Health permission request. | Domain, Store |
| `Import` | shared | Reads the Google export and writes visits and legs. Implements `ImportControlling`. | Domain, Store |
| `Stats` | shared | Statistics and recap queries over `EffectiveTimeline`. | Domain, Store |
| `Notifications` | shared rules, iPhone delivery | Notification rules, city stay counting, the scheduler, and the notification permission request. | Domain, Store, Stats |
| `Pipeline` | shared | The stage runner, the timeline stage adapter, background tasks, MetricKit diagnostics. Implements `PipelineTriggering`, `StatusProviding` and `DiagnosticsProviding`. | Domain, Store, Timeline, Enrichment, Stats, Notifications |
| `SolaKit` | shared | Sola design tokens (the only source of colours and type styles), permission explainer view, iCloud opt-in view, logging. | — |
| `SolaPathUI` | shared | SwiftUI screens. | Domain, Store, Stats, SolaKit |
| `TestSupport` | shared | Fakes for every provider and service protocol, a fake clock and a fake sync engine. Used by tests and `PathReplay`. | Domain |
| `PathReplay` | macOS tool | Replays raw traces through the timeline and distance rules. | Domain, Timeline, Enrichment, TestSupport |

**Wiring rule.** No module imports a module that isn't in its "May depend on" column, and only the app target imports `Capture`, `Sync` or `Import`. When a module needs behaviour from a module it can't import:
- it uses a protocol declared in `Domain`
- the providing module implements that protocol
- `AppEnvironment` creates the concrete type and injects it

Events that flow upward travel as an `AsyncStream`, and the app target forwards them.

| Service protocol | Used by | Implemented by |
| --- | --- | --- |
| `RecorderRoleProviding` | Capture, Notifications, Import, SolaPathUI | Sync. Milestones A and B use a stub that always returns `true`. |
| `PipelineTriggering` | SolaPathUI, app target | Pipeline |
| `PipelineStage` | Pipeline | Capture (buffer drain), Sync (hand-off) |
| `ImportControlling` | SolaPathUI | Import |
| `BackupControlling` | SolaPathUI | Sync |
| `PermissionRequesting` | SolaPathUI | `AppEnvironment` combines the requests from Capture, Enrichment and Notifications |
| `StatusProviding`, `DiagnosticsProviding` | SolaPathUI | Pipeline, with capture and sync state injected by `AppEnvironment` |
| `ProtectedDataSignal` | Store, Enrichment, Capture | App target, using `UIApplication`'s protected-data notifications |

Platform-specific code (UIKit, `BGTaskScheduler`, the contact picker, `CLLocationManager`) sits behind `#if os(iOS)` or in the app target. That lets `swift build` and `swift test` run on macOS.

### Capture (iPhone)

**Startup.** iOS relaunches the app in the background for location events. `AppDelegate.application(_:didFinishLaunchingWithOptions:)` runs these steps in order:
1. Create `AppEnvironment`. The store isn't opened yet; see "Before the first unlock".
2. Start `LocationCapture`. It reads `capture-config.json` and holds a `CLServiceSession` asking for "Always" authorisation. If `isRecorder` is true and recording isn't paused, it starts visit monitoring and significant-change monitoring.
3. Register background tasks.
4. Set the `UNUserNotificationCenter` delegate.
5. Call `registerForRemoteNotifications()`.
6. Open the store if it's available, and start sync if backup is on. Otherwise wait for `ProtectedDataSignal`.

**Each wake.** A wake is a visit event, significant change, background refresh or the app opening. Capture's work runs inside `beginBackgroundTask`:
1. Append the event as a `RawVisitEvent` or `RawLocationSample`, including the device's current time zone ID. Open visit ends (`.distantPast`, `.distantFuture`) are stored as empty.
2. Copy motion history: query `CMMotionActivityManager` from the `motionCopiedUntil` watermark (at most 7 days back) and append `RawMotionActivity` rows. When iOS reports several activity flags at once, the type is the first match in this order: automotive, cycling, running, walking, stationary, otherwise unknown.
3. For each new walking or running activity interval, query `CMPedometer` for exactly that interval and append one `RawPedometerInterval` row.
4. Apply the trip sampling policy.
5. Publish a `CaptureEvent`. The app target forwards it to `PipelineTriggering.requestRun(reason: .locationEvent)`.

**Trip sampling policy.** Two candidates. The recorder test measures the battery cost of both, and phase 4 picks the one that ships:
- **`none`:** only the coordinates from visit and significant-change events.
- **`driving`:** standard location updates while motion says automotive, then stop.
  - Starts on a significant-change wake when the latest motion is automotive.
  - Settings: accuracy `kCLLocationAccuracyHundredMeters`, `distanceFilter` 200 m, `activityType` `.automotiveNavigation`, `allowsBackgroundLocationUpdates` true, `pausesLocationUpdatesAutomatically` true.
  - Stops once motion has been non-automotive for 3 minutes, or iOS pauses the updates.
  - Whether updates started from a background wake keep running is checked in phase 0 **(verify)**.

The unused policy is deleted after phase 4.

**Before the first unlock.** After a reboot, iOS can wake the app before the user has unlocked the phone. Files with the default protection class can't be read until then.
- **Detecting it:** at first launch the app writes a small sentinel file with protection `completeUntilFirstUserAuthentication`. If the sentinel can't be read, the phone hasn't been unlocked since boot. (`isProtectedDataAvailable` isn't used for this, because it turns false every time the phone locks.)
- **While it lasts:** Capture appends each event as one JSON line to `prebuffer.jsonl`, which has `.noFileProtection`. Each line carries a UUID that becomes the raw row's `id`.
  - Settings that Capture needs (`isRecorder`, `recordingPaused`, `samplingPolicy`) come from `capture-config.json`, which also has `.noFileProtection` and holds no location data.
  - Pipeline runs do nothing.
- **Draining:** on `ProtectedDataSignal`, or the first wake that can read the sentinel:
  1. rename the buffer to `prebuffer-draining.jsonl`
  2. insert its rows, skipping IDs that already exist
  3. save
  4. delete the file

  A crash at any step leaves either the file or the saved rows, never duplicates.

**Permissions and status.**
- With approximate location, recording continues, and the Status screen warns that places will be blurred.
- Without Motion, legs have mode `unknown` (shown as "Moving").
- When "Always" is revoked or restored, or recording is paused or resumed, Capture appends a `RawStatusEvent`. The timeline builder turns these into gaps.

**Recorder role.** Capture receives a `RecorderRoleProviding`. It starts monitoring only while `isRecorder` is true. When the role is lost, it calls `stopMonitoringVisits()`, `stopMonitoringSignificantLocationChanges()` and `stopUpdatingLocation()`, and appends a `recorderLost` status event.

### Timeline builder

The builder is a pure function in `Timeline`, with the types in "Data contracts". It runs in two modes:
- **Live window:** on each pipeline pass, the last 48 hours, extended back to the start of any visit that crosses the window edge. A long visit is never cut in two.
- **Rebuild:** one local day at a time, after an algorithm version change (see below).

Steps (all numbers are *starting values* in `TimelineConfig`):
1. **Visits.**
   - Visit events give arrival and departure times.
   - Raw points that stay within 150 m of each other for at least 10 minutes, while motion says stationary, also become a visit. Under the `none` policy few such points exist, so most visits come from visit events. Phase 3 measures whether that meets the 90% goal; if not, a motion-based stay detector is added then.
   - When motion data shows the start or end more precisely than a visit event, the motion time is used.
2. **Legs.** The time between two visits is split where motion activity changes (walk, run, cycle, automotive) and the new activity lasts at least 2 minutes with medium or high confidence. Consecutive legs with the same mode are merged. Each leg's path is the sampled points within it, plus the centres of the visits at each end.
3. **Likely flight.** When the straight-line speed between two visits is above 250 km/h and the distance is at least 100 km, the interval becomes one leg with mode `flight`.
4. **Gaps.**
   - `permissionRevoked` and `recordingPaused` gaps come from status events, whatever their length.
   - `locationMissing`: motion data exists but no location data for more than 3 hours outside a visit, for example after a force-quit.
   - `noData`: neither exists for more than 3 hours.
5. **Pinned rows.** A visit or leg is pinned if it has an edit record (including one marked removed) or, for visits, at least one tag.
   - It keeps its ID, start and end, and the builder builds the other rows around it without merging across it, splitting it or deleting it.
   - The one exception: a pinned visit that is still ongoing may get its end time set.
   - A removed pinned row still counts as occupied time, so the same raw data can't recreate it.
6. **Stable IDs for unpinned rows.** "Overlap" is the overlapping time divided by the shorter of the two intervals, with an open end treated as now.
   - A new visit reuses an existing unpinned visit's ID at 50% overlap or more and within 150 m.
   - A new leg reuses an existing unpinned leg's ID if it runs between the same two visits and overlaps by 50% or more.
   - A gap's ID is a name-based UUID (UUIDv5) of its start time and reason.
   - Everything else gets a new ID.
7. **Stamping.** Every output row gets `algorithmVersion`.

**Rebuilding after an algorithm change.** When the stored algorithm version (`PipelineState`) is lower than `TimelineConfig.algorithmVersion`, the processing task rebuilds history one local day at a time, newest first. It skips:
- days with no raw data on this phone: days older than the retention period, restored history, and deleted days
- days that contain a pinned row

The `rebuildOldestFinishedDay` watermark lets the rebuild resume after being stopped. Skipped rows keep their old version number.

### Places, cities and enrichment

**Matching visits to places** (`PlaceMatcher`, a pipeline stage; the only code that creates places):
- Each visit without a place is assigned to the nearest place whose radius (75 m, *starting value*) contains its centre. Places that were removed are skipped, and merged places resolve to the place they were merged into.
- Imported visits with a Google place ID join the place that already has that ID.
- Otherwise a new `Place` is created at the visit's centre, with a `GeocodeJob`.
- A place's centre doesn't move after creation.

**Job queue** (`JobQueue`). Geocoding and distance jobs are saved rows, run in priority order: native before imported, and newest first within each group.
- **Geocoding** goes through one rate limiter: one request per second (*starting value*, measured in phase 1). When MapKit reports `MKError.loadingThrottled`, the delay doubles, from 2 seconds up to 10 minutes. It resets after 20 successes in a row.
- **Failed jobs** retry with the same doubling delay, up to 8 attempts, then become `failedPermanently`. A geocode that returns no address becomes `noResult`, and the place is shown as "Unnamed place".
- **Jobs that need HealthKit** wait until `ProtectedDataSignal` reports data available.
- **Who creates distance jobs:**
  - the timeline stage, for each new leg or leg whose times changed
  - `StoreWriter.relabelLeg`
  - import, for imported legs without a Google distance

**Geocoding a place** (`MapKitGeocoder`):
1. `MKReverseGeocodingRequest` for the place's centre, with `preferredLocale` set to `en_US_POSIX`. From the result the app stores:
   - the street address, as the place's `systemName`
   - the country code
   - the city name and region, which build the city key
2. If no `City` with that key exists, one more request in the device's locale gets the city's display name. That's one request per city, not per place.
3. If business names are on, `MKLocalPointsOfInterestRequest` within 50 m. The closest result replaces `systemName`, and its category and `MKMapItem.Identifier` are stored.

Which `MKMapItem` fields hold city, region and country code is confirmed in phase 1.

**City keys.** A city's key is the country code, region and city name from the fixed-locale result, lowercased with accents removed, for example `pt|porto|porto`. When Apple returns no city, the region stands in for it. Because the locale is fixed, a change of device language doesn't create a second city. City merging isn't in v1.

**Distance per leg** (`DistanceCalculator`). Each leg stores `distanceMeters` and `distanceMethod`. Factors are *starting values* set in phase 4.

| Mode | Method | Fallback |
| --- | --- | --- |
| walk, run | Sum of HealthKit `distanceWalkingRunning` samples in the leg's time range | Pedometer intervals overlapping the leg, counted in proportion to the overlap; then path length |
| cycle | Sum of HealthKit `distanceCycling` samples | Path length × 1.1 |
| automotive (shown as Vehicle) | Path length × 1.2 | — |
| flight | Great-circle distance between the two visits | — |
| train, bus, tram, subway, ferry, other (set by the user) | Path length × 1.1 | Great-circle distance × 1.2 |
| imported | Google's recorded distance | Great-circle distance × 1.2 |

"Path length" is the sum of straight-line distances between the leg's path points. If phase 4 shows that vehicle legs miss the 10% goal under the chosen policy, Apple routing (`MKDirections`) is added for vehicle legs with too few points. It is listed as a conditional file.

**Time zones.**
- Native visits and legs take the time zone ID stored on their first raw event.
- Imported rows use a fixed-offset time zone built from the export's UTC offset. If the export has no offset, they use the device's current time zone.

### Data model

All models are SwiftData `@Model` classes in `Store`, grouped in `SchemaV1`.
- Enums are stored as `String` raw values, with typed accessors. Unknown values read as `.unknown` where the enum has it.
- Coordinates are stored as two `Double`s.
- Every synced model also has two local-only fields that are never sent to CloudKit:
  - `ckSystemFields: Data?`, CloudKit's encoded system fields
  - `syncHash: Data?`, a SHA-256 of the synced fields. `StoreWriter` skips writes that don't change it.

**Enums** (`Domain`):

| Enum | Cases |
| --- | --- |
| `TransportMode` | `walk`, `run`, `cycle`, `automotive` (shown as "Vehicle"), `flight`, `train`, `bus`, `tram`, `subway`, `ferry`, `other`, `unknown` (shown as "Moving") |
| `MotionType` | `stationary`, `walking`, `running`, `cycling`, `automotive`, `unknown` |
| `Confidence` | `low`, `medium`, `high` |
| `DataSource` | `native`, `imported` |
| `GapReason` | `noData`, `locationMissing`, `permissionRevoked`, `recordingPaused` |
| `DistanceMethod` | `health`, `pedometer`, `pathLength`, `greatCircle`, `google`, `none` |
| `PlaceKind` | `home`, `work`, `other` |
| `RawLocationSource` | `visitArrival`, `visitDeparture`, `significantChange`, `gps` |
| `StatusEventKind` | `recordingPaused`, `recordingResumed`, `permissionRevoked`, `permissionRestored`, `recorderLost`, `recorderGained` |
| `JobState` | `pending`, `done`, `noResult`, `failedPermanently` |
| `TripSamplingPolicy` | `none`, `driving` |

**Raw data** (on this phone only, never synced, deleted after 365 days):

| Model | Fields |
| --- | --- |
| `RawLocationSample` | `id: UUID`, `time: Date`, `latitude: Double`, `longitude: Double`, `horizontalAccuracy: Double`, `speed: Double?`, `sourceRaw: String`, `timeZoneID: String` |
| `RawVisitEvent` | `id: UUID`, `arrival: Date?`, `departure: Date?`, `latitude: Double`, `longitude: Double`, `horizontalAccuracy: Double`, `timeZoneID: String`, `receivedAt: Date` |
| `RawMotionActivity` | `id: UUID`, `start: Date`, `typeRaw: String`, `confidenceRaw: String` |
| `RawPedometerInterval` | `id: UUID`, `start: Date`, `end: Date`, `steps: Int`, `distanceMeters: Double?` |
| `RawStatusEvent` | `id: UUID`, `time: Date`, `kindRaw: String` |

**Computed data** (synced, written only by the recorder):

| Model | Fields |
| --- | --- |
| `Visit` | `id: UUID`, `startUTC: Date`, `endUTC: Date?` (empty while ongoing), `timeZoneID: String`, `latitude: Double`, `longitude: Double`, `placeID: UUID?`, `sourceRaw: String`, `algorithmVersion: Int`, `modifiedAt: Date` |
| `Leg` | `id: UUID`, `startUTC: Date`, `endUTC: Date`, `timeZoneID: String`, `fromVisitID: UUID?`, `toVisitID: UUID?`, `modeRaw: String`, `modeConfidenceRaw: String`, `distanceMeters: Double?`, `distanceMethodRaw: String`, `path: Data` (encoded polyline, precision 1e-5, at most 500 points; longer paths are thinned), `sourceRaw: String`, `algorithmVersion: Int`, `modifiedAt: Date` |
| `Gap` | `id: UUID` (UUIDv5 of start and reason), `startUTC: Date`, `endUTC: Date`, `reasonRaw: String`, `algorithmVersion: Int`, `modifiedAt: Date` |
| `Place` | `id: UUID`, `latitude: Double`, `longitude: Double`, `radiusMeters: Double`, `systemName: String?`, `poiCategory: String?`, `mapItemIdentifier: String?`, `cityID: UUID?`, `countryCode: String?`, `googlePlaceID: String?`, `modifiedAt: Date` |
| `City` | `id: UUID`, `key: String`, `displayName: String`, `countryCode: String`, `latitude: Double`, `longitude: Double` (centre of the first place in it), `modifiedAt: Date` |

**Edits** (synced; each edit's `id` equals its target's `id`, so there is never more than one edit per target):

| Model | Fields |
| --- | --- |
| `VisitEdit` | `id: UUID`, `startUTC: Date?`, `endUTC: Date?`, `placeID: UUID?`, `mergedIntoVisitID: UUID?`, `isRemoved: Bool`, `modifiedAt: Date` |
| `LegEdit` | `id: UUID`, `modeRaw: String?`, `isRemoved: Bool`, `modifiedAt: Date` |
| `PlaceEdit` | `id: UUID`, `name: String?`, `kindRaw: String?`, `mergedIntoPlaceID: UUID?`, `isRemoved: Bool`, `modifiedAt: Date` |

**People** (synced):

| Model | Fields |
| --- | --- |
| `Person` | `id: UUID`, `displayName: String`, `isRemoved: Bool`, `modifiedAt: Date` |
| `VisitPerson` | `id: UUID` (UUIDv5 of visit ID and person ID), `visitID: UUID`, `personID: UUID`, `isRemoved: Bool`, `modifiedAt: Date` |
| `PlacePerson` | `id: UUID` (UUIDv5 of place ID and person ID), `placeID: UUID`, `personID: UUID`, `isRemoved: Bool`, `modifiedAt: Date`. A row that isn't removed means "this is the person's place". |
| `PersonContactLink` (this phone only) | `personID: UUID`, `contactIdentifier: String` |

The field is named `isRemoved`, not `isDeleted`, so it doesn't clash with SwiftData's `PersistentModel.isDeleted`.

**Local working data** (never synced):

| Model | Fields |
| --- | --- |
| `GeocodeJob` | `id: UUID`, `placeID: UUID`, `priority: Int` (0 native, 1 imported), `createdAt: Date`, `attempts: Int`, `nextAttemptAt: Date`, `stateRaw: String`, `lastError: String?` |
| `DistanceJob` | `id: UUID`, `legID: UUID`, `needsHealth: Bool`, `createdAt: Date`, `attempts: Int`, `nextAttemptAt: Date`, `stateRaw: String`, `lastError: String?` |
| `ImportJob` | `id: UUID`, `fileName: String`, `fileSize: Int`, `startedAt: Date`, `finishedAt: Date?`, `visitsCreated: Int`, `legsCreated: Int`, `skippedOverlap: Int`, `skippedInvalid: Int`, `result: String?` |
| `NotificationLog` | `id: UUID`, `kindRaw: String`, `subjectKey: String`, `sentAt: Date` |
| `WakeLog` | `id: UUID`, `time: Date`, `reason: String`, `durationMs: Int`, `result: String` (kept 30 days) |
| `MetricDay` | `id: UUID`, `day: Date`, `payload: Data` (MetricKit JSON) |
| `PipelineState` | `key: String` (unique), `dateValue: Date?`, `intValue: Int?`. Keys: `motionCopiedUntil`, `algorithmVersion`, `rebuildOldestFinishedDay`, `lastRetentionRun`. |
| `PendingSyncChange` | `id: UUID`, `recordName: String`, `isDelete: Bool`, `createdAt: Date` |
| `SyncEngineState` | `id: UUID`, `data: Data` (the saved `CKSyncEngine.State.Serialization`; one row) |

**Indexes:** `startUTC` on `Visit`, `Leg`, `Gap` and the raw models; `googlePlaceID` on `Place`; `key` on `City`; `placeID` on `Visit`; `visitID` on `VisitPerson`.

**Removal, merging and deletion** (all through `StoreWriter`):

| Action | Effect |
| --- | --- |
| Remove a visit or leg | Sets `isRemoved` on its edit. The row stays as a pinned, removed row. |
| Merge a visit with the previous or next one | On the surviving visit's edit: start = earlier start, end = later end. Tags on the merged-away visit move to the survivor (new `VisitPerson` rows). The merged-away visit's edit gets `mergedIntoVisitID` and `isRemoved`. |
| Rename a place, or set it as Home or Work | Sets `name` or `kind` on its `PlaceEdit`. Only one place can be Home and one Work; setting a new one clears the old one. |
| Merge a place into another | `mergedIntoPlaceID` on its `PlaceEdit`. Its visits show the target place. New visits match the target. |
| Remove a place | Its `PlaceEdit.isRemoved`, plus `isRemoved` on every visit at that place and on its `PlacePerson` rows. |
| Remove a person | `Person.isRemoved`, plus `isRemoved` on all their `VisitPerson` and `PlacePerson` rows. |
| Delete a day or date range | Deletes the raw rows in the range, and sets `isRemoved` on every visit and leg that starts in it, in one save. |
| Delete everything | Deletes the CloudKit zone (if backup is on), the store, both buffer files, `capture-config.json`, the app's `UserDefaults` and all pending notifications. Keeps only the Keychain device ID, which holds no personal data. |

**Effective values and change stream.**
- Screens, statistics, notifications and export read through `EffectiveTimeline`. It joins each computed row with its edit and returns one value per field: the user's if set, otherwise the system's.
- It leaves out removed and merged-away rows, and resolves place merges.
- After each save, `StoreWriter` publishes `changes: AsyncStream<StoreChange>`, giving the changed time range and model kinds. View models re-query when a change touches what they show.
- Notification text is computed when it's scheduled, so it can be a few hours behind the screens.

**Settings.**
- `AppSettings` reads and writes `UserDefaults` (not synced) under these keys:
  - `backupEnabled`
  - `notify.weeklyRecap`, `notify.newCity`, `notify.friend`
  - `businessNames`
  - `onboardingCompleted`
- Recording pause, the recorder flag and the sampling policy live in `capture-config.json`, so Capture can read them before the first unlock.
- These aren't settings: units come from the device locale, the recap time is fixed at 19:00, and raw retention is fixed at 365 days.

### Sync (opt-in iCloud backup for one phone; the Mac in v1.1)

In v1, sync is a backup for one phone at a time. That phone records, computes and edits, and iCloud holds a copy that can be restored to a new phone.

**Setup.**
- One custom zone, `SolaPath`, in the private database of container `iCloud.<prefix>.solapath`.
- Each synced model is one record type with the same name. The record name is `<Type>.<uuid>`, for example `Visit.2F1C…`, so a record name tells the engine which model to load.
- Field names and types match the model: `UUID` and enums as `String`, `Data` as bytes.
- `ckSystemFields` is used to rebuild each record, so updates carry CloudKit's change tag.

**Tracking changes.**
- When backup is on, `StoreWriter` inserts a `PendingSyncChange` row in the same save as each change to a synced model. A change is therefore never lost to a crash.
- After each save, and at startup, `SyncController` adds the pending rows to the engine's state.
- It deletes them once the engine reports them sent.
- While backup is off, no rows are written.

**Engine events and errors.**

| Event or error | Action |
| --- | --- |
| State update | Save the state to `SyncEngineState`. |
| Account change: signed out | Stop the engine, keep local data, show "Backup paused: not signed in to iCloud". |
| Account change: switched account | Stop the engine and keep local data. If the user turns backup on again, the three cases below apply. |
| Fetched database changes: zone deleted, purged or reset | Turn backup off, keep local data, and say why in Settings. |
| Fetched record changes | Apply through `StoreWriter` with origin `.remote`, which writes no pending changes. Skip any record that has a local pending change, so local wins. Ignore unknown record types. |
| Fetched `RecorderClaim` with another device ID | Recorder role lost (see below). |
| Sent: success | Save the returned system fields; delete the matching `PendingSyncChange`. |
| Sent: `serverRecordChanged` | Copy local fields onto the server's record and send again (local wins). |
| Sent: `zoneNotFound` | Recreate the zone and queue every synced row again. |
| Sent: `unknownItem` | Clear `ckSystemFields` and send as a new record. |
| Sent: `quotaExceeded` | Pause the engine and show "iCloud storage full". Retry when the user opens Settings. |
| Network and rate-limit errors | The engine retries. |

**Turning backup on.**

| iCloud copy | Data on this phone | What happens |
| --- | --- | --- |
| none | any | Upload everything, and take the recorder role. Settings shows progress (rows sent / rows total). |
| exists | none | Download everything, and take the recorder role. |
| exists | exists | Ask once. **"Keep this phone's data"** deletes the iCloud copy, then uploads. **"Keep iCloud's data"** deletes this phone's data, then downloads. The dialog warns in plain words that the other copy will be deleted permanently. There's no merging. |

**Turning backup off.** Stop the engine and keep local data. The user chooses whether to also delete the iCloud copy, which deletes the zone.

**Recorder role.**
- A `RecorderClaim` record with the fixed name `RecorderClaim.current`, stored in the zone, holds `deviceID` and `claimedAt`.
- A phone takes the claim when it uploads or downloads as above.
- The device ID is a UUID created once and stored in the Keychain with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`. It normally survives a reinstall.
- When a phone fetches a claim held by another device, it:
  1. sets `isRecorder = false` in `capture-config.json`, which stops Capture
  2. deletes its `PendingSyncChange` rows for computed records
  3. turns backup off and shows "Recording moved to another iPhone"

  Its local data stays.
- With backup off, the phone is always the recorder.
- **Known limitation:** a phone that keeps recording while offline after another phone took the claim uploads duplicates when it reconnects. Fencing comes in v1.1.

**Restore.** Raw data isn't backed up, so restored history is never rebuilt and keeps its algorithm version.

### Google import

v1 imports **one** export structure: the one in the author's own export, which is checked in phase 1. Until then the design assumes the structure described in the community article (Dawarich, see Additional Resources):
- A top-level object.
- `semanticSegments`: an array of elements. Each has `startTime` and `endTime` (ISO 8601 with UTC offset) and one of these:
  - `visit`, with `topCandidate.placeId` and `topCandidate.placeLocation.latLng` as a `"48.1°, 11.5°"` string
  - `activity`, with `start.latLng`, `end.latLng`, `distanceMeters` and `topCandidate.type`
  - `timelinePath`, which is ignored
- `rawSignals`: skipped without decoding.
- `userLocationProfile.frequentPlaces`, with `placeId`, `placeLocation` and an optional `label` of `HOME` or `WORK`.

If the author's file differs, the adapter is written for that structure instead, and `docs/GoogleExportFormats.md` records it. Other structures are rejected with a message: legacy Takeout "Semantic Location History" folders, `Records.json`, and anything else.

**Steps.**
1. **Instructions:** in the strings catalog. On iPhone: Google Maps → profile picture → Settings → Personal content → Export Timeline data.
2. **Picking the file:** the user picks one `.json` file, which the app copies into its own temporary folder before reading. If the user picks a `.zip`, the app asks them to unzip it in the Files app first.
3. **Reading the file:** the file is memory-mapped. `JSONStreamScanner` walks the top-level object, decodes one `semanticSegments` element at a time, and skips other values (such as `rawSignals`) by tracking brackets. Progress is bytes read over file size.
4. **Mapping:** a visit element becomes a `Visit`, with source `imported`, `googlePlaceID` set and no place. An activity element becomes a `Leg`. Modes come from the table in `GoogleModeMapping` (see the Detailed Implementation Plan). Times use a fixed-offset time zone from the element's offset.
5. **No duplicates:** an imported visit or leg is skipped if it overlaps an existing one, native or imported, by more than 50%. That makes re-importing a no-op, and lets a killed import simply start again.
6. **Places:** import creates no places. `PlaceMatcher` groups imported visits by `googlePlaceID` on the next pipeline pass.
7. **Home and Work:** if `frequentPlaces` labels Home or Work and none is set, the app suggests it.
8. **Rules:** imports run only on the recorder, and never trigger notifications.
9. **Report:** elements read, visits and legs created, rows skipped (overlap, invalid), and places waiting for names.

### Notifications

The planner runs at the end of each pipeline pass on the recorder. It considers native visits that have lasted at least 10 minutes by now. Notifications go out when the app learns about such a visit, which can be late (see the Goals).

**New city / been here before.**
- **Skipped when:**
  - Home isn't set
  - any imported place is still waiting for geocoding (so "first time" can't be wrong)
  - the city is the home city
- **If the city isn't known yet,** the planner retries on later passes for up to 6 hours after the visit started, then drops it.
- **One per city stay,** logged with the key `city|<cityID>|<stay start>`.
- **Text:** "First time in <city>" when there are no earlier city stays (imported ones count), otherwise "Welcome back to <city>. You've been here <n> times before."

**Visiting a friend.**
- **When:** a native visit of at least 10 minutes at a place with a `PlacePerson` row that isn't removed.
- **One per visit,** logged with the key `friend|<visitID>`.
- **Text:** "You're at <name>'s place again. Last time: <date>. Visit <n> in total." N counts all visits to that place, including this one and imported ones.

**Weekly recap.**
- **Week:** Monday 00:00 to Sunday 23:59, local time (ISO 8601 calendar).
- **Scheduling:** after each pass, if the week has at least one visit, the planner replaces the pending request `weekly-recap` with a non-repeating `UNCalendarNotificationTrigger` for Sunday 19:00. If the week has no visits, it removes the request. Date components without a time zone follow the device's time zone **(verify)**.
- **Contents:**
  - distinct places visited
  - new cities (cities whose first-ever stay began this week)
  - total distance
  - the mode with the most distance
  - distinct people tagged

  Tapping the notification opens the recap screen, which computes the numbers when it opens.

**Delivery.** Only the recorder delivers notifications. Each kind can be turned off. The texts use plural rules from the strings catalog.

### Statistics

`StatsQueries` computes everything on demand from `EffectiveTimeline` on a background actor, for the chosen range (week, month, year, all time):
- distinct places, cities and countries
- distance by mode
- visits per place
- people seen
- the recap numbers

There are no stored summaries. If phase 7 measures a screen taking more than 1 second, a cache is added then.

### Screens

The tab bar has four tabs: Timeline, Places, Stats, Settings.

| Screen | Purpose |
| --- | --- |
| Timeline (day) | Visits, legs and gaps for one day, plus a map. Legs are drawn through their path points; flights are drawn as geodesic lines (`MapPolyline` with `contourStyle: .geodesic`). Pulling down requests a pipeline run. |
| Visit detail | Rename the place, change times, change place, merge with the previous or next visit, remove. Tag people (contact picker). "Mark as <name>'s place" for a tagged person. |
| Leg detail | Change mode (leg row → mode, two taps), remove. Shows the distance and how it was measured. |
| Places | Segments for places, cities, countries and people, with visit counts. Places can be renamed, merged, removed, or set as Home or Work. People can be renamed or removed. |
| Stats and Recap | Totals by range; the recap screen. |
| Settings | Pause recording, notification switches, business names, iCloud backup (on/off, progress, the "keep which data" choice), Import, Export, Delete (visit and place deletion live on their own screens; here: a day, a date range, everything), Status, and Diagnostics (Debug and TestFlight builds only). |
| Import | Instructions, file picker, progress, report. |
| Status | Whether recording works and why not, permissions, last wake, today's gaps, backup state, geocode queue size. |
| Diagnostics | Wake log, MetricKit days, job errors, sync events, import reports, sampling policy picker, raw-trace export with coordinates, and the phase 1 geocoder probe. Debug and TestFlight builds only, detected with `AppTransaction`'s environment. |

### Network calls and privacy

This is the complete list of network connections the app makes:

| Service | When |
| --- | --- |
| Apple Maps: map display, reverse geocoding, points-of-interest search | Always (points of interest only when business names are on) |
| Apple Maps routing (`MKDirections`) | Only if phase 4 adds it |
| CloudKit private database | When backup is on |
| Apple Push Notification service (silent pushes for `CKSyncEngine`) | When backup is on |

HealthKit, CoreMotion and MetricKit stay on the device. There is no analytics or crash-reporting service and no server.

**App Store.**
- The target privacy label is "Data Not Collected": data in the user's own iCloud private database isn't collected by the developer **(verify against Apple's current guidance)**.
- `PrivacyInfo.xcprivacy` declares no tracking and the required-reason codes for file timestamps (C617.1) and `UserDefaults` (CA92.1).
- The App Review notes explain why the app needs "Always" location.

**Export.**
- One JSON file with `schemaVersion`, `exportedAt` and arrays of effective visits, legs, places, cities, people, visit tags and place tags.
- One GPX 1.1 file with one track per leg, and visits as waypoints.
- Both are written to a temporary folder for the share sheet and deleted afterwards.

### Testing approach

- **Unit tests** cover `Domain`, `Store`, `Sync` (with a fake engine behind `SyncEngineProtocol`), `Capture` (the buffer and the motion copier, with fakes), `Timeline`, `Enrichment`, `Import` (synthetic fixtures), `Stats`, `Notifications` and `Pipeline`.
- **`PathReplay`** replays raw traces against expected timelines; the formats are in `Fixtures/Replay/README.md`. A run fails when any measure is worse than the baseline stored with the fixture. The measures are visits found, timing error, mode matches and distance error.
- **Fixture data:** only synthetic traces are committed. Real traces from the recorder test stay in `Fixtures/Private/`, which git ignores.
- **Ground truth:** about 30 trips (walks and drives) the author notes during phase 0, with times, modes and distances measured on a map.
- **Device tests:** a manual checklist in `docs/DeviceTests.md`.

## Alternatives Considered

Each rejection states the cost it accepts. Small internal choices are in the table at the end.

### Alternative A: Use an existing app (Arc Timeline, Dawarich, OwnTracks, Overland)

*   **Pros**: No development. Arc Timeline already does on-device visit detection and transport classification on iOS.
*   **Cons**:
    *   Arc is a closed product, so its data model, sync and roadmap aren't the author's to change.
    *   Dawarich and OwnTracks need a server.
    *   None of them is part of the Sola suite.
*   **Reason for Rejection**: Rejected by author: owning the data model and roadmap inside the Sola suite is the point of the project. The accepted cost is building and maintaining an app that partly exists already.

### Alternative B: Android support

*   **Pros**: Reaches the platform where Google Timeline is used most.
*   **Cons**: On Android, location and activity detection that is light on battery depends on Google Play Services. That brings back the dependency the app exists to remove.
*   **Reason for Rejection**: Rejected by author: iPhone only. The accepted cost is losing Android users.

### Alternative C: Offline map packs or a bundled place database

*   **Pros**: Naming places would need no network calls.
*   **Cons**: Worldwide place data takes gigabytes and goes out of date.
*   **Reason for Rejection**: Rejected by author: too much storage. Apple Maps services are an acceptable network call. A bundled country-boundary file falls under the same rule.

### Alternative D: SwiftData's built-in CloudKit sync

*   **Pros**: The least code, with no record mapping.
*   **Cons**:
    *   It deletes the synced store from the phone when iCloud is turned off for the app, the user signs out, or iCloud wrongly reports itself unavailable. Changes not yet uploaded are lost. Apple engineers describe this as intentional ([forum 761189](https://developer.apple.com/forums/thread/761189), [forum 811294](https://developer.apple.com/forums/thread/811294)).
    *   Conflicts can't be controlled by the app ([forum 751480](https://developer.apple.com/forums/thread/751480)).
*   **Reason for Rejection**: Rejected by author: deleting local data contradicts "data is stored on the phone; iCloud is a backup". The accepted cost is writing the sync layer.

### Alternative E: GRDB (SQLite) with the app's own `CKSyncEngine` layer

*   **Pros**: Plain SQL for statistics, and full control over migrations.
*   **Cons**:
    *   A third-party dependency.
    *   More code to observe changes in SwiftUI.
    *   The same amount of sync code.
*   **Reason for Rejection**: Rejected by author: the Sola rule is no third-party dependencies. SwiftData still provides model definitions, migrations and observation for simple screens. The accepted cost is giving up SQL for statistics; this design computes statistics in memory instead.

### Alternative F: SQLiteData (Point-Free), with sync included

*   **Pros**: The sync layer is already written, including per-field "last edit wins" merging.
*   **Cons**:
    *   A third-party dependency.
    *   Its merge model is still changing, with open edge-case issues ([tracking repo](https://github.com/structuredpath/sqlite-data-conflict-resolution)).
*   **Reason for Rejection**: Rejected by author: no third-party dependencies, and the author wants to control sync behaviour. The accepted cost is writing the sync layer.

### Alternative G: Minimum iOS 26

*   **Pros**: Reaches more users. Every API this design uses exists in iOS 26.
*   **Cons**: Two OS versions to build and test against.
*   **Reason for Rejection**: Rejected by author: for a solo v1, one OS version to test matters more than reach. The accepted cost is excluding iPhones not yet on iOS 27.

### Alternative H: CoreMotion pedometer only, for walking and cycling distance

*   **Pros**: No Health permission.
*   **Cons**:
    *   Only 7 days of history.
    *   Misses steps when the phone is left behind but an Apple Watch is worn.
    *   No cycling distance.
*   **Reason for Rejection**: Rejected by author: HealthKit has no 7-day limit and includes Watch data. The accepted cost is one more permission screen and the HealthKit entitlement.

### Alternative I: CloudKit encrypted fields for location data

*   **Pros**: Apple couldn't read coordinates or names stored in iCloud.
*   **Cons**:
    *   If the user's iCloud Keychain is reset, the encrypted backup can't be read.
    *   The choice can't be reversed per field after deploy.
*   **Reason for Rejection**: Rejected by author: standard iCloud encryption is enough. The accepted cost is that Apple could technically read the backup, unless the user has turned on Advanced Data Protection. Switching later needs new fields and a full data copy.

### Alternative J: Full Contacts permission, with a searchable list

*   **Pros**:
    *   Type-ahead search in the tagging screen.
    *   Names stay current.
*   **Cons**: One more permission and the App Review justification for it.
*   **Reason for Rejection**: Rejected by author: the system contact picker needs no permission. The accepted cost is that a name is copied when picked and doesn't change afterwards.

### Alternative L: Continuous GPS during every trip, and road-accurate routes

*   **Pros**: Exact routes and exact distances.
*   **Cons**: Estimated at 10–20% of battery per day, far over the 3% target.
*   **Reason for Rejection**: Rejected in review of `concepts_brief.md`, and the author agreed that visits plus rough lines are enough. The accepted cost is approximate routes. The `driving` policy is a limited form of this, and phase 0 measures its cost.

### Alternative U: Support two active devices in v1

*   **Pros**:
    *   A second iPhone could display and edit.
    *   Handover between phones would have no duplicate risk.
*   **Cons**: It needs per-field merging, fencing, a conflict rule for the claim, a reconcile step, and a way to tell "wipe" from "stop syncing". All of that would be designed before the real second device, the Mac, exists.
*   **Reason for Rejection**: Rejected by author: v1 is a backup for one phone. The accepted cost is possible duplicates from an old phone that stays offline.

### Alternative V: Rebuild all history on every algorithm change

*   **Pros**: Every day with raw data gets the latest logic.
*   **Cons**: Edited days would have to be rebuilt around pinned rows, which is the hardest case for the builder.
*   **Reason for Rejection**: Rejected by author: rebuild day by day and skip days with pinned rows. The accepted cost is that edited days keep the older logic.

### Alternative W: Apply algorithm changes to new data only

*   **Pros**: The simplest option.
*   **Cons**: Past days never improve, which wastes the raw data kept for 365 days.
*   **Reason for Rejection**: Rejected by author, in favour of rebuilding days that have no pinned rows.

### Smaller choices

| Alternative | Decision and accepted cost | By |
| --- | --- | --- |
| K. Read postal addresses from contacts to find friends' homes | Rejected. It would need Contacts permission and send friends' addresses to Apple. Friend places come only from the user marking them. | Author |
| M. Visit events only, with no legs | Rejected. No modes and no distance. | Review |
| N. Lock a whole visit when anything is edited | Replaced by pinned rows. An ongoing pinned visit can still get its end time. | Review |
| O. The Mac reprocesses raw data as a full peer (v1.1) | Rejected. The Mac has no sensors, and two computing devices would conflict. | Review |
| P. Geocode every imported visit separately | Rejected. Each place is geocoded once. | Review |
| Q. A server for the recap, geocoding or sync | Rejected. The author would hold users' location data. | Review |
| R. Location-triggered notifications for friends' places | Deferred. They fire when driving past, and their text is fixed when scheduled. Region monitoring stays a possible improvement if notifications arrive too late. | Review |
| S. A zip library for Takeout archives | Rejected. The Files app can already unzip. | Drafting |
| T. Drop events that arrive before the first unlock | Rejected. An unencrypted buffer that is deleted after draining is accepted. | Author |
| X. iOS "Significant Locations" or Journaling Suggestions | Rejected. Significant Locations has no public API, and Journaling Suggestions returns one picked entry at a time. | Review |
| Y. Hashed phone number or email as the person key | Rejected. It can be reversed by trying common values. People use their own UUIDs. | Review |
| Z. Import every Google export format | Rejected. v1 imports the author's format; the others stay out of scope. | Delegated |
| AA. Apple routing for all vehicle distances | Deferred to the phase 4 result. Path length comes first. | Delegated |
| AB. A timer that fires the arrival notification at the 10-minute mark | Rejected. The arrival event itself is often late, so best-effort timing is accepted. | Delegated |
| AC. Stored daily summaries for statistics | Deferred until a screen is measured to be slow. | Delegated |
| AD. Encrypt the pre-unlock buffer with a public key | Deferred. It would remove the plaintext window, at the cost of key handling. Listed in Future Improvements. | Review |

--------------------------------------------------------------------------------

## Non-Functional Requirements

**Security and privacy**
*   **Main store:** location history lives in a SwiftData store whose folder has protection `completeUntilFirstUserAuthentication`. `ModelConfiguration` has no protection setting **(verify)**, so `StoreContainer` creates the folder, sets `FileAttributeKey.protectionKey` on it, and passes its URL to `ModelConfiguration(url:)`.
*   **Unprotected files:**
    *   `prebuffer.jsonl` holds the events since the last reboot, until the first unlock.
    *   `capture-config.json` holds no location data.
*   **Logging:** coordinates are logged only at debug level, with `.private` privacy.
*   **Exports and diagnostic files** are written to a temporary folder for the share sheet and deleted afterwards.

**Battery**
*   **Target:** an average of 3% or less over any 7 days, and no day above 5% (see Goals).
*   **Wake passes** stop after 10 seconds of wall-clock time. Heavy work (rebuild, import naming backlog, retention) runs in a `BGProcessingTask` with `requiresExternalPower = true`.
*   **Sync** writes only changed rows, because `syncHash` skips unchanged upserts.
*   **Milestone C** includes a second battery check with backup on.

**Storage**
*   **Raw data:** estimated per day as a few hundred location samples, up to a few thousand motion rows, and some tens of pedometer intervals. That's under 1 MB per day, or about 300 MB over 365 days in the worst case. The estimate is checked against real phase 0 data.
*   **Computed and edit data:** for 10 years of history, estimated at under 100 MB locally and in iCloud.

**Rollout and rollback**
*   **CloudKit schema.** Fields and record types can be added after the production deploy. Renaming, removing or retyping them isn't possible. The deploy therefore has to get right:
    *   record type names
    *   the `<Type>.<uuid>` record names
    *   edits and tags as separate records
    *   `isRemoved`
    *   the type of every field

    The production deploy happens only after phase 8's gate passes.
*   **SwiftData schema.** `SchemaV1` is frozen at the first TestFlight build of milestone A. Before that, phase 0 stores are exported and wiped when the schema changes.
*   **Algorithm changes.** Raising `algorithmVersion` starts the day-by-day rebuild in the processing task.

--------------------------------------------------------------------------------

## Additional Resources

*   [`concepts_brief.md`](../../concepts_brief.md): the brainstorm this design came from.
*   [`review/round-1/consolidated_review_report.md`](../../review/round-1/consolidated_review_report.md): review round 1 findings and the decisions taken on them.
*   Apple Developer Forums on SwiftData and Core Data CloudKit sync deleting local data ([forum 761189](https://developer.apple.com/forums/thread/761189), [forum 811294](https://developer.apple.com/forums/thread/811294)), and on SwiftData conflicts ([forum 751480](https://developer.apple.com/forums/thread/751480)).
*   [`MKReverseGeocodingRequest`](https://developer.apple.com/documentation/mapkit/mkreversegeocodingrequest) (local copy: `docs/context/apple_mkreversegeocodingrequest.md`); throttling reported in [forum 795522](https://developer.apple.com/forums/thread/795522).
*   [CKSyncEngine questions and answers](https://christianselig.com/2026/01/cksyncengine/) (community write-up).
*   [What's inside your Google Timeline export](https://dawarich.app/blog/whats-inside-your-google-timeline-export/) (community write-up; local copy in `docs/context/`).

## Future Improvements

*   **Mac app (v1.1).** The same SwiftUI project with Capture left out. It never takes the recorder role, and reads and edits through sync.
*   **Editing from a second device (v1.1).** New fields:
    *   per-field timestamps on edit, person and tag records, with field-by-field merging (removal wins for people and tags)
    *   a claim number on computed records, so a reconnecting old phone can't upload duplicates
    *   an edit-race sync test
*   **Raw data backup.** One compressed record per closed day, so a restored phone can reprocess its history. Adds about 10–50 MB of iCloud storage per year.
*   **Encrypted pre-unlock buffer.** Lines encrypted with a public key whose private key is in the Keychain.
*   **Splitting a visit, automatic friend-place suggestions, places where nothing is recorded, city merging.**
*   **Photos and notes on visits.** New `VisitAttachment` and `VisitNote` records that point at visit IDs.
*   **Suggested modes.** Suggest "train" when the same pair of places was relabelled as train before.
*   **Region monitoring for friend places.** Up to about 20 regions with `CLMonitor`, if notifications arrive too late.
*   **Importing a Sola Path export,** and other Google formats.
*   **A shared Sola package.** `SolaKit` moves to its own repo when a second Sola app needs it.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

The repo starts empty, so every file below is new (Create). Paths are relative to the repo root. `<prefix>` is the bundle ID prefix, which must be chosen before phase 0. Each file entry says what the file does and points to the Technical Plan section that holds its rules. Rules and constants aren't repeated here.

### Milestones and phases

Each phase has a pass/fail gate. A failed gate stops the plan until the design is updated.

| Phase | Content | Gate |
| --- | --- | --- |
| **Prerequisite** | Choose `<prefix>` and the CloudKit container name. | Written into the README. |
| **Milestone A: first build for the author (TestFlight)** | | |
| 0 | Project and package setup; `Domain`; `Store` raw models, `PipelineState`, `WakeLog`, `MetricDay`; `Capture`; `Pipeline` with buffer drain and wake logging; basic `OnboardingFlow`; Status and Diagnostics with raw-trace export. The **recorder test** runs for 14 days on the author's iPhone: 7 days with `none`, 7 with `driving`. The author keeps a visit diary and notes about 30 ground-truth trips. | App records for 14 days without crashing. Daily battery from Settings → Battery is ≤ 3% average with `none`. `driving` cost recorded. Whether `driving` keeps running when started from a background wake is recorded. Results in `docs/Spikes.md`. |
| 1 | Geocoder probe in Diagnostics (50 coordinates from the phase 0 traces); author's Google export checked. | City, region and country code fields identified under `en_US_POSIX`. Throttle rate measured. Business-name results reviewed. Export structure written to `docs/GoogleExportFormats.md`. |
| 2 | Complete `SchemaV1`, `StoreWriter`, `EffectiveTimeline`, settings, export, delete. Phase 0 stores are exported, then wiped. | Store, Domain and export tests pass. |
| 3 | `Timeline` and `PathReplay`, run on the phase 0 traces against the diary. | ≥ 90% of stays of 10 minutes or more found; ≥ 80% of found visits within 10 minutes for both start and end. If not, add a motion-based stay detector and repeat. |
| 4 | `Enrichment`: place matching, job queue, geocoding, distances. | Walking within 10% and vehicle legs over 2 km within 10% on the ground-truth trips. Picks the sampling policy: `none` if it meets the goal, otherwise `driving` if its phase 0 cost fits the budget, otherwise add Apple routing. The unused policy is deleted. |
| 5 | Timeline, detail, editing, places and settings screens. | CUJ 2 and CUJ 3 pass on the device. |
| 6 | `Import` for the confirmed structure. | CUJ 4 passes with the author's file. |
| | **Milestone A TestFlight build.** `SchemaV1` is frozen here. | |
| **Milestone B** | | |
| 7 | People, friend places, `Stats`, `Notifications`. | CUJ 5, 6 and 7 pass. Statistics for "all time" open in under 1 second, or a cache is added. |
| **Milestone C** | | |
| 8 | `Sync` and the recorder role. | CUJ 8 and the `docs/DeviceTests.md` checklist pass. Battery with backup on is ≤ 3% average over 7 days. Then the CloudKit schema is deployed to production. |
| **Milestone D: App Store** | | |
| 9 | Onboarding copy, App Review notes, privacy label, screenshots, store text. | CUJ 1 and CUJ 9 pass. App submitted. |

### Target Files to Create/Modify

#### Project, documentation and configuration

| # | File | What it is |
| --- | --- | --- |
| 1 | `SolaPath.xcodeproj` | Created from Xcode's iOS App template. One target, `SolaPath`, with iOS 27 deployment, Swift 6 language mode and strict concurrency. Capabilities: Background Modes, HealthKit, Push Notifications from phase 0; iCloud (CloudKit) added in phase 8. Links the local package. |
| 2 | `README.md` | Build steps, module map (from "Code layout"), `<prefix>`, how to run `PathReplay` and the tests. |
| 3 | `.gitignore` | Xcode user data, `DerivedData`, `.build`, `Fixtures/Private/`. |
| 4 | `.swift-format` | Formatter configuration: 4-space indent, 120-column lines. |
| 5 | `docs/Spikes.md` | Results and decisions from phases 0, 1, 3 and 4: battery per policy, `driving` background behaviour, geocoder fields and rate, business names, visit accuracy, distance accuracy, the chosen policy. |
| 6 | `docs/GoogleExportFormats.md` | The confirmed export structure, from a redacted sample. |
| 7 | `docs/DeviceTests.md` | Manual checklist with expected results: force-quit, reboot before first unlock, permission downgrade, approximate location, airplane mode abroad, iCloud sign-out, account switch, backup off and on, "keep which data" (both choices), handover with the old phone online, reinstall keeps the device ID, delete everything. |
| 8 | `Fixtures/Replay/README.md` | Formats for raw traces (the Diagnostics raw-trace export: JSON arrays of each raw model) and expected timelines (visits and legs with times, modes, distances, plus a stored baseline). |
| 9 | `Fixtures/Replay/*.json` | Synthetic traces and expected timelines only. |

#### App target `SolaPath/`

| # | File | What it is |
| --- | --- | --- |
| 10 | `SolaPath/SolaPathApp.swift` | App entry. Shows `OnboardingFlow` until `onboardingCompleted`, then the four tabs. Routes a tap on the `weekly-recap` notification to `WeeklyRecapView`. |
| 11 | `SolaPath/AppDelegate.swift` | Runs the startup order in "Capture". Acts as the `UNUserNotificationCenterDelegate` (routing; shows the banner in the foreground) and receives remote notifications for `CKSyncEngine`. |
| 12 | `SolaPath/AppEnvironment.swift` | Creates every concrete type and injects it as its service protocol ("Wiring rule"). Builds the external pipeline stages. Forwards `CaptureEvent`s and import completion to `PipelineTriggering`. Provides `ProtectedDataSignal` from `UIApplication`. Uses the always-recorder stub until milestone C. |
| 13 | `SolaPath/Info.plist` | `NSLocationWhenInUseUsageDescription`, `NSLocationAlwaysAndWhenInUseUsageDescription`, `NSMotionUsageDescription`, `NSHealthShareUsageDescription`; `UIBackgroundModes`: `location`, `fetch`, `processing`, `remote-notification`; `BGTaskSchedulerPermittedIdentifiers`: `<prefix>.solapath.refresh`, `<prefix>.solapath.processing`. |
| 14 | `SolaPath/SolaPath.entitlements` | HealthKit; `aps-environment` (`development` for Debug, `production` for Release); the iCloud container `iCloud.<prefix>.solapath` with CloudKit from phase 8. |
| 15 | `SolaPath/PrivacyInfo.xcprivacy` | No tracking, no collected data types; required-reason codes C617.1 and CA92.1. |
| 16 | `SolaPath/Assets.xcassets` | App icon only. Colours come from `SolaKit`. |
| 17 | `SolaPath.xctestplan` | Runs all package test targets on the iOS Simulator. |

#### Package `SolaPathKit/`

| # | File | What it is |
| --- | --- | --- |
| 18 | `SolaPathKit/Package.swift` | Tools version: the first that defines `.iOS(.v27)` **(verify with Xcode 27)**. Platforms `.iOS(.v27)`, `.macOS(.v27)`. `defaultLocalization: "en"`. Targets and dependencies exactly as in "Code layout". Product `.executable(name: "path-replay", targets: ["PathReplay"])`. Test targets for Domain, Store, Sync, Capture, Timeline, Enrichment, Import, Stats, Notifications, Pipeline. Swift 6 language mode. No external dependencies. |

#### `Domain`

| # | File | What it is |
| --- | --- | --- |
| 19 | `Sources/Domain/Identifiers.swift` | Typed ID wrappers (`VisitID`, `LegID`, `PlaceID`, `CityID`, `PersonID`, `DeviceID`). `UUID.v5(namespace:name:)` using CryptoKit `Insecure.SHA1`, with a fixed namespace UUID. |
| 20 | `Sources/Domain/Enums.swift` | Every enum from "Data model", with display names and `init(raw:)` that falls back to `.unknown` where present. |
| 21 | `Sources/Domain/Values.swift` | `TimeRange`, `Coordinate` (with great-circle distance), the `overlapRatio(_:_:)` function ("Timeline builder", step 6), polyline encoding and decoding. |
| 22 | `Sources/Domain/Pinning.swift` | `effective(system:user:)` and `isPinned(...)`, the rules from "Timeline builder" and "Effective values". |
| 23 | `Sources/Domain/Providers.swift` | `ReverseGeocoder` (`func geocode(_: Coordinate, locale: Locale) async throws(GeocodeError) -> GeocodeResult`, where `GeocodeError` is `.throttled`, `.network` or `.other(String)` and `GeocodeResult` holds an address, city, region, country code, or a `.noResult` flag), `PlaceNameProvider` (`func nearestPOI(_: Coordinate, radius: Double) async throws(GeocodeError) -> POIResult?`), `HealthDistanceProvider` (`func distance(_: TimeRange, kind: HealthDistanceKind) async -> Double?`, where kind is `walkingRunning` or `cycling`; `nil` means no samples), `Clock`. |
| 24 | `Sources/Domain/ServiceProtocols.swift` | The service protocols in "Wiring rule", with their value types (`RunReason`, `ImportProgress`, `ImportReport`, `PermissionKind`, `PermissionState`, `RecordingStatus`, `BackupState`, `BackupChoice`). |

#### `Store`

| # | File | What it is |
| --- | --- | --- |
| 25 | `Sources/Store/SchemaV1.swift` | Every model in "Data model", with fields, indexes and the local-only `ckSystemFields` and `syncHash`. |
| 26 | `Sources/Store/MigrationPlan.swift` | `SchemaMigrationPlan` with `SchemaV1` only. |
| 27 | `Sources/Store/StoreContainer.swift` | Opens the container lazily: protected folder, sentinel file check, retry on `ProtectedDataSignal` ("Before the first unlock", NFR). |
| 28 | `Sources/Store/StoreWriter.swift` | A `ModelActor`, and the only write path. Upserts computed rows (skipping unchanged `syncHash`). Implements every action in the "Removal, merging and deletion" table, plus `relabelLeg` (which creates a `DistanceJob`), `tag`, `untag`, `markFriendPlace`. Writes `PendingSyncChange` rows when backup is on. Applies remote changes with origin `.remote`. Publishes `changes`. |
| 29 | `Sources/Store/EffectiveTimeline.swift` | Read layer. Returns `TimelineItem` values (visit, leg or gap) with effective fields for a time range, and lookups for places, cities and people. |
| 30 | `Sources/Store/AppSettings.swift` | The `UserDefaults` keys and `capture-config.json` from "Settings". |
| 31 | `Sources/Store/Retention.swift` | Deletes raw rows older than 365 days and `WakeLog` rows older than 30 days. Runs once a day in the processing task. |
| 32 | `Sources/Store/ExportService.swift` | The JSON and GPX export from "Network calls and privacy". |

#### `Sync`

| # | File | What it is |
| --- | --- | --- |
| 33 | `Sources/Sync/SyncEngineProtocol.swift` | A protocol over the parts of `CKSyncEngine` the app uses, so tests can use a fake. |
| 34 | `Sources/Sync/SyncController.swift` | Implements `BackupControlling`, the three-case enable, disable, delete everything, and every row of the "Engine events and errors" table. Provides the sync hand-off `PipelineStage`, which adds pending rows to the engine. |
| 35 | `Sources/Sync/RecordMapping.swift` | Model ↔ `CKRecord` for each synced model: `<Type>.<uuid>` names, system fields, field types. Unknown record types and fields are ignored. |
| 36 | `Sources/Sync/RecorderRole.swift` | Implements `RecorderRoleProviding`. Reads and writes `RecorderClaim.current`, handles the Keychain device ID, and runs the role-loss steps from "Recorder role". |

#### `Capture` (iOS only)

| # | File | What it is |
| --- | --- | --- |
| 37 | `Sources/Capture/LocationCapture.swift` | The location manager, `CLServiceSession`, monitoring start and stop by role and pause, wake handling with `beginBackgroundTask`, the `events` stream, and the location part of `PermissionRequesting` ("Capture"). |
| 38 | `Sources/Capture/MotionHistoryCopier.swift` | Copies motion history and per-interval pedometer data from the watermark; maps activity flags; provides the motion permission request. |
| 39 | `Sources/Capture/TripSampler.swift` | The `none` and `driving` behaviour ("Trip sampling policy"). |
| 40 | `Sources/Capture/PreUnlockBuffer.swift` | The buffer file and its drain steps; provides the `drainBuffer` `PipelineStage`. |

#### `Timeline`

| # | File | What it is |
| --- | --- | --- |
| 41 | `Sources/Timeline/TimelineTypes.swift` | `TimelineInput` (window, samples, visit events, motion, status events, existing visits and legs as snapshots with `id`, `range`, `centre`, `fromVisitID`/`toVisitID` for legs, `isPinned`, `isRemoved`) and `TimelineOutput` (visit, leg and gap drafts to upsert; IDs to delete). |
| 42 | `Sources/Timeline/TimelineConfig.swift` | `algorithmVersion` and every starting value in "Timeline builder". The only place these numbers live. |
| 43 | `Sources/Timeline/TimelineBuilder.swift` | `build(_:) -> TimelineOutput`. Runs the four helpers below in order. |
| 44 | `Sources/Timeline/VisitDetector.swift` | Step 1. |
| 45 | `Sources/Timeline/LegSegmenter.swift` | Steps 2–3. |
| 46 | `Sources/Timeline/GapDetector.swift` | Step 4. |
| 47 | `Sources/Timeline/IdentityMatcher.swift` | Steps 5–7. |

#### `Enrichment`

| # | File | What it is |
| --- | --- | --- |
| 48 | `Sources/Enrichment/PlaceMatcher.swift` | "Matching visits to places". |
| 49 | `Sources/Enrichment/JobQueue.swift` | "Job queue": order, retries, terminal states, HealthKit wait, time budget. |
| 50 | `Sources/Enrichment/RateLimiter.swift` | One shared limiter, as specified in "Job queue". Every MapKit call goes through it. |
| 51 | `Sources/Enrichment/MapKitProviders.swift` | `MapKitGeocoder` (`MKReverseGeocodingRequest` with `preferredLocale`; `MKError.loadingThrottled` → `.throttled`) and `MapKitPlaceNames` (`MKLocalPointsOfInterestRequest`, 50 m). Both are guarded by `canImport(MapKit)`. |
| 52 | `Sources/Enrichment/HealthKitDistance.swift` | `HealthDistanceProvider` using an `HKStatisticsQuery` (cumulative sum) per leg, and the Health permission request. HealthKit doesn't reveal whether read access was denied, so "no samples" and "denied" both return `nil`. |
| 53 | `Sources/Enrichment/DistanceCalculator.swift` | "Distance per leg". |
| 54 | `Sources/Enrichment/CityKey.swift` | "City keys". |
| 55 | `Sources/Enrichment/MapKitRouter.swift` | **Conditional:** created only if the phase 4 gate requires routing. |

#### `Import`

| # | File | What it is |
| --- | --- | --- |
| 56 | `Sources/Import/ImportService.swift` | Implements `ImportControlling`; recorder-only; copies the file in; runs the scanner and adapter; applies the overlap rule; writes through `StoreWriter`; publishes progress and completion; builds the report ("Google import"). |
| 57 | `Sources/Import/JSONStreamScanner.swift` | Walks a memory-mapped file by key path (for example `semanticSegments`), returns each element's bytes, and skips other values. It tracks nesting depth and string escapes. |
| 58 | `Sources/Import/TimelineExportAdapter.swift` | Decodes one element of the confirmed structure into an imported visit or leg; parses the degree-sign coordinate strings; reads `frequentPlaces` labels. |
| 59 | `Sources/Import/GoogleModeMapping.swift` | Upper-cased lookup: `WALKING`→walk; `RUNNING`→run; `CYCLING`→cycle; `IN_PASSENGER_VEHICLE`, `IN_VEHICLE`, `IN_ROAD_VEHICLE`, `IN_TAXI`, `MOTORCYCLING`→automotive; `IN_BUS`→bus; `IN_RAIL_VEHICLE`, `IN_TRAIN`→train; `IN_SUBWAY`→subway; `IN_TRAM`→tram; `IN_FERRY`→ferry; `FLYING`→flight; `STILL`, `UNKNOWN_ACTIVITY_TYPE`→unknown; anything else→other. Phase 1 adds any type found in the author's file. |

#### `Stats`

| # | File | What it is |
| --- | --- | --- |
| 60 | `Sources/Stats/StatsQueries.swift` | "Statistics": range totals, distinct counts, most visited, recap numbers. Each visit belongs to the local day (in its own time zone) on which it starts. Each leg's distance belongs to the local day on which it starts. |

#### `Notifications`

| # | File | What it is |
| --- | --- | --- |
| 61 | `Sources/Notifications/NotificationPlanner.swift` | The rules in "Notifications". A pure function from inputs (changed visits, home city, friend places, the log, settings, whether import naming is pending, now) to notifications to send plus the recap request. |
| 62 | `Sources/Notifications/CityStayCounter.swift` | City stays and earlier-stay counts. |
| 63 | `Sources/Notifications/NotificationScheduler.swift` | `UNUserNotificationCenter` adapter. Delivery is recorder-only. Replaces or removes `weekly-recap`. Writes `NotificationLog`. Handles the notification permission request. |
| 64 | `Sources/Notifications/Resources/Localizable.xcstrings` | Notification texts with plural rules. |

#### `Pipeline`

| # | File | What it is |
| --- | --- | --- |
| 65 | `Sources/Pipeline/PipelineRunner.swift` | An actor implementing `PipelineTriggering`. One pass at a time; a trigger during a pass causes one follow-up pass. Wake passes have a 10-second wall-clock budget. Processing passes add rebuild and retention, and run until cancelled. Stages run in the order in the diagram. Each pass is logged to `WakeLog`. |
| 66 | `Sources/Pipeline/TimelineStage.swift` | Loads the live window or a rebuild day from `Store` with pinned state, calls `TimelineBuilder`, writes through `StoreWriter`, creates `DistanceJob`s for new or changed legs, advances the rebuild watermark. |
| 67 | `Sources/Pipeline/BackgroundTasks.swift` | iOS only. `BGAppRefreshTaskRequest` (earliest begin in 1 hour) runs a wake pass. `BGProcessingTaskRequest` (`requiresExternalPower = true`, `requiresNetworkConnectivity = false`, earliest begin in 15 minutes) runs a processing pass. The expiration handler cancels the pass, and `setTaskCompleted(success:)` reports whether it finished. Both are rescheduled at the end of each pass. |
| 68 | `Sources/Pipeline/Diagnostics.swift` | MetricKit subscriber (stores `MetricDay`). Implements `StatusProviding` and `DiagnosticsProviding`, including the raw-trace export (Debug and TestFlight only) and the geocoder probe. |

#### `SolaKit`

| # | File | What it is |
| --- | --- | --- |
| 69 | `Sources/SolaKit/DesignTokens.swift` | Colours, type styles and spacing. Placeholders until the Sola Design Guidelines exist. |
| 70 | `Sources/SolaKit/PermissionExplainerView.swift` | One screen per permission: why it's needed, what doesn't work without it. |
| 71 | `Sources/SolaKit/ICloudOptInView.swift` | Explains what the backup stores, that raw data isn't backed up, and what turning it off does. |
| 72 | `Sources/SolaKit/Log.swift` | `os.Logger` categories per module. |

#### `SolaPathUI`

| # | File | What it is |
| --- | --- | --- |
| 73 | `Sources/SolaPathUI/Onboarding/OnboardingFlow.swift` | CUJ 1 through `PermissionRequesting`, then setting Home, then an optional Google import. The phase 0 version has the permission steps only. |
| 74 | `Sources/SolaPathUI/Timeline/DayTimelineView.swift` | Day list of `TimelineItem`s. Pulling down calls `requestRun(reason: .userRefresh)`. Re-queries on `StoreChange`. |
| 75 | `Sources/SolaPathUI/Timeline/DayMapView.swift` | Map with visit markers and leg lines ("Screens"). |
| 76 | `Sources/SolaPathUI/Detail/VisitDetailView.swift` | Visit actions from "Screens", through `StoreWriter`. |
| 77 | `Sources/SolaPathUI/Detail/LegDetailView.swift` | Mode picker and remove. |
| 78 | `Sources/SolaPathUI/People/ContactPicker.swift` | iOS only. Presents `CNContactPickerViewController` from a host view controller. Creates or reuses a `Person` with the name formatted by `CNContactFormatter`, and stores the `PersonContactLink`. If a person with the same name exists but has no link on this phone (after a restore), it offers to reuse them. |
| 79 | `Sources/SolaPathUI/Places/PlacesView.swift` | Places, cities, countries and people segments, with their actions. |
| 80 | `Sources/SolaPathUI/Stats/StatsView.swift` | Range picker, totals, distance-by-mode chart (Swift Charts), most visited. |
| 81 | `Sources/SolaPathUI/Stats/WeeklyRecapView.swift` | The recap for a given week. |
| 82 | `Sources/SolaPathUI/Import/ImportView.swift` | Instructions, file importer (`.json`), progress and report through `ImportControlling`. |
| 83 | `Sources/SolaPathUI/Settings/SettingsView.swift` | The Settings items in "Screens", with backup through `BackupControlling` and `ICloudOptInView`. |
| 84 | `Sources/SolaPathUI/Status/StatusView.swift` | Reads `StatusProviding`. |
| 85 | `Sources/SolaPathUI/Status/DiagnosticsView.swift` | Reads `DiagnosticsProviding`; Debug and TestFlight builds only. |
| 86 | `Sources/SolaPathUI/Resources/Localizable.xcstrings` | All UI text, including the import instructions. |

#### `TestSupport` and `PathReplay`

| # | File | What it is |
| --- | --- | --- |
| 87 | `Sources/TestSupport/Fakes.swift` | Fakes for every provider and service protocol, a fake `SyncEngineProtocol`, and a controllable `Clock`. |
| 88 | `Sources/PathReplay/main.swift` | `path-replay <trace.json> --expected <expected.json>` or `path-replay --all Fixtures/Replay`. Runs `TimelineBuilder` and `DistanceCalculator` with fakes, prints the measures, and exits non-zero when any measure is worse than the stored baseline. |

#### Tests

| # | File | What it covers |
| --- | --- | --- |
| 89 | `Tests/DomainTests/DomainTests.swift` | Overlap ratio; UUIDv5 is stable; pinning; effective values; unknown enum values; polyline round-trip. |
| 90 | `Tests/StoreTests/StoreWriterTests.swift` | Every action in the removal and merge table; `syncHash` skips unchanged writes; pending rows are written only when backup is on; remote writes add no pending rows; `relabelLeg` creates a `DistanceJob`. |
| 91 | `Tests/StoreTests/EffectiveTimelineTests.swift` | Removed and merged rows are hidden; place merges resolve; edited modes show; gaps are included. |
| 92 | `Tests/StoreTests/ExportRetentionTests.swift` | JSON contains every record kind; GPX validates as GPX 1.1; retention deletes only old rows; delete everything clears all listed items. |
| 93 | `Tests/SyncTests/SyncControllerTests.swift` | The three enable cases; disable keeps or deletes the zone; every row of the events-and-errors table; role loss. |
| 94 | `Tests/SyncTests/RecordMappingTests.swift` | Round-trip of every synced model; system fields are kept; unknown fields and types are ignored. |
| 95 | `Tests/CaptureTests/CaptureTests.swift` | Buffer drain is idempotent after a crash at each step; motion copier watermark and 7-day cap; per-interval pedometer queries; monitoring stops on role loss (with fakes). |
| 96 | `Tests/TimelineTests/TimelineBuilderTests.swift` | The CUJ 2 day gives 4 visits and 3 legs; cluster visit; open visit-event ends; flight at 251 km/h over 100 km, but not at exactly 250 km/h; gaps at 3 h 1 min but not at exactly 3 h; `locationMissing` and status-event gaps. |
| 97 | `Tests/TimelineTests/IdentityTests.swift` | Unpinned IDs are stable; a pinned leg and a tagged visit keep their ID and times when raw data changes; a removed visit isn't recreated; an ongoing pinned visit gets its end; the window doesn't cut a long visit; leg and gap identity; rebuild mode skips the right days and resumes. |
| 98 | `Tests/EnrichmentTests/EnrichmentTests.swift` | Distance per mode and fallbacks; pedometer overlap proportion; rate limiter backoff and reset; job retries and terminal states; HealthKit wait; city keys with the region fallback; place matching (nearest, radius, removed and merged places, Google place ID). |
| 99 | `Tests/ImportTests/ImportTests.swift` | Scanner: nested values, escapes, skipped keys. Adapter: maps fixture elements. Mode mapping for every listed type. Overlap rule (re-import adds nothing). Unsupported files rejected with the right message. |
| 100 | `Tests/ImportTests/Fixtures/` | `segments_small.json` (hand-written, invented coordinates) and `records_unsupported.json`. |
| 101 | `Tests/NotificationsTests/NotificationTests.swift` | City stays with the 12-hour rule; earlier-stay count including imports; one notification per city stay; skipped while Home is unset or import naming is pending; home city skipped; 6-hour retry then drop; friend count includes the current visit; recap request replaced or removed; no notifications for imported visits. |
| 102 | `Tests/StatsTests/StatsTests.swift` | Day assignment by start time and time zone; range totals; distinct counts; recap numbers. |
| 103 | `Tests/PipelineTests/PipelineTests.swift` | Stage order; a trigger during a pass causes exactly one follow-up pass; wake budget; processing pass adds rebuild and retention; cancellation. |

### Verification Plan

*   **Compilation/Build**:
    *   `xcodebuild -project SolaPath.xcodeproj -scheme SolaPath -destination 'generic/platform=iOS' build`
    *   `swift build --package-path SolaPathKit` (shared modules and `PathReplay` on macOS)
*   **Dependency boundaries**: `swift build --package-path SolaPathKit --explicit-target-dependency-import-check error` must pass. It fails when a target imports a module it doesn't declare. Xcode may compile such an import silently, so this command is the authoritative check. It runs before every TestFlight build.
*   **Unit Tests**:
    *   `swift test --package-path SolaPathKit --enable-code-coverage` for the shared modules on macOS.
    *   `xcodebuild test -project SolaPath.xcodeproj -scheme SolaPath -testPlan SolaPath -destination 'platform=iOS Simulator,OS=27.0,name=<an installed iPhone simulator>'` for everything, including iOS-only code.
*   **Static Analysis & Linting**:
    *   `xcodebuild analyze -project SolaPath.xcodeproj -scheme SolaPath -destination 'generic/platform=iOS'`
    *   `swift format lint --recursive --configuration .swift-format SolaPathKit SolaPath`
*   **Test Coverage Requirement**:
    *   At least 85% line coverage for `Domain`, `Timeline`, `Import`, `Stats`, `Notifications` (`NotificationPlanner`, `CityStayCounter`), `Enrichment` (`DistanceCalculator`, `RateLimiter`, `CityKey`, `PlaceMatcher`, `JobQueue`), `Sync` (`RecordMapping`, `SyncController`) and `StoreWriter`.
    *   Measured with `xcrun llvm-cov report` on the coverage data from `swift test`, filtered to those files.
*   **E2E/Integration**:
    *   `swift run --package-path SolaPathKit path-replay --all Fixtures/Replay` with no regressions.
    *   The `docs/DeviceTests.md` checklist passes on the author's iPhone before each TestFlight build.
    *   The CUJs pass on the device at the phase gates listed above.
*   **Success metrics** (as stated in Goals):
    *   **Battery:** ≤ 3% average over any 7 days and no day above 5%, from Settings → Battery logged daily. MetricKit location and CPU figures serve as supporting data.
    *   **Visits:** ≥ 90% of stays of 10 minutes or more detected, and ≥ 80% of detected visits within 10 minutes at both ends, against the diary.
    *   **Distance:** walking legs and vehicle legs over 2 km each within 10% of map-measured distance, on the ground-truth trips. The pedometer fallback is checked once with Health access turned off.
    *   **Privacy:** during one recorded day that includes one import and one export, a proxy on the Mac shows no connection from the app to hosts outside Apple Maps (and CloudKit and Apple push when backup is on). System daemon traffic can't be attributed to the app, so the check covers the app process only.

--------------------------------------------------------------------------------

*Drafted with EGM*
