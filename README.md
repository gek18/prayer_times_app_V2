# أوقات الصلاة - Salat Time

Salat Time is a Flutter and Dart app from StructaCode for Arabic-speaking users on Android and iOS. Its Solar Precision interface shows the five daily prayers and sunrise on a live timeline, with a countdown to the next event. The app uses Arabic typography and a right-to-left layout throughout.

## Availability

- **Android** — [Get Salat Time on Google Play](https://play.google.com/store/apps/details?id=com.wisam.salatTime). The owner confirmed public availability on 15 December 2026.
- **iOS** — Version 1.0.0 (Build 5) was submitted for App Review on 13 December 2026. Approval was still pending on 15 December.
- **Screenshots and product details** — Visit StructaCode in [Arabic](https://structacode.dev/apps/salat/) or [English](https://structacode.dev/en/apps/salat/). The app itself runs in Arabic only.

Salat Time is free with ads and requires no account. It has no subscriptions or in-app purchases.

## Planning the day

- Choose a city or use the device’s location. Preview how a new location or calculation method changes the schedule before applying it.
- Use the regional default or select one of five methods — Turkey, Muslim World League, Umm al-Qura, Egyptian or Karachi. Adjust the Asr school, high-latitude rule and individual prayer offsets.
- Set local prayer reminders and choose notification sounds. Sunrise appears on the timeline without a prayer alert.
- Find the Qibla with a compass on supported devices and read the bundled Arabic *Hisn al-Muslim* supplications.
- Choose light, dark or system appearance.

Once a usable location is set, routine prayer calculations and bundled supplications work offline. Geocoding, advertising and consent flows may require connectivity.

## How the schedule works

The app calculates prayer times locally using [Adhan and a partial-event adapter](lib/data/services/prayer_calculation.dart). The adapter evaluates each event independently. For example, if twilight never reaches the required angle, the app can still retain available events such as sunrise and Maghrib. It distinguishes astronomical times, high-latitude estimates, fixed intervals and unavailable events. See [incomplete astronomical days](docs/3b3c1_event_repair.md).

- **Local dates** — [Coordinate lookup](lib/data/services/prayer_location_zone.dart) resolves the selected location’s IANA time zone. The schedule follows that location’s civil date and daylight saving transitions even when the phone is in another zone.
- **Ramadan** — Under Umm al-Qura, Isha is scheduled 120 minutes after astronomical sunset during Ramadan. The [calendar policy](lib/data/services/umm_al_qura_ramadan.dart) uses recorded dates for 2023–2026 and predicted dates for other years.

## Reminder reliability

The [reconciler](lib/data/services/prayer_notification_reconciler.dart) uses stable notification IDs and normally keeps existing requests while preparing replacements. On Android, a [shared lock](lib/data/services/prayer_sync_lock.dart) serializes updates across Flutter engines so foreground changes and [background refreshes](lib/data/services/prayer_background_work.dart) can coordinate through persisted preferences.

The Android [notification service](lib/data/services/notification_service.dart) falls back to inexact alarms when exact-alarm permission prevents exact scheduling. A [native receiver](android/app/src/main/kotlin/com/example/prayer_times_app/NotificationRecoveryReceiver.kt) initiates recovery after reboot or app updates. Migrating native audio resources follows a separate path that cancels affected requests before refilling the schedule. Gaps are possible, and delivery timing depends on the operating system.

## Code map

Riverpod connects the Flutter screens to a [prayer view model](lib/presentation/viewmodels/prayer_viewmodel.dart) built on `ChangeNotifier`. The view model coordinates location, calculation preferences and notifications.

- [lib/presentation](lib/presentation/) — screens, comparison views and timeline widgets.
- [lib/data](lib/data/) — repositories, local preferences, Adhan calculations, time zones and notification scheduling.
- [lib/core](lib/core/) — themes, adaptive layout, permission prompts and [AdMob consent management](lib/core/services/ads_consent_coordinator.dart).
- [Android](android/app/src/main/) and [iOS](ios/Runner/) — native platform integrations and notification sounds.
- [lib/l10n](lib/l10n/) — localization resources. The [app entry point](lib/main.dart) currently enables Arabic only.
- [test](test/) and [tool](tool/) — regression suites and calculation comparison tools.

## Run a development build

Use [Flutter](https://docs.flutter.dev/) 3.47.9 stable with Dart 3.13.7 to match the validation environment. For Android, install SDK Platform 36 and JDK 17. For iOS, use macOS with Xcode and CocoaPods. The iOS workflow specifies Xcode 26.4 and CocoaPods 1.16.2, with an iOS 15.0 deployment target.

From the repository root, connect a development device and run the following. Keep test ads enabled during development.

```sh
flutter doctor
flutter pub get
flutter devices
flutter run --dart-define=ADMOB_TEST_MODE=true
```

## Quality checks

At [`27b2d0c`](https://github.com/gek18/prayer_times_app_V2/commit/27b2d0c4027edbd8573dd40ae258b708cc12d99a), an isolated export of all 382 tracked files passed static analysis with zero diagnostics. **680 tests passed across 54 suites**, with zero failures or skips. This historical result covers that source snapshot. Store artifacts have separate validation records.

Coverage includes [comparisons with USNO solar events and a published Istanbul timetable](test/prayer_engine_independent_reference_test.dart), [polar conditions](test/polar_characterization_test.dart), [notification recovery](test/prayer_notification_recovery_test.dart) and [settings persistence](test/settings_persistence_reliability_test.dart).

```sh
flutter analyze --no-pub
flutter test --no-pub --dart-define=ADMOB_TEST_MODE=true --machine
```

## Release records and rights

The [release register](docs/releases/README.md) distinguishes the [Android RC3 source equivalent](docs/releases/android-1.0.0-build-4-rc3.md) from the [iOS Build 5 signed source](docs/releases/ios-1.0.0-build-5.md). Both the Android application ID and the iOS bundle identifier are `com.wisam.salatTime`.

See the [asset notices](docs/third_party_assets.md), [font notices](docs/third_party_fonts.md) and [supplication source](docs/hisn/SOURCE.md). Rights for the Madinah recording remain unresolved. This README grants no software or asset redistribution rights.
