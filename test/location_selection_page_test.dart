import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:prayer_times_app/core/services/interstitial_ad_manager.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/daily_prayer_details_page.dart';
import 'package:prayer_times_app/presentation/home_page.dart';
import 'package:prayer_times_app/presentation/location_selection_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

const _istanbul = LocationData(
  latitude: 41.0082,
  longitude: 28.9784,
  city: 'إسطنبول',
  zoneId: 'Europe/Istanbul',
  countryCode: 'TR',
  isManual: true,
);

const _london = LocationData(
  latitude: 51.5072,
  longitude: -0.1276,
  city: 'لندن',
  region: 'Greater London',
  zoneId: 'Europe/London',
  countryCode: 'GB',
  isManual: true,
);

const _paris = LocationData(
  latitude: 48.8566,
  longitude: 2.3522,
  city: 'باريس',
  region: 'Île-de-France',
  zoneId: 'Europe/Paris',
  countryCode: 'FR',
  isManual: true,
);

const _ankara = LocationData(
  latitude: 39.9334,
  longitude: 32.8597,
  city: 'أنقرة',
  region: 'Ankara Province',
  zoneId: 'Europe/Istanbul',
  countryCode: 'TR',
);

class _LocationTestRepository extends LocationRepository {
  _LocationTestRepository({
    LocationData applied = _istanbul,
    List<LocationData> manualCandidates = const [_london, _paris],
  })  : _applied = applied,
        manualCandidates = List.of(manualCandidates);

  LocationData _applied;
  final LocationData currentCandidate = _ankara;
  final List<LocationData> manualCandidates;
  final List<String> manualQueries = [];
  int currentLocationCalls = 0;
  int backgroundLocationCalls = 0;
  int persistCalls = 0;
  bool failManualSearch = false;
  bool failCurrentLocation = false;
  bool failPersistence = false;
  Completer<List<LocationData>>? pendingManualCandidates;
  Completer<void>? pendingPersistence;

  @override
  Future<LocationData?> loadCachedLocation() async => _applied;

  @override
  Future<LocationData> resolveCurrentLocation({
    double? oldLat,
    double? oldLon,
    bool forceFresh = false,
  }) async {
    if (forceFresh) {
      currentLocationCalls++;
      if (failCurrentLocation) throw StateError('Permission unavailable');
      return currentCandidate;
    }
    backgroundLocationCalls++;
    return _applied;
  }

  @override
  Future<List<LocationData>> resolveManualLocationCandidates(
    String query,
  ) async {
    manualQueries.add(query);
    if (failManualSearch) throw StateError('No geocoding match');
    final pending = pendingManualCandidates;
    if (pending != null) return pending.future;
    return manualCandidates;
  }

  @override
  Future<void> persistAppliedLocation(LocationData candidate) async {
    persistCalls++;
    if (failPersistence) {
      throw const LocationPersistenceFailure('injected_write_failure');
    }
    await pendingPersistence?.future;
    await super.persistAppliedLocation(candidate);
    _applied = candidate;
  }
}

class _LocationTestNotificationService extends NotificationService {
  int permissionChecks = 0;
  int schedules = 0;
  bool failScheduling = false;
  PrayerCoordinates? lastCoordinates;

  @override
  Future<bool> requestPermissions() async {
    permissionChecks++;
    return false;
  }

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {
    schedules++;
    lastCoordinates = coordinates;
    if (failScheduling) throw StateError('Notification refresh failed');
  }
}

class _UnusedInterstitialLoader implements InterstitialAdLoader {
  @override
  Future<InterstitialAdHandle?> load(String adUnitId) async => null;
}

class _LocationHarness {
  const _LocationHarness({
    required this.container,
    required this.manager,
    required this.repository,
    required this.notifications,
    required this.viewModel,
  });

  final ProviderContainer container;
  final InterstitialAdManager manager;
  final _LocationTestRepository repository;
  final _LocationTestNotificationService notifications;
  final PrayerViewModel viewModel;
}

