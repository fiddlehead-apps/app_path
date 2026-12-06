# Google Timeline export formats

v1 imports the on-device Timeline export from Google Maps (Settings → Personal content → Export Timeline data). Until phase 1 checks the author's own file, the importer reads both structures known from community write-ups; once the author's structure is confirmed, the other adapter branch can be deleted (design decision: one import format).

## Android-style object (`semanticSegments`)

```json
{
  "semanticSegments": [
    { "startTime": "2024-05-01T08:00:00.000+02:00", "endTime": "…", "startTimeTimezoneUtcOffsetMinutes": 120,
      "visit": { "topCandidate": { "placeId": "…", "semanticType": "HOME", "placeLocation": { "latLng": "48.1371°, 11.5754°" } } } },
    { "startTime": "…", "endTime": "…",
      "activity": { "start": { "latLng": "…" }, "end": { "latLng": "…" }, "distanceMeters": 1530.5, "topCandidate": { "type": "IN_SUBWAY" } } },
    { "startTime": "…", "endTime": "…", "timelinePath": [ … ] }
  ],
  "rawSignals": [ … ],
  "userLocationProfile": { "frequentPlaces": [ { "placeId": "…", "placeLocation": "48.1°, 11.5°", "label": "HOME" } ] }
}
```

## iPhone-style array

```json
[
  { "startTime": "2024-06-02T09:00:00.000+01:00", "endTime": "…",
    "visit": { "topCandidate": { "placeID": "…", "semanticType": "Unknown", "placeLocation": "geo:51.507400,-0.127800" } } },
  { "startTime": "…", "endTime": "…",
    "activity": { "start": "geo:…", "end": "geo:…", "distanceMeters": "2400.0", "topCandidate": { "type": "walking" } } }
]
```

Differences the adapter handles: `placeId` vs `placeID`, `"48.1°, 11.5°"` vs `"geo:48.1,11.5"`, coordinates as a string or as `{ "latLng": … }`, numbers as numbers or strings, activity types upper-case with underscores or lower-case with spaces.

Rejected with a message: zip files (unzip first), legacy Takeout "Semantic Location History" folders, `Records.json`, anything without visits or activities.

## Author's file (phase 1)

- Structure:
- Activity types found that `GoogleModeMapping` doesn't list:
- Sample (redacted):
