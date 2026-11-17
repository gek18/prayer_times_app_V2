# 3B-3C-1 — Event timeline and incomplete astronomical days

## Files changed

- Production: `lib/data/services/prayer_calculation.dart`, `lib/data/services/prayer_event_timeline.dart` (new), `lib/data/services/prayer_schedule.dart`, `lib/data/services/prayer_notification_reconciler.dart`, `lib/data/services/prayer_background_work.dart`, `lib/presentation/viewmodels/prayer_viewmodel.dart`, and `lib/presentation/home_page.dart`.
- Regression tests: `test/prayer_event_timeline_test.dart` (new), `test/polar_characterization_test.dart`, `test/prayer_background_work_test.dart`, and `test/prayer_notification_reconciler_test.dart`.
- This implementation report: `docs/3b3c1_event_repair.md` (new). The prior `docs/3b3c_polar_report.md` remains the pre-fix audit.

## Implemented behavior

The production display and notification scheduler now consume `PrayerEventTimeline`. It calculates the location's previous civil date, current civil date, and a bounded future window, then sorts available events by their actual UTC instants. Every event keeps its originating prayer date, prayer type, IANA zone, and stable identity. The display uses a three-date window; the notification scheduler uses ten dates (yesterday through eight days ahead) and retains its existing 48 Android / 30 iOS request limits. The one-second countdown reads the prepared timeline and performs no astronomical calculations.

`PrayerDayResult` has an independent `PrayerTimeResult` for each event. The origin is `astronomical`, `fixedInterval`, `highLatitudeEstimate`, or `unavailable`. It retains the raw astronomical sign when present, and stores the calculation method's minute adjustment separately from the user's adjustment. The fixed 90/120-minute Umm al-Qura Isha is classified as an interval, never as an observed twilight sign. A missing astronomical event has no fabricated timestamp.

When the complete `adhan 2.0.0+1` calculation succeeds, its six UTC instants remain authoritative and unchanged. When it needs a missing *tomorrow* sunrise or a polar sunrise/sunset, the partial adapter asks the same pinned adhan solar model for each independent sign. It does not apply a new polar estimate. A finite Asr that is not after transit or is not before a real sunset is individually unavailable (`inconsistent_solar_geometry`), without suppressing valid Dhuhr or other events. The compatibility `prayerTimesForDate` API still reports its historical whole-day failure; production UI and scheduling now use the partial result.

The view model obtains today's display result and its countdown from the same timeline. A post-midnight prayer from yesterday is labeled “من أمس” in the countdown and does not highlight today's row. A missing row displays `--:--`; existing “تقديري” labels remain for high-latitude bounds. No additional setting was added.

Notifications are selected from the same event identities, with reminders anchored to the matching Fajr identity. The scheduler combines prayers at exactly the same UTC instant into one audible notification after retaining both identities. It groups before applying the OS request cap. The reconciler still installs and verifies replacements under the existing cross-isolate lock before cancelling stale requests. A planned but unavailable event is absent from the desired set, so an old notification for a superseded location or method is removed after successful reconciliation. Failed OS scheduling rolls back new requests and preserves the old set.

WorkManager now treats an expected partial polar day as a successful refresh. It retries platform, I/O, timeout, lock, and typed notification scheduling failures; deterministic calculation/configuration errors and programming errors finish with `invalid_state` instead of requesting indefinite backoff. It still reads the saved location and IANA zone, without GPS or new permissions.

## Before and after

| Case | Before | After |
| --- | --- | --- |
| Normal complete days at the nine audit sites on both 2025 equinoxes and solstices | `adhan` six-event result | **0 minutes difference** for every event on every date where the old calculation succeeded. |
| Berlin, 2025-06-21 | Seventh: Fajr 03:42, Isha 22:35; angle: 02:34/23:35; half-night: 01:08/next-day 01:08 | Exactly the same three results; their policy differences are regression assertions. |
| Reykjavik, 2025-06-21 Isha | 2025-06-22 00:29 local, but omitted from the next-day countdown and new notification window | Same 00:29 instant; retained with prayer date June 21 in both countdown and notification window after midnight. |
| Kiruna, 2025-05-27 | Whole day fails because May 28 sunrise is missing | May 27 natural sunrise, Maghrib, Dhuhr and other valid independent events remain available; missing dependent events have no timestamp. |
| McMurdo, 2025-04-20 | Whole day fails an ordering check | Dhuhr and other valid events remain; Asr, calculated one minute before Dhuhr, is individually unavailable. No time is moved. |
| Polar day in a notification horizon | Entire replacement fails and WorkManager retries | Valid events continue to be scheduled. Missing events produce no alarm and do not request a retry. |

The existing high-latitude night bounds still cap astronomical Fajr/Isha when the library does so, including the documented Berlin 2025-03-20 case. Their origin is now recorded explicitly as an estimate and the original astronomical sign remains in the result. Altering that *selection policy* awaits 3B-3C-2.

## Remaining limits

- No automatic polar nearest-place/day, MWL local-relative, or Diyanet estimation was introduced. Prayer events without a supported sign or existing policy remain unavailable.
- The pinned adhan release has no public partial-event API. The adapter uses its internal `SolarTime` and rounding classes; exact-instant parity tests protect this dependency until a supported API exists.
- Real Android and iOS device verification remains necessary for OS alarm delivery, WorkManager timing, and battery use. Android Debug assembly checks compilation, not device delivery.

## Verification

`flutter test --no-pub` passed **110/110** tests, including the existing Ramadan, IANA and notification suites. `flutter analyze --no-pub` reported no errors or warnings, but retained 16 pre-existing `info` diagnostics and therefore exited with code 1. `flutter build apk --debug --no-pub` completed `assembleDebug` successfully. Gradle printed a non-blocking NDK-version advisory for the existing `integration_test` plugin; no Android configuration was changed for this task. No Android manifest/component, package version, application ID, signing, AdMob, Release, or AAB change was made.