void main() {
  final screenshotDirectory =
      Platform.environment['SALAT_LOCATION_SCREENSHOT_DIR'];

  setUpAll(() async {
    timezone_data.initializeTimeZones();
    GoogleFonts.config.allowRuntimeFetching = false;
    if (screenshotDirectory != null && screenshotDirectory.isNotEmpty) {
      final materialIcons = FontLoader('MaterialIcons');
      materialIcons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await materialIcons.load();
      await GoogleFonts.pendingFonts([
        GoogleFonts.tajawal(fontWeight: FontWeight.w400),
        GoogleFonts.tajawal(fontWeight: FontWeight.w500),
        GoogleFonts.tajawal(fontWeight: FontWeight.w600),
        GoogleFonts.tajawal(fontWeight: FontWeight.w700),
      ]);
    }
  });

  setUp(() {
    timezone.setLocalLocation(timezone.getLocation('Europe/Istanbul'));
    SharedPreferences.setMockInitialValues({
      'cached_location_snapshot_v1': 'legacy-applied-location',
      'unrelated-setting': 'preserve-me',
    });
  });

  testWidgets('opening, searching and cancelling never apply a draft',
      (tester) async {
    final harness = await _mountHome(tester);
    try {
      final appliedDay = harness.viewModel.dayResult!;
      final initialSchedules = harness.notifications.schedules;
      final initialPreferences = await _preferenceSnapshot();
      await _openLocationSelection(tester);

      expect(harness.repository.currentLocationCalls, 0);
      expect(harness.repository.manualQueries, isEmpty);
      await tester.enterText(
        find.byKey(const ValueKey<String>('location-search-field')),
        'Paris, France',
      );
      await tester.pump();
      expect(harness.repository.manualQueries, isEmpty);
      expect(identical(harness.viewModel.dayResult, appliedDay), isTrue);

      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('location-find-candidates')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('location-find-candidates')),
      );
      await tester.pumpAndSettle();
      expect(harness.repository.manualQueries, ['Paris, France']);
      expect(find.byKey(const ValueKey<String>('location-selected-preview')),
          findsNothing);
      expect(
        tester
            .getSemantics(find.byKey(const ValueKey<String>(
              'location-confirm-apply',
            )))
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isFalse,
      );
      expect(identical(harness.viewModel.dayResult, appliedDay), isTrue);
      expect(harness.notifications.schedules, initialSchedules);
      expect(await _preferenceSnapshot(), initialPreferences);

      final parisKey = _candidateKey(_paris);
      await _tapCandidate(tester, parisKey);
      expect(find.byKey(const ValueKey<String>('location-selected-preview')),
          findsOneWidget);
      expect(identical(harness.viewModel.dayResult, appliedDay), isTrue);
      expect(harness.repository.persistCalls, 0);
      expect(await _preferenceSnapshot(), initialPreferences);

      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('location-cancel')),
      );
      await tester.tap(find.byKey(const ValueKey<String>('location-cancel')));
      await tester.pumpAndSettle();
      expect(find.byType(LocationSelectionPage), findsNothing);
      expect(identical(harness.viewModel.dayResult, appliedDay), isTrue);
      expect(harness.repository.persistCalls, 0);
      expect(await _preferenceSnapshot(), initialPreferences);
      expect(harness.notifications.schedules, initialSchedules);

      await _openLocationSelection(tester);
      await tester.tap(find.byKey(const ValueKey<String>('location-back')));
      await tester.pumpAndSettle();
      expect(find.byType(LocationSelectionPage), findsNothing);
      expect(identical(harness.viewModel.dayResult, appliedDay), isTrue);
      expect(await _preferenceSnapshot(), initialPreferences);
      expect(tester.takeException(), isNull);
    } finally {
      await _disposeHarness(tester, harness);
    }
  });

  testWidgets(
      'selected genuine candidate applies across Home and Daily Details',
      (tester) async {
    final repository = _LocationTestRepository();
    final harness = await _mountHome(tester, repository: repository);
    try {
      final originalDay = harness.viewModel.dayResult!;
      final schedulesBefore = harness.notifications.schedules;
      final preferencesBefore = await _preferenceSnapshot();
      await _openLocationSelection(tester);
      await _search(tester, 'Paris, France');

      final parisKey = _candidateKey(_paris);
      await _tapCandidate(tester, parisKey);
      final selected =
          tester.getSemantics(find.byKey(parisKey)).getSemanticsData();
      expect(selected.flagsCollection.isSelected.toString(), 'Tristate.isTrue');
      expect(find.text('باريس'), findsWidgets);
      expect(repository.persistCalls, 0);
      expect(identical(harness.viewModel.dayResult, originalDay), isTrue);
      expect(await _preferenceSnapshot(), preferencesBefore);

      await _applySelected(tester);

      expect(find.byType(LocationSelectionPage), findsNothing);
      expect(repository.persistCalls, 1);
      expect(harness.viewModel.city, 'باريس');
      expect(harness.viewModel.isManualLocation, isTrue);
      expect(
          harness.viewModel.dayResult!.coordinates.latitude, _paris.latitude);
      expect(
          harness.viewModel.dayResult!.coordinates.longitude, _paris.longitude);
      expect(harness.viewModel.dayResult!.zoneId, 'Europe/Paris');
      expect(harness.viewModel.dayResult!.profile.method,
          PrayerMethod.muslimWorldLeague);
      expect(harness.notifications.schedules, schedulesBefore + 1);
      expect(
        harness.notifications.lastCoordinates?.longitude,
        _paris.longitude,
      );
      final saved = jsonDecode(
        (await SharedPreferences.getInstance())
            .getString('applied_location_snapshot_v1')!,
      ) as Map<String, dynamic>;
      expect(saved['city'], 'باريس');
      expect(saved['longitude'], _paris.longitude);
      expect(saved['zoneId'], 'Europe/Paris');

      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('action-open-daily-details')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('action-open-daily-details')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DailyPrayerDetailsPage), findsOneWidget);
      final fajr = harness.viewModel.dayResult!.timeFor(PrayerEvent.fajr)!;
      expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey<String>('prayer-time-الفجر')))
            .data,
        harness.viewModel.formatTime(fajr),
      );
      expect(tester.takeException(), isNull);
    } finally {
      await _disposeHarness(tester, harness);
    }
  });

  testWidgets('stale search result cannot replace the current query',
      (tester) async {
    final repository = _LocationTestRepository()
      ..pendingManualCandidates = Completer<List<LocationData>>();
    final harness = await _mountHome(tester, repository: repository);
    try {
      await _openLocationSelection(tester);
      await tester.enterText(
        find.byKey(const ValueKey<String>('location-search-field')),
        'Old query',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('location-find-candidates')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('location-find-candidates')),
      );
      await tester.pump();
      expect(repository.manualQueries, ['Old query']);

      await tester.enterText(
        find.byKey(const ValueKey<String>('location-search-field')),
        'New query',
      );
      repository.pendingManualCandidates!.complete([_london]);
      await tester.pumpAndSettle();
      expect(find.byKey(_candidateKey(_london)), findsNothing);

      repository.pendingManualCandidates = null;
      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('location-find-candidates')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('location-find-candidates')),
      );
      await tester.pumpAndSettle();
      expect(repository.manualQueries, ['Old query', 'New query']);
      expect(find.byKey(_candidateKey(_london)), findsOneWidget);
      expect(harness.viewModel.city, 'إسطنبول');
      expect(repository.persistCalls, 0);
    } finally {
      await _disposeHarness(tester, harness);
    }
  });

  testWidgets('empty and failed search states stay in the draft flow',
      (tester) async {
    final repository = _LocationTestRepository(manualCandidates: const []);
    final harness = await _mountHome(tester, repository: repository);
    try {
      await _openLocationSelection(tester);
      await _search(tester, 'No such place');
      expect(find.byKey(const ValueKey<String>('location-empty-results')),
          findsOneWidget);
      expect(repository.persistCalls, 0);

      repository.failManualSearch = true;
      await tester.enterText(
        find.byKey(const ValueKey<String>('location-search-field')),
        'Provider error',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('location-find-candidates')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('location-operation-error')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('location-empty-results')),
          findsNothing);
      expect(repository.persistCalls, 0);
      expect(harness.viewModel.city, 'إسطنبول');
    } finally {
      await _disposeHarness(tester, harness);
    }
  });

  testWidgets('current location is previewed before explicit application',
      (tester) async {
    final repository = _LocationTestRepository();
    final harness = await _mountHome(tester, repository: repository);
    try {
      final originalDay = harness.viewModel.dayResult!;
      final schedulesBefore = harness.notifications.schedules;
      final preferencesBefore = await _preferenceSnapshot();
      await _openLocationSelection(tester);
      expect(repository.currentLocationCalls, 0);

      await tester.tap(
        find.byKey(const ValueKey<String>('location-use-current')),
      );
      await tester.pumpAndSettle();
      expect(repository.currentLocationCalls, 1);
      expect(find.byKey(const ValueKey<String>('location-selected-preview')),
          findsOneWidget);
      expect(find.text('أنقرة'), findsWidgets);
      expect(repository.persistCalls, 0);
      expect(identical(harness.viewModel.dayResult, originalDay), isTrue);
      expect(harness.notifications.schedules, schedulesBefore);
      expect(await _preferenceSnapshot(), preferencesBefore);

      await _applySelected(tester);
      expect(find.byType(LocationSelectionPage), findsNothing);
      expect(harness.viewModel.city, 'أنقرة');
      expect(harness.viewModel.isManualLocation, isFalse);
      expect(
          harness.viewModel.dayResult!.coordinates.latitude, _ankara.latitude);
      expect(repository.persistCalls, 1);
      expect(harness.notifications.schedules, schedulesBefore + 1);
    } finally {
      await _disposeHarness(tester, harness);
    }
  });

  testWidgets('current-location lookup failure does not apply or persist',
      (tester) async {
    final repository = _LocationTestRepository()..failCurrentLocation = true;
    final harness = await _mountHome(tester, repository: repository);
    try {
      final originalDay = harness.viewModel.dayResult!;
      final schedulesBefore = harness.notifications.schedules;
      final preferencesBefore = await _preferenceSnapshot();
      await _openLocationSelection(tester);
      await tester.tap(
        find.byKey(const ValueKey<String>('location-use-current')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('location-operation-error')),
          findsOneWidget);
      expect(repository.currentLocationCalls, 1);
      expect(repository.persistCalls, 0);
      expect(identical(harness.viewModel.dayResult, originalDay), isTrue);
      expect(harness.notifications.schedules, schedulesBefore);
      expect(await _preferenceSnapshot(), preferencesBefore);
    } finally {
      await _disposeHarness(tester, harness);
    }
  });

  testWidgets('persistence failure keeps old state; notification failure warns',
      (tester) async {
    final repository = _LocationTestRepository()..failPersistence = true;
    final harness = await _mountHome(tester, repository: repository);
    try {
      final previousDay = harness.viewModel.dayResult!;
      final schedulesBefore = harness.notifications.schedules;
      await _openLocationSelection(tester);
      await _search(tester, 'Paris, France');
      await _tapCandidate(tester, _candidateKey(_paris));
      await _applySelected(tester);
      expect(find.byType(LocationSelectionPage), findsOneWidget);
      expect(identical(harness.viewModel.dayResult, previousDay), isTrue);
      expect(harness.viewModel.city, 'إسطنبول');
      expect(harness.notifications.schedules, schedulesBefore);
      expect(find.byKey(const ValueKey<String>('location-operation-error')),
          findsOneWidget);
    } finally {
      await _disposeHarness(tester, harness);
    }

    final notifyRepository = _LocationTestRepository();
    final notifyHarness =
        await _mountHome(tester, repository: notifyRepository);
    try {
      notifyHarness.notifications.failScheduling = true;
      await _openLocationSelection(tester);
      await _search(tester, 'Paris, France');
      await _tapCandidate(tester, _candidateKey(_paris));
      await _applySelected(tester);
      expect(find.byType(LocationSelectionPage), findsOneWidget);
      expect(notifyHarness.viewModel.city, 'باريس');
      expect(notifyHarness.viewModel.dayResult!.zoneId, 'Europe/Paris');
      expect(
        find.byKey(const ValueKey<String>('location-notification-warning')),
        findsOneWidget,
      );
      expect(notifyHarness.viewModel.notificationSyncPending, isTrue);
    } finally {
      await _disposeHarness(tester, notifyHarness);
    }
  });

  testWidgets('duplicate confirmation is locked during persistence',
      (tester) async {
    final repository = _LocationTestRepository()
      ..pendingPersistence = Completer<void>();
    final harness = await _mountHome(tester, repository: repository);
    try {
      await _openLocationSelection(tester);
      await _search(tester, 'London, United Kingdom');
      await _tapCandidate(tester, _candidateKey(_london));
      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('location-confirm-apply')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('location-confirm-apply')),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('location-operation-progress')),
          findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('location-confirm-apply')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('location-confirm-apply')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(repository.persistCalls, 1);
      repository.pendingPersistence!.complete();
      await tester.pumpAndSettle();
      expect(harness.viewModel.city, 'لندن');
      expect(repository.persistCalls, 1);
    } finally {
      if (repository.pendingPersistence?.isCompleted == false) {
        repository.pendingPersistence!.complete();
      }
      await _disposeHarness(tester, harness);
    }
  });

  testWidgets('screen fits phone, tablet, RTL, keyboard and 200% text',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _LocationTestRepository(
      applied: LocationData(
        latitude: 41.0082,
        longitude: 28.9784,
        city: 'اسم مدينة طويل جدًا للاختبار يلتف عبر عدة أسطر دون اقتطاع',
        zoneId: 'Europe/Istanbul',
        countryCode: 'TR',
        isManual: true,
      ),
    );
    final viewModel = PrayerViewModel(
      repository,
      _LocationTestNotificationService(),
      now: () => DateTime.utc(2026, 6, 1, 8),
    );
    await _waitForPrayerData(tester, viewModel);

    const sizes = <Size>[
      Size(320, 568),
      Size(390, 844),
      Size(430, 932),
      Size(600, 900),
      Size(744, 1133),
      Size(834, 1194),
      Size(1024, 1366),
      Size(1194, 834),
      Size(1366, 1024),
    ];
    for (final size in sizes) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(_locationPageApp(viewModel));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'viewport $size');
      expect(find.byKey(const ValueKey<String>('location-applied-panel')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('location-search-field')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('location-confirm-apply')),
          findsOneWidget);
    }

    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpWidget(
      _locationPageApp(viewModel, textScale: 2, bottomInset: 260),
    );
    expect(tester.takeException(), isNull, reason: '200% text and keyboard');
    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('location-confirm-apply')),
    );
    await tester.pump();
    expect(tester.takeException(), isNull, reason: 'keyboard scroll action');
    expect(
      tester
          .getRect(find.byKey(const ValueKey<String>('location-confirm-apply')))
          .height,
      greaterThanOrEqualTo(48),
    );
    expect(
      Directionality.of(tester.element(find.byType(LocationSelectionPage))),
      TextDirection.rtl,
    );
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  if (screenshotDirectory == null || screenshotDirectory.isEmpty) {
    test('Location Selection Flutter screenshots are opt-in', () {});
  } else {
    testWidgets('captures real Flutter candidate-flow screenshots',
        (tester) async {
      final repository = _LocationTestRepository();
      final viewModel = PrayerViewModel(
        repository,
        _LocationTestNotificationService(),
        now: () => DateTime.utc(2026, 6, 1, 8),
      );
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _waitForPrayerData(tester, viewModel);
      await tester.runAsync(
        () => Directory(screenshotDirectory).create(recursive: true),
      );

      for (final mode in const ['dark', 'light']) {
        await _captureLocationScreenshot(
          tester,
          viewModel,
          mode: mode,
          size: mode == 'dark' ? const Size(390, 844) : const Size(834, 1194),
          name: 'location_${mode}_applied.png',
          outputDirectory: screenshotDirectory,
        );
      }
      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(834, 1194),
        name: 'location_ipad_dark_applied.png',
        outputDirectory: screenshotDirectory,
      );

      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(390, 844),
        name: 'location_results.png',
        outputDirectory: screenshotDirectory,
        beforeCapture: (tester) async {
          await _search(tester, 'London, United Kingdom');
        },
      );
      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(834, 1194),
        name: 'location_ipad_results.png',
        outputDirectory: screenshotDirectory,
        beforeCapture: (tester) async {
          await _search(tester, 'London, United Kingdom');
        },
      );
      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(430, 932),
        name: 'location_selected_preview.png',
        outputDirectory: screenshotDirectory,
        beforeCapture: (tester) async {
          await _search(tester, 'London, United Kingdom');
          await tester.tap(find.byKey(_candidateKey(_london)));
          await tester.pumpAndSettle();
        },
      );
      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(834, 1194),
        name: 'location_ipad_selected_preview.png',
        outputDirectory: screenshotDirectory,
        beforeCapture: (tester) async {
          await _search(tester, 'London, United Kingdom');
          await tester.tap(find.byKey(_candidateKey(_london)));
          await tester.pumpAndSettle();
        },
      );

      final originalCandidates = repository.manualCandidates.toList();
      repository.manualCandidates.clear();
      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(390, 844),
        name: 'location_empty.png',
        outputDirectory: screenshotDirectory,
        beforeCapture: (tester) async {
          await _search(tester, 'No such place');
        },
      );
      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(834, 1194),
        name: 'location_ipad_empty.png',
        outputDirectory: screenshotDirectory,
        beforeCapture: (tester) async {
          await _search(tester, 'No such place');
        },
      );
      repository.manualCandidates.addAll(originalCandidates);

      repository.failManualSearch = true;
      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(390, 844),
        name: 'location_search_failure.png',
        outputDirectory: screenshotDirectory,
        beforeCapture: (tester) async {
          await _search(tester, 'Provider error');
        },
      );
      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(834, 1194),
        name: 'location_ipad_search_failure.png',
        outputDirectory: screenshotDirectory,
        beforeCapture: (tester) async {
          await _search(tester, 'Provider error');
        },
      );
      repository.failManualSearch = false;

      repository.failPersistence = true;
      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(390, 844),
        name: 'location_application_failure.png',
        outputDirectory: screenshotDirectory,
        beforeCapture: (tester) async {
          await _search(tester, 'London, United Kingdom');
          await _tapCandidate(tester, _candidateKey(_london));
          await _applySelected(tester);
        },
      );
      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(834, 1194),
        name: 'location_ipad_application_failure.png',
        outputDirectory: screenshotDirectory,
        beforeCapture: (tester) async {
          await _search(tester, 'London, United Kingdom');
          await _tapCandidate(tester, _candidateKey(_london));
          await _applySelected(tester);
        },
      );
      repository.failPersistence = false;

      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(390, 844),
        name: 'location_current_preview.png',
        outputDirectory: screenshotDirectory,
        beforeCapture: (tester) async {
          await tester.tap(
            find.byKey(const ValueKey<String>('location-use-current')),
          );
          await tester.pumpAndSettle();
        },
      );
      await _captureLocationScreenshot(
        tester,
        viewModel,
        mode: 'dark',
        size: const Size(834, 1194),
        name: 'location_ipad_current_preview.png',
        outputDirectory: screenshotDirectory,
        beforeCapture: (tester) async {
          await tester.tap(
            find.byKey(const ValueKey<String>('location-use-current')),
          );
          await tester.pumpAndSettle();
        },
      );

      await tester.pumpWidget(const SizedBox.shrink());
      viewModel.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    });
  }
}

