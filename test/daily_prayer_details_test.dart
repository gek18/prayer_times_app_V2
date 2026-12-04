import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:prayer_times_app/core/services/interstitial_ad_manager.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_notification_scheduler.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/daily_prayer_details_page.dart';
import 'package:prayer_times_app/presentation/home_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;
import 'helpers/rtl_rendering_test_utils.dart';

class _DetailsLocationRepository extends LocationRepository {
  _DetailsLocationRepository({LocationData? location})
      : _location = location ??
            LocationData(
              latitude: 41.0082,
              longitude: 28.9784,
              city: 'إسطنبول',
              zoneId: 'Europe/Istanbul',
              countryCode: 'TR',
            );

  final LocationData _location;

  @override
  Future<LocationData?> loadCachedLocation() async => _location;

  @override
  Future<LocationData> resolveCurrentLocation({
    double? oldLat,
    double? oldLon,
    bool forceFresh = false,
    bool requestPermission = true,
  }) async =>
      _location;
}

class _DetailsNotificationScheduler implements PrayerNotificationScheduler {
  int scheduleCallCount = 0;

  @override
  Future<bool> requestPermissions() async => false;

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {
    scheduleCallCount++;
  }
}

class _DetailsNotificationService extends NotificationService {
  @override
  Future<bool> requestPermissions() async => false;

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {}
}

class _PendingNotificationService extends NotificationService {
  final requestResult = Completer<bool>();
  int requestCount = 0;

  @override
  Future<bool> areNotificationsEnabled() async => false;

  @override
  Future<bool> requestPermissions() {
    requestCount++;
    return requestResult.future;
  }

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {}
}

