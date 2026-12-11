import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/location_city_search_page.dart';
import 'package:prayer_times_app/presentation/location_impact_review_page.dart';
import 'package:prayer_times_app/presentation/location_selection_page.dart';
import 'package:prayer_times_app/presentation/models/prayer_time_comparison.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

const _istanbul = LocationData(
  latitude: 41.0082,
  longitude: 28.9784,
  city: 'إسطنبول',
  region: 'Istanbul',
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

const _tokyo = LocationData(
  latitude: 35.6762,
  longitude: 139.6503,
  city: 'Tokyo',
  region: 'Tokyo',
  zoneId: 'Asia/Tokyo',
  countryCode: 'JP',
);

class _LocationRepository extends LocationRepository {
  _LocationRepository() : applied = _istanbul;

  LocationData applied;
  bool noCache = false;
  Completer<LocationData>? pendingCurrent;
  final List<LocationData> candidates = const [_london, _paris];
  int currentResolutions = 0;
  int candidateResolutions = 0;
  int persistCalls = 0;
  bool failCurrentResolution = false;
  bool failCandidateResolution = false;
  bool returnEmptyCandidates = false;
  bool failPreparationByInvalidCandidate = false;
  bool failPersistence = false;
  Completer<List<LocationData>>? pendingCandidates;
  Completer<void>? pendingPersistence;

  @override
  Future<LocationData?> loadCachedLocation() async => noCache ? null : applied;

  @override
  Future<LocationData> resolveCurrentLocation({
    double? oldLat,
    double? oldLon,
    bool forceFresh = false,
    bool requestPermission = true,
  }) async {
    if (!forceFresh) return applied;
    currentResolutions++;
    if (pendingCurrent != null) return pendingCurrent!.future;
    if (failCurrentResolution) throw StateError('Permission denied');
    return failPreparationByInvalidCandidate
        ? const LocationData(
            latitude: 900,
            longitude: 900,
            city: 'Unresolved',
            zoneId: 'Europe/Istanbul',
          )
        : _ankara;
  }

  @override
  Future<List<LocationData>> resolveManualLocationCandidates(
      String query) async {
    candidateResolutions++;
    if (failCandidateResolution) throw StateError('No location matches');
    if (returnEmptyCandidates) return const [];
    final pending = pendingCandidates;
    if (pending == null) return candidates;
    return pending.future;
  }

  @override
  Future<void> persistAppliedLocation(LocationData candidate) async {
    persistCalls++;
    if (failPersistence) {
      throw const LocationPersistenceFailure('injected_write_failure');
    }
    await pendingPersistence?.future;
    applied = candidate;
  }
}

class _NotificationService extends NotificationService {
  int permissionChecks = 0;
  int schedules = 0;
  PrayerCoordinates? lastCoordinates;
  bool failScheduling = false;

  @override
  Future<bool> requestPermissions() async {
    permissionChecks++;
    return false;
  }

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {
    schedules++;
    lastCoordinates = coordinates;
    if (failScheduling) throw StateError('Injected notification failure');
  }
}

class _Harness {
  _Harness({
    required this.repository,
    required this.notifications,
    required this.viewModel,
  });

  final _LocationRepository repository;
  final _NotificationService notifications;
  final PrayerViewModel viewModel;
}

Future<_Harness> _pumpOverview(
  WidgetTester tester, {
  _LocationRepository? repository,
  _NotificationService? notifications,
  double textScale = 1,
  Locale locale = const Locale('ar'),
  String mode = 'dark',
}) async {
  SharedPreferences.setMockInitialValues({
    'preserve-setting': 'untouched',
  });
  final repo = repository ?? _LocationRepository();
  final notifier = notifications ?? _NotificationService();
  final viewModel = PrayerViewModel(
    repo,
    notifier,
    now: () => DateTime.utc(2026, 1, 1, 12),
    loadSettings: () async => const PrayerCalculationPreferences(),
  );
  await tester.pumpWidget(
    _app(LocationSelectionPage(viewModel: viewModel),
        locale: locale, textScale: textScale, mode: mode),
  );
  for (var i = 0; i < 12 && viewModel.dayResult == null; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(viewModel.dayResult, repo.noCache ? isNull : isNotNull);
  await tester.pumpAndSettle();
  return _Harness(
    repository: repo,
    notifications: notifier,
    viewModel: viewModel,
  );
}

Future<void> _dispose(WidgetTester tester, _Harness harness) async {
  await tester.pumpWidget(const SizedBox.shrink());
  harness.viewModel.dispose();
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> _openSearch(WidgetTester tester) async {
  final chooseCity = find.byKey(const ValueKey<String>('location-choose-city'));
  await tester.ensureVisible(chooseCity);
  await tester.tap(chooseCity);
  await tester.pumpAndSettle();
  expect(find.byType(LocationCitySearchPage), findsOneWidget);
}

Future<void> _requestCurrentLocation(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('location-use-current')));
  await tester.pumpAndSettle();
  await tester
      .tap(find.byKey(const ValueKey<String>('location-current-confirm')));
  await tester.pumpAndSettle();
}

Future<void> _searchAndSelect(
    WidgetTester tester, String query, LocationData candidate) async {
  await tester.enterText(
    find.byKey(const ValueKey<String>('location-search-field')),
    query,
  );
  await tester
      .tap(find.byKey(const ValueKey<String>('location-find-candidates')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(_candidateKey(candidate)));
  await tester.pump();
}

Future<void> _continue(WidgetTester tester) async {
  await tester.ensureVisible(
    find.byKey(const ValueKey<String>('location-continue-review')),
  );
  await tester.tap(
    find.byKey(const ValueKey<String>('location-continue-review')),
  );
  await tester.pumpAndSettle();
}

ValueKey<String> _candidateKey(LocationData candidate) => ValueKey<String>(
      'location-candidate-${candidate.latitude}-${candidate.longitude}',
    );

Widget _app(
  Widget child, {
  Locale locale = const Locale('ar'),
  String mode = 'dark',
  double textScale = 1,
}) =>
    RepaintBoundary(
      key: const ValueKey<String>('location-capture-root'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme:
            (mode == 'light' ? ThemeData.light() : ThemeData.dark()).copyWith(
          extensions: <ThemeExtension<dynamic>>[
            mode == 'light' ? SalatDesignTokens.light : SalatDesignTokens.dark,
          ],
        ),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: child,
          ),
        ),
      ),
    );

