# Sola Path

*   **Author:** Christoph Schneider
*   **Status:** Accepted for v1 build (revision 3, after review round 2; implementation notes added 2026-12-07)
*   **Date:** 2026-12-06

--------------------------------------------------------------------------------

## Overview

Sola Path is an iPhone app that keeps a location diary and replaces Google Maps Timeline.
*   **Recording.** The app records in the background where you stayed (visits) and how you moved between them (legs and trips).
*   **Enrichment.** It names places and cities using Apple Maps services, and detects the transport modes the phone's motion sensors can tell apart.
*   **Editing.** You correct the record, tag people from your Contacts on visits, and import your old Google Timeline history.
*   **Notifications.** It sends three kinds: a Sunday weekly recap, a "new city / been here before" message, and a "visiting a friend" message.

**Where data goes.** Location history is stored on the phone. To name places and measure distances, coordinates are sent to Apple Maps services (see "Network calls"). Version 1 has no iCloud sync of its own: the phone's normal device backup (iCloud Backup or a Mac backup) includes the app's data. The opt-in CloudKit backup that the Sola Design Guidelines ask for arrives in version 1.1, together with the Mac app.

**Scope.** Version 1 is iPhone-only and supports one phone at a time. Opt-in CloudKit backup and a Mac app that browses and edits the synced data follow in version 1.1. The app is built first for the author and ships on the App Store as part of the author's Sola app suite. All Sola apps follow these rules:
- Data is stored on the device first.
- iCloud is opt-in.
- No third-party services or SDKs.
- They share one visual design language.

The written Sola Design Guidelines don't exist yet. Shared decisions live in `../sola-common/` next to the other Sola apps, and `SolaKit` holds the visual placeholders until the guidelines exist.

This design was developed from [`concepts_brief.md`](../../concepts_brief.md). It was revised after two five-stage reviews; the reports are in [`review/round-1/`](../../review/round-1/) and [`review/round-2/`](../../review/round-2/). Revision 3 applies the author's answers to the round-2 decisions (A1–A6) and the three round-2 Blockers.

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
| **Raw coverage start** | The time of the first raw event this phone recorded. The timeline builder never rebuilds anything before it. |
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
*   Recording costs an average of **3% of a full charge per day or less** over any 7-day period on the author's iPhone, and no single day goes above 5%.
*   **How it's measured** (author decision A6): Settings → Battery shows each app's *share* of the battery used that day. The daily cost is that share multiplied by the day's total drain in percentage points. Example: the app has 6% of usage on a day the battery fell by 60 points, so it cost 3.6% of a full charge. Charging during the day is counted by adding up the drops in the battery chart.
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
*   **No delete in v1** (author decision A4). The record is corrected by merging, retiming, relabelling and untagging. A wrong visit can only be merged into a neighbour. Deleting the app deletes all its data.

**Privacy**
*   The app connects only to Apple Maps services.
*   The target App Store privacy label is "Data Not Collected".

**Backup**
*   v1 relies on the phone's device backup. The store lives in Application Support and is not excluded from backup, so restoring a device backup brings back everything, including raw data.
*   Opt-in CloudKit backup comes in v1.1 (author decision A1).

**Ready for version 1.1**
*   Edits and tags are separate records with stable IDs, so v1.1 can map them to CloudKit records without a data migration of their meaning.
*   v1.1 adds the sync-only fields (`ckSystemFields`, `syncHash`) and the pending-change table through a SwiftData migration.

## Non-Goals

*   **Platforms.** No Mac app in v1 (moved to v1.1). No Android, no iPad-specific layout, no Apple Watch app.
*   **iCloud sync.** No CloudKit backup and no second device in v1. Both come in v1.1.
*   **Deleting history.** No delete actions in v1 (see Goals).
*   **Services and bundled data.**
    *   No Google or other third-party services, SDKs or analytics.
    *   No server run by the author.
    *   No bundled data: no offline map packs, no place database, no country-boundary file.
*   **Detailed routes.** No road-accurate route lines and no continuous GPS tracking. The map shows legs as lines through the few points recorded.
*   **Automatic detection of specific vehicles.** Train, bus, tram and ferry are set by the user.
*   **Contact addresses.** The app never reads postal addresses or any other field beyond the name from contact cards.
*   **Import scope.** Only one Google export format is imported: the one the author's own export uses (see "Google import").
*   **Later features.** These come after v1: photos and notes on visits, splitting a visit, automatic friend-place suggestions, places where nothing is recorded, and city merging.

## Open Questions and Risks

### Open questions

| Question | Decided when | Default until then |
| --- | --- | --- |
| **Which Google export structure the author's file uses.** | Phase 1 | The `semanticSegments` structure described in the community article ([Dawarich](https://dawarich.app/blog/whats-inside-your-google-timeline-export/)) |
| **Whether the battery target holds, and which sampling policy ships.** | Phase 0 | `none` |
| **Whether `cityWithContext` gives stable city keys across a country.** The iOS 26 `MKAddressRepresentations` has `cityName`, `cityWithContext`, `regionName` (the country name) and `region` (the country as `Locale.Region`), but no state or province field. | Phase 1 geocoder probe | Key = country code + `cityWithContext(.short)` |
| **Business names from MapKit's points-of-interest search.** It's an Apple service, under the same privacy line as the geocoder. | Author to confirm | On, with a Settings switch |
| **Notification counting rules.** City stays count imported visits; the home city is excluded; N includes the current visit. | Author to confirm | As written in "Notifications" |
| **Raw data retention.** Raw data is kept 365 days. | Author to confirm | 365 days |

Decided in revision 3: the bundle ID is `eu.fiddlehead.sola.path`, from the suite's `BUNDLE_ID_PREFIX = eu.fiddlehead.sola` (author decision A5, adjusted to the suite convention on 2026-12-06).

### Risks

| Risk | Where it is handled | Status |
| --- | --- | --- |
| The 3% battery target is not met. | Phase 0 gate; sampling policy | Assumption |
| iOS behaviour after a force-quit (whether visit and SLC events still relaunch the app). | Device test checklist | Assumption |
| App Review rejects the "Always" location justification. | Onboarding explains the purpose before the prompt; the review notes describe the diary feature | Open |
| The app gets no wake for 7 days, so CoreMotion history is lost. | Gap with reason `noData`; Status screen shows the last wake | Accepted |
| MapKit throttles geocoding. | One-request-per-second limiter with backoff; persistent queue; network and throttle errors don't use up attempts | Rate unverified; measured in phase 1 |
| Coordinates sit unencrypted in the pre-unlock buffer until the first unlock. | Author decision (Alternative T); buffer deleted after drain | Accepted |
| No delete in v1: a visit the phone invented can only be merged away. | Author decision A4 | Accepted |
| Device backup is all-or-nothing and many people turn it off. | CloudKit backup in v1.1; JSON export meanwhile | Accepted for v1 |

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

