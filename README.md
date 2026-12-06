# Sola Path (iOS)

The app is called **Sola Path** in every language.

A private location diary that replaces Google Maps Timeline: it records in the background where you stay and how you travel, names places and cities with Apple Maps, and shows a timeline, places, statistics and a weekly recap. Everything stays on the iPhone. Native SwiftUI app, iOS 27+, English and German.

- **Design:** [docs/designs/sola_path.md](docs/designs/sola_path.md) (revision 3). Reviews in [review/](review/).
- **Build log:** [docs/STATUS.md](docs/STATUS.md): what's done, what's next, what needs the author.

## Setup

1. Team and bundle ID live in `Config/Config.xcconfig` (`BUNDLE_ID_PREFIX = eu.fiddlehead.sola`, app ID `eu.fiddlehead.sola.path`, background tasks `eu.fiddlehead.sola.path.refresh` and `.processing`). For your own copy, override `SOLA_TEAM` and `BUNDLE_ID_PREFIX` in `../sola-local.xcconfig`, which every Sola app reads if it exists.
2. v1 has no iCloud entitlement (CloudKit backup comes in v1.1). The HealthKit entitlement needs a team that can sign it.
3. Open `SolaPath.xcodeproj` and run on your iPhone, or use `./build.sh`.

```bash
./build.sh --test     # module boundaries, package tests, replay fixtures, German strings
./build.sh --sim      # compile check for the simulator, no signing
./build.sh            # Release build for the iPhone and install
```

In the simulator, launch with sample data (Debug builds only):

```bash
xcrun simctl launch booted eu.fiddlehead.sola.path -demoData -onboardingCompleted YES -AppleLanguages '(de)'
```

`-demoData` writes a week of invented raw events and lets the pipeline build the timeline, so places get real Apple Maps names. `-tab places|stats|settings` opens a tab.

## Project layout

```
Config/              xcconfig, Info.plist, entitlements
SolaPath/            App target: entry, AppDelegate, AppEnvironment (wiring), permissions, demo data, icon, permission texts
SolaPathKit/         Local Swift package with one target per module (below), tests and the path-replay tool
Fixtures/Replay/     Synthetic raw traces and expected timelines for path-replay
scripts/             check-strings.py: every UI text has a German translation
tools/               make_icon.py: renders the app icon
appstore/            App Store texts (fastlane format), screenshots, release notes (metadata.md)
fastlane/            status, beta (TestFlight upload), metadata
docs/                Design, build log, device test checklist, phase results
review/              Design review reports (EGM)
```

`SolaPath/` is a synchronized folder: new files are picked up by Xcode automatically. `README.md` files in it must be listed in `membershipExceptions` in `project.pbxproj`.

## Modules

Each module is its own package target, so the compiler enforces the dependency rules. `./build.sh --test` runs `swift build --explicit-target-dependency-import-check error`, which fails when a module imports one it doesn't declare.

| Module | What it does | Depends on |
| --- | --- | --- |
| `Domain` | Value types, enums, name-based IDs, data contracts, provider and service protocols | — |
| `Store` | SwiftData schema, `StoreWriter` (the only write path), `StoreReader` (effective values), settings, export, retention | Domain |
| `Capture` | Location and visit monitoring, the driving sampler, motion and pedometer copy, the pre-unlock buffer (iOS) | Domain, Store |
| `Timeline` | The timeline builder: pure functions from raw data to visits, legs and gaps | Domain |
| `Enrichment` | Place matching, the geocode and distance job queue, rate limiter, MapKit, HealthKit and network adapters | Domain, Store |
| `Import` | Google Timeline import: streaming JSON scanner, both on-device export structures | Domain, Store |
| `Stats` | Statistics and the weekly recap, computed on demand | Domain, Store |
| `Notifications` | City stays, the notification planner, the scheduler, notification texts (en, de) | Domain, Store, Stats |
| `Pipeline` | The stage runner, stages, background tasks, diagnostics, MetricKit | Domain, Store, Timeline, Enrichment, Stats, Notifications |
| `SolaKit` | Sola design tokens, the permission explainer, logging | Domain |
| `SolaPathUI` | All screens, UI texts (en, de) | Domain, Store, Stats, SolaKit |
| `TestSupport` | Fakes for tests and path-replay | Domain |
| `PathReplay` | `path-replay` command-line tool | Domain, Timeline, Enrichment, TestSupport |

Only the app target imports `Capture`, `Import` and `Pipeline`; it wires everything in `SolaPath/AppEnvironment.swift`.

## Localization

UI text is written in English in the code as `L("...")`. German lives in `SolaPathKit/Sources/SolaPathUI/Resources/de.lproj/Localizable.strings` (plurals in `.stringsdict`); notification texts in `SolaPathKit/Sources/Notifications/Resources/`. Permission texts are in `SolaPath/{en,de}.lproj/InfoPlist.strings`. `python3 scripts/check-strings.py` lists UI texts without a German translation.

## Release

See `appstore/metadata.md`. In short: create the app once in App Store Connect (the API can't), then `fastlane beta` archives, signs with the Apple ID signed in to Xcode and uploads to TestFlight. Store texts upload with `fastlane metadata`.

## Privacy

No account, no server, no analytics, no third-party code. Coordinates go only to Apple Maps. The store lives in Application Support (protection `completeUntilFirstUserAuthentication`) and is part of the device backup. Before the first unlock after a reboot, events go to an unprotected buffer file that is drained and deleted at the first unlock (design, "Before the first unlock").
