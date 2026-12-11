import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/core/services/first_launch_setup.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_screen.dart';
import 'package:prayer_times_app/core/services/native_dialog_coordinator.dart';
import 'package:prayer_times_app/core/services/notification_permission_coordinator.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_notification_scheduler.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;

const _istanbul = LocationData(
    latitude: 41.0082,
    longitude: 28.9784,
    city: 'Istanbul',
    countryCode: 'TR',
    zoneId: 'Europe/Istanbul');

/// Records the launch chain so tests can assert order and prompts.
class _Chain {
  _Chain({
    this.locationMissing = true,
    this.exactNeeded = true,
    this.exactGranted = true,
  });

  bool locationMissing;
  bool exactNeeded;
  bool exactGranted;
  final log = <String>[];

  Future<void> run(FirstLaunchSetup setup) => setup.run(
        beforeLocation: () async => log.add('history'),
        savedLocationMissing: () async => locationMissing,
        detectLocation: ({required bool requestPermission}) async =>
            log.add('location(prompt: $requestPermission)'),
        afterLocation: () async => log.add('notifications'),
        exactAlarmNeeded: () async => exactNeeded,
        offerExactAlarm: () async {
          log.add('exactOffer');
          return exactGranted;
        },
        onExactAlarmGranted: () async => log.add('reconcile'),
      );
}

class _Repo extends LocationRepository {
  _Repo({this.cached});
  final LocationData? cached;
  Object? failure;
  LocationData gps = _istanbul;
  int requests = 0;
  final prompts = <bool>[];
  int writes = 0;

  @override
  Future<LocationData?> loadCachedLocation() async => cached;

  @override
  Future<LocationData> resolveCurrentLocation(
      {double? oldLat,
      double? oldLon,
      bool forceFresh = false,
      bool requestPermission = true}) async {
    requests++;
    prompts.add(requestPermission);
    if (failure != null) throw failure!;
    return gps;
  }

  @override
  Future<void> persistAppliedLocation(LocationData candidate) async {
    writes++;
    await super.persistAppliedLocation(candidate);
  }
}

class _Notifications implements PrayerNotificationScheduler {
  int schedules = 0;
  @override
  Future<bool> requestPermissions() async => false;
  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {
    schedules++;
  }
}

final _models = <PrayerViewModel>[];

Future<PrayerViewModel> _vm(WidgetTester tester, _Repo repo,
    _Notifications notifications) async {
  final vm = PrayerViewModel(repo, notifications,
      now: () => DateTime.utc(2026, 1, 1, 12),
      loadSettings: () async => const PrayerCalculationPreferences());
  _models.add(vm);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1));
  return vm;
}

void _vmTest(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    try {
      await body(tester);
    } finally {
      for (final vm in _models) {
        vm.dispose();
      }
      _models.clear();
    }
  });
}