### CUJ 8: Restore to a new iPhone from a device backup

*   **Given**: The old iPhone is backed up with iCloud Backup or to a Mac.
*   **When**: The user sets up a new iPhone from that backup and opens Sola Path.
*   **Then**:
    *   All visits, legs, places, people, tags, edits and raw data are there.
    *   iOS may ask for location permission again. The Status screen says so if recording isn't active **(verify on device)**.
    *   The backup restores `rawCoverageStart` with the store, so the builder keeps working on the restored raw data exactly as on the old phone, and never reaches before it.

### CUJ 9: Export

*   **Given**: The user has months of history.
*   **When**: The user exports their data.
*   **Then**: The export produces one JSON file and one GPX file, shared through the share sheet.

## Technical Plan (Architecture)

### Decisions this plan is built on

"Author" means the author decided. "Review" means it came from a review and the author accepted it. The five decisions marked "Delegated" in revision 2 were confirmed by the author on 2026-12-06 (A2).

| Decision | Choice | Decided by |
| --- | --- | --- |
| Platforms | iPhone in v1; the Mac in v1.1, from the same SwiftUI project | Author |
| Minimum OS | iOS 27 / macOS 27 | Author |
| Bundle ID | `eu.fiddlehead.sola.path`, team and prefix from the suite's `Config.xcconfig` pattern | Author (A5) |
| Local storage | SwiftData | Author |
| Backup and sync | None of its own in v1; device backup covers it. The app's own `CKSyncEngine` layer and the Mac come in v1.1. | Author (A1) |
| Devices | One phone at a time | Author |
| Delete | No delete actions in v1 | Author (A4) |
| Walking, running and cycling distance | HealthKit first, CoreMotion pedometer as fallback | Author |
| People | System contact picker; no Contacts permission | Author |
| Pre-unlock events | Unencrypted buffer file, drained and deleted after the first unlock | Author |
| Rebuild after an algorithm change | Deferred to the first algorithm change. Until then a Diagnostics action rebuilds a chosen range with the live-window builder. | Author (A3) |
| Geocoding | MapKit `MKReverseGeocodingRequest` with a fixed locale for keys | Author (Apple-only); API from review |
| Module boundaries | Separate targets, enforced by the compiler | Author |
| Import scope | One Google export structure, the one the author's file uses | Author (A2) |
| Notification timing | Best effort; no timer | Author (A2) |
| Build milestones | A: first build for the author; B: people, notifications, statistics; C: App Store. The first TestFlight upload contains A and B. | Author (A2) |
| Vehicle distance | Path length first; Apple routing only if phase 4 shows path length misses the goal | Author (A2) |
| Statistics | Computed on demand; no stored summaries | Author (A2) |
| Battery metric | Share × total drain, as a percentage of a full charge | Author (A6) |
| Languages | English and German; German is the primary App Store language, as in the other Sola apps | Author |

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
                                   │  notifications                              │
  Google export ──▶ Import ───────▶│  (processing task adds: retention)          │
                                   └──────────────────┬──────────────────────────┘
                                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│ Store (SwiftData), all writes through StoreWriter                            │
│  computed: Visit, Leg, Gap, Place, City   edits: VisitEdit, LegEdit, PlaceEdit│
│  people: Person, VisitPerson, PlacePerson   local: raw, jobs, logs, state     │
└───────────────┬────────────────────────────────────────┬────────────────────┘
                │ EffectiveTimeline + change stream
                ▼
         SwiftUI screens
```

**Design rule.** Each stage reads saved data and writes saved data. No stage calls another directly. Each stage records how far it got (a watermark), so it can run again after a crash, a kill or an algorithm change without creating duplicates.

### Code layout

The repo is one Xcode project and one local Swift package, `SolaPathKit`. Each module is its own target, so the compiler enforces which module may depend on which. The package declares one library product, `SolaPathKit`, that contains every module the app imports (not `TestSupport`), and one executable product, `path-replay`. The Xcode project follows the other Sola apps: `Config/Config.xcconfig` with `BUNDLE_ID_PREFIX`, an optional `../sola-local.xcconfig`, and a synchronized `SolaPath/` folder.

| Module | Platform | What it does | May depend on |
| --- | --- | --- | --- |
| `Domain` | shared | Value types, enums, ID helpers, the pinning rule, provider protocols, and the service protocols that let modules reach each other (see "Wiring rule"). Foundation only. | — |
| `Store` | shared | SwiftData models, `StoreWriter`, `EffectiveTimeline`, the change stream, settings, export, retention. | Domain |
| `Capture` | iPhone | Location manager, trip sampling, copying motion and step history, the pre-unlock buffer, and the location and motion permission requests. Publishes `CaptureEvent`s; provides the buffer-drain stage. | Domain, Store |
| `Timeline` | shared | Pure functions: raw data and existing rows in; visits, legs and gaps out. | Domain |
| `Enrichment` | shared | Place matching, the job queue, the rate limiter, MapKit and HealthKit providers, and the Health permission request. | Domain, Store |
| `Import` | shared | Reads the Google export and writes visits and legs. Implements `ImportControlling`. | Domain, Store |
| `Stats` | shared | Statistics and recap queries over `EffectiveTimeline`. | Domain, Store |
| `Notifications` | shared rules, iPhone delivery | Notification rules, city stay counting, the scheduler, and the notification permission request. | Domain, Store, Stats |
| `Pipeline` | shared | The stage runner, the timeline stage adapter, background tasks, MetricKit diagnostics. Implements `PipelineTriggering`, `StatusProviding` and `DiagnosticsProviding`. | Domain, Store, Timeline, Enrichment, Stats, Notifications |
| `SolaKit` | shared | Sola design tokens (the only source of colours and type styles, including mode colours and symbols), permission explainer view, logging. | Domain |
| `SolaPathUI` | shared | SwiftUI screens. | Domain, Store, Stats, SolaKit |
| `TestSupport` | shared | Fakes for every provider protocol and a controllable clock. Used by tests and `PathReplay`. | Domain |
| `PathReplay` | macOS tool | Replays raw traces through the timeline and distance rules. | Domain, Timeline, Enrichment, TestSupport |

**Wiring rule.** No module imports a module that isn't in its "May depend on" column, and only the app target imports `Capture` or `Import`. (`Sync` joins in v1.1.) When a module needs behaviour from a module it can't import:
- it uses a protocol declared in `Domain`
- the providing module implements that protocol
- `AppEnvironment` creates the concrete type and injects it

Events that flow upward travel as an `AsyncStream`, and the app target forwards them.

| Service protocol | Used by | Implemented by |
| --- | --- | --- |
| `PipelineTriggering` | SolaPathUI, app target | Pipeline |
| `PipelineStage` | Pipeline | Capture (buffer drain) |
| `ImportControlling` | SolaPathUI | Import |
| `PermissionRequesting` | SolaPathUI | `AppEnvironment` combines the requests from Capture, Enrichment and Notifications |
| `StatusProviding`, `DiagnosticsProviding` | SolaPathUI | Pipeline, with capture state injected by `AppEnvironment` |
| `ProtectedDataSignal` | Store, Enrichment, Capture | App target, using `UIApplication`'s protected-data notifications |

Platform-specific code (UIKit, `BGTaskScheduler`, the contact picker, `CLLocationManager`) sits behind `#if os(iOS)` or in the app target. That lets `swift build` and `swift test` run on macOS.

