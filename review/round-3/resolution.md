# Round 3 (Stage 9) – resolution

Stage 9 ran on revision 3 while implementation had already started. Its report is `implementation_readiness_report.md`. Each finding was checked against the code on 2026-12-07.

## Blockers

| Finding | Resolution |
| --- | --- |
| B1. Plan and code disagree; nothing says which is the contract. | Fixed in the design: "Implementation notes (2026-12-07)" makes the code in `SolaPathKit/` the contract of record and lists every difference from the plan. |
| B2. Phase 0 depends on later phases; a schema change would wipe the recorder test. | Fixed in code: the full `SchemaV1` exists from the first build; changes before the App Store release are additive only. |

## Majors

| # | Status | Where |
| --- | --- | --- |
| M1 StoreWriter API, single write path, one subscriber | Fixed in code: `StoreWriter` and its extensions; `ChangeHub` gives each subscriber its own stream. **Open:** a retimed visit clips legs but not gaps. | `Store/` |
| M2 UI to Capture; Home creates a place | Fixed in code: `CaptureControls` in `AppModel`; `StoreWriter.setHome(at:)` creates the place and its geocode job. | `SolaPathUI/App/AppModel.swift` |
| M3 Window start, restore rule | Fixed: `pendingRawStart`; `rawCoverageStart` set by the first location or status event; CUJ 8 now says the backup restores it. | `StoreWriter.swift`, design |
| M4 Retention plus range rebuild deletes history | Fixed in code: retention writes `rawRetainedFrom`; no window or range rebuild starts before it. Test `retentionMovesTheBuildFloor`. | `StoreWriter.buildFloor()` |
| M5 `DataSource` fallback | Fixed: falls back to `.imported`. | `Domain/Enums.swift` |
| M6 Google mode table | Fixed in code. | `Import/GoogleModeMapping.swift` |
| M7 Import suggestion, imported legs, re-import | Fixed in code: suggestion shown with "Use Google's Home"; legs path [start, end], method `google`; re-import skips existing rows (keeps `placeID` and edits); zip rejected with a message. | `Import/`, `ImportView.swift` |
| M8 Geocode "newest first" | Fixed in code: `GeocodeJob.sortTime` = start of the visit that created the place. | `SchemaV1.swift` |
| M9 Capture tests, motion copier rules | Fixed: `CaptureTests` (buffer drain after a crash at each step, torn lines, stable motion IDs). Copier: watermark = start of the last activity; stable IDs make recopies replace rows. | `Tests/CaptureTests/` |
| M10 Localization | Fixed: `.strings`/`.stringsdict` per module, `L(...)` with `Bundle.module`, `scripts/check-strings.py`. | |
| M11 Pass details | Mostly fixed: job queues keep a 2-second reserve so notifications run; processing adds retention last; background task parameters in `BackgroundTasks.swift`. The Capture background task covers the whole pass because the wake awaits it. | `Pipeline/` |
| M12 Error mapping, HealthKit fallback | Fixed: `MapKitErrors.map`; a Health sum of 0 falls back to the pedometer. **Open:** late Apple Watch samples aren't re-read. | `Enrichment/` |
| M13 Notification candidates, city stays, key | Fixed: candidates are ongoing or ended < 6 h ago; city key = city + first visit of the stay (test `cityKeyIsStableWhenTheVisitIsRetimed`); 12-hour rule plus "24 hours with no visits". | `Notifications/` |
| M14 Visit detection rules | Fixed in code: pairing by arrival (±2 min, 150 m), centre = most accurate event, refinement ±10 min. Pinned rows are resolved after detection, not cut out before it. **Open:** the motion-based stay detector (phase 3 fallback) is not designed. | `Timeline/` |
| M15 PathReplay measures | Partly fixed: match = overlap ≥ 0.5, recall / on-time / mode accuracy, baseline, exit code 1. **Open:** distance error and diary transcription. | `PathReplay/main.swift`, `Fixtures/Replay/README.md` |
| M16 Gates drift from Goals | Partly: `docs/DeviceTests.md` and `docs/Spikes.md` keep the 5% cap. **Open:** the design's gate table wording. | |
| M17 Test plan | Partly: 73 tests including the listed B1, StableID vector, city key, city-stay and buffer cases. **Open:** the design still lists tests by glob. | `Tests/` |
| M18 Coverage gate | **Open:** no coverage threshold script. | |
| M19 Device checklist | Fixed: 16 items with expected results. | `docs/DeviceTests.md` |
| M20 Boundary check misses iOS code | Partly: `./build.sh --test` also compiles the package for iOS. The import check itself still runs on macOS only. | `build.sh` |
| M21 Privacy check method | **Open:** use the App Privacy Report on the device; `AppTransaction` (TestFlight detection) is not yet in the network list. | |
| M22 File list paths, Fixtures ignore | Partly: `.gitignore` uses `**/Fixtures/Private/`. **Open:** design file-list paths. | |
| M23 Settings copied from Tracker | Fixed in the project: iPhone only, one entitlements file, local package reference, usage texts in English and German. | `SolaPath.xcodeproj`, `SolaPath/*.lproj` |
| M24 beta lane | Fixed: `fastlane ipa` (sign and export, verified) and `fastlane beta` (+ upload, build number = latest + 1). **Not yet run:** the upload, because the App Store Connect app record doesn't exist. | `fastlane/Fastfile` |
| M25 Diagnostics hidden in TestFlight | Fixed: shown in Debug, and in Release when `AppTransaction` reports the sandbox (TestFlight) environment. | `AppEnvironment.swift` |

Nits were not reworked one by one.
