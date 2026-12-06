# Build status

Log of the overnight build (2026-12-06/07). Read this first when picking the work up again.

## State

Milestones A and B are written in full: recording, timeline, places, distances, corrections, Google import, people, notifications, statistics. Nothing has run on a real iPhone yet. **No phase gate has run.** Battery, visit accuracy, the author's Google export structure, the MapKit field mapping on real places, and everything device-only (background wakes, force-quit, reboot before unlock, HealthKit, motion) are unverified.

What was verified:

- `./build.sh --test`: module boundaries (`--explicit-target-dependency-import-check error`), 73 package tests, the package compiled for iOS, the replay fixture, German strings complete.
- Simulator, Debug and Release builds: no errors and no warnings.
- Simulator run with `-demoData`: raw visit events and motion go through the real pipeline (timeline builder → place matching → Apple Maps geocoding and business names → distances) and show up in Timeline, Places and Stats, in German and English.
- `fastlane ipa` on the latest commit archives and signs an App Store `.ipa` (team Z4Z62632W2, signed by the Apple ID in Xcode). `fastlane beta` adds only the upload, which hasn't run.
- `../build-sola-apps.sh --sim path` builds.

## Needs the author

1. **Create the app in App Store Connect** (the API can't: "The resource 'apps' does not allow 'CREATE'"). Apps → + → New App → iOS, name "Sola Path", primary language German, bundle ID `eu.fiddlehead.sola.path` (already registered), SKU `eu.fiddlehead.sola.path`. Then run `fastlane beta notes:"Erster Test: Aufzeichnung, Zeitachse, Import"` (uploads to internal TestFlight).
2. **Review and push the website**: `~/git/fiddlehead.eu` has one local commit with `/sola-path/`, `/support/` and `/privacy/` pages and the icon. Not pushed.
3. **Phase 0 recorder test** on your iPhone (`docs/Spikes.md`, `docs/DeviceTests.md`): 7 days with sampling policy `none`, 7 with `driving` (Diagnostics → Trip sampling policy), visit diary, about 30 ground-truth trips. Export raw traces from Diagnostics into `Fixtures/Private/` for `path-replay`.
4. **Phase 1**: run Diagnostics → Geocoder probe after a few days; export your Google Timeline once and check which structure it is (`docs/GoogleExportFormats.md`).
5. `../build-sola-apps.sh` now includes `path` (comment says "alle sieben").

## Decisions made on your behalf tonight

- **Both Google export structures** are imported (Android `semanticSegments` object and the iPhone array). The design said one; phase 1 deletes the one you don't use.
- **Home and Work** show as "Zuhause"/"Arbeit" unless you rename them, because business names found within 50 m were wrong for a home in testing.
- **City stays** also end after more than 24 hours without any visit (not only after 12 hours elsewhere).
- **App Store category** Travel, second Lifestyle; subtitle "Dein privates Ortstagebuch". Texts in `appstore/metadata/`.
- **Icon**: ochre `#B8862B`, a circle (a place) with a path that rolls into a fiddlehead spiral (`tools/make_icon.py`).
- **No delete (A4)** means: no delete for visits, trips, places, people, days. Untagging a person and unmarking a friend's place are still possible. A visit that didn't happen can only be merged into a neighbour.

## Known gaps

- Trip sampling policy `driving` is untested on a device (background start from a significant-change wake).
- `requestAlways` polls for 4 seconds; iOS may show the "Always" upgrade prompt later instead.
- No automatic rebuild after an algorithm change (decision A3); Diagnostics → "Rebuild last 7 days" exists.
- Statistics load all visits for "all time"; fine for thousands of visits, not measured beyond.
- The import keeps elements in memory one batch at a time but copies the picked file first; very large exports (hundreds of MB) are untested.
- Only the Timeline, Places, Stats, Settings and the first onboarding screen were looked at in the simulator. Visit and leg detail, the two-tap relabel (CUJ 3), the contact picker, import and the share sheet were compiled but never tapped.
- Round-3 items still open (see `review/round-3/resolution.md`): gaps aren't clipped by a retimed visit; late Apple Watch samples aren't re-read; no coverage threshold; the stay-detector fallback for phase 3 isn't designed.

## Log

- Repo moved to `~/git/app_path`, GitHub `fiddlehead-apps/app_path` (public). Dawarich page removed from history.
- Design revision 3 (A1–A6, B1–B3); Stage 9 re-check in `review/round-3/` with `resolution.md`; implementation notes in the design.
- Modules: Domain, Store, Timeline, Enrichment, Import, Stats, Notifications, Pipeline, Capture, SolaKit, SolaPathUI, TestSupport, PathReplay.
- App target, wiring, permissions, demo data, German UI, App Store texts and screenshots, fastlane `status`/`beta`/`metadata`, `build.sh`, README, device checklist.