### Capture (iPhone)

**Startup.** iOS relaunches the app in the background for location events. `AppDelegate.application(_:didFinishLaunchingWithOptions:)` runs these steps in order:
1. Create `AppEnvironment`. The store isn't opened yet; see "Before the first unlock".
2. Start `LocationCapture`. It reads `capture-config.json` and holds a `CLServiceSession` asking for "Always" authorisation. If recording isn't paused, it starts visit monitoring and significant-change monitoring.
3. Register background tasks.
4. Set the `UNUserNotificationCenter` delegate.
5. Open the store if it's available. Otherwise wait for `ProtectedDataSignal`.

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
  - Settings that Capture needs (`recordingPaused`, `samplingPolicy`) come from `capture-config.json`, which also has `.noFileProtection` and holds no location data.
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


### Timeline builder

The builder is a pure function in `Timeline`. It runs over one **window** per pipeline pass (fix for round-2 Blocker B1):
- **Start of the window:** the earlier of "now minus 48 hours" and "the earliest raw row inserted since the last pass" (late motion copies and the drained pre-unlock buffer can be older than 48 hours).
- **Never before `rawCoverageStart`**, the first raw event this phone recorded (stored in `PipelineState`). History from a restore or an import that is older than this is never rebuilt or deleted.
- **Extended to visit boundaries:** back to the start of any visit that crosses the window start, so a long visit is never cut in two.
- **Only rows with source `native`** are candidates for deletion. Imported rows are never touched by the builder.
- **Diagnostics rebuild:** Diagnostics can run the same builder over a chosen older range, one window at a time. There is no automatic rebuild in v1 (author decision A3).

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
5. **Pinned rows.** A visit or leg is pinned if it has an edit record (including one marked merged away) or, for visits, at least one tag.
   - It keeps its ID, start and end, and the builder builds the other rows around it without merging across it, splitting it or deleting it.
   - The one exception: a pinned visit or leg that is still ongoing (its end is the last raw event) may get its end time set.
   - A merged-away pinned row still counts as occupied time, so the same raw data can't recreate it.
6. **Stable IDs for unpinned rows.** "Overlap" is the overlapping time divided by the shorter of the two intervals, with an open end treated as now.
   - A new visit reuses an existing unpinned visit's ID at 50% overlap or more and within 150 m.
   - A new leg reuses an existing unpinned leg's ID if it runs between the same two visits and overlaps by 50% or more.
   - A gap's ID is a name-based UUID (UUIDv5) of its start time and reason.
   - Everything else gets a new ID.
7. **Stamping.** Every output row gets `algorithmVersion`.

**Algorithm changes.** Rows carry `algorithmVersion`. v1 ships version 1 and has no automatic rebuild. The first change to the builder after milestone A designs the rebuild (author decision A3); until then the Diagnostics range rebuild is the tool.

### Places, cities and enrichment

**Matching visits to places** (`PlaceMatcher`, a pipeline stage; the only code that creates places):
- Each visit without a place is assigned to the nearest place whose radius (75 m, *starting value*) contains its centre. Places that were removed are skipped, and merged places resolve to the place they were merged into.
- Imported visits with a Google place ID (`Visit.googlePlaceID`) join the place that already has that ID; a new place created for them copies the ID.
- Otherwise a new `Place` is created at the visit's centre, with a `GeocodeJob`.
- A place's centre doesn't move after creation.

**Job queue** (`JobQueue`). Geocoding and distance jobs are saved rows, run in priority order: native before imported, and newest first within each group.
- **Geocoding** goes through one rate limiter: one request per second (*starting value*, measured in phase 1). When MapKit reports `MKError.loadingThrottled`, the delay doubles, from 2 seconds up to 10 minutes. It resets after 20 successes in a row.
- **Failed jobs** retry with the same doubling delay. Only `.other` errors count as attempts; after 8 of them the job becomes `failedPermanently`. `.network` and `.throttled` errors don't count (fix for round-2 Blocker B3).
- **Offline:** the queue pauses while `NWPathMonitor` reports no network, and resumes on the next pass after it returns.
- **No result:** a geocode that returns no address becomes `noResult`, and the place is shown as "Unnamed place".
- **Jobs that need HealthKit** wait until `ProtectedDataSignal` reports data available.
- **Who creates distance jobs:**
  - the timeline stage, for each new leg or leg whose times changed
  - `StoreWriter.relabelLeg`
  - import, for imported legs without a Google distance

**Geocoding a place** (`MapKitGeocoder`):
1. `MKReverseGeocodingRequest` for the place's centre, with `preferredLocale` set to `en_US_POSIX`. From the first `MKMapItem` the app stores:
   - `address.shortAddress` (or `fullAddress`), as the place's `systemName`
   - the country code, from `addressRepresentations.region?.identifier`
   - `addressRepresentations.cityWithContext(.short)`, which builds the city key
2. If no `City` with that key exists, one more request in the device's locale gets the city's display name (`cityName`). That's one request per city, not per place.
3. If business names are on, `MKLocalPointsOfInterestRequest` within 50 m. The closest result replaces `systemName`, and its category and `MKMapItem.Identifier` are stored.

The phase 1 geocoder probe checks that these fields are filled for the author's places.

**City keys.** A city's key is the country code and `cityWithContext(.short)` from the fixed-locale result, lowercased with accents and punctuation removed, for example `pt|porto` or `us|cupertino ca`. When Apple returns no city, the place has a country but no city. Because the locale is fixed, a change of device language doesn't create a second city. City merging isn't in v1.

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
- The sync-only fields from revision 2 (`ckSystemFields`, `syncHash`) are left out of v1 and added by the v1.1 migration.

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
| `StatusEventKind` | `recordingPaused`, `recordingResumed`, `permissionRevoked`, `permissionRestored` |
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

**Computed data** (rebuilt by the pipeline or written by import):

