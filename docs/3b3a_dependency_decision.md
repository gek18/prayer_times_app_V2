# 3B-3A: coordinate timezone dependency decision

Date: 2026-11-15. This is the **pre-approval dependency decision** recorded before implementation. The subsequent implementation and verification are documented in `3b3a_implementation_report.md`.

## Verified dependency results

| Isolated solver input | Result |
| --- | --- |
| `flutter_local_notifications 19.5.0` + `timezone 0.10.1` + `timezone_finder 1.0.2` | Impossible: FLN requires `timezone ^0.10.0`; finder requires `^0.11.2`. |
| Same FLN/timezone + `timezone_finder 0.2.0` | Also impossible: older finder requires `timezone >=0.11.1 <1.0.0`. |
| `flutter_local_notifications 20.1.0` + `timezone ^0.11.2` + finder 1.0.2 | Impossible: FLN 20.1.0 still requires `timezone ^0.10.0`. |
| `flutter_local_notifications 21.0.0` + `timezone 0.11.2` + finder 1.0.2 | **Resolved** in an isolated Flutter package. This is the smallest tested compatible FLN release. |
| Existing FLN 19.5.0 + timezone 0.10.1 + `lat_lng_to_timezone 0.2.0` | **Resolved** in the isolated package; no notification/toolchain change. |

No `dependency_overrides` were used. The isolated probe lives in `tool/3b3_dependency_probe`; its final pubspec/lock demonstrates the legacy option. The compatible FLN 21 resolution was also run and recorded above, but not applied to the app.

## Upgrade scope and risks

FLN 21.0.0 is a **major upgrade** from 19.5.0. Its changelog sets minimum Flutter 3.38.1/Dart 3.10, Android API 24, iOS 13, Android compileSdk 36, and Android Gradle Plugin 8.11.1. Version 20 changed `initialize`, `show`, `cancel`, and `zonedSchedule` from positional to named arguments; the app calls all four and would need mechanical changes in `NotificationService`. The installed Flutter is 3.38.6/Dart 3.10.7, the current Flutter default app minSdk is 24, `ios/Podfile` is already 13, and app compileSdk is already 36. Thus the recorded app configuration would not lose Android/iOS OS-version support, but the notification API and build system do change. [FLN 21 changelog](https://pub.dev/packages/flutter_local_notifications/versions/21.0.0/changelog).

The app currently has AGP **8.7.0** and Gradle wrapper **8.10.2**. FLN 21 itself builds with AGP **8.11.1**, for which the Android documentation lists Gradle **8.13** as minimum. Its own package documentation recommends the application use at least the plugin's AGP version. This requires changing `android/settings.gradle.kts` and `android/gradle/wrapper/gradle-wrapper.properties`, then rebuilding/rechecking notification scheduling and WorkManager. It is not merely a pubspec update. [Android AGP/Gradle compatibility](https://developer.android.com/build/releases/about-agp), [FLN 21 package](https://pub.dev/packages/flutter_local_notifications/versions/21.0.0).

The FLN 19.5.0 and 21.0.0 library manifests both declare only `VIBRATE` and `POST_NOTIFICATIONS`. `timezone_finder` is Dart-only and requests no Android permission. The existing debug merged manifest (built 2026-11-14) includes the application's existing exact alarm, location, boot, wake-lock and network permissions. This is **baseline only**; no post-upgrade merged manifest or background-isolate smoke test exists yet. The candidate upgrade changes the Linux/Windows notification subpackages as well; iOS 13 support is unchanged. WorkManager's dependency resolution worked in the existing app, but its runtime compatibility with FLN 21 needs a debug build and a real worker run.

## Offline lookup choice

`timezone_finder 1.0.2` is preferred technically: its land polygons have a documented `2026f` boundary release, the matching `timezone 0.11.2` package contains tzdb `2026e`, and the earlier 19-point sample (including borders and multi-zone countries) yielded 19 exact IDs. The package can run offline and has an explicit `null` result for unsupported water points. Its boundary data are ODbL: the app would need the required OpenStreetMap/Timezone Boundary Builder attribution and license access. The prior isolated Windows AOT probe grew by **5,661,696 bytes** and about **14.5 MB RSS** after first lookup; those are not Android/iOS measurements. The installed boundary container is 4,214,958 bytes. Store a verified zone ID with the location snapshot and look up polygons only when the coordinates change; WorkManager should use that stored ID without loading the polygon index or GPS. [Finder package and license guidance](https://pub.dev/packages/timezone_finder).

`lat_lng_to_timezone 0.2.0` keeps FLN 19.5.0 and timezone 0.10.1. It also returned 19/19 exact IDs in the earlier sample, is offline, and its generated Dart source is about 2.17 MB. However it was last published about five years ago, gives no current boundary release/update path, and 19 samples cannot establish accuracy on global borders or future jurisdiction changes. Its own documentation describes hard-coded polygons and uncertain source recency. It is a lower-integration-risk **short-term option**, but a higher long-term correctness risk for a prayer app whose priority is global accuracy. [Version history](https://pub.dev/packages/lat_lng_to_timezone/versions), [package documentation](https://pub.dev/documentation/lat_lng_to_timezone/latest/).

The current debug APK is **211,428,111 bytes** (built 2026-11-14, before 3B-3A). No candidate app APK was built, so no Android APK size delta or mobile battery/RSS result exists. No Android SDK device or iOS build was exercised in this decision pass.

## Proposed implementation if FLN 21 route is authorized

1. Upgrade FLN to exactly 21.0.0, timezone to ^0.11.2, finder to 1.0.2; update only the necessary Android Gradle versions. Keep `adhan 2.0.0+1` production and `adhan_dart 2.0.1` dev-only.
2. Move notification API calls to named parameters. Preserve the existing notification reconciliation, exact-alarm fallback, channels, and WorkManager architecture. Build Android Debug and inspect the merged manifest before accepting the upgrade.
3. Resolve IANA from each GPS/manual coordinate using `findLocation(longitude, latitude)`. Persist coordinates and zone ID atomically; validate the zone against `timezone` data when reading. Do not silently fall back to the device zone. For unresolved land/water/invalid data, show a specific state and offer a manual location correction. Existing legacy snapshots need one offline lookup/migration before calculation or scheduling.
4. Use that saved zone for local date, daily calculation, display, next prayer and scheduling. Store prayer instants as UTC. WorkManager reads the saved zone and settings only. Do not use fixed offsets or GPS in the worker.
5. Add tests for TR/DE/SA, US/Canada, Australia, multiple-zone and border sites, device/location mismatch and date rollover, both DST transitions, manual changes, cached offline startup, new scheduling, and worker reuse of the zone. Compare displayed UTC prayer instants with pending notifications. Test null lookup and corrupt snapshot. Check actual Android runtime scheduling after a debug build.

## Current validation

- `flutter test --no-pub --reporter compact`: **72/72 passed** against the unchanged app.
- `flutter analyze --no-pub`: **16 existing info lints**, no errors/warnings; command exits 1.
- At this pre-approval checkpoint no production files had been changed. No Release or AAB was built.
