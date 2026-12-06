# Device tests

Manual checklist for the author's iPhone, run before each TestFlight build that changes Capture, Pipeline or the store. Record the date, build and result for each row in `docs/Spikes.md` when it fails.

| # | Test | Steps | Expected |
| --- | --- | --- | --- |
| 1 | First launch (CUJ 1) | Delete the app, install, go through onboarding allowing everything. | Each permission is explained before iOS asks; Home can be set on the map; Status shows "Recording". |
| 2 | Normal day (CUJ 2) | Carry the phone through a day without opening the app. | In the evening the timeline shows the visits and legs; places are named; legs have distances. |
| 3 | Correcting (CUJ 3) | Relabel a leg to Train from the timeline (two taps); rename a place. | The leg shows Train and a new distance; future visits to the place show the new name. |
| 4 | Google import (CUJ 4) | Export from Google Maps on the phone, import in Settings. | Visits appear as batches are saved; names fill in over time; a second import adds nothing. |
| 5 | Friend's place (CUJ 5) | Tag a person on a visit and mark their place; visit again for 10+ minutes. | One notification with the last date and the total, possibly late. |
| 6 | Arriving in a city (CUJ 6) | Travel to a city visited before (or imported). | One "Welcome back" notification per city stay; none for the home city. |
| 7 | Weekly recap (CUJ 7) | Wait for Sunday 19:00 with visits that week. | One recap notification; tapping opens the week's statistics. |
| 8 | Restore (CUJ 8) | Restore a device backup to another iPhone. | All history is there; Status says if location permission must be granted again. |
| 9 | Export (CUJ 9) | Settings → Export. | A JSON and a GPX file in the share sheet. |
| 10 | Force-quit | Swipe the app away, then move more than 1 km. | Visit and significant-change events still relaunch the app (check the wake log in Diagnostics). |
| 11 | Reboot before first unlock | Reboot, move without unlocking, then unlock. | Events from before the unlock appear after it (buffer drained); no duplicates. |
| 12 | Permission downgrade | Set location to "While Using", later back to "Always". | A gap "Location access turned off" for that time; Status explains. |
| 13 | Approximate location | Turn Precise Location off. | Status warns that places are blurred; recording continues. |
| 14 | Airplane mode abroad | Fly with airplane mode on; land; turn it off later. | Places stay "Naming…" while offline and get names once online; none end as "Unnamed place" because of the flight (B3). |
| 15 | Pause | Pause recording in Settings for an hour. | A gap "Recording paused" for that hour; nothing recorded during it. |
| 16 | Battery | 7 days of normal use. | Daily cost ≤ 3% of a full charge on average, no day above 5% (share × total drain from Settings → Battery). |
