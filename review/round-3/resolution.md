# Round 3 (Stage 9) – resolution

Stage 9 ran on revision 3 while implementation had already started. Its report is `implementation_readiness_report.md`.

| Finding | Resolution |
| --- | --- |
| **B1. Plan and code disagree; nothing says which is the contract.** | The design's Detailed Implementation Plan now starts with "Implementation notes (2026-12-07)": the code in `SolaPathKit/` is the contract of record, and every difference from the plan is listed with its reason. |
| **B2. Phase 0 depends on files from phases 2 and 4; a schema change would wipe the recorder test.** | The complete `SchemaV1`, `StoreWriter`, settings and enrichment exist from the first build. Schema changes before the App Store release are additive only (`SchemaV1.swift` header), so no TestFlight store is wiped. |
| **M5. `DataSource` falls back to `.native`.** | Falls back to `.imported` (`Domain/Enums.swift`), tested in `DomainTests`. |
| **M16. Battery gate drops "no day above 5%".** | `docs/DeviceTests.md` row 16 and the phase 0 gate in `docs/Spikes.md` keep both limits. |
| Other Majors and Nits | Mostly about plan wording for code that now exists. Not reworked one by one; the code and its tests (67 tests, `./build.sh --test`) are the reference. Open items that need the device are in `docs/STATUS.md`. |
