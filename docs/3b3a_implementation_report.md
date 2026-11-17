# 3B-3A: coordinate-derived IANA time zones

Date: 2026-11-15. The production prayer library remains `adhan 2.0.0+1`; the calculation-method and Ramadan policies were not changed. Version `3.2.0+2`, application ID, signing, AdMob IDs, and release configuration were preserved. No Release or AAB was built.

## Dependencies and build tools

| Item | Result |
| --- | --- |
| Flutter / Dart | Installed Flutter 3.38.6 / Dart 3.10.7. |
| JDK | `java -version` in the shell is Oracle JDK 24.0.2; Flutter doctor uses Android Studio OpenJDK **21.0.8** for Android builds. |
| Prayer library | `adhan 2.0.0+1` remains a main dependency; `adhan_dart 2.0.1` remains **dev-only** for comparison tests. |
| Notifications | `flutter_local_notifications 21.0.0`, with its required Linux/Windows/platform-interface transitive upgrades. Public calls to `initialize`, `show`, `zonedSchedule`, and `cancel` now use named parameters. |
| Time zones | `timezone 0.11.2` with `latest_all` tzdb (installed data version 2026e); `timezone_finder 1.0.2` with boundary release 2026f. `findLocation` receives **longitude then latitude**. |
| Android tools | AGP 8.11.1, Gradle 8.13; `compileSdk` remains 36, targetSdk 36, minSdk 24. Existing desugaring 2.1.5 and Java/Kotlin target 17 were sufficient. iOS Podfile and plugin both require iOS 13. |

