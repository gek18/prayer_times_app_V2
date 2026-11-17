# 3B-3B — Ramadan prayer-time audit

Date: 2026-11-15. Production remains on `adhan 2.0.0+1`, version `3.2.0+2`.

## Evidence and decision

The installed `adhan` preset uses an 18.5° Fajr angle and a 90-minute Isha interval. Its [package documentation](https://pub.dev/packages/adhan/versions/2.0.0%2B1) calls for a 30-minute Isha adjustment in Ramadan. The preset does not identify Ramadan. Saudi Ministry of Islamic Affairs instructions reported by the [Saudi Press Agency](https://www.spa.gov.sa/809372) describe a two-hour Maghrib-to-Isha interval during Ramadan. The adjustment is therefore applied only to the Umm al-Qura method, by setting its Isha interval to 120 minutes before `adhan.PrayerTimes` calculates the day. Existing per-prayer user offsets still apply once. No Fajr or Maghrib offset was added.

Confirmed Saudi month boundaries are embedded as date intervals, with the first day inclusive and the first Shawwal day exclusive:

| Hijri year | First Ramadan | First Shawwal | Announcement |
| --- | --- | --- | --- |
| 1444 | 2023-03-23 | 2023-04-21 | [Ramadan](https://www.spa.gov.sa/w1874455), [Shawwal](https://www.moj.gov.sa/english/MediaCenter/News/Pages/SupremeCourtNewsDetails.aspx?itemId=23) |
| 1445 | 2024-03-11 | 2024-04-10 | [Ramadan](https://www.spa.gov.sa/en/w2062566), [Shawwal](https://www.spa.gov.sa/en/N2081613) |
| 1446 | 2025-03-01 | 2025-03-30 | [Ramadan](https://www.spa.gov.sa/w2272518), [Shawwal](https://www.spa.gov.sa/fr/N2290426) |
| 1447 | 2026-02-18 | 2026-03-20 | [Ramadan](https://spa.gov.sa/fr/N2516831), [Shawwal](https://spa.gov.sa/fr/N2541066) |

For all other years, the existing `hijri 3.0.0` bundled Umm al-Qura conversion predicts Ramadan. This keeps the app offline and automatic, but **cannot guarantee a future Saudi moon-sighting decision or another country's official calendar**. A dated official calendar feed with authenticated updates would be needed for that guarantee. The `hijri` package's own documented data range ends in 1500 AH / 2077 CE; dates outside that range need separate handling before the app could claim support there.

The 3B-2 [AlAdhan sample](3b2_ramadan_reference.csv) still returns a 120-minute interval on 2025-03-30 while labeling that date 1 Shawwal. The Supreme Court announced that day as Eid. The regression test now records this source disagreement instead of extending Ramadan into Shawwal. The sample's Fajr and Maghrib remain within one displayed minute of the production result.

## Before and after

| Makkah civil date | Before: Maghrib-to-Isha | After | Reason |
| --- | ---: | ---: | --- |
| 2025-02-28 | 90 min | 90 min | Sha'ban |
| 2025-03-01 | 90 min | 120 min | First Ramadan |
| 2025-03-10, 2025-03-20, 2025-03-29 | 90 min | 120 min | Ramadan |
| 2025-03-30 | 90 min | 90 min | First Shawwal per Saudi announcement |

The prayer day is calculated from the selected location's local civil date and stored IANA zone. Display, countdown, foreground notifications, and WorkManager's cached-location refresh all call the same prayer calculation path. No new network call, periodic task, location lookup, or user setting was added. Existing manual Fajr and Isha offsets remain available but are not required for Ramadan.

## Verification

- Confirmed boundaries, two days on each side, were tested across 1444–1447 AH; Fajr, Maghrib, other methods, and manual offsets were compared with direct `adhan` results.
- Notification timestamps were checked against the calculated instants across each year's boundaries. A Makkah countdown test checks the displayed Isha instant during Ramadan.
- `flutter test --no-pub`: **90/90 passed**, including the new countdown test.
- `flutter analyze --no-pub`: no errors or warnings; 16 existing `info` diagnostics in unrelated UI files, so the command exits 1.
- `flutter build apk --debug --no-pub`: succeeded (`app-debug.apk`). Gradle repeated the pre-existing `integration_test` NDK 28.2 versus project NDK 27 advisory; it did not block the build.

Physical Android/iOS tests remain necessary for actual alarm delivery, device time-zone behavior, and background execution. No Release or AAB was produced.