| Model | Fields |
| --- | --- |
| `Visit` | `id: UUID`, `startUTC: Date`, `endUTC: Date?` (empty while ongoing), `timeZoneID: String`, `latitude: Double`, `longitude: Double`, `placeID: UUID?`, `googlePlaceID: String?` (imported visits), `sourceRaw: String`, `algorithmVersion: Int`, `modifiedAt: Date` |
| `Leg` | `id: UUID`, `startUTC: Date`, `endUTC: Date`, `timeZoneID: String`, `fromVisitID: UUID?`, `toVisitID: UUID?`, `modeRaw: String`, `modeConfidenceRaw: String`, `distanceMeters: Double?`, `distanceMethodRaw: String`, `path: Data` (encoded polyline, precision 1e-5, at most 500 points; longer paths are thinned), `sourceRaw: String`, `algorithmVersion: Int`, `modifiedAt: Date` |
| `Gap` | `id: UUID` (UUIDv5 of start and reason), `startUTC: Date`, `endUTC: Date`, `reasonRaw: String`, `algorithmVersion: Int`, `modifiedAt: Date` |
| `Place` | `id: UUID`, `latitude: Double`, `longitude: Double`, `radiusMeters: Double`, `systemName: String?`, `poiCategory: String?`, `mapItemIdentifier: String?`, `cityID: UUID?`, `countryCode: String?`, `googlePlaceID: String?`, `modifiedAt: Date` |
| `City` | `id: UUID`, `key: String`, `displayName: String`, `countryCode: String`, `latitude: Double`, `longitude: Double` (centre of the first place in it), `modifiedAt: Date` |

**Edits** (each edit's `id` equals its target's `id`, so there is never more than one edit per target). `isRemoved` is kept in the schema for v1.1 but nothing in v1 sets it, except merges:

| Model | Fields |
| --- | --- |
| `VisitEdit` | `id: UUID`, `startUTC: Date?`, `endUTC: Date?`, `placeID: UUID?`, `mergedIntoVisitID: UUID?`, `isRemoved: Bool`, `modifiedAt: Date` |
| `LegEdit` | `id: UUID`, `modeRaw: String?`, `isRemoved: Bool`, `modifiedAt: Date` |
| `PlaceEdit` | `id: UUID`, `name: String?`, `kindRaw: String?`, `mergedIntoPlaceID: UUID?`, `isRemoved: Bool`, `modifiedAt: Date` |

**People:**

| Model | Fields |
| --- | --- |
| `Person` | `id: UUID`, `displayName: String`, `isRemoved: Bool`, `modifiedAt: Date` |
| `VisitPerson` | `id: UUID` (UUIDv5 of visit ID and person ID), `visitID: UUID`, `personID: UUID`, `isRemoved: Bool`, `modifiedAt: Date` |
| `PlacePerson` | `id: UUID` (UUIDv5 of place ID and person ID), `placeID: UUID`, `personID: UUID`, `isRemoved: Bool`, `modifiedAt: Date`. A row that isn't removed means "this is the person's place". |
| `PersonContactLink` | `personID: UUID`, `contactIdentifier: String` |

The field is named `isRemoved`, not `isDeleted`, so it doesn't clash with SwiftData's `PersistentModel.isDeleted`.

**Local working data:**

| Model | Fields |
| --- | --- |
| `GeocodeJob` | `id: UUID`, `placeID: UUID`, `priority: Int` (0 native, 1 imported), `createdAt: Date`, `attempts: Int`, `nextAttemptAt: Date`, `stateRaw: String`, `lastError: String?` |
| `DistanceJob` | `id: UUID`, `legID: UUID`, `needsHealth: Bool`, `createdAt: Date`, `attempts: Int`, `nextAttemptAt: Date`, `stateRaw: String`, `lastError: String?` |
| `ImportJob` | `id: UUID`, `fileName: String`, `fileSize: Int`, `startedAt: Date`, `finishedAt: Date?`, `visitsCreated: Int`, `legsCreated: Int`, `skippedRecent: Int` (elements that end after `rawCoverageStart`), `skippedInvalid: Int`, `result: String?` |
| `NotificationLog` | `id: UUID`, `kindRaw: String`, `subjectKey: String`, `sentAt: Date` |
| `WakeLog` | `id: UUID`, `time: Date`, `reason: String`, `durationMs: Int`, `result: String` (kept 30 days) |
| `MetricDay` | `id: UUID`, `day: Date`, `payload: Data` (MetricKit JSON) |
| `PipelineState` | `key: String` (unique), `dateValue: Date?`, `intValue: Int?`. Keys: `motionCopiedUntil`, `rawCoverageStart`, `lastTimelinePass`, `lastRetentionRun`. |

**Indexes:** `startUTC` on `Visit`, `Leg`, `Gap` and the raw models; `googlePlaceID` on `Place`; `key` on `City`; `placeID` on `Visit`; `visitID` on `VisitPerson`.

**Corrections** (all through `StoreWriter`; there is no delete in v1):

| Action | Effect |
| --- | --- |
| Change a visit's times | Sets `startUTC` / `endUTC` on its `VisitEdit`. Legs that the new times fully cover are hidden by `EffectiveTimeline`; legs that overlap are clipped for display. |
| Change a visit's place | Sets `placeID` on its `VisitEdit`. |
| Merge a visit with the previous or next one | On the surviving visit's edit: start = earlier start, end = later end. Tags on the merged-away visit move to the survivor (new `VisitPerson` rows). The merged-away visit's edit gets `mergedIntoVisitID`. Legs between the two are hidden. |
| Relabel a leg | Sets `modeRaw` on its `LegEdit` and creates a `DistanceJob`. |
| Rename a place, or set it as Home or Work | Sets `name` or `kind` on its `PlaceEdit`. Only one place can be Home and one Work; setting a new one writes `kind = other` on the old one's edit. |
| Merge a place into another | `mergedIntoPlaceID` on its `PlaceEdit`. Its visits show the target place. New visits match the target. |
| Tag or untag a person | Inserts a `VisitPerson`, or sets `isRemoved` on it. |
| Mark or unmark a friend's place | Inserts a `PlacePerson`, or sets `isRemoved` on it. |
| Rename a person | Sets `displayName`. |

**Effective values and change stream.**
- Screens, statistics, notifications and export read through `EffectiveTimeline`. It joins each computed row with its edit and returns one value per field: the user's if set, otherwise the system's.
- It leaves out merged-away rows and legs hidden by a visit edit, and resolves place merges.
- After each save, `StoreWriter` publishes `changes: AsyncStream<StoreChange>`, giving the changed time range and model kinds. View models re-query when a change touches what they show.
- Notification text is computed when it's scheduled, so it can be a few hours behind the screens.

