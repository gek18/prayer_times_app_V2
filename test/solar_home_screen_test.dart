import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_notification_scheduler.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_screen.dart';
import 'package:prayer_times_app/presentation/widgets/solar_prayer_hero.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;
import 'helpers/rtl_rendering_test_utils.dart';

class _HomeLocationRepository extends LocationRepository {
  final _location = _homeLocation;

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

class _PendingHomeLocationRepository extends _HomeLocationRepository {
  final pendingLocation = Completer<LocationData?>();

  @override
  Future<LocationData?> loadCachedLocation() => pendingLocation.future;
}

class _UnavailableHomeLocationRepository extends LocationRepository {
  @override
  Future<LocationData?> loadCachedLocation() async => null;

  @override
  Future<LocationData> resolveCurrentLocation({
    double? oldLat,
    double? oldLon,
    bool forceFresh = false,
    bool requestPermission = true,
  }) async =>
      throw StateError('No current location in the deterministic fixture.');
}

class _ControlledLoadingPrayerViewModel extends PrayerViewModel {
  _ControlledLoadingPrayerViewModel(
    super.locationRepo,
    super.notificationService, {
    super.now,
  });

  bool loading = true;

  @override
  bool get isLoading => loading;

  void setLoading(bool value) {
    loading = value;
    notifyListeners();
  }
}

const _homeLocation = LocationData(
  latitude: 41.0082,
  longitude: 28.9784,
  city: 'إسطنبول',
  zoneId: 'Europe/Istanbul',
  countryCode: 'TR',
);

class _BannerLifecycle {
  int mounts = 0;
  int disposals = 0;
}

class _BannerProbe extends StatefulWidget {
  const _BannerProbe({required this.lifecycle});

  final _BannerLifecycle lifecycle;

  @override
  State<_BannerProbe> createState() => _BannerProbeState();
}

class _BannerProbeState extends State<_BannerProbe> {
  @override
  void initState() {
    super.initState();
    widget.lifecycle.mounts++;
  }

  @override
  void dispose() {
    widget.lifecycle.disposals++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox(
        key: ValueKey<String>('home-test-banner'),
        width: 320,
        height: 50,
      );
}

class _HomeNotificationScheduler implements PrayerNotificationScheduler {
  @override
  Future<bool> requestPermissions() async => false;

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

  testWidgets('countdown ticks leave the banner alone until prayer changes',
      (tester) async {
    var now = DateTime.utc(2026, 6, 1, 8);
    final vm = PrayerViewModel(
        _HomeLocationRepository(), _HomeNotificationScheduler(),
        now: () => now);
    await _waitForPrayerData(tester, vm);
    var builds = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: [prayerViewModelProvider.overrideWith((ref) => vm)],
      child: Consumer(builder: (_, ref, __) {
        ref.watch(homePrayerSelection);
        return _homeTestApp(vm, listenToAllChanges: false,
            bannerAdBuilder: (_) {
          builds++;
          return const SizedBox.shrink();
        });
      }),
    ));
    await tester.pump();
    SolarPrayerHero hero() => tester.widget(find.byType(SolarPrayerHero));
    final initialBuilds = builds;
    final initialName = hero().eventName;
    final initialCountdown = hero().countdown;
    expect(initialBuilds, greaterThan(0));
    for (var i = 0; i < 3; i++) {
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(hero().countdown, isNot(initialCountdown));
    expect(builds, initialBuilds);
    now = vm.nextPrayerTime!.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(hero().eventName, isNot(initialName));
    expect(builds, greaterThan(initialBuilds));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Solar Home stays within the approved responsive matrix',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final viewModel = _createViewModel();

    await _waitForPrayerData(tester, viewModel);

    const sizes = <Size>[
      Size(320, 568),
      Size(360, 800),
      Size(390, 844),
      Size(412, 915),
      Size(428, 926),
      Size(430, 932),
      Size(600, 900),
      Size(744, 1133),
      Size(834, 1194),
      Size(900, 900),
      Size(1024, 1366),
      Size(1194, 834),
      Size(1366, 1024),
    ];

    for (final size in sizes) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(_homeTestApp(viewModel));
      await tester.pump();

      expect(tester.takeException(), isNull, reason: 'viewport $size');
      expect(find.byKey(const ValueKey<String>('home-hijri-date')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('prayer-entry-الفجر')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('prayer-entry-الشروق')),
          findsOneWidget);
      expect(find.text(viewModel.calculationMethodName), findsOneWidget);
    }
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('an empty banner reserves no gap and home scroll is clamped',
      (tester) async {
    final vm = _createViewModel();
    await _waitForPrayerData(tester, vm);
    await tester.pumpWidget(_homeTestApp(vm));
    final top = tester.getTopLeft(find.text(vm.city)).dy;
    await tester.pumpWidget(
        _homeTestApp(vm, bannerAdBuilder: (_) => const SizedBox.shrink()));
    expect(tester.getTopLeft(find.text(vm.city)).dy, top);
    final scroll = tester.widget<SingleChildScrollView>(
        find.byType(SingleChildScrollView).first);
    expect(scroll.physics, isA<ClampingScrollPhysics>());
    await tester.pumpWidget(const SizedBox.shrink());
    vm.dispose();
  });