void main() {
  setUpAll(() {
    timezone_data.initializeTimeZones();
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    timezone.setLocalLocation(timezone.getLocation('Europe/Istanbul'));
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Details shows six real events and browses calculated dates',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();

    final viewModel = _createViewModel();
    var isDisposed = false;
    void disposeViewModel() {
      if (isDisposed) return;
      viewModel.dispose();
      isDisposed = true;
    }

    addTearDown(disposeViewModel);
    await _waitForPrayerData(tester, viewModel);
    final liveDay = viewModel.dayResult!;

    await tester.pumpWidget(_detailsApp(viewModel, liveDay));
    final l10n = AppLocalizations.of(tester.element(
      find.byType(DailyPrayerDetailsPage),
    ));
    expect(
      Directionality.of(tester.element(find.byType(DailyPrayerDetailsPage))),
      TextDirection.rtl,
    );
    expect(find.byType(Switch), findsNothing);
    expect(
        find.byKey(const ValueKey<String>('next-event-time')), findsOneWidget);

    const expectedNames = <String>[
      'الفجر',
      'الشروق',
      'الظهر',
      'العصر',
      'المغرب',
      'العشاء',
    ];
    for (var index = 0; index < PrayerEvent.values.length; index++) {
      final event = PrayerEvent.values[index];
      final name = expectedNames[index];
      expect(
          find.byKey(ValueKey<String>('prayer-entry-$name')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(ValueKey<String>('prayer-entry-$name')),
          matching: find.text(viewModel.formatTime(liveDay.timeFor(event))),
        ),
        findsOneWidget,
      );
    }
    expect(find.text(l10n.sunriseMarker), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp(r'الشروق.*مؤشر شمسي وليس صلاة')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('prayer-entry-الشروق')),
        matching: find.byIcon(Icons.wb_sunny_outlined),
      ),
      findsOneWidget,
    );
    expect(find.text('طريقة الحساب'), findsOneWidget);
    expect(find.text(liveDay.profile.methodName), findsOneWidget);
    expect(
      find.text(
          'تُدار تنبيهات الصلاة من الإعدادات؛ لا تتوفر إعدادات مستقلة لكل صلاة.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    final yesterday = DateTime.utc(
      liveDay.date.year,
      liveDay.date.month,
      liveDay.date.day - 1,
    );
    final yesterdayResult = viewModel.dayResultForDate(yesterday)!;
    expectRtlDirectionalIconRendered(
      tester,
      find.byKey(const ValueKey<String>('daily-previous-day')),
      logicalIcon: Icons.chevron_left,
    );
    expectRtlDirectionalIconRendered(
      tester,
      find.byKey(const ValueKey<String>('daily-next-day')),
      logicalIcon: Icons.chevron_right,
    );
    expectRtlDirectionalIconRendered(
      tester,
      find.byKey(const ValueKey<String>('daily-details-back')),
      logicalIcon: Icons.arrow_back,
    );
    expectRtlDirectionalIconRendered(
      tester,
      find.byKey(const ValueKey<String>('daily-method-entry')),
      logicalIcon: Icons.chevron_right,
    );
    await tester.tap(find.byKey(const ValueKey<String>('daily-previous-day')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('daily-return-to-today')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('next-event-time')), findsNothing);
    expect(
      find.text('العد التنازلي والحالة المباشرة متاحان لليوم الحالي فقط.'),
      findsOneWidget,
    );
    for (final event in PrayerEvent.values) {
      final name = expectedNames[PrayerEvent.values.indexOf(event)];
      expect(
        find.byKey(ValueKey<String>('prayer-marker-$name-past')),
        findsOneWidget,
      );
      expect(
        find.text(viewModel.formatTime(yesterdayResult.timeFor(event))),
        findsOneWidget,
      );
    }

    await tester.tap(find.byKey(const ValueKey<String>('daily-next-day')));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey<String>('next-event-time')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('daily-return-to-today')),
        findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('daily-next-day')));
    await tester.pumpAndSettle();
    expect(
      find.text('العد التنازلي والحالة المباشرة متاحان لليوم الحالي فقط.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey<String>('next-event-time')), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('daily-return-to-today')),
      findsOneWidget,
    );

    await tester
        .tap(find.byKey(const ValueKey<String>('daily-return-to-today')));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey<String>('next-event-time')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('daily-return-to-today')),
        findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
    disposeViewModel();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('previous and next actions cross month and year boundaries',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _verifyDateBoundary(
      tester,
      initialDate: DateTime.utc(2025, 3, 1),
      actions: [
        ('previous', DateTime.utc(2025, 2, 28)),
        ('next', DateTime.utc(2025, 3, 1)),
      ],
    );
    await _verifyDateBoundary(
      tester,
      initialDate: DateTime.utc(2025, 12, 31),
      actions: [
        ('next', DateTime.utc(2026, 1, 1)),
        ('previous', DateTime.utc(2025, 12, 31)),
      ],
    );
  });

  testWidgets('Details fits the nine viewport matrix and 200% text scale',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final viewModel = _createViewModel();
    var isDisposed = false;
    void disposeViewModel() {
      if (isDisposed) return;
      viewModel.dispose();
      isDisposed = true;
    }

    addTearDown(disposeViewModel);
    await _waitForPrayerData(tester, viewModel);
    final day = viewModel.dayResult!;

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
      await tester.pumpWidget(_detailsApp(viewModel, day));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'viewport $size');
      expect(find.byKey(const ValueKey<String>('daily-previous-day')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('prayer-entry-العشاء')),
          findsOneWidget);
      expect(find.byType(DailyPrayerDetailsPage), findsOneWidget);
    }

    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpWidget(_detailsApp(viewModel, day, textScale: 2));
    expect(tester.takeException(), isNull, reason: '200% text scale');
    await tester.ensureVisible(
      find.text(
          'تُدار تنبيهات الصلاة من الإعدادات؛ لا تتوفر إعدادات مستقلة لكل صلاة.'),
    );
    await tester.pump();
    expect(tester.takeException(), isNull, reason: '200% scrolled content');
    expect(
      find.text(
          'تُدار تنبيهات الصلاة من الإعدادات؛ لا تتوفر إعدادات مستقلة لكل صلاة.'),
      findsOneWidget,
    );
    disposeViewModel();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
      'selected dates leave applied prayer, location, preferences and notices untouched',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'cached_location_snapshot_v1': 'applied-location-sentinel',
      'unrelated-setting': 'keep-me',
    });

    final schedule = _DetailsNotificationScheduler();
    final viewModel = _createViewModel(
      locationRepository: _DetailsLocationRepository(
        location: LocationData(
          latitude: 40.7128,
          longitude: -74.0060,
          city: 'نيويورك',
          zoneId: 'America/New_York',
          countryCode: 'US',
          isManual: true,
        ),
      ),
      scheduler: schedule,
    );
    var isDisposed = false;
    void disposeViewModel() {
      if (isDisposed) return;
      viewModel.dispose();
      isDisposed = true;
    }

    addTearDown(disposeViewModel);
    await _waitForPrayerData(tester, viewModel);
    await tester.pump();
    final appliedDay = viewModel.dayResult!;
    final appliedNextEvent = viewModel.nextPrayer;
    final appliedNextTime = viewModel.nextPrayerTime;
    final appliedCountdown = viewModel.timeUntilNextPrayer;
    final appliedCity = viewModel.city;
    final appliedMethod = appliedDay.profile;
    final appliedZone = appliedDay.zoneId;
    final appliedManual = viewModel.isManualLocation;
    final schedulesBeforeBrowsing = schedule.scheduleCallCount;
    final prefs = await SharedPreferences.getInstance();
    Map<String, Object?> preferenceSnapshot() => {
          for (final key in prefs.getKeys()) key: prefs.get(key),
        };
    final persistedBeforeBrowsing = preferenceSnapshot();

    void expectLiveStateUnchanged() {
      expect(identical(viewModel.dayResult, appliedDay), isTrue);
      expect(viewModel.nextPrayer, appliedNextEvent);
      expect(viewModel.nextPrayerTime, appliedNextTime);
      expect(viewModel.timeUntilNextPrayer, appliedCountdown);
      expect(viewModel.city, appliedCity);
      expect(viewModel.calculationMethodName, appliedMethod.methodName);
      expect(viewModel.dayResult?.profile.method, appliedMethod.method);
      expect(viewModel.dayResult?.zoneId, appliedZone);
      expect(viewModel.isManualLocation, appliedManual);
      expect(schedule.scheduleCallCount, schedulesBeforeBrowsing);
      expect(preferenceSnapshot(), persistedBeforeBrowsing);
    }

    await tester.pumpWidget(_detailsApp(viewModel, appliedDay));
    await tester.tap(find.byKey(const ValueKey<String>('daily-previous-day')));
    await tester.pumpAndSettle();
    expectLiveStateUnchanged();
    await tester.tap(find.byKey(const ValueKey<String>('daily-next-day')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('daily-next-day')));
    await tester.pumpAndSettle();
    expectLiveStateUnchanged();

    final boundaryDates = <DateTime>[
      DateTime.utc(2026, 6, 30), // End of month.
      DateTime.utc(2026, 12, 31), // End of year.
      DateTime.utc(2028, 2, 29), // Leap day.
      DateTime.utc(2026, 3, 8), // America/New_York spring DST boundary.
      DateTime.utc(2026, 11, 1), // America/New_York fall DST boundary.
    ];
    final activeZone = timezone.getLocation(appliedZone);
    for (final date in boundaryDates) {
      final projected = viewModel.dayResultForDate(date);
      expect(projected, isNotNull, reason: 'supported date $date');
      expect(projected!.date, date);
      expect(projected.coordinates.latitude, appliedDay.coordinates.latitude);
      expect(projected.coordinates.longitude, appliedDay.coordinates.longitude);
      expect(projected.zoneId, appliedZone);
      expect(projected.profile.method, appliedMethod.method);
      for (final event in PrayerEvent.values) {
        final instant = projected.timeFor(event);
        if (instant == null) continue;
        final local = timezone.TZDateTime.from(instant, activeZone);
        expect(
          DateTime.utc(local.year, local.month, local.day),
          date,
          reason: '$event belongs to selected location date $date',
        );
      }
      expectLiveStateUnchanged();
    }

    await tester.pumpWidget(const SizedBox.shrink());
    disposeViewModel();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('Home opens Details and returns to Home', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final manager = InterstitialAdManager(
      readiness: Future<bool>.value(false),
      loader: _UnusedInterstitialLoader(),
      adUnitId: null,
    );
    addTearDown(manager.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          locationRepositoryProvider
              .overrideWithValue(_DetailsLocationRepository()),
          notificationServiceProvider
              .overrideWithValue(_DetailsNotificationService()),
          interstitialAdManagerProvider.overrideWithValue(manager),
        ],
        child: _localizedApp(const HomePage()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1));
    for (var attempt = 0;
        attempt < 20 &&
            find
                .byKey(const ValueKey<String>('home-hijri-date'))
                .evaluate()
                .isEmpty;
        attempt++) {
      await tester.pump();
    }

    expect(find.byType(SolarHomeScreen), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('action-open-daily-details')),
    );
    await tester
        .tap(find.byKey(const ValueKey<String>('action-open-daily-details')));
    await tester.pumpAndSettle();
    expect(find.byType(DailyPrayerDetailsPage), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('prayer-entry-العشاء')),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('daily-details-back')));
    await tester.pumpAndSettle();
    expect(find.byType(DailyPrayerDetailsPage), findsNothing);
    expect(find.byType(SolarHomeScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    // This test supplies the provider's manager, so it owns its disposal.
    // Dispose before the widget-test binding checks for pending fake timers.
    manager.dispose();
  });

  testWidgets(
      'Home requests notification permission before ads readiness and '
      'tolerates disposal during the native request', (tester) async {
    final adReadiness = Completer<bool>();
    final manager = InterstitialAdManager(
      readiness: adReadiness.future,
      loader: _UnusedInterstitialLoader(),
      adUnitId: null,
    );
    final service = _PendingNotificationService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          locationRepositoryProvider
              .overrideWithValue(_DetailsLocationRepository()),
          notificationServiceProvider.overrideWithValue(service),
          interstitialAdManagerProvider.overrideWithValue(manager),
        ],
        child: _localizedApp(const HomePage()),
      ),
    );
    await tester.pump();
    for (var attempt = 0;
        attempt < 10 && service.requestCount == 0;
        attempt++) {
      await tester.pump();
    }
    expect(service.requestCount, 1,
        reason: 'the notification request is independent of ad readiness');
    expect(adReadiness.isCompleted, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    service.requestResult.complete(true);
    await tester.pump();
    expect(tester.takeException(), isNull);

    adReadiness.complete(false);
    await tester.pump();
    manager.dispose();
  });
}