**Settings.**
- `AppSettings` reads and writes `UserDefaults` (not synced) under these keys:
  - `notify.weeklyRecap`, `notify.newCity`, `notify.friend`
  - `businessNames`
  - `onboardingCompleted`
- Recording pause and the sampling policy live in `capture-config.json`, so Capture can read them before the first unlock.
- These aren't settings: units come from the device locale, the recap time is fixed at 19:00, and raw retention is fixed at 365 days.

### Backup in v1, sync in v1.1

v1 has no sync code (author decision A1).
- **Device backup:** the store folder is in Application Support and is not marked excluded from backup. `prebuffer.jsonl` and `capture-config.json` are excluded (`isExcludedFromBackup`), because they only matter on the phone that wrote them.
- **After a restore,** `rawCoverageStart` stays as it was in the backup, so the builder keeps working on the restored raw data. History older than the backup's raw data is untouched.
- **v1.1** adds the `Sync` module from revision 2 (archived in `docs/designs/archive/sola_path-2026-11-29-round2.md`, section "Sync"), the round-2 sync findings (enable sequence, `zoneNotFound`, the restore trap during onboarding), the Mac app, and the SwiftData migration for the sync-only fields.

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
5. **Only history before this phone's recording:** elements that end after `rawCoverageStart` are skipped and counted as `skippedRecent`, because this phone recorded that period itself (fix for B1). Before the first raw event exists, `rawCoverageStart` is "now".
6. **No duplicates:** each imported row's ID is a UUIDv5 of kind, start and end. A re-import upserts the same rows, so it adds nothing, and a killed import simply starts again. Rows the user edited keep their edits, because edits are separate records.
7. **Places:** import creates no places. `PlaceMatcher` groups imported visits by `googlePlaceID` on the next pipeline pass.
8. **Home and Work:** if `frequentPlaces` labels Home or Work and none is set, the app suggests it.
9. **Rules:** imports never trigger notifications.
10. **Report:** elements read, visits and legs created, rows skipped (recent, invalid), and places waiting for names.

### Notifications

The planner runs at the end of each pipeline pass. It considers native visits that have lasted at least 10 minutes by now. Notifications go out when the app learns about such a visit, which can be late (see the Goals).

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

**Delivery.** Each kind can be turned off. The texts use plural rules from the strings catalog.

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
| Visit detail | Rename the place, change times, change place, merge with the previous or next visit. Tag and untag people (contact picker). "Mark as <name>'s place" for a tagged person. |
| Leg detail | Change mode (leg row → mode, two taps). Shows the distance and how it was measured. |
| Places | Segments for places, cities, countries and people, with visit counts. Places can be renamed, merged, or set as Home or Work. People can be renamed. |
| Stats and Recap | Totals by range; the recap screen. |
| Settings | Pause recording, notification switches, business names, Import, Export, Status, About (privacy text), and Diagnostics (Debug and TestFlight builds only). |
| Import | Instructions, file picker, progress, report. |
| Status | Whether recording works and why not, permissions, last wake, today's gaps, geocode queue size. |
| Diagnostics | Wake log, MetricKit days, job errors, import reports, sampling policy picker, raw-trace export with coordinates, the range rebuild, and the phase 1 geocoder probe. Debug and TestFlight builds only, detected with `AppTransaction`'s environment. |

### Network calls and privacy

This is the complete list of network connections the app makes:

| Service | When |
| --- | --- |
| Apple Maps: map display, reverse geocoding, points-of-interest search | Always (points of interest only when business names are on) |
| Apple Maps routing (`MKDirections`) | Only if phase 4 adds it |

HealthKit, CoreMotion and MetricKit stay on the device. There is no analytics or crash-reporting service and no server.

**App Store.**
- The target privacy label is "Data Not Collected": nothing leaves the phone except requests to Apple Maps, which Apple handles under its own privacy policy.
- `PrivacyInfo.xcprivacy` declares no tracking and the required-reason codes for file timestamps (C617.1) and `UserDefaults` (CA92.1).
- The App Review notes explain why the app needs "Always" location.

**Export.**
- One JSON file with `schemaVersion`, `exportedAt` and arrays of effective visits, legs, places, cities, people, visit tags and place tags.
- One GPX 1.1 file with one track per leg, and visits as waypoints.
- Both are written to a temporary folder for the share sheet and deleted afterwards.

### Testing approach

- **Unit tests** cover `Domain`, `Store`, `Capture` (the buffer and the motion copier, with fakes), `Timeline`, `Enrichment`, `Import` (synthetic fixtures), `Stats`, `Notifications` and `Pipeline`.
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
*   **Wake passes** stop after 10 seconds of wall-clock time. Every stage in a wake pass shares that one budget. Heavy work (import naming backlog, retention) runs in a `BGProcessingTask` with `requiresExternalPower = true`.
*   **Measurement:** see Goals (share × total drain).

**Storage**
*   **Raw data:** estimated per day as a few hundred location samples, up to a few thousand motion rows, and some tens of pedometer intervals. That's under 1 MB per day, or about 300 MB over 365 days in the worst case. The estimate is checked against real phase 0 data.
*   **Computed and edit data:** for 10 years of history, estimated at under 100 MB.
*   **Device backup:** raw data is part of the device backup, about 300 MB at most.

**Rollout and rollback**
*   **SwiftData schema.** `SchemaV1` is frozen at the first App Store release. Until then, TestFlight builds may change the schema; a build that does says so in its TestFlight notes, and the store is exported and wiped.
*   **Algorithm changes.** See "Algorithm changes" under the Timeline builder.

--------------------------------------------------------------------------------

## Additional Resources