`flutter pub get` succeeded. No other direct dependency was upgraded. The first debug build hit a Gradle Jetifier `Java heap space` failure at the old 2 GB heap. The project now allows 4 GB with at most two Gradle workers; subsequent Android Debug builds succeeded. The build continues to warn that `integration_test` requests NDK 28.2 while the app pins NDK 27; this warning did not prevent Debug and was not changed without need. [FLN 21 changelog](https://pub.dev/packages/flutter_local_notifications/versions/21.0.0/changelog), [Android AGP/Gradle compatibility](https://developer.android.com/build/releases/about-agp).

## Location, calendar date, and scheduling

`PrayerLocationZone.forCoordinates(latitude, longitude)` resolves an offline IANA ID through `timezone_finder`. It initializes `timezone/data/latest_all.dart` once per isolate. An unsupported water point, invalid coordinate, or missing ID produces an explicit failure; the device zone is never silently used for prayer calculation. The local device-zone fallback in app bootstrap was changed from Istanbul to UTC for device-only UI state. The headless WorkManager path initializes tzdb directly and no longer needs the device-zone plugin, GPS, or network.

`LocationRepository` saves the verified zone ID in the same JSON snapshot as latitude, longitude, city, country, and manual/GPS selection. Earlier snapshots are migrated offline on first read. A valid saved ID is reused on later launches and in WorkManager without loading polygon boundaries again; an invalid ID is re-resolved from the same coordinates. A fresh GPS reading is checked against the boundary even when it is within 100 m of the previous point, so a short move across a border cannot be suppressed by distance alone. A previously verified zone can be reused if an identical GPS coordinate is seen and lookup fails. Otherwise the old snapshot/schedule remains and the UI presents manual correction rather than substituting the phone's zone.

The view model derives the **location's** date from the saved IANA rules, calculates today and tomorrow for that date, and presents UTC instants in the saved zone. The same saved zone and calculation settings are consumed by the foreground scheduler and WorkManager. `PrayerNotification` now carries its zone ID; `zonedSchedule` receives `TZDateTime` constructed in that zone, and its stable ID includes the zone. This causes a zone change to reconcile pending requests even when two zones happen to share the same UTC offset. The current reconciler, exact-alarm check/fallback, channel IDs/sounds, WorkManager periodic registration, and same-instant prayer merge were preserved.

## Verification

- **`flutter test --no-pub`: 86/86 passed.** This includes all previous reference, reconciliation, partial-failure, simultaneous-prayer, WorkManager, and widget tests plus the new timezone cases.
- IANA tests: the previous **19/19** city/border samples and four added Maastricht/Aachen/San Diego/Tijuana samples returned expected IDs. Cases cover Turkey, Germany, Saudi Arabia, US, Canada, Australia and multi-zone countries. Tests also cover a device/location date mismatch, Berlin/Detroit/Sydney DST changes, manual versus cached GPS selection, offline migration and reload, missing/invalid zones, headless stored-zone use, and replacement requests after crossing Detroit/Windsor. Existing tests compare displayed prayer instants with scheduled notification instants, including southern locations and midnight.
- **`flutter analyze --no-pub`:** no errors or warnings; **16 existing `info` lints** in application files, so the command exits 1.
- **`flutter build apk --debug --no-pub`: succeeded.** This compiles the FLN 21 Android API and upgraded Gradle toolchain. No Android phone/emulator appeared in `flutter devices`; real alarm delivery, channel playback, exact-alarm denial, reboot recovery, and OEM battery behavior remain untested on hardware. No iOS build was possible on this Windows machine.
- Merged Android Debug Manifest: minSdk **24**, targetSdk **36**; retains `POST_NOTIFICATIONS`, `VIBRATE`, `RECEIVE_BOOT_COMPLETED`, `SCHEDULE_EXACT_ALARM`, `WAKE_LOCK`, existing fine/coarse location and network/AdMob permissions. It includes `ScheduledNotificationReceiver`, `ScheduledNotificationBootReceiver`, `WorkManagerInitializer`, `SystemJobService`, and `RescheduleReceiver`. It does **not** include `FOREGROUND_SERVICE_DATA_SYNC` or background-location permission. No source `AndroidManifest.xml` change was needed in this phase. The merged manifest still contains WorkManager's `SystemForegroundService` component, but the app does not register foreground or expedited work and no foreground-service permission was added.

### Size and performance

| Measurement | Result and limit |
| --- | --- |
| Prior available Android Debug APK | 211,428,111 bytes (built 2026-11-14 before 3B-3A). |
| Final Android Debug APK | **252,036,316 bytes**, +40,608,205 bytes (about 38.73 MiB). A second unchanged build reproduced the larger size within 143 bytes; the new debug `kernel_blob.bin` was the dominant archive entry. This comparison includes changed dependencies and build tools, and does **not** predict a release APK/AAB size. |
| Offline boundary lookup on Windows Dart JIT | First lookup about **44 ms**; 20,000 warm lookups **182 ms** total, about **9.1 µs** each. The benchmark process RSS was about 287 MB after cold lookup, but this is the entire JIT process, not incremental app memory. |
| Earlier isolated Windows AOT CLI estimate | Adding finder increased executable size by about 5.66 MB and post-lookup RSS by about 14.5 MB. This is not a mobile measurement. |

No GPS lookup or polygon search runs on the one-second countdown. A boundary lookup runs only when saving a new GPS/manual coordinate or migrating an old snapshot; WorkManager reads the stored ID. The package's embedded boundary index is about 4.2 MB before compilation. Mobile memory, first-launch latency, and battery usage require hardware profiling.

## License and remaining limits

The boundary database is derived from OpenStreetMap/Timezone Boundary Builder under **ODbL 1.0**, separately from the package's MIT source license. The required attribution and license URL were registered in Flutter's `LicenseRegistry`, and a “التراخيص ومصدر المناطق الزمنية” entry opens the license page from settings. The home design was unchanged. [Package licensing instructions](https://pub.dev/packages/timezone_finder).

The polygon dataset describes current boundaries; future border and legal clock changes require package/tzdb updates. Very near a border, GPS measurement error can still select the wrong side, even when the polygon lookup itself is correct. Open-ocean locations intentionally remain unresolved. The app's manual place search uses the existing platform geocoder and may need network; once coordinates and zone are cached, prayer calculation and background refresh work offline. The user should test sound channels, exact/inexact alarms, reboot, and 12-hour WorkManager renewal on an Android phone before treating notification delivery as verified. iOS scheduling likewise needs a macOS build and device test.

### Modified in this implementation

- Dependency/build: `pubspec.yaml`, `pubspec.lock`, `android/settings.gradle.kts`, `android/gradle/wrapper/gradle-wrapper.properties`, `android/gradle.properties`.
- Time-zone/storage/scheduling: `lib/data/repositories/location_repository.dart`, `lib/data/services/prayer_location_zone.dart`, `lib/data/services/local_timezone.dart`, `lib/data/services/notification_service.dart`, `lib/data/services/prayer_schedule.dart`, `lib/data/services/prayer_background_work.dart`, `lib/presentation/viewmodels/prayer_viewmodel.dart`.
- Attribution/correction UI: `lib/data/services/timezone_boundary_license.dart`, `lib/main.dart`, `lib/presentation/settings/app_settings_page.dart`, `lib/presentation/home_page.dart`.
- Tests: `test/prayer_location_zone_test.dart`, `test/prayer_calculation_engine_test.dart`, `test/prayer_notification_reconciler_test.dart`, `test/prayer_schedule_test.dart`, `test/prayer_viewmodel_refresh_test.dart`, `test/widget_test.dart`.
