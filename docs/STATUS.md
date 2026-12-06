# Build status

Working log for the overnight build session (2026-12-06/07). Newest first.

## Done

- Xcode project (`SolaPath.xcodeproj`), `Config/`, local package `SolaPathKit` with the module targets and the `SolaPathKit` library product. Simulator build green.
- Signing: a Release archive signs with team Z4Z62632W2 and exports an App Store `.ipa` when Xcode's signed-in Apple ID does the signing. The API key can't (Apple: "Cloud signing permission error"), so `fastlane beta` signs through Xcode and uses the key only for App Store Connect.
- Bundle ID `eu.fiddlehead.sola.path` registered (by Xcode).
- Design revision 3 committed; Stage 9 re-check in `review/round-3/`.
- Repo moved to `~/git/app_path`, GitHub `fiddlehead-apps/app_path`.

## Next

- Modules: Store, Timeline, Enrichment, Import, Stats, Notifications, Pipeline, Capture, UI.

## Blocked (needs the author)

- **App record in App Store Connect.** Apple's API doesn't allow creating apps ("The resource 'apps' does not allow 'CREATE'"). Create it once in App Store Connect → Apps → + → New App: platform iOS, name "Sola Path", primary language German, bundle ID `eu.fiddlehead.sola.path`, SKU `eu.fiddlehead.sola.path`. Then `fastlane beta` uploads.