*   [`concepts_brief.md`](../../concepts_brief.md): the brainstorm this design came from.
*   [`review/round-1/consolidated_review_report.md`](../../review/round-1/consolidated_review_report.md) and [`review/round-2/consolidated_review_report.md`](../../review/round-2/consolidated_review_report.md): review findings and the decisions taken on them.
*   [`../sola-common/`](../../../sola-common/): decisions shared by the Sola apps.
*   Apple Developer Forums on SwiftData and Core Data CloudKit sync deleting local data ([forum 761189](https://developer.apple.com/forums/thread/761189), [forum 811294](https://developer.apple.com/forums/thread/811294)), and on SwiftData conflicts ([forum 751480](https://developer.apple.com/forums/thread/751480)).
*   [`MKReverseGeocodingRequest`](https://developer.apple.com/documentation/mapkit/mkreversegeocodingrequest) (local copy: `docs/context/apple_mkreversegeocodingrequest.md`); throttling reported in [forum 795522](https://developer.apple.com/forums/thread/795522).
*   [CKSyncEngine questions and answers](https://christianselig.com/2026/01/cksyncengine/) (community write-up).
*   [What's inside your Google Timeline export](https://dawarich.app/blog/whats-inside-your-google-timeline-export/) (community write-up).

## Future Improvements

*   **CloudKit backup and the Mac app (v1.1).** The `Sync` module from revision 2 with the round-2 sync fixes. The Mac never records; it reads and edits through sync.
*   **Delete actions.** Removing a visit, leg, place, person, day or range, as tombstones that clear coordinates (round-2 decision A4 option a), when the author wants them.
*   **Automatic rebuild after an algorithm change** (A3).
*   **Editing from a second device (v1.1).** New fields:
    *   per-field timestamps on edit, person and tag records, with field-by-field merging (removal wins for people and tags)
    *   a claim number on computed records, so a reconnecting old phone can't upload duplicates
    *   an edit-race sync test
*   **Encrypted pre-unlock buffer.** Lines encrypted with a public key whose private key is in the Keychain.
*   **Splitting a visit, automatic friend-place suggestions, places where nothing is recorded, city merging.**
*   **Photos and notes on visits.** New `VisitAttachment` and `VisitNote` records that point at visit IDs.
*   **Suggested modes.** Suggest "train" when the same pair of places was relabelled as train before.
*   **Region monitoring for friend places.** Up to about 20 regions with `CLMonitor`, if notifications arrive too late.
*   **Importing a Sola Path export,** and other Google formats.
*   **A shared Sola package.** `SolaKit` moves to its own repo when a second Sola app needs it.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

### Implementation notes (2026-12-07)

The v1 code was written in one pass after revision 3, so the code in `SolaPathKit/` is now the contract of record (Stage 9 round 3, Blocker 1). Where the code settles something this plan left open, or differs from it, the code wins and the difference is listed here:

| Topic | Plan said | Code does | Why |
| --- | --- | --- | --- |
| Tools version | 6.2 | 6.4 | The first version that defines `.iOS(.v27)` and `.macOS(.v27)`. |
| Clock protocol | `Clock` | `TimeSource` | `Clock` clashes with the standard library protocol. |
| Enum fallback | `init(raw:)`, `.unknown` where present | `StoredEnum.init(stored:)` with a fallback for every enum | One rule for all stored enums. `DataSource` falls back to `.imported`, so an unreadable source can never make a row deletable (round 3, M5). |
| Contracts | Types spread over Timeline and Store | `Domain/Contracts.swift` holds raw values, builder input and output, import drafts and the effective-timeline items | Modules exchange plain values without importing each other. |
| Name-based IDs | UUIDv5 with a fixed namespace | Namespace `6F1C2A6E-5B0D-4E8A-9C5E-50A1A7A0C0DE`; names `gap\|<start>\|<reason>`, `import\|<kind>\|<start>\|<end>`, `visit-person\|…`, `place-person\|…`, `motion\|…`, `steps\|…` (seconds since 1970) | Stable IDs make the buffer drain, motion copy and re-import idempotent. |
| Google import | One structure | Both on-device structures (Android object, iPhone array) | The author's structure is checked in phase 1; the unused branch is deleted then (docs/GoogleExportFormats.md). |
| Schema phasing | Phase 2 completes the schema, then wipes stores | The full `SchemaV1` exists from the first build; changes before the App Store release are additive only, so no store is wiped (round 3, Blocker 2) | The 14-day recorder test can't be thrown away. |
| Window start | "earliest raw row inserted since the last pass" | `PipelineState.pendingRawStart`, lowered by every raw append and cleared by each timeline pass | No insertion timestamp column needed. `rawCoverageStart` counts location and status events only, not motion history copied from before the install. |
| City stays | Ends after 12 hours outside the city | Also ends after more than 24 hours with no visits at all | Without any visit elsewhere there is no evidence of leaving. |
| "Recent" visits for notifications | 6 hours after the visit started | Ongoing, or ended less than 6 hours ago | iOS sometimes reports a visit only at departure. |
| Home and Work names | — | Shown as "Home" / "Work" unless the user named them | A business name found within 50 m is wrong for a home. |
| Motion copy | Part of each Capture wake | A pipeline stage (`MotionCopyStage`) that runs after the buffer drain | It shares the wake budget and needs the store. |
| SolaKit dependencies | none | Domain | Mode colours and symbols. |
| UI on macOS | — | `MacShims.swift` lets `SolaPathUI` compile on macOS | `swift build` and the boundary check cover every module. |
| Test plan | `SolaPath.xctestplan`, iOS simulator tests | `swift test` on macOS; iOS-only adapters are covered by `docs/DeviceTests.md` | iOS-only code is thin adapters. |

The phases below remain the order of the **gates**; the code for all phases exists. Each gate still has to pass on the author's iPhone before the App Store release (milestone C).

Paths are relative to the repo root. The bundle ID prefix is `eu.fiddlehead.sola`, set in `Config/Config.xcconfig` and overridable in `../sola-local.xcconfig`, like the other Sola apps. Each file entry says what the file does and points to the Technical Plan section that holds its rules. Rules and constants aren't repeated here.

### Milestones and phases

Each phase has a pass/fail gate. Gates that need days of recording on the author's iPhone run while the build continues; a failed gate stops the release, not the coding.

| Phase | Content | Gate |
| --- | --- | --- |
| **Milestone A: first build for the author** | | |
| 0 | Project, package, `Domain`, raw models, `Capture`, `Pipeline` with buffer drain and wake logging, onboarding, Status and Diagnostics with raw-trace export. **Recorder test:** 14 days on the author's iPhone, 7 with `none` and 7 with `driving`, with a visit diary and about 30 ground-truth trips. | Pass: no crash in 14 days, battery ≤ 3% of a full charge per day on average with `none` (measured as in Goals). Recorded: the `driving` cost and whether `driving` keeps running when started from a background wake. Results in `docs/Spikes.md`. |
| 1 | Geocoder probe in Diagnostics (50 coordinates from the phase 0 traces); the author's Google export checked. | Pass: `cityWithContext`, `region` and `shortAddress` filled for ≥ 45 of 50 coordinates; throttle rate measured; export structure written to `docs/GoogleExportFormats.md`. |
| 2 | Complete `SchemaV1`, `StoreWriter`, `EffectiveTimeline`, settings, export. | Pass: `swift test` green for Domain and Store. |
| 3 | `Timeline` and `PathReplay`, run on the phase 0 traces against the diary. | Pass: ≥ 90% of stays of 10 minutes or more found; ≥ 80% of found visits within 10 minutes at both ends. Fail: add a motion-based stay detector and repeat. |
| 4 | `Enrichment`: place matching, job queue, geocoding, distances. | Pass: walking within 10% and vehicle legs over 2 km within 10% on the ground-truth trips. Picks the sampling policy: `none` if it meets the goal, otherwise `driving` if its phase 0 cost fits the budget, otherwise add Apple routing. |
| 5 | Timeline, detail, editing, places and settings screens. | Pass: CUJ 2 and CUJ 3 on the device. |
| 6 | `Import` for the confirmed structure. | Pass: CUJ 4 with the author's file. |
| **Milestone B** | | |
| 7 | People, friend places, `Stats`, `Notifications`. | Pass: CUJ 5, 6 and 7; "all time" statistics open in under 1 second, or a cache is added. |
| | **First TestFlight upload (A + B), internal testing only.** | |
| **Milestone C: App Store** | | |
| 8 | Onboarding copy, App Review notes, privacy label, screenshots, store text, support and privacy pages. | Pass: CUJ 1, 8 and 9; `docs/DeviceTests.md` checklist. App submitted. |

### Target Files to Create/Modify

The repo started with documents only, so every file below is new (Create) unless marked Modify.

#### Project, configuration and tooling

| # | File | What it is |
| --- | --- | --- |
| 1 | `SolaPath.xcodeproj/project.pbxproj` | One app target, `SolaPath`, iOS 27, Swift 6 language mode. `SolaPath/` is a synchronized folder; `Config/` is a plain group. Links the `SolaPathKit` library product from the local package. Based on the Sola Tracker project. |
| 2 | `Config/Config.xcconfig` | `BUNDLE_ID_PREFIX = eu.fiddlehead.sola`, `SOLA_TEAM`, `DEVELOPMENT_TEAM`, includes `../../sola-local.xcconfig` if it exists. Bundle ID `$(BUNDLE_ID_PREFIX).path`. |
| 3 | `Config/SolaPath-Info.plist` | `UIBackgroundModes`: `location`, `fetch`, `processing`. `BGTaskSchedulerPermittedIdentifiers`: `$(BUNDLE_ID_PREFIX).path.refresh`, `$(BUNDLE_ID_PREFIX).path.processing`. `ITSAppUsesNonExemptEncryption = NO`. Usage descriptions come from `INFOPLIST_KEY_*` build settings and `InfoPlist.strings`. |
| 4 | `Config/SolaPath.entitlements` | HealthKit only. No iCloud and no push in v1. |
| 5 | `SolaPath/SolaPathApp.swift` | App entry. Shows `OnboardingFlow` until `onboardingCompleted`, then the four tabs. Routes a tap on the `weekly-recap` notification to `WeeklyRecapView`. |
| 6 | `SolaPath/AppDelegate.swift` | Runs the startup order in "Capture"; `UNUserNotificationCenterDelegate`. |
| 7 | `SolaPath/AppEnvironment.swift` | Creates every concrete type and injects it as its service protocol ("Wiring rule"). Forwards `CaptureEvent`s and import completion to `PipelineTriggering`. Provides `ProtectedDataSignal`. Seeds demo data in DEBUG when launched with `-demoData`. |
| 8 | `SolaPath/Assets.xcassets` | App icon (from `tools/make_icon.py`) and accent colour. |
| 9 | `SolaPath/PrivacyInfo.xcprivacy` | No tracking, no collected data types; required-reason codes C617.1 (file timestamps) and CA92.1 (`UserDefaults`). |
| 10 | `SolaPath/{en,de}.lproj/InfoPlist.strings` | Permission texts in English and German. |
| 11 | `build.sh` | As in Sola Tracker: `--sim` compile check, device build and install, `--no-install`, `--install-only`. |
| 12 | `fastlane/Appfile`, `fastlane/Fastfile` | Lanes `status`, `metadata` (as in Sola Tracker) and `beta`: archive with cloud signing through the App Store Connect API key, upload to TestFlight, no external testers. API key from `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_PATH`. |
| 13 | `appstore/metadata.md`, `appstore/metadata/{de-DE,en-US}/*.txt`, `appstore/metadata/review_information/*.txt` | Store texts in fastlane format, review notes explaining "Always" location. |
| 14 | `tools/make_icon.py` | Renders the 1024 px app icon. |
| 15 | `README.md` (Modify) | Build steps, module map, tests, `PathReplay`, release steps. |
| 16 | `.gitignore` (Modify) | Adds `Fixtures/Private/`, `fastlane/report.xml`, `*.ipa`, `*.dSYM.zip`. |
| 17 | `docs/Spikes.md`, `docs/GoogleExportFormats.md`, `docs/DeviceTests.md`, `docs/STATUS.md` | Phase results, the confirmed export structure, the device checklist, and the build log. |
| 18 | `~/git/build-sola-apps.sh` (Modify, outside the repo) | Adds `path` to the list of apps. |

#### Package `SolaPathKit/`

| # | File | What it is |
| --- | --- | --- |
| 19 | `SolaPathKit/Package.swift` | Tools version 6.2. Platforms `.iOS(.v27)`, `.macOS(.v27)`. `defaultLocalization: "en"`. Targets and dependencies exactly as in "Code layout" (no `Sync`). Products: `.library(name: "SolaPathKit", targets: [Domain, Store, Capture, Timeline, Enrichment, Import, Stats, Notifications, Pipeline, SolaKit, SolaPathUI])` and `.executable(name: "path-replay", targets: ["PathReplay"])`. Test targets for Domain, Store, Timeline, Enrichment, Import, Stats, Notifications, Pipeline. |
| 20 | `Sources/Domain/Identifiers.swift` | `UUID.v5(namespace:name:)` with CryptoKit `Insecure.SHA1` and the fixed namespace `6F1C2A6E-5B0D-4E8A-9C5E-50A1A7A0C0DE`. |
| 21 | `Sources/Domain/Enums.swift` | Every enum from "Data model", with `init(raw:)` that falls back to `.unknown` where present. |
| 22 | `Sources/Domain/Values.swift` | `TimeRange`, `Coordinate` (great-circle distance), `overlapRatio`, polyline encoding. |
| 23 | `Sources/Domain/Providers.swift` | `ReverseGeocoder`, `PlaceNameProvider`, `HealthDistanceProvider`, `PedometerProvider`, `Clock`, `GeocodeError` (`.throttled`, `.network`, `.other`). |
| 24 | `Sources/Domain/ServiceProtocols.swift` | `PipelineTriggering`, `PipelineStage`, `ImportControlling`, `PermissionRequesting`, `StatusProviding`, `DiagnosticsProviding`, `ProtectedDataSignal`, with their value types. |
| 25 | `Sources/Store/SchemaV1.swift` | Every model in "Data model". |
| 26 | `Sources/Store/StoreContainer.swift` | Protected store folder in Application Support, sentinel check, lazy open. |
| 27 | `Sources/Store/StoreWriter.swift` | A `ModelActor`, the only write path: upserts from the timeline stage and import, every action in "Corrections", jobs, state, logs. Publishes `changes`. |
| 28 | `Sources/Store/EffectiveTimeline.swift` | Read layer with effective values. |
| 29 | `Sources/Store/AppSettings.swift` | `UserDefaults` keys and `capture-config.json`. |
| 30 | `Sources/Store/Retention.swift` | Deletes raw rows older than 365 days and `WakeLog` rows older than 30 days. |
| 31 | `Sources/Store/ExportService.swift` | JSON and GPX export. |
| 32 | `Sources/Capture/LocationCapture.swift` | iOS only. Location manager, `CLServiceSession`, monitoring by pause state, wake handling, `events` stream, location permission. |
| 33 | `Sources/Capture/MotionHistoryCopier.swift` | iOS only. Motion history and pedometer copy from the watermark. |
| 34 | `Sources/Capture/TripSampler.swift` | iOS only. `none` and `driving`. |
| 35 | `Sources/Capture/PreUnlockBuffer.swift` | The buffer file and the drain stage (shared, so it is testable on macOS). |
| 36 | `Sources/Timeline/TimelineTypes.swift`, `TimelineConfig.swift`, `TimelineBuilder.swift`, `VisitDetector.swift`, `LegSegmenter.swift`, `GapDetector.swift`, `IdentityMatcher.swift` | "Timeline builder". |
| 37 | `Sources/Enrichment/PlaceMatcher.swift`, `JobQueue.swift`, `RateLimiter.swift`, `DistanceCalculator.swift`, `CityKey.swift` | "Places, cities and enrichment". |
| 38 | `Sources/Enrichment/MapKitProviders.swift`, `HealthKitDistance.swift`, `NetworkMonitor.swift` | Apple framework adapters, guarded by `canImport`. |
| 39 | `Sources/Import/ImportService.swift`, `JSONStreamScanner.swift`, `TimelineExportAdapter.swift`, `GoogleModeMapping.swift` | "Google import". |
| 40 | `Sources/Stats/StatsQueries.swift` | "Statistics". |
| 41 | `Sources/Notifications/NotificationPlanner.swift`, `CityStayCounter.swift`, `NotificationScheduler.swift` | "Notifications". |
| 42 | `Sources/Pipeline/PipelineRunner.swift`, `TimelineStage.swift`, `EnrichmentStage.swift`, `NotificationStage.swift`, `BackgroundTasks.swift`, `Diagnostics.swift` | The stage runner and its stages, background tasks, MetricKit, status and diagnostics. Every stage in a wake pass shares the 10-second budget. |
| 43 | `Sources/SolaKit/DesignTokens.swift`, `PermissionExplainerView.swift`, `Log.swift`, `Localized.swift` | Shared look, permission explainer, logging, and `tr(_:)` which looks strings up in the module bundle. |
| 44 | `Sources/SolaPathUI/**` | Onboarding, Timeline (day list and map), Visit and Leg detail, People (contact picker), Places, Stats and Recap, Import, Settings, Status, Diagnostics. |
| 45 | `Sources/*/Resources/{en,de}.lproj/Localizable.strings(dict)` | UI and notification texts, English and German, with plural rules. |
| 46 | `Sources/TestSupport/Fakes.swift` | Fakes for every provider and service protocol and a controllable clock. |
| 47 | `Sources/PathReplay/main.swift` | `path-replay <trace.json> --expected <expected.json>` or `--all <dir>`. |
| 48 | `Tests/**` | One test target per module listed in file 19, covering the rules named in "Testing approach", plus: B1 (restored and imported rows outside the window are never deleted; late raw rows widen the window), B3 (network and throttle errors don't use up attempts), import IDs are stable across re-imports. |
| 49 | `Fixtures/Replay/README.md`, `Fixtures/Replay/*.json` | Synthetic traces and expected timelines. |

#### Website (outside the repo, committed locally in `~/git/fiddlehead.eu`)

| # | File | What it is |
| --- | --- | --- |
| 50 | `sola-path/index.md`, `sola-path/support.md`, `sola-path/privacy.md` | Product, support and privacy pages, following the Sola Tracker pages. |

### Verification Plan

*   **Compilation/Build**:
    *   `./build.sh --sim` (generic iOS Simulator, no signing)
    *   `swift build --package-path SolaPathKit` (shared modules and `PathReplay` on macOS)
*   **Dependency boundaries**: `swift build --package-path SolaPathKit --explicit-target-dependency-import-check error` must pass. It fails when a target imports a module it doesn't declare. Xcode may compile such an import silently, so this command is the authoritative check. It runs before every TestFlight build.
*   **Unit Tests**:
    *   `swift test --package-path SolaPathKit --enable-code-coverage` for the shared modules on macOS.
    *   iOS-only code (`Capture` adapters, `BackgroundTasks`, UIKit bridges) has no unit tests; it is covered by `docs/DeviceTests.md`.
*   **Static Analysis & Linting**:
    *   `xcodebuild analyze -project SolaPath.xcodeproj -scheme SolaPath -destination 'generic/platform=iOS'`
*   **Test Coverage Requirement**:
    *   At least 85% line coverage for `Domain`, `Timeline`, `Import`, `Stats`, `Notifications` (`NotificationPlanner`, `CityStayCounter`), `Enrichment` (`DistanceCalculator`, `RateLimiter`, `CityKey`, `PlaceMatcher`, `JobQueue`), and `StoreWriter`.
    *   Measured with `xcrun llvm-cov report` on the coverage data from `swift test`, filtered to those files.
*   **E2E/Integration**:
    *   `swift run --package-path SolaPathKit path-replay --all Fixtures/Replay` with no regressions.
    *   The `docs/DeviceTests.md` checklist passes on the author's iPhone before each TestFlight build.
    *   The CUJs pass on the device at the phase gates listed above.
*   **Success metrics** (as stated in Goals):
    *   **Battery:** ≤ 3% of a full charge per day on average over any 7 days and no day above 5%, computed as share × total drain from Settings → Battery and logged daily. MetricKit location and CPU figures serve as supporting data.
    *   **Visits:** ≥ 90% of stays of 10 minutes or more detected, and ≥ 80% of detected visits within 10 minutes at both ends, against the diary.
    *   **Distance:** walking legs and vehicle legs over 2 km each within 10% of map-measured distance, on the ground-truth trips. The pedometer fallback is checked once with Health access turned off.
    *   **Privacy:** during one recorded day that includes one import and one export, a proxy on the Mac shows no connection from the app to hosts outside Apple Maps. System daemon traffic can't be attributed to the app, so the check covers the app process only.

--------------------------------------------------------------------------------

*Drafted with EGM*
