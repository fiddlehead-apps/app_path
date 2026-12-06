# App Store Connect – Sola Path

Texte und Einstellungen für App Store Connect. Die Texte liegen im fastlane-Format unter `metadata/` und sind die einzige Quelle: hier ändern, dann mit `fastlane metadata` hochladen.

## Allgemein

| Feld             | Wert                                                            |
| ---------------- | --------------------------------------------------------------- |
| Name             | Sola Path (in jeder Sprache)                                    |
| Bundle-ID        | `eu.fiddlehead.sola.path`                                       |
| SKU              | `eu.fiddlehead.sola.path`                                       |
| Plattform        | iPhone (nur iPhone, `TARGETED_DEVICE_FAMILY = 1`)                |
| Primärsprache    | Deutsch (weitere: Englisch)                                     |
| Kategorie        | Reisen (Travel)                                                 |
| Zweite Kategorie | Lifestyle                                                       |
| Preis            | Kostenlos                                                       |
| Copyright        | 2026 Christoph Schneider                                        |
| Support-URL      | https://fiddlehead.eu/sola-path/support/                        |
| Marketing-URL    | https://fiddlehead.eu/sola-path/                                |
| Datenschutz-URL  | https://fiddlehead.eu/sola-path/privacy/                        |
| Verschlüsselung  | Im Info.plist erledigt (`ITSAppUsesNonExemptEncryption = NO`)   |

## App anlegen (einmalig, von Hand)

Apples API erlaubt kein Anlegen von Apps, daher einmal in App Store Connect: Apps → + → Neue App → iOS, Name „Sola Path“, Primärsprache Deutsch, Bundle-ID `eu.fiddlehead.sola.path` (ist schon registriert), SKU `eu.fiddlehead.sola.path`, Zugriff: Vollzugriff. Danach lädt `fastlane beta` Builds hoch.

## TestFlight

- `fastlane beta notes:"Was zu testen ist"` baut, signiert über den in Xcode angemeldeten Account und lädt hoch (nur interne Tester).
- Interne Tester brauchen keine Beta-Prüfung. Für externe Tester braucht TestFlight die Datenschutz-URL und eine Beta-Prüfung.
- Hinweis für die Testgruppe: Vor dem ersten App-Store-Release kann ein Build das Datenmodell ändern. Bisher sind alle Änderungen additiv, die Daten bleiben erhalten.

## App-Datenschutz

„Daten werden nicht erfasst“ („Data Not Collected“). Die App hat keinen Server; Koordinaten gehen nur an Apple Karten, das zählt nicht als Datenerfassung durch dich (Apple verarbeitet sie nach eigener Richtlinie). Health-Daten werden nur gelesen und verlassen das Gerät nicht.

## Altersfreigabe

Alle Fragen „Nein/Keine“ → 4+.

## Screenshots

`appstore/screenshots/<sprache>/` (6,9-Zoll, 1320 × 2868). Im Simulator mit Beispieldaten aufnehmen:

```bash
xcrun simctl launch booted eu.fiddlehead.sola.path -demoData -onboardingCompleted YES -AppleLanguages '(de)' -tab stats
xcrun simctl io booted screenshot appstore/screenshots/de-DE/02-stats.png
```

`-demoData` gibt es nur in Debug-Builds.

## Prüfungshinweise

`metadata/review_information/notes.txt` erklärt „Immer“ für den Standort. Die Telefonnummer kommt aus `ASC_REVIEW_PHONE` (siehe `fastlane/Fastfile`).