PrayerViewModel _createViewModel({
  LocationRepository? locationRepository,
  _DetailsNotificationScheduler? scheduler,
  DateTime Function()? now,
}) =>
    PrayerViewModel(
      locationRepository ?? _DetailsLocationRepository(),
      scheduler ?? _DetailsNotificationScheduler(),
      now: now ?? () => DateTime.utc(2026, 6, 1, 8),
    );

Future<void> _expectSelectedDate(
  WidgetTester tester,
  PrayerViewModel viewModel,
  DateTime date,
) async {
  final context = tester.element(find.byType(DailyPrayerDetailsPage));
  final l10n = AppLocalizations.of(context);
  final fullDate = MaterialLocalizations.of(context).formatFullDate(
    DateTime(date.year, date.month, date.day),
  );
  expect(
    find.bySemanticsLabel(
      l10n.selectedDateSemantics(
        fullDate,
        viewModel
            .hijriDateForDate(DateTime.utc(date.year, date.month, date.day)),
      ),
    ),
    findsOneWidget,
  );
}

Future<void> _verifyDateBoundary(
  WidgetTester tester, {
  required DateTime initialDate,
  required List<(String, DateTime)> actions,
}) async {
  final viewModel =
      _createViewModel(now: () => initialDate.add(const Duration(hours: 8)));
  await _waitForPrayerData(tester, viewModel);
  final semantics = tester.ensureSemantics();
  await tester.pumpWidget(_detailsApp(viewModel, viewModel.dayResult!));
  await _expectSelectedDate(tester, viewModel, initialDate);

  for (final (direction, expectedDate) in actions) {
    final key =
        direction == 'previous' ? 'daily-previous-day' : 'daily-next-day';
    await tester.tap(find.byKey(ValueKey<String>(key)));
    await tester.pumpAndSettle();
    await _expectSelectedDate(tester, viewModel, expectedDate);
  }

  semantics.dispose();
  await tester.pumpWidget(const SizedBox.shrink());
  viewModel.dispose();
}

Widget _detailsApp(
  PrayerViewModel viewModel,
  PrayerDayResult day, {
  double textScale = 1,
}) =>
    _localizedApp(
      AnimatedBuilder(
        animation: viewModel,
        builder: (context, _) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: DailyPrayerDetailsPage(
              viewModel: viewModel,
              initialDay: day,
            ),
          ),
        ),
      ),
    );

Widget _localizedApp(Widget home) => MaterialApp(
      locale: const Locale('ar', 'SA'),
      supportedLocales: const [Locale('ar', 'SA')],
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData.dark().copyWith(
        extensions: const <ThemeExtension<dynamic>>[SalatDesignTokens.dark],
      ),
      home: home,
    );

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

class _UnusedInterstitialLoader implements InterstitialAdLoader {
  @override
  Future<InterstitialAdHandle?> load(String adUnitId) async => null;
}