  testWidgets('banner construction and lifecycle follow the stable load gate',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _PendingHomeLocationRepository();
    final viewModel = _ControlledLoadingPrayerViewModel(
      repository,
      _HomeNotificationScheduler(),
      now: () => DateTime.utc(2026, 6, 1, 8),
    );
    final bannerLifecycle = _BannerLifecycle();
    var bannerBuilds = 0;

    await tester.pumpWidget(
      _homeTestApp(
        viewModel,
        bannerAdBuilder: (_) {
          bannerBuilds++;
          return _BannerProbe(lifecycle: bannerLifecycle);
        },
      ),
    );

    expect(viewModel.isLoading, isTrue);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('action-select-location')),
        findsNothing);
    expect(find.byType(_BannerProbe), findsNothing);
    expect(bannerBuilds, 0);
    expect(bannerLifecycle.mounts, 0);

    repository.pendingLocation.complete(_homeLocation);
    await _waitForPrayerData(tester, viewModel);
    expect(viewModel.isLoading, isTrue);
    expect(find.byType(_BannerProbe), findsNothing);
    expect(bannerBuilds, 0);

    viewModel.setLoading(false);
    await tester.pump();
    expect(find.byType(_BannerProbe), findsOneWidget);
    expect(bannerBuilds, 1);
    expect(bannerLifecycle.mounts, 1);
    expect(bannerLifecycle.disposals, 0);
    final bannerRect = tester.getRect(
      find.byKey(const ValueKey<String>('home-test-banner')),
    );
    final cityRect = tester.getRect(find.text(viewModel.city));
    expect(bannerRect.bottom, lessThan(cityRect.top));

    viewModel.setLoading(false);
    await tester.pump();
    expect(bannerBuilds, 2);
    expect(bannerLifecycle.mounts, 1);
    expect(bannerLifecycle.disposals, 0);

    viewModel.setLoading(true);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(_BannerProbe), findsNothing);
    expect(bannerBuilds, 2);
    expect(bannerLifecycle.mounts, 1);
    expect(bannerLifecycle.disposals, 1);