Future<_LocationHarness> _mountHome(
  WidgetTester tester, {
  _LocationTestRepository? repository,
}) async {
  final locationRepository = repository ?? _LocationTestRepository();
  final notificationService = _LocationTestNotificationService();
  final manager = InterstitialAdManager(
    readiness: Future<bool>.value(false),
    loader: _UnusedInterstitialLoader(),
    adUnitId: null,
  );
  final container = ProviderContainer(
    overrides: [
      locationRepositoryProvider.overrideWithValue(locationRepository),
      notificationServiceProvider.overrideWithValue(notificationService),
      interstitialAdManagerProvider.overrideWithValue(manager),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: _localizedApp(const HomePage()),
    ),
  );
  final viewModel = container.read(prayerViewModelProvider.notifier);
  await _waitForPrayerData(tester, viewModel);
  await tester.pump();
  return _LocationHarness(
    container: container,
    manager: manager,
    repository: locationRepository,
    notifications: notificationService,
    viewModel: viewModel,
  );
}

Future<void> _openLocationSelection(WidgetTester tester) async {
  await tester.ensureVisible(
    find.byKey(const ValueKey<String>('action-select-location')),
  );
  await tester
      .tap(find.byKey(const ValueKey<String>('action-select-location')));
  await tester.pumpAndSettle();
  expect(find.byType(LocationSelectionPage), findsOneWidget);
}

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(
    find.byKey(const ValueKey<String>('location-search-field')),
    query,
  );
  await tester.ensureVisible(
    find.byKey(const ValueKey<String>('location-find-candidates')),
  );
  await tester.tap(
    find.byKey(const ValueKey<String>('location-find-candidates')),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapCandidate(
  WidgetTester tester,
  ValueKey<String> candidateKey,
) async {
  await tester.ensureVisible(find.byKey(candidateKey));
  await tester.tap(find.byKey(candidateKey));
  await tester.pump();
}

Future<void> _applySelected(WidgetTester tester) async {
  await tester.ensureVisible(
    find.byKey(const ValueKey<String>('location-confirm-apply')),
  );
  await tester.tap(
    find.byKey(const ValueKey<String>('location-confirm-apply')),
  );
  await tester.pumpAndSettle();
}

ValueKey<String> _candidateKey(LocationData candidate) => ValueKey<String>(
      'location-candidate-${candidate.latitude}-${candidate.longitude}',
    );

Future<void> _disposeHarness(
  WidgetTester tester,
  _LocationHarness harness,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  harness.container.dispose();
  harness.manager.dispose();
  await tester.pump(const Duration(milliseconds: 1));
}

Widget _locationPageApp(
  PrayerViewModel viewModel, {
  String mode = 'dark',
  double textScale = 1,
  double bottomInset = 0,
}) =>
    _localizedApp(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            viewInsets: EdgeInsets.only(bottom: bottomInset),
          ),
          child: LocationSelectionPage(viewModel: viewModel),
        ),
      ),
      mode: mode,
    );