void main() {
  setUpAll(timezone_data.initializeTimeZones);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('launch chain', () {
    test('fresh install runs location, notifications, then exact alarm',
        () async {
      final chain = _Chain();
      await chain.run(FirstLaunchSetup());
      expect(chain.log, [
        'history',
        'location(prompt: true)',
        'notifications',
        'exactOffer',
        'reconcile',
      ]);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(FirstLaunchSetup.pendingKey), isNull);
      expect(prefs.getBool(FirstLaunchSetup.locationPromptKey), isTrue);
    });

    test('each step starts only after the previous one settles', () async {
      final location = Completer<void>();
      final log = <String>[];
      final run = FirstLaunchSetup().run(
        beforeLocation: () async {},
        savedLocationMissing: () async => true,
        detectLocation: ({required bool requestPermission}) =>
            location.future,
        afterLocation: () async => log.add('notifications'),
        exactAlarmNeeded: () async => false,
        offerExactAlarm: () async => false,
        onExactAlarmGranted: () async {},
      );
      await Future<void>.delayed(Duration.zero);
      expect(log, isEmpty, reason: 'notifications wait for location');
      location.complete();
      await run;
      expect(log, ['notifications']);
    });

    test('runs once per process even when started twice', () async {
      final chain = _Chain();
      final setup = FirstLaunchSetup();
      await Future.wait([chain.run(setup), chain.run(setup)]);
      await chain.run(setup);
      expect(chain.log.where((e) => e == 'notifications'), hasLength(1));
    });

    test('existing user with a saved location is not onboarded again',
        () async {
      final chain = _Chain(locationMissing: false);
      await chain.run(FirstLaunchSetup());
      expect(chain.log, ['history', 'notifications']);
    });

    test('location prompt is asked once; later launches detect silently',
        () async {
      final first = _Chain(exactNeeded: false);
      await first.run(FirstLaunchSetup());
      final second = _Chain(exactNeeded: false);
      await second.run(FirstLaunchSetup());
      expect(first.log, contains('location(prompt: true)'));
      expect(second.log, contains('location(prompt: false)'));
    });

    test('exact alarm already granted or unsupported is never offered',
        () async {
      final chain = _Chain(exactNeeded: false);
      await chain.run(FirstLaunchSetup());
      expect(chain.log, isNot(contains('exactOffer')));
      expect(
          (await SharedPreferences.getInstance())
              .getBool(FirstLaunchSetup.pendingKey),
          isNull);
    });

    test('declined exact alarm is not reconciled and not offered again',
        () async {
      final chain = _Chain(exactGranted: false);
      await chain.run(FirstLaunchSetup());
      expect(chain.log, isNot(contains('reconcile')));
      final later = _Chain(locationMissing: false);
      await later.run(FirstLaunchSetup());
      expect(later.log, isNot(contains('exactOffer')));
    });

    test('setup interrupted after location resumes at exact alarm only',
        () async {
      // Process death after the location was saved, before the offer.
      SharedPreferences.setMockInitialValues({
        FirstLaunchSetup.pendingKey: true,
        FirstLaunchSetup.locationPromptKey: true,
      });
      final chain = _Chain(locationMissing: false);
      await chain.run(FirstLaunchSetup());
      expect(chain.log, ['history', 'notifications', 'exactOffer', 'reconcile']);
    });

    test('a failing step does not block the later steps', () async {
      final log = <String>[];
      await FirstLaunchSetup().run(
        beforeLocation: () async {},
        savedLocationMissing: () async => true,
        detectLocation: ({required bool requestPermission}) async =>
            throw StateError('gps'),
        afterLocation: () async => log.add('notifications'),
        exactAlarmNeeded: () async => true,
        offerExactAlarm: () async {
          log.add('exactOffer');
          return false;
        },
        onExactAlarmGranted: () async {},
      );
      expect(log, ['notifications', 'exactOffer']);
    });
  });

  group('notification history', () {
    test('a location saved during setup does not suppress the fresh ask',
        () async {
      final dialogs = NativeDialogCoordinator();
      final coordinator =
          NotificationPermissionCoordinator(dialogCoordinator: dialogs);
      await coordinator.captureInstallHistory();
      // First-launch setup persists the detected location next.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('applied_location_snapshot_v1', '{}');
      var requests = 0;
      await coordinator.requestAtFirstLaunch(
        notificationsEnabled: () async => false,
        requestPermissions: () async {
          requests++;
          return true;
        },
        onGranted: () async {},
      );
      expect(requests, 1);
    });

    test('an upgrade with an earlier saved location is still not asked',
        () async {
      SharedPreferences.setMockInitialValues(
          {'applied_location_snapshot_v1': '{}'});
      final coordinator = NotificationPermissionCoordinator();
      await coordinator.captureInstallHistory();
      var requests = 0;
      await coordinator.requestAtFirstLaunch(
        notificationsEnabled: () async => false,
        requestPermissions: () async {
          requests++;
          return true;
        },
        onGranted: () async {},
      );
      expect(requests, 0);
    });
  });

  group('first location', () {
    _vmTest('construction alone never reads the device location',
        (tester) async {
      final repo = _Repo();
      final vm = await _vm(tester, repo, _Notifications());
      expect(repo.requests, 0);
      expect(await vm.savedLocationMissing(), isTrue);
    });

    _vmTest('detection saves and schedules with no preview, times shown',
        (tester) async {
      final repo = _Repo();
      final notifications = _Notifications();
      final vm = await _vm(tester, repo, notifications);
      await vm.detectCurrentLocation(requestPermission: true);
      expect(repo.prompts, [true]);
      expect(repo.writes, 1);
      expect(vm.dayResult, isNotNull);
      expect(vm.city, 'Istanbul');
      expect(vm.isLoading, isFalse);
      expect(vm.errorMessage, isEmpty);
      expect(notifications.schedules, 1);
      expect(await vm.savedLocationMissing(), isFalse);
    });

    _vmTest('a saved location is not replaced and not re-detected',
        (tester) async {
      final repo = _Repo(cached: _istanbul);
      final vm = await _vm(tester, repo, _Notifications());
      expect(await vm.savedLocationMissing(), isFalse);
    });

    for (final (issue, text) in [
      (LocationAccessIssue.permissionDenied, 'تم رفض الوصول إلى الموقع'),
      (
        LocationAccessIssue.permissionPermanentlyDenied,
        'محظور في إعدادات النظام'
      ),
      (LocationAccessIssue.servicesDisabled, 'خدمات الموقع متوقفة'),
    ]) {
      _vmTest('$issue keeps manual choice open and saves nothing',
          (tester) async {
        final repo = _Repo()..failure = LocationAccessFailure(issue);
        final notifications = _Notifications();
        final vm = await _vm(tester, repo, notifications);
        await vm.detectCurrentLocation(requestPermission: false);
        expect(repo.prompts, [false]);
        expect(vm.locationAccessIssue, issue);
        expect(vm.errorMessage, contains(text));
        expect(vm.isLoading, isFalse);
        expect(vm.dayResult, isNull);
        expect(repo.writes, 0);
        expect(notifications.schedules, 0);
      });
    }

    _vmTest('timeout or no fix shows the retryable failure, nothing saved',
        (tester) async {
      final repo = _Repo()..failure = Exception('Failed to get location');
      final vm = await _vm(tester, repo, _Notifications());
      await vm.detectCurrentLocation();
      expect(vm.locationAccessIssue, isNull);
      expect(vm.errorMessage, 'تعذّر تحديد الموقع الحالي.');
      expect(vm.isLoading, isFalse);
      expect(repo.writes, 0);

      repo.failure = null;
      await vm.detectCurrentLocation();
      expect(vm.dayResult, isNotNull);
      expect(vm.errorMessage, isEmpty);
      expect(repo.writes, 1);
    });

    _vmTest('an invalid fix is rejected without a spinner or a saved place',
        (tester) async {
      final repo = _Repo()
        ..gps = const LocationData(
            latitude: 41.0082,
            longitude: 28.9784,
            city: 'Nowhere',
            zoneId: 'Invalid/Zone');
      final vm = await _vm(tester, repo, _Notifications());
      await vm.detectCurrentLocation();
      expect(vm.isLoading, isFalse);
      expect(vm.dayResult, isNull);
      expect(vm.errorMessage, isNotEmpty);
      expect(repo.writes, 0);
    });

    _vmTest('concurrent detections share one location request',
        (tester) async {
      final repo = _Repo();
      final vm = await _vm(tester, repo, _Notifications());
      await Future.wait(
          [vm.detectCurrentLocation(), vm.detectCurrentLocation()]);
      expect(repo.requests, 1);
      expect(repo.writes, 1);
    });
  });

  group('home recovery', () {
    Future<int> pumpHome(WidgetTester tester, PrayerViewModel vm) async {
      var opened = 0;
      var retried = 0;
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('ar', 'SA'),
        supportedLocales: const [Locale('ar', 'SA')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: ThemeData.dark().copyWith(
          extensions: const <ThemeExtension<dynamic>>[
            SalatDesignTokens.dark
          ],
        ),
        home: SolarHomeScreen(
          state: vm,
          viewModel: vm,
          bannerAdBuilder: null,
          onSelectLocation: () {},
          onUseCurrentLocation: () => retried++,
          onOpenSettings: () {},
          onOpenQibla: () {},
          onOpenHisn: () {},
          onOpenDailyDetails: () {},
          onOpenLocationSettings: () => opened++,
        ),
      ));
      await tester.pump();
      final settings =
          find.byKey(const ValueKey<String>('home-location-open-settings'));
      if (settings.evaluate().isNotEmpty) {
        await tester.tap(settings);
        await tester.pump();
      }
      await tester.tap(
          find.byKey(const ValueKey<String>('action-current-location')));
      await tester.pump();
      expect(retried, 1, reason: 'retry stays available on home');
      return opened;
    }

    _vmTest('permanent denial offers the app settings shortcut',
        (tester) async {
      final repo = _Repo()
        ..failure = const LocationAccessFailure(
            LocationAccessIssue.permissionPermanentlyDenied);
      final vm = await _vm(tester, repo, _Notifications());
      await vm.detectCurrentLocation(requestPermission: false);
      expect(await pumpHome(tester, vm), 1);
      expect(find.text('فتح إعدادات التطبيق'), findsOneWidget);
    });

    _vmTest('services off offers the location settings shortcut',
        (tester) async {
      final repo = _Repo()
        ..failure =
            const LocationAccessFailure(LocationAccessIssue.servicesDisabled);
      final vm = await _vm(tester, repo, _Notifications());
      await vm.detectCurrentLocation(requestPermission: false);
      expect(await pumpHome(tester, vm), 1);
      expect(find.text('فتح إعدادات الموقع'), findsOneWidget);
    });

    _vmTest('a plain denial offers retry and manual choice, no settings',
        (tester) async {
      final repo = _Repo()
        ..failure =
            const LocationAccessFailure(LocationAccessIssue.permissionDenied);
      final vm = await _vm(tester, repo, _Notifications());
      await vm.detectCurrentLocation(requestPermission: false);
      expect(await pumpHome(tester, vm), 0);
      expect(find.byKey(const ValueKey<String>('action-select-location-error')),
          findsOneWidget);
    });
  });
}