    viewModel.setLoading(false);
    await tester.pump();
    expect(find.byType(_BannerProbe), findsOneWidget);
    expect(bannerBuilds, 3);
    expect(bannerLifecycle.mounts, 2);
    expect(bannerLifecycle.disposals, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('banner remains eligible when loaded content has an error',
      (tester) async {
    final viewModel = PrayerViewModel(
      _UnavailableHomeLocationRepository(),
      _HomeNotificationScheduler(),
      now: () => DateTime.utc(2026, 6, 1, 8),
    );
    final bannerLifecycle = _BannerLifecycle();

    await tester.pumpWidget(
      _homeTestApp(
        viewModel,
        bannerAdBuilder: (_) => _BannerProbe(lifecycle: bannerLifecycle),
      ),
    );
    for (var attempt = 0; attempt < 20 && viewModel.isLoading; attempt++) {
      await tester.pump();
    }

    expect(viewModel.isLoading, isFalse);
    expect(viewModel.dayResult, isNull);
    expect(viewModel.errorMessage, isNotEmpty);
    expect(find.byType(_BannerProbe), findsOneWidget);
    expect(bannerLifecycle.mounts, 1);
    expect(find.byKey(const ValueKey<String>('action-select-location-error')),
        findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('Solar Thread follows live state and marks sunrise as a marker',
      (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var now = DateTime.utc(2026, 6, 1, 8);
    final viewModel = _createViewModel(now: () => now);
    await _waitForPrayerData(tester, viewModel);

    await tester.pumpWidget(_homeTestApp(viewModel));
    expect(
      find.byKey(const ValueKey<String>('solar-thread-progress-0.500')),
      findsOneWidget,
    );
    expectRtlDirectionalIconRendered(
      tester,
      find.byKey(const ValueKey<String>('action-calculation-method')),
      logicalIcon: Icons.chevron_right,
    );
    final sunrise = viewModel.dayResult!.timeFor(PrayerEvent.sunrise)!;
    now = sunrise.toUtc().subtract(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(viewModel.nextPrayer, PrayerEvent.sunrise);
    expect(
      find.byKey(const ValueKey<String>('solar-thread-progress-0.333')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('prayer-marker-الشروق-upcoming')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('prayer-entry-الشروق')),
        matching: find.byIcon(Icons.wb_sunny_outlined),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('prayer-time-الشروق')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey<String>('prayer-time-الشروق')),
          )
          .data,
      viewModel.formatTime(sunrise),
    );
    expect(find.text('الحدث الشمسي القادم'), findsOneWidget);
    expect(find.text('مؤشر شمسي'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp(r'الشروق.*مؤشر شمسي وليس صلاة')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('prayer-status-الشروق-upcoming')),
      findsOneWidget,
    );

    now = sunrise.toUtc().add(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(viewModel.nextPrayer, PrayerEvent.dhuhr);
    expect(
      find.byKey(const ValueKey<String>('solar-thread-progress-0.500')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('prayer-marker-الظهر-upcoming')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('prayer-status-الفجر-past')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('prayer-status-الشروق-past')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('prayer-status-الظهر-upcoming')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey<String>('prayer-time-العصر')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('hero restores F2 event-time hierarchy responsively',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final viewModel = _createViewModel();
    await _waitForPrayerData(tester, viewModel);

    await tester.pumpWidget(_homeTestApp(viewModel));
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey<String>('next-event-name')))
          .style
          ?.fontSize,
      40,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey<String>('next-event-time')))
          .style
          ?.fontSize,
      52,
    );
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpWidget(_homeTestApp(viewModel));
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey<String>('next-event-name')))
          .style
          ?.fontSize,
      32,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey<String>('next-event-time')))
          .style
          ?.fontSize,
      40,
    );
    expect(tester.takeException(), isNull);
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('Home actions expose RTL semantics and existing destinations',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();

    final viewModel = _createViewModel();
    await _waitForPrayerData(tester, viewModel);

    final opened = <String>[];
    await tester.pumpWidget(
      _homeTestApp(
        viewModel,
        onSelectLocation: () => opened.add('location'),
        onOpenSettings: () => opened.add('settings'),
        onOpenQibla: () => opened.add('qibla'),
        onOpenHisn: () => opened.add('hisn'),
      ),
    );

    expect(
      Directionality.of(tester.element(find.byType(SolarHomeScreen))),
      TextDirection.rtl,
    );
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('الإعدادات'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    final cityBounds = tester
        .getRect(find.byKey(const ValueKey<String>('action-select-location')));
    final settingsBounds = tester
        .getRect(find.byKey(const ValueKey<String>('action-open-settings')));
    expect(cityBounds.center.dx, greaterThan(settingsBounds.center.dx));

    for (final action in const <(String, String)>[
      ('action-select-location', 'location'),
      ('action-open-settings', 'settings'),
      ('action-calculation-method', 'settings'),
      ('action-qibla', 'qibla'),
      ('action-hisn', 'hisn'),
    ]) {
      final finder = find.byKey(ValueKey<String>(action.$1));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pump(const Duration(milliseconds: 120));
    }

    expect(opened, ['location', 'settings', 'settings', 'qibla', 'hisn']);
    // Exact owner-approved label, compared by code point.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('action-hisn')),
        matching: find.text('ذِكْرٌ وَدُعَاءٌ'),
      ),
      findsOneWidget,
    );
    semantics.dispose();
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets('opaque hero fallback avoids backdrop blur', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar', 'SA'),
        supportedLocales: const [Locale('ar', 'SA')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: ThemeData.dark().copyWith(
          extensions: const <ThemeExtension<dynamic>>[SalatDesignTokens.dark],
        ),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: SolarPrayerHero(
                eventName: 'الظهر',
                eventTime: '12:34',
                countdown: '02:34:18',
                isSunrise: false,
                threadProgress: 0.5,
                opaqueFallback: true,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(SolarPrayerHero), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hero backdrop blur is clipped to the card bounds',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar', 'SA'),
        supportedLocales: const [Locale('ar', 'SA')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: ThemeData.dark().copyWith(
          extensions: const <ThemeExtension<dynamic>>[SalatDesignTokens.dark],
        ),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: SolarPrayerHero(
                eventName: 'الظهر',
                eventTime: '12:34',
                countdown: '02:34:18',
                isSunrise: false,
                threadProgress: 0.5,
              ),
            ),
          ),
        ),
      ),
    );

    final backdrop = find.byType(BackdropFilter);
    expect(backdrop, findsOneWidget);
    expect(
      find.ancestor(of: backdrop, matching: find.byType(ClipRRect)),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('light hero countdown uses the approved contrast color',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar', 'SA'),
        supportedLocales: const [Locale('ar', 'SA')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: ThemeData.light().copyWith(
          extensions: const <ThemeExtension<dynamic>>[SalatDesignTokens.light],
        ),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: SolarPrayerHero(
                eventName: 'الظهر',
                eventTime: '12:34',
                countdown: '02:34:18',
                isSunrise: false,
                threadProgress: 0.5,
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      tester
          .widget<Text>(
              find.byKey(const ValueKey<String>('next-event-countdown')))
          .style
          ?.color,
      SalatPalette.light.accentText,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Solar Home remains readable at 200 percent text scaling',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final viewModel = _createViewModel();
    await _waitForPrayerData(tester, viewModel);

    await tester.pumpWidget(_homeTestApp(viewModel, textScale: 2));
    expect(find.byKey(const ValueKey<String>('next-event-countdown')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('action-qibla')), findsOneWidget);
    expect(tester.takeException(), isNull);
    viewModel.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });
}

PrayerViewModel _createViewModel({DateTime Function()? now}) => PrayerViewModel(
      _HomeLocationRepository(),
      _HomeNotificationScheduler(),
      now: now ?? () => DateTime.utc(2026, 6, 1, 8),
    );

Widget _homeTestApp(
  PrayerViewModel viewModel, {
  bool listenToAllChanges = true,
  double textScale = 1,
  WidgetBuilder? bannerAdBuilder,
  VoidCallback? onSelectLocation,
  VoidCallback? onOpenSettings,
  VoidCallback? onOpenQibla,
  VoidCallback? onOpenHisn,
}) =>
    MaterialApp(
      locale: const Locale('ar', 'SA'),
      supportedLocales: const [Locale('ar', 'SA')],
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData.dark().copyWith(
        extensions: const <ThemeExtension<dynamic>>[SalatDesignTokens.dark],
      ),
      home: AnimatedBuilder(
        animation:
            listenToAllChanges ? viewModel : const AlwaysStoppedAnimation(0),
        builder: (context, _) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: SolarHomeScreen(
              state: viewModel,
              viewModel: viewModel,
              bannerAdBuilder: bannerAdBuilder,
              onSelectLocation: onSelectLocation ?? _noOp,
              onUseCurrentLocation: _noOp,
              onOpenSettings: onOpenSettings ?? _noOp,
              onOpenQibla: onOpenQibla ?? _noOp,
              onOpenHisn: onOpenHisn ?? _noOp,
              onOpenDailyDetails: _noOp,
            ),
          ),
        ),
      ),
    );

void _noOp() {}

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