Widget _localizedApp(Widget home, {String mode = 'dark'}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar', 'SA'),
      supportedLocales: const [Locale('ar', 'SA')],
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: (mode == 'light' ? ThemeData.light() : ThemeData.dark()).copyWith(
        extensions: <ThemeExtension<dynamic>>[
          mode == 'light' ? SalatDesignTokens.light : SalatDesignTokens.dark,
        ],
      ),
      home: home,
    );

Future<void> _captureLocationScreenshot(
  WidgetTester tester,
  PrayerViewModel viewModel, {
  required String mode,
  required Size size,
  required String name,
  required String outputDirectory,
  Future<void> Function(WidgetTester tester)? beforeCapture,
}) async {
  final boundaryKey = GlobalKey();
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundaryKey,
      child: _locationPageApp(viewModel, mode: mode),
    ),
  );
  await tester.pump();
  if (beforeCapture != null) await beforeCapture(tester);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: name);
  final screenContext = tester.element(find.byType(LocationSelectionPage));
  final actualPalette =
      Theme.of(screenContext).extension<SalatDesignTokens>()?.palette;
  expect(
    actualPalette?.background,
    mode == 'dark'
        ? SalatPalette.dark.background
        : SalatPalette.light.background,
  );
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(boundaryKey),
  );
  final bytes = await tester.runAsync<Uint8List>(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final data = await image.toByteData(format: ImageByteFormat.png);
      if (data == null) throw StateError('Flutter returned no PNG data.');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  });
  expect(bytes, isNotNull, reason: name);
  final file = File('$outputDirectory${Platform.pathSeparator}$name');
  final written = await tester.runAsync(
    () => file.writeAsBytes(bytes!, flush: true),
  );
  expect(written, isNotNull);
  expect(await tester.runAsync(file.length), greaterThan(8));
}

Future<Map<String, Object?>> _preferenceSnapshot() async {
  final preferences = await SharedPreferences.getInstance();
  return {
    for (final key in preferences.getKeys()) key: preferences.get(key),
  };
}

Future<void> _waitForPrayerData(
  WidgetTester tester,
  PrayerViewModel viewModel,
) async {
  await tester.pump(const Duration(milliseconds: 1));
  for (var attempt = 0;
      attempt < 20 && viewModel.dayResult == null;
      attempt++) {
    await tester.pump();
  }
  expect(viewModel.dayResult, isNotNull);
}