void main() {
  final screenshotDirectory =
      Platform.environment['SALAT_LOCATION_SCREENSHOT_DIR'];
  for (final locale in [const Locale('en'), const Locale('ar')]) {
    testWidgets(
        'D06 first manual review ${locale.languageCode} shows proposed times only and cancels',
        (tester) async {
      final repo = _LocationRepository()
        ..noCache = true
        ..failCurrentResolution = true;
      final h = await _pumpOverview(tester, repository: repo, locale: locale);
      await _openSearch(tester);
      await _searchAndSelect(tester, 'London', _london);
      await _continue(tester);
      final l10n = AppLocalizations.of(
          tester.element(find.byType(LocationImpactReviewPage)));
      expect(find.text(l10n.locationFirstReviewTitle), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('first-location-timetable')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('location-prayer-comparison')),
          findsNothing);
      expect(find.text(l10n.locationReviewCurrent), findsNothing);
      expect(find.text(l10n.locationMethodUnchanged), findsNothing);
      expect(find.text(l10n.locationCompareCurrent), findsNothing);
      for (final label in [
        l10n.prayerNameFajr,
        l10n.prayerNameSunrise,
        l10n.prayerNameDhuhr,
        l10n.prayerNameAsr,
        l10n.prayerNameMaghrib,
        l10n.prayerNameIsha
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Europe/London'), findsOneWidget);
      final preview = tester
          .widget<LocationImpactReviewPage>(
              find.byType(LocationImpactReviewPage))
          .preview;
      expect(find.text(l10n.prayerMethodMwl), findsOneWidget);
      for (final event in PrayerEvent.values) {
        final local = timezone.TZDateTime.from(
            preview.proposedDay.timeFor(event)!,
            timezone.getLocation('Europe/London'));
        expect(
            find.descendant(
                of: find
                    .byKey(const ValueKey<String>('first-location-timetable')),
                matching: find
                    .text(DateFormat.jm(locale.languageCode).format(local))),
            findsWidgets);
      }
      expect(repo.persistCalls, 0);
      expect(h.notifications.schedules, 0);
      final output =
          Platform.environment['SALAT_FIRST_LOCATION_SCREENSHOT_DIR'];
      if (output != null) {
        await tester.runAsync(() => Directory(output).create(recursive: true));
        await _capture(tester, Directory(output),
            size: const Size(430, 1500),
            name: 'first-location-${locale.languageCode}.png');
      }
      await tester
          .ensureVisible(find.byKey(const ValueKey<String>('location-cancel')));
      await tester.tap(find.byKey(const ValueKey<String>('location-cancel')));
      await tester.pumpAndSettle();
      expect(find.byType(LocationImpactReviewPage), findsNothing);
      expect(repo.persistCalls, 0);
      expect(h.viewModel.dayResult, isNull);
      expect(h.notifications.schedules, 0);
      expect((await SharedPreferences.getInstance()).getKeys(),
          {'preserve-setting'});
      await _dispose(tester, h);
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  testWidgets(
      'UX-01 GPS retry applies the first location with no confirm or review',
      (tester) async {
    final repo = _LocationRepository()
      ..noCache = true
      ..failCurrentResolution = true;
    final h = await _pumpOverview(tester, repository: repo);
    repo.failCurrentResolution = false;
    await tester
        .tap(find.byKey(const ValueKey<String>('location-use-current')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('location-current-confirm')),
        findsNothing);
    expect(find.byType(LocationImpactReviewPage), findsNothing);
    expect(repo.persistCalls, 1);
    expect(h.viewModel.city, _ankara.city);
    expect(h.notifications.schedules, 1);
    await _dispose(tester, h);
  });

  testWidgets('UX-01 changing an existing location keeps confirm and review',
      (tester) async {
    final repo = _LocationRepository();
    final h = await _pumpOverview(tester, repository: repo);
    expect(h.viewModel.dayResult, isNotNull);
    await _requestCurrentLocation(tester);
    expect(find.byType(LocationImpactReviewPage), findsOneWidget);
    expect(repo.persistCalls, 0);
    await _dispose(tester, h);
  });

  testWidgets(
      'D06 first review changes to existing comparison before a second confirm',
      (tester) async {
    final repo = _LocationRepository()
      ..noCache = true
      ..failCurrentResolution = true;
    final h = await _pumpOverview(tester, repository: repo);
    await _openSearch(tester);
    await _searchAndSelect(tester, 'London', _london);
    await _continue(tester);
    await h.viewModel.applyLocationCandidate(_ankara);
    await tester.ensureVisible(
        find.byKey(const ValueKey<String>('location-confirm-apply')));
    await tester
        .tap(find.byKey(const ValueKey<String>('location-confirm-apply')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('first-location-timetable')),
        findsNothing);
    expect(find.byKey(const ValueKey<String>('location-prayer-comparison')),
        findsOneWidget);
    expect(repo.persistCalls, 1);
    expect(h.viewModel.city, _ankara.city);
    final output = Platform.environment['SALAT_FIRST_LOCATION_SCREENSHOT_DIR'];
    if (output != null) {
      await tester.runAsync(() => Directory(output).create(recursive: true));
      await tester.drag(
          find.byType(SingleChildScrollView).last, const Offset(0, 2000));
      await _capture(tester, Directory(output),
          size: const Size(430, 1600),
          name: 'existing-location-refreshed-ar.png');
    }
    await tester.ensureVisible(
        find.byKey(const ValueKey<String>('location-confirm-apply')));
    await tester
        .tap(find.byKey(const ValueKey<String>('location-confirm-apply')));
    await tester.pumpAndSettle();
    expect(repo.persistCalls, 2);
    expect(h.viewModel.city, _london.city);
    await _dispose(tester, h);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('D06 dismissed review ignores late persistence completion',
      (tester) async {
    final repo = _LocationRepository()
      ..noCache = true
      ..failCurrentResolution = true;
    final h = await _pumpOverview(tester, repository: repo);
    await _openSearch(tester);
    await _searchAndSelect(tester, 'London', _london);
    await _continue(tester);
    repo.pendingPersistence = Completer<void>();
    await tester.ensureVisible(
        find.byKey(const ValueKey<String>('location-confirm-apply')));
    await tester
        .tap(find.byKey(const ValueKey<String>('location-confirm-apply')));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    repo.pendingPersistence!.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(repo.persistCalls, 1);
    expect(h.viewModel.city, _london.city);
    h.viewModel.dispose();
    await tester.pump();
  });

  testWidgets('D06 first review fits narrow Arabic layout with enlarged text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    final repo = _LocationRepository()
      ..noCache = true
      ..failCurrentResolution = true;
    final h = await _pumpOverview(tester, repository: repo, textScale: 2);
    await _openSearch(tester);
    await _searchAndSelect(tester, 'London', _london);
    await _continue(tester);
    await tester.ensureVisible(
        find.byKey(const ValueKey<String>('location-confirm-apply')));
    expect(tester.takeException(), isNull);
    await _dispose(tester, h);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('D06 dismissed selection ignores late GPS resolution',
      (tester) async {
    final repo = _LocationRepository()
      ..noCache = true
      ..failCurrentResolution = true;
    final h = await _pumpOverview(tester, repository: repo);
    repo.pendingCurrent = Completer<LocationData>();
    await tester
        .tap(find.byKey(const ValueKey<String>('location-use-current')));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    repo.pendingCurrent!.complete(_ankara);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(repo.persistCalls, 0);
    expect(h.viewModel.dayResult, isNull);
    expect(h.notifications.schedules, 0);
    h.viewModel.dispose();
    await tester.pump();
  });

  setUpAll(() async {
    timezone_data.initializeTimeZones();
    timezone.setLocalLocation(timezone.getLocation('Europe/Istanbul'));
    GoogleFonts.config.allowRuntimeFetching = false;
    if ((screenshotDirectory != null && screenshotDirectory.isNotEmpty) ||
        Platform.environment['SALAT_FIRST_LOCATION_SCREENSHOT_DIR'] != null) {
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

  testWidgets('overview stays concise and opening it does not request location',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final harness = await _pumpOverview(tester);
    final schedules = harness.notifications.schedules;
    expect(find.text('الموقع'), findsOneWidget);
    expect(find.text('إسطنبول'), findsOneWidget);
    expect(find.text('طريقة الحساب'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('location-search-field')),
        findsNothing);
    expect(find.byKey(const ValueKey<String>('location-prayer-comparison')),
        findsNothing);
    expect(find.textContaining('41.0082'), findsNothing);
    expect(harness.repository.currentResolutions, 0);
    expect(harness.repository.persistCalls, 0);
    expect(harness.notifications.schedules, schedules);
    await _dispose(tester, harness);
  });

  testWidgets('search selection remains unapplied until review confirmation',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final harness = await _pumpOverview(tester);
    final schedules = harness.notifications.schedules;
    await _openSearch(tester);
    expect(find.byKey(const ValueKey<String>('location-search-field')),
        findsOneWidget);
    await _searchAndSelect(tester, 'London', _london);
    expect(find.text('لندن'), findsOneWidget);
    expect(find.textContaining('51.5072'), findsNothing);
    expect(harness.repository.persistCalls, 0);
    await _continue(tester);
    expect(find.byType(LocationImpactReviewPage), findsOneWidget);
    expect(find.text('لن يتغير موقعك أو مواقيتك قبل التأكيد.'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('location-prayer-comparison')),
        findsOneWidget);
    expect(harness.repository.persistCalls, 0);
    expect(harness.notifications.schedules, schedules);
    await tester.tap(find.byType(BackButtonIcon).first);
    await tester.pumpAndSettle();
    expect(find.byType(LocationCitySearchPage), findsOneWidget);
    expect(find.text('لندن'), findsOneWidget);
    expect(harness.repository.applied.city, _istanbul.city);
    await tester.tap(find.byType(BackButtonIcon).first);
    await tester.pumpAndSettle();
    expect(harness.repository.applied.city, _istanbul.city);
    expect(harness.repository.persistCalls, 0);
    expect(harness.notifications.schedules, schedules);
    await _dispose(tester, harness);
  });

  testWidgets('search loading, provider failure and empty results are distinct',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final pendingRepository = _LocationRepository()
      ..pendingCandidates = Completer<List<LocationData>>();
    final pendingHarness = await _pumpOverview(
      tester,
      locale: const Locale('en'),
      repository: pendingRepository,
    );
    await _openSearch(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('location-search-field')),
      'London',
    );
    await tester.tap(find.byKey(
      const ValueKey<String>('location-find-candidates'),
    ));
    await tester.pump();
    expect(find.text('Finding locations…'), findsOneWidget);
    expect(pendingRepository.persistCalls, 0);
    pendingRepository.pendingCandidates!.complete(const []);
    await tester.pumpAndSettle();
    expect(
      find.text(
          'No matching locations were found. Try adding a country or region.'),
      findsOneWidget,
    );
    await _dispose(tester, pendingHarness);

    tester.view.physicalSize = const Size(390, 844);
    final failedRepository = _LocationRepository()
      ..failCandidateResolution = true;
    final failedHarness = await _pumpOverview(
      tester,
      locale: const Locale('en'),
      repository: failedRepository,
    );
    await _openSearch(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('location-search-field')),
      'London',
    );
    await tester.tap(find.byKey(
      const ValueKey<String>('location-find-candidates'),
    ));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not search locations. Try adding a country or region.'),
      findsOneWidget,
    );
    expect(failedRepository.persistCalls, 0);
    await _dispose(tester, failedHarness);

    tester.view.physicalSize = const Size(390, 844);
    final emptyRepository = _LocationRepository()..returnEmptyCandidates = true;
    final emptyHarness = await _pumpOverview(
      tester,
      locale: const Locale('en'),
      repository: emptyRepository,
    );
    await _openSearch(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('location-search-field')),
      'Nowhere',
    );
    await tester.tap(find.byKey(
      const ValueKey<String>('location-find-candidates'),
    ));
    await tester.pumpAndSettle();
    expect(
      find.text(
          'No matching locations were found. Try adding a country or region.'),
      findsOneWidget,
    );
    expect(emptyRepository.persistCalls, 0);
    await _dispose(tester, emptyHarness);
  });

  testWidgets(
      'English search action resolves only and selected state is semantic',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final semantics = tester.ensureSemantics();
    final harness = await _pumpOverview(tester, locale: const Locale('en'));
    await _openSearch(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('location-search-field')),
      'London',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(harness.repository.candidateResolutions, 1);
    expect(harness.repository.persistCalls, 0);
    final candidate = find.byKey(_candidateKey(_london));
    await tester.tap(candidate);
    await tester.pump();
    expect(
      tester
          .getSemantics(candidate)
          .getSemanticsData()
          .flagsCollection
          .toStrings()
          .contains('isSelected'),
      isTrue,
    );
    expect(harness.repository.persistCalls, 0);
    semantics.dispose();
    await _dispose(tester, harness);
  });

  testWidgets('selected city survives a viewport resize', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final harness = await _pumpOverview(tester);
    await _openSearch(tester);
    await _searchAndSelect(tester, 'London', _london);
    tester.view.physicalSize = const Size(744, 1133);
    await tester.pumpAndSettle();
    expect(find.byKey(_candidateKey(_london)), findsOneWidget);
    expect(
      tester
          .widget<InkWell>(find.descendant(
            of: find.byKey(const ValueKey<String>('location-continue-review')),
            matching: find.byType(InkWell),
          ))
          .onTap,
      isNotNull,
    );
    await _dispose(tester, harness);
  });

  testWidgets('confirmation commits reviewed candidate once', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final harness = await _pumpOverview(tester);
    final schedules = harness.notifications.schedules;
    await _openSearch(tester);
    await _searchAndSelect(tester, 'Paris', _paris);
    await _continue(tester);
    await tester.ensureVisible(
        find.byKey(const ValueKey<String>('location-confirm-apply')));
    await tester
        .tap(find.byKey(const ValueKey<String>('location-confirm-apply')));
    await tester.pumpAndSettle();
    expect(harness.repository.applied, same(_paris));
    expect(harness.repository.persistCalls, 1);
    expect(harness.viewModel.city, _paris.city);
    expect(harness.notifications.schedules, schedules + 1);
    expect(find.byType(LocationSelectionPage), findsOneWidget);
    expect(find.text('باريس'), findsOneWidget);
    await _dispose(tester, harness);
  });

  testWidgets('notification refresh failure stays visible after commit',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final notifications = _NotificationService();
    final harness = await _pumpOverview(
      tester,
      locale: const Locale('en'),
      notifications: notifications,
    );
    notifications.failScheduling = true;
    await _openSearch(tester);
    await _searchAndSelect(tester, 'Paris', _paris);
    await _continue(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('location-confirm-apply')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('location-confirm-apply')),
    );
    await tester.pumpAndSettle();
    expect(harness.repository.applied, same(_paris));
    expect(harness.viewModel.notificationSyncPending, isTrue);
    expect(
      find.text(
          'Location applied, but prayer reminders could not be refreshed.'),
      findsOneWidget,
    );
    await _dispose(tester, harness);
  });

  testWidgets('current-location lookup prepares review without applying',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final harness = await _pumpOverview(tester);
    final schedules = harness.notifications.schedules;
    await _requestCurrentLocation(tester);
    expect(harness.repository.currentResolutions, 1);
    expect(find.byType(LocationImpactReviewPage), findsOneWidget);
    expect(harness.repository.persistCalls, 0);
    expect(harness.notifications.schedules, schedules);
    await tester.tap(find.byType(BackButtonIcon).first);
    await tester.pumpAndSettle();
    expect(harness.repository.applied, same(_istanbul));
    await _dispose(tester, harness);
  });

  testWidgets('current-location and preparation failures are recoverable',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final repository = _LocationRepository()..failCurrentResolution = true;
    final harness = await _pumpOverview(tester, repository: repository);
    await _requestCurrentLocation(tester);
    expect(find.textContaining('تعذر تحديد الموقع الحالي'), findsOneWidget);
    expect(repository.persistCalls, 0);
    await _dispose(tester, harness);

    tester.view.physicalSize = const Size(390, 844);
    final invalid = _LocationRepository()
      ..failPreparationByInvalidCandidate = true;
    final second = await _pumpOverview(tester, repository: invalid);
    await _requestCurrentLocation(tester);
    expect(find.textContaining('تعذر إعداد مقارنة موثوقة'), findsOneWidget);
    expect(invalid.persistCalls, 0);
    expect(second.viewModel.city, _istanbul.city);
    await _dispose(tester, second);
  });

  testWidgets('duplicate confirmation is locked while persistence is pending',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final repository = _LocationRepository()
      ..pendingPersistence = Completer<void>();
    final harness = await _pumpOverview(tester, repository: repository);
    await _openSearch(tester);
    await _searchAndSelect(tester, 'Paris', _paris);
    await _continue(tester);
    final button = find.byKey(const ValueKey<String>('location-confirm-apply'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    expect(
        tester
            .widget<InkWell>(find.descendant(
              of: button,
              matching: find.byType(InkWell),
            ))
            .onTap,
        isNull);
    expect(repository.persistCalls, 1);
    repository.pendingPersistence!.complete();
    await tester.pumpAndSettle();
    expect(repository.persistCalls, 1);
    await _dispose(tester, harness);
  });

  testWidgets('changed preferences invalidate the prior preview',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    var preferences = const PrayerCalculationPreferences();
    final repository = _LocationRepository();
    final notifications = _NotificationService();
    SharedPreferences.setMockInitialValues({});
    final viewModel = PrayerViewModel(
      repository,
      notifications,
      now: () => DateTime.utc(2026, 1, 1, 12),
      loadSettings: () async => preferences,
    );
    for (var i = 0; i < 12 && viewModel.dayResult == null; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    final preview = await viewModel.prepareLocationImpact(_paris);
    preferences = const PrayerCalculationPreferences(
      methodOverride: PrayerMethod.karachi,
      asrSchool: AsrSchool.hanafi,
    );
    final schedules = notifications.schedules;
    final result = await viewModel.applyLocationImpact(preview);
    expect(result.status, LocationImpactApplyStatus.reviewRequired);
    expect(repository.persistCalls, 0);
    expect(repository.applied, same(_istanbul));
    expect(notifications.schedules, schedules);
    expect(result.updatedPreview!.proposedDay.profile.method,
        PrayerMethod.karachi);
    expect(result.updatedPreview!.isAutomaticMethod, isFalse);
    final confirmed =
        await viewModel.applyLocationImpact(result.updatedPreview!);
    expect(confirmed.status, LocationImpactApplyStatus.applied);
    expect(viewModel.dayResult!.profile.method, PrayerMethod.karachi);
    expect(viewModel.dayResult!.profile.asrSchool, AsrSchool.hanafi);
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('preview uses production engine and automatic method policy',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    final harness = await _pumpOverview(tester);
    final schedules = harness.notifications.schedules;
    final preview = await harness.viewModel.prepareLocationImpact(_paris);
    expect(preview.currentDay!.profile.method, PrayerMethod.turkey);
    expect(preview.proposedDay.profile.method, PrayerMethod.muslimWorldLeague);
    expect(preview.isAutomaticMethod, isTrue);
    expect(preview.timezonesDiffer, isTrue);
    expect(preview.currentMethodName, isNotEmpty);
    expect(preview.proposedMethodName, isNotEmpty);
    final expectedCurrent =
        const AdhanPrayerCalculationEngine().calculatePartial(
      coordinates: preview.currentDay!.coordinates,
      date: preview.comparisonDate,
      zoneId: preview.currentDay!.zoneId,
      profile: preview.currentDay!.profile,
    );
    final expectedProposed =
        const AdhanPrayerCalculationEngine().calculatePartial(
      coordinates: preview.proposedDay.coordinates,
      date: preview.comparisonDate,
      zoneId: preview.proposedDay.zoneId,
      profile: preview.proposedDay.profile,
    );
    for (final event in PrayerEvent.values) {
      expect(
        preview.currentDay!.timeFor(event),
        expectedCurrent.timeFor(event),
      );
      expect(
        preview.proposedDay.timeFor(event),
        expectedProposed.timeFor(event),
      );
    }
    final comparison = PrayerTimeComparisonData.fromDays(
      current: preview.currentDay!,
      proposed: preview.proposedDay,
      comparisonDate: preview.comparisonDate,
      localeName: 'ar',
    );
    expect(comparison.rows, hasLength(6));
    expect(comparison.timezoneNoteRequired, isTrue);
    expect(harness.repository.persistCalls, 0);
    expect(harness.notifications.schedules, schedules);
    await _dispose(tester, harness);
  });

  testWidgets('different local dates compare the same displayed civil date',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repository = _LocationRepository();
    final notifications = _NotificationService();
    final viewModel = PrayerViewModel(
      repository,
      notifications,
      now: () => DateTime.utc(2026, 1, 1, 16),
      loadSettings: () async => const PrayerCalculationPreferences(),
    );
    for (var i = 0; i < 12 && viewModel.dayResult == null; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(viewModel.dayResult!.date, DateTime.utc(2026, 1, 1));
    final schedules = notifications.schedules;
    final preview = await viewModel.prepareLocationImpact(_tokyo);
    expect(preview.isDayBoundary, isTrue);
    expect(preview.timezonesDiffer, isTrue);
    expect(preview.comparisonDate, DateTime.utc(2026, 1, 1));
    expect(preview.currentDay!.date, DateTime.utc(2026, 1, 1));
    expect(preview.proposedDay.date, DateTime.utc(2026, 1, 1));
    expect(repository.persistCalls, 0);
    expect(notifications.schedules, schedules);
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
      'comparison uses six engine events and preserves signed local time',
      (tester) async {
    timezone_data.initializeTimeZones();
    final current = _comparisonDay(
      zoneId: 'Europe/Istanbul',
      fajr: DateTime.utc(2026, 1, 1, 2),
      sunrise: DateTime.utc(2026, 1, 1, 3, 30),
      dhuhr: DateTime.utc(2026, 1, 1, 9),
      asr: DateTime.utc(2026, 1, 1, 12),
      maghrib: DateTime.utc(2026, 1, 1, 15),
      isha: DateTime.utc(2026, 1, 1, 17),
    );
    final proposed = _comparisonDay(
      zoneId: 'Europe/London',
      fajr: DateTime.utc(2026, 1, 1, 4, 30),
      sunrise: DateTime.utc(2026, 1, 1, 5, 30),
      dhuhr: DateTime.utc(2026, 1, 1, 12),
      asr: DateTime.utc(2026, 1, 1, 14),
      maghrib: DateTime.utc(2026, 1, 1, 17),
      isha: DateTime.utc(2026, 1, 1, 19),
    );
    final data = PrayerTimeComparisonData.fromDays(
      current: current,
      proposed: proposed,
      comparisonDate: DateTime.utc(2026, 1, 1),
      localeName: 'en',
    );
    expect(data.rows, hasLength(6));
    expect(data.rows[1].event, PrayerEvent.sunrise);
    expect(data.rows[0].differenceMinutes, -30);
    expect(data.timezoneNoteRequired, isTrue);
  });

  testWidgets(
      'comparison does not wrap midnight differences and handles missing events',
      (tester) async {
    final current = _comparisonDay(
      zoneId: 'Europe/Istanbul',
      fajr: DateTime.utc(2026, 1, 1, 20, 55),
      sunrise: DateTime.utc(2026, 1, 1, 3),
      dhuhr: DateTime.utc(2026, 1, 1, 9),
      asr: DateTime.utc(2026, 1, 1, 12),
      maghrib: DateTime.utc(2026, 1, 1, 15),
      isha: null,
    );
    final proposed = _comparisonDay(
      zoneId: 'Europe/Istanbul',
      fajr: DateTime.utc(2026, 1, 1, 21, 5),
      sunrise: DateTime.utc(2026, 1, 1, 3),
      dhuhr: DateTime.utc(2026, 1, 1, 9),
      asr: DateTime.utc(2026, 1, 1, 12),
      maghrib: DateTime.utc(2026, 1, 1, 15),
      isha: DateTime.utc(2026, 1, 1, 17),
    );
    final data = PrayerTimeComparisonData.fromDays(
      current: current,
      proposed: proposed,
      comparisonDate: DateTime.utc(2026, 1, 1),
      localeName: 'en',
    );
    expect(data.rows[0].differenceMinutes, 10);
    expect(data.rows[0].currentDayOffset, 0);
    expect(data.rows[0].proposedDayOffset, 1);
    expect(data.rows[5].differenceMinutes, isNull);
    expect(data.rows[5].currentTime, isNull);
  });

  testWidgets('comparison preserves a month and year boundary day offset',
      (tester) async {
    final current = _comparisonDay(
      zoneId: 'Europe/Istanbul',
      fajr: DateTime.utc(2026, 12, 31, 20, 55),
      sunrise: DateTime.utc(2026, 12, 31, 21, 30),
      dhuhr: DateTime.utc(2026, 12, 31, 9),
      asr: DateTime.utc(2026, 12, 31, 12),
      maghrib: DateTime.utc(2026, 12, 31, 15),
      isha: DateTime.utc(2026, 12, 31, 17),
    );
    final proposed = _comparisonDay(
      zoneId: 'Europe/Istanbul',
      fajr: DateTime.utc(2026, 12, 31, 21, 5),
      sunrise: DateTime.utc(2026, 12, 31, 21, 30),
      dhuhr: DateTime.utc(2026, 12, 31, 9),
      asr: DateTime.utc(2026, 12, 31, 12),
      maghrib: DateTime.utc(2026, 12, 31, 15),
      isha: DateTime.utc(2026, 12, 31, 17),
    );
    final data = PrayerTimeComparisonData.fromDays(
      current: current,
      proposed: proposed,
      comparisonDate: DateTime.utc(2026, 12, 31),
      localeName: 'en',
    );
    expect(data.rows.first.differenceMinutes, 10);
    expect(data.rows.first.currentDayOffset, 0);
    expect(data.rows.first.proposedDayOffset, 1);
    expect(data.dateLabel, contains('December 31, 2026'));
  });

  testWidgets('DST changes preserve the civil-clock comparison basis',
      (tester) async {
    final current = _comparisonDay(
      zoneId: 'Europe/London',
      fajr: DateTime.utc(2026, 3, 29, 0, 30),
      sunrise: DateTime.utc(2026, 3, 29, 5),
      dhuhr: DateTime.utc(2026, 3, 29, 12),
      asr: DateTime.utc(2026, 3, 29, 15),
      maghrib: DateTime.utc(2026, 3, 29, 18),
      isha: DateTime.utc(2026, 3, 29, 20),
    );
    final proposed = _comparisonDay(
      zoneId: 'Europe/London',
      fajr: DateTime.utc(2026, 3, 29, 1, 30),
      sunrise: DateTime.utc(2026, 3, 29, 6),
      dhuhr: DateTime.utc(2026, 3, 29, 13),
      asr: DateTime.utc(2026, 3, 29, 16),
      maghrib: DateTime.utc(2026, 3, 29, 19),
      isha: DateTime.utc(2026, 3, 29, 21),
    );
    final comparison = PrayerTimeComparisonData.fromDays(
      current: current,
      proposed: proposed,
      comparisonDate: DateTime.utc(2026, 3, 29),
      localeName: 'en',
    );
    expect(comparison.timezoneNoteRequired, isFalse);
    expect(comparison.rows.first.differenceMinutes, 120);
  });

  testWidgets('responsive routes fit required viewports and large text',
      (tester) async {
    for (final size in const [
      Size(320, 568),
      Size(390, 844),
      Size(430, 932),
      Size(600, 900),
      Size(744, 1133),
      Size(834, 1194),
      Size(1024, 1366),
      Size(1194, 834),
      Size(1366, 1024),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      final harness = await _pumpOverview(tester);
      expect(tester.takeException(), isNull, reason: '$size overview');
      await _openSearch(tester);
      await _searchAndSelect(tester, 'London', _london);
      expect(tester.takeException(), isNull, reason: '$size search');
      await _continue(tester);
      expect(tester.takeException(), isNull, reason: '$size review');
      await _dispose(tester, harness);
    }
    tester.view.physicalSize = const Size(320, 568);
    final largeText = await _pumpOverview(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    await _openSearch(tester);
    await _searchAndSelect(tester, 'London', _london);
    await _continue(tester);
    expect(tester.takeException(), isNull);
    await _dispose(tester, largeText);
  });

  if (screenshotDirectory == null || screenshotDirectory.isEmpty) {
    test('Flutter screenshot capture is opt-in through environment', () {});
  } else {
    testWidgets('captures location flow and token preview screenshots',
        (tester) async {
      final output = Directory(screenshotDirectory);
      if (!output.existsSync()) output.createSync(recursive: true);
      await _captureOverview(tester, output,
          mode: 'dark',
          size: const Size(390, 844),
          name: 'location_overview_dark.png');
      await _captureOverview(tester, output,
          mode: 'light',
          size: const Size(390, 844),
          name: 'location_overview_light.png');
      await _captureSearch(tester, output,
          size: const Size(320, 568),
          selected: false,
          name: 'city_search_results_320x568.png');
      await _captureSearch(tester, output,
          size: const Size(430, 932),
          selected: true,
          name: 'city_search_selected_430x932.png');
      await _captureReview(tester, output,
          candidate: _paris,
          size: const Size(390, 844),
          name: 'impact_review_timezone_method.png');
      await _captureReview(tester, output,
          candidate: _london,
          size: const Size(834, 1194),
          name: 'impact_review_ipad_portrait.png');
      await _captureReview(tester, output,
          candidate: _london,
          size: const Size(1194, 834),
          name: 'impact_review_ipad_landscape.png');
      await _captureApplicationFailure(tester, output);
    });
  }
}

PrayerDayResult _comparisonDay({
  required String zoneId,
  required DateTime? fajr,
  required DateTime? sunrise,
  required DateTime? dhuhr,
  required DateTime? asr,
  required DateTime? maghrib,
  required DateTime? isha,
}) {
  const coordinates = PrayerCoordinates(41, 29, countryCode: 'TR');
  final profile = const PrayerCalculationPreferences().resolve(coordinates);
  final instants = <PrayerEvent, DateTime?>{
    PrayerEvent.fajr: fajr,
    PrayerEvent.sunrise: sunrise,
    PrayerEvent.dhuhr: dhuhr,
    PrayerEvent.asr: asr,
    PrayerEvent.maghrib: maghrib,
    PrayerEvent.isha: isha,
  };
  return PrayerDayResult(
    coordinates: coordinates,
    date: DateTime.utc(2026, 1, 1),
    zoneId: zoneId,
    profile: profile,
    times: {
      for (final entry in instants.entries)
        entry.key: PrayerTimeResult(
          origin: entry.value == null
              ? PrayerTimeOrigin.unavailable
              : PrayerTimeOrigin.astronomical,
          instant: entry.value,
        ),
    },
  );
}

Future<void> _captureOverview(
  WidgetTester tester,
  Directory output, {
  required String mode,
  required Size size,
  required String name,
}) async {
  final harness = await _pumpOverview(tester, mode: mode);
  await _capture(tester, output, size: size, name: name, mode: mode);
  await _dispose(tester, harness);
}

Future<void> _captureSearch(
  WidgetTester tester,
  Directory output, {
  required Size size,
  required bool selected,
  required String name,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  final harness = await _pumpOverview(tester);
  await _openSearch(tester);
  await tester.enterText(
      find.byKey(const ValueKey<String>('location-search-field')), 'London');
  await tester
      .tap(find.byKey(const ValueKey<String>('location-find-candidates')));
  await tester.pumpAndSettle();
  if (selected) {
    await tester.tap(find.byKey(_candidateKey(_london)));
    await tester.pump();
  }
  await _capture(tester, output, size: size, name: name);
  await _dispose(tester, harness);
}

Future<void> _captureReview(
  WidgetTester tester,
  Directory output, {
  required LocationData candidate,
  required Size size,
  required String name,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  final harness = await _pumpOverview(tester);
  await _openSearch(tester);
  await _searchAndSelect(tester, candidate.city, candidate);
  await _continue(tester);
  await _capture(tester, output, size: size, name: name);
  await _dispose(tester, harness);
}

Future<void> _captureApplicationFailure(
  WidgetTester tester,
  Directory output,
) async {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  final repository = _LocationRepository()..failPersistence = true;
  final harness = await _pumpOverview(tester, repository: repository);
  await _openSearch(tester);
  await _searchAndSelect(tester, 'Paris', _paris);
  await _continue(tester);
  await tester.ensureVisible(
      find.byKey(const ValueKey<String>('location-confirm-apply')));
  await tester
      .tap(find.byKey(const ValueKey<String>('location-confirm-apply')));
  await tester.pumpAndSettle();
  await _capture(
    tester,
    output,
    size: const Size(320, 568),
    name: 'impact_application_failure_320x568.png',
  );
  await _dispose(tester, harness);
}

Future<void> _capture(
  WidgetTester tester,
  Directory output, {
  required Size size,
  required String name,
  String mode = 'dark',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: name);
  final context = tester.element(find.byType(Scaffold).first);
  final palette = Theme.of(context).extension<SalatDesignTokens>()?.palette;
  expect(
    palette?.background,
    mode == 'dark'
        ? SalatPalette.dark.background
        : SalatPalette.light.background,
  );
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey<String>('location-capture-root')),
  );
  final bytes = await tester.runAsync<Uint8List>(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final data = await image.toByteData(format: ImageByteFormat.png);
      if (data == null) throw StateError('No screenshot bytes returned.');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  });
  expect(bytes, isNotNull);
  final file = File('${output.path}${Platform.pathSeparator}$name');
  await tester.runAsync(() => file.writeAsBytes(bytes!, flush: true));
  expect(await tester.runAsync(file.length), greaterThan(8));
}
