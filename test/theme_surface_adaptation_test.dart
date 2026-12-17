import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_qiblah/flutter_qiblah.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/core/theme/salat_theme.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/hisn_page.dart';
import 'package:prayer_times_app/presentation/location_city_search_page.dart';
import 'package:prayer_times_app/presentation/qubla_finder.dart';
import 'package:prayer_times_app/presentation/settings/app_settings_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'prayer_viewmodel_refresh_test.dart'
    show FakeLocationRepository, FakePrayerNotifications;

class _Permissions extends NotificationService {
  _Permissions({this.enabled = true});
  final bool enabled;
  @override
  Future<bool> areNotificationsEnabled() async => enabled;
  @override
  Future<bool> canScheduleExactAlarms() async => enabled;
}

class _Locations extends FakeLocationRepository {
  @override
  Future<List<LocationData>> resolveManualLocationCandidates(
          String query) async =>
      const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String hisnSourceJson;
  setUpAll(() async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    HijriCalendar.setLocal('ar');
    GoogleFonts.config.allowRuntimeFetching = false;
    await (FontLoader('NotoNaskhArabic')
          ..addFont(rootBundle.load('assets/fonts/NotoNaskhArabic.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
    await GoogleFonts.pendingFonts([
      GoogleFonts.tajawal(fontWeight: FontWeight.w400),
      GoogleFonts.tajawal(fontWeight: FontWeight.w500),
      GoogleFonts.tajawal(fontWeight: FontWeight.w600),
      GoogleFonts.tajawal(fontWeight: FontWeight.w700),
      GoogleFonts.robotoMono(fontWeight: FontWeight.w700),
    ]);
    hisnSourceJson = await File('assets/hisn_al_muslim.json').readAsString();
  });

  for (final isDark in [true, false]) {
    final mode = isDark ? 'dark' : 'light';
    final theme = isDark ? SalatTheme.dark() : SalatTheme.light();
    final palette =
        (isDark ? SalatDesignTokens.dark : SalatDesignTokens.light).palette;

    testWidgets(
        'Qibla uses $mode surroundings and retains dark compass artwork',
        (tester) async {
      await _setViewport(tester, const Size(320, 568));
      await tester.pumpWidget(_app(
        theme,
        QiblaFinder(
          requestLocationPermission: () async => true,
          sensorSupported: true,
          directionStream: Stream.value(const QiblahDirection(42, 0, 0)),
        ),
      ));
      await _pumpFrames(tester, 8);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('qibla-artwork-surface')),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
      expect(
          find.byKey(const ValueKey('qibla-artwork-surface')), findsOneWidget);
      expect(
          find.text(
              AppLocalizations.of(tester.element(find.byType(QiblaFinder)))
                  .qiblaPointTowardArrow),
          findsOneWidget);
      for (final direction in ['شمال', 'شرق', 'جنوب', 'غرب']) {
        expect(find.text(direction), findsOneWidget);
      }
      expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          palette.background);
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.backgroundColor, palette.background);
      expect(appBar.foregroundColor, palette.text);
      final surface = tester.widget<Container>(
          find.byKey(const ValueKey('qibla-artwork-surface')));
      final decoration = surface.decoration! as BoxDecoration;
      expect((decoration.gradient! as LinearGradient).colors, const [
        Color(0xFF0F2027),
        Color(0xFF203A43),
        Color(0xFF2C5364),
      ]);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Qibla permission, sensor and loading states are themed in $mode',
        (tester) async {
      await _setViewport(tester, const Size(320, 568));
      await tester.pumpWidget(_app(
        theme,
        QiblaFinder(
          key: const ValueKey<String>('permission-denied'),
          requestLocationPermission: () async => false,
        ),
      ));
      await _pumpFrames(tester, 4);
      expect(find.byKey(const ValueKey('qibla-retry')), findsOneWidget);
      expect(
          find.text(
              AppLocalizations.of(tester.element(find.byType(QiblaFinder)))
                  .qiblaPermissionRequired),
          findsOneWidget);
      expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          palette.background);

      await tester.pumpWidget(_app(
        theme,
        QiblaFinder(
            key: const ValueKey<String>('sensor-unsupported'),
            requestLocationPermission: () async => true,
            sensorSupported: false),
      ));
      await _pumpFrames(tester, 4);
      expect(
          find.text(
              AppLocalizations.of(tester.element(find.byType(QiblaFinder)))
                  .qiblaSensorUnsupported),
          findsOneWidget);

      final stream = StreamController<QiblahDirection>();
      addTearDown(stream.close);
      await tester.pumpWidget(_app(
        theme,
        QiblaFinder(
            key: const ValueKey<String>('sensor-loading'),
            requestLocationPermission: () async => true,
            sensorSupported: true,
            directionStream: stream.stream),
      ));
      await _pumpFrames(tester, 4);
      expect(find.byKey(const ValueKey('qibla-loading')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Qibla request and sensor stream failures remain recoverable in $mode',
        (tester) async {
      await _setViewport(tester, const Size(320, 568));
      await tester.pumpWidget(_app(
        theme,
        QiblaFinder(
            key: const ValueKey<String>('permission-failure'),
            requestLocationPermission: () async =>
                throw StateError('permission')),
      ));
      await _pumpFrames(tester, 4);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(QiblaFinder)));
      expect(find.text(l10n.qiblaPermissionFailure), findsOneWidget);

      final failedStream = StreamController<QiblahDirection>();
      addTearDown(failedStream.close);
      await tester.pumpWidget(_app(
        theme,
        QiblaFinder(
          key: const ValueKey<String>('sensor-stream-failure'),
          requestLocationPermission: () async => true,
          sensorSupported: true,
          directionStream: failedStream.stream,
        ),
      ));
      await _pumpFrames(tester, 4);
      failedStream.addError(StateError('sensor stream'));
      await _pumpFrames(tester, 2);
      expect(find.text(l10n.qiblaSensorFailure), findsOneWidget);
      expect(find.byKey(const ValueKey('qibla-retry')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Hisn preserves categories and Arabic reading content in $mode',
        (tester) async {
      await _setViewport(tester, const Size(320, 568));
      await tester.pumpWidget(_app(
        theme,
        HisnPage(loadData: () async => hisnSourceJson),
      ));
      await _pumpFrames(tester, 8);
      expect(find.byKey(const ValueKey('hisn-category-list')), findsOneWidget);
      final sections = jsonDecode(hisnSourceJson) as List<dynamic>;
      expect(
        tester
            .widget<ListView>(
              find.byKey(const ValueKey('hisn-category-list')),
            )
            .childrenDelegate
            .estimatedChildCount,
        sections.length + 1, // the source credit closes the list
      );
      expect(find.byKey(const ValueKey('hisn-category-0')), findsOneWidget);
      expect(find.text('أذكار الصباح'), findsOneWidget);
      expect(find.byIcon(Icons.book_outlined), findsNothing);
      final firstSection =
          find.byKey(const PageStorageKey<String>('hisn-section-0'));
      await tester.ensureVisible(firstSection);
      await tester.tap(firstSection);
      await tester.pump(const Duration(milliseconds: 250));
      final firstDhikr =
          (sections.first as Map<String, dynamic>)['azkar'] as List<dynamic>;
      final firstEntry = firstDhikr.first as Map<String, dynamic>;
      expect(find.text(firstEntry['text'] as String), findsOneWidget);
      final reading =
          tester.widget<Text>(find.text(firstEntry['text'] as String));
      expect(reading.style?.fontFamily, 'NotoNaskhArabic');
      expect(reading.textDirection, TextDirection.rtl);
      // References stay in the asset; only an established repeat count shows.
      expect(find.textContaining(firstEntry['source'] as String), findsNothing);
      final counted = firstDhikr.cast<Map<String, dynamic>>().firstWhere(
            (entry) => entry['repeat'] is int,
          );
      expect(
        find.text(AppLocalizations.of(tester.element(find.byType(HisnPage)))
            .hisnRepeatCount(counted['repeat'] as int)),
        findsWidgets,
      );
      expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          palette.background);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Hisn loading, empty and failed asset states are distinct in $mode',
        (tester) async {
      final pending = Completer<String>();
      await tester
          .pumpWidget(_app(theme, HisnPage(loadData: () => pending.future)));
      await tester.pump();
      expect(find.byKey(const ValueKey('hisn-loading')), findsOneWidget);
      pending.complete('[]');
      await _pumpFrames(tester, 3);
      expect(find.byKey(const ValueKey('hisn-empty')), findsOneWidget);

      await tester.pumpWidget(_app(
          theme,
          HisnPage(
              key: const ValueKey<String>('failed-hisn'),
              loadData: () async => throw StateError('asset'))));
      await _pumpFrames(tester, 4);
      expect(find.byKey(const ValueKey('hisn-error')), findsOneWidget);
      expect(
        find.text(
          AppLocalizations.of(tester.element(find.byType(HisnPage)))
              .hisnLoadFailure,
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('hisn-retry')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Settings dialog and numeric field retain themed input shapes in $mode',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(_app(
        theme,
        const AppSettingsPage(),
        notificationsEnabled: false,
      ));
      await _pumpFrames(tester, 6);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(AppSettingsPage)));
      expect(find.byType(AlertDialog), findsOneWidget);
      final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
      expect(dialog.backgroundColor, palette.surface);
      expect(find.text(l10n.settingsPermissionsTitle), findsOneWidget);
      await tester.tap(find.text(l10n.settingsPermissionLater));
      await _pumpFrames(tester, 4);
      await tester
          .ensureVisible(find.byKey(const ValueKey('settings-offsets')));
      await tester.tap(find.byKey(const ValueKey('settings-offsets')));
      await _pumpFrames(tester, 4);
      final field = find.byKey(const ValueKey('offset-fajr'));
      expect(field, findsOneWidget);
      final input = tester.widget<TextField>(field);
      expect(input.decoration!.border, isA<OutlineInputBorder>());
      expect(input.decoration!.focusedBorder, isA<OutlineInputBorder>());
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'Qibla and Hisn remain usable at compact, tablet and 200% text sizes',
      (tester) async {
    for (final size in [const Size(320, 568), const Size(834, 1194)]) {
      for (final isDark in [true, false]) {
        final theme = isDark ? SalatTheme.dark() : SalatTheme.light();
        await _setViewport(tester, size);
        await tester.pumpWidget(_app(
            theme,
            QiblaFinder(
              requestLocationPermission: () async => true,
              sensorSupported: true,
              directionStream: Stream.value(const QiblahDirection(65, 0, 0)),
            ),
            textScale: 2));
        await _pumpFrames(tester, 6);
        expect(find.byKey(const ValueKey('qibla-artwork-surface')),
            findsOneWidget);
        expect(tester.takeException(), isNull,
            reason: 'Qibla $size $isDark at 200%');
        await tester.pumpWidget(_app(
          theme,
          HisnPage(loadData: () async => hisnSourceJson),
          textScale: 2,
        ));
        await _pumpFrames(tester, 12);
        if (find.byKey(const ValueKey('hisn-loading')).evaluate().isNotEmpty) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.pump();
        }
        expect(
            find.byKey(const ValueKey('hisn-category-list')), findsOneWidget);
        expect(tester.takeException(), isNull,
            reason: 'Hisn $size $isDark at 200%');
      }
    }
  });

  testWidgets(
      'Qibla and Hisn retain the supported Arabic RTL and English LTR directions',
      (tester) async {
    for (final locale in [const Locale('ar', 'SA'), const Locale('en')]) {
      final theme = SalatTheme.light();
      await _setViewport(tester, const Size(390, 844));
      await tester.pumpWidget(_app(theme, const HisnPage(), locale: locale));
      await _pumpFrames(tester, 8);
      expect(Directionality.of(tester.element(find.byType(HisnPage))),
          locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr);
      await tester.pumpWidget(_app(
          theme,
          QiblaFinder(
            requestLocationPermission: () async => true,
            sensorSupported: true,
            directionStream: Stream.value(const QiblahDirection(45, 0, 0)),
          ),
          locale: locale));
      await _pumpFrames(tester, 6);
      expect(Directionality.of(tester.element(find.byType(QiblaFinder))),
          locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr);
      expect(tester.takeException(), isNull);
    }
  });

  for (final appearance in [
    ('dark', SalatTheme.dark()),
    ('light', SalatTheme.light()),
  ]) {
    testWidgets(
        'Hisn reading uses a comfortable tablet width in ${appearance.$1}',
        (tester) async {
      await _setViewport(tester, const Size(1194, 834));
      await tester.pumpWidget(_app(
        appearance.$2,
        HisnPage(loadData: () async => hisnSourceJson),
      ));
      await _pumpFrames(tester, 12);

      final list = find.byKey(const ValueKey<String>('hisn-category-list'));
      expect(tester.getSize(list).width, lessThanOrEqualTo(760));
      final section =
          find.byKey(const PageStorageKey<String>('hisn-section-0'));
      await tester.ensureVisible(section);
      await tester.tap(section);
      await tester.pumpAndSettle();
      expect(
          find.byKey(const ValueKey<String>('hisn-dhikr-0-0')), findsOneWidget);
      expect(
        tester
            .getSize(find.byKey(const ValueKey<String>('hisn-category-0')))
            .width,
        lessThanOrEqualTo(760),
      );
      expect(tester.takeException(), isNull);
    });
  }

  final outputDirectory = Platform.environment['SALAT_5C2B_SCREENSHOT_DIR'];
  if (outputDirectory == null || outputDirectory.isEmpty) {
    test(
        'Flutter surface screenshot capture is opt-in through SALAT_5C2B_SCREENSHOT_DIR',
        () {});
    return;
  }

  testWidgets('captures representative real Flutter surfaces in both themes',
      (tester) async {
    const compact = Size(390, 844);
    const tablet = Size(834, 1194);
    SharedPreferences.setMockInitialValues({});
    final vm = PrayerViewModel(
      _Locations(),
      FakePrayerNotifications(),
      now: () => DateTime.utc(2026, 6, 1, 8),
    );
    var vmDisposed = false;
    void disposeVm() {
      if (vmDisposed) return;
      vmDisposed = true;
      vm.dispose();
    }

    addTearDown(disposeVm);
    await tester.pump(const Duration(milliseconds: 1));
    for (var attempt = 0; attempt < 20 && vm.dayResult == null; attempt++) {
      await tester.pump();
    }
    expect(vm.dayResult, isNotNull);
    // Finish the fake notification sync started after the result is published.
    for (var attempt = 0; attempt < 4; attempt++) {
      await tester.pump();
    }
    await tester
        .runAsync(() => Directory(outputDirectory).create(recursive: true));

    for (final isDark in [true, false]) {
      final name = isDark ? 'dark' : 'light';
      final theme = isDark ? SalatTheme.dark() : SalatTheme.light();
      final direction = Stream.value(const QiblahDirection(52, 0, 0));
      await _capture(
          tester,
          theme,
          QiblaFinder(
            requestLocationPermission: () async => true,
            sensorSupported: true,
            directionStream: direction,
          ),
          '$name-qibla-390x844',
          compact,
          outputDirectory);
      await _capture(
          tester,
          theme,
          QiblaFinder(
            requestLocationPermission: () async => true,
            sensorSupported: true,
            directionStream: Stream.value(const QiblahDirection(52, 0, 0)),
          ),
          '$name-qibla-834x1194',
          tablet,
          outputDirectory);

      await _capture(tester, theme, const HisnPage(), '$name-hisn-list-390x844',
          compact, outputDirectory);
      await _capture(tester, theme, const HisnPage(),
          '$name-hisn-list-834x1194', tablet, outputDirectory);
      await _capture(
          tester,
          theme,
          const HisnPage(),
          '$name-hisn-reading-390x844',
          compact,
          outputDirectory, afterPump: (tester) async {
        final section =
            find.byKey(const PageStorageKey<String>('hisn-section-0'));
        await tester.ensureVisible(section);
        await tester.tap(section);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('hisn-dhikr-0-0')),
          findsOneWidget,
          reason: 'The reading capture includes an expanded dhikr section',
        );
      });
      await _capture(
          tester,
          theme,
          const HisnPage(),
          '$name-hisn-reading-1194x834',
          const Size(1194, 834),
          outputDirectory, afterPump: (tester) async {
        final section =
            find.byKey(const PageStorageKey<String>('hisn-section-0'));
        await tester.ensureVisible(section);
        await tester.tap(section);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('hisn-dhikr-0-0')),
          findsOneWidget,
          reason: 'The landscape capture includes an expanded dhikr section',
        );
      });

      await _capture(tester, theme, _home(vm), '$name-home-390x844', compact,
          outputDirectory);
      SharedPreferences.setMockInitialValues({});
      await _capture(tester, theme, const AppSettingsPage(),
          '$name-settings-390x844', compact, outputDirectory);
      await _capture(tester, theme, LocationCitySearchPage(viewModel: vm),
          '$name-city-search-390x844', compact, outputDirectory);
      SharedPreferences.setMockInitialValues({});
      await _capture(tester, theme, const AppSettingsPage(),
          '$name-settings-permission-dialog-390x844', compact, outputDirectory,
          notificationsEnabled: false,
          afterPump: (tester) async =>
              expect(find.byType(AlertDialog), findsOneWidget));
    }
    await tester.pumpWidget(const SizedBox.shrink());
    disposeVm();
    await tester.pump(const Duration(milliseconds: 1));
  });
}

Widget _home(PrayerViewModel vm) => SolarHomeScreen(
      state: vm,
      viewModel: vm,
      bannerAdBuilder: null,
      onSelectLocation: () {},
      onUseCurrentLocation: () {},
      onOpenSettings: () {},
      onOpenQibla: () {},
      onOpenHisn: () {},
      onOpenDailyDetails: () {},
    );

Widget _app(ThemeData theme, Widget child,
        {double textScale = 1,
        bool notificationsEnabled = true,
        Locale locale = const Locale('ar', 'SA')}) =>
    ProviderScope(
      overrides: [
        notificationServiceProvider.overrideWithValue(
          _Permissions(enabled: notificationsEnabled),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: theme,
        builder: (context, appChild) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: appChild!,
        ),
        home: child,
      ),
    );

Future<void> _setViewport(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpFrames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

typedef _AfterPump = Future<void> Function(WidgetTester tester);

Future<void> _capture(
  WidgetTester tester,
  ThemeData theme,
  Widget child,
  String name,
  Size size,
  String directory, {
  bool notificationsEnabled = true,
  _AfterPump? afterPump,
}) async {
  final key = GlobalKey();
  await _setViewport(tester, size);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      notificationServiceProvider.overrideWithValue(
        _Permissions(enabled: notificationsEnabled),
      ),
    ],
    child: RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar', 'SA'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: theme,
        home: child,
      ),
    ),
  ));
  await _pumpFrames(tester, 8);
  if (afterPump != null) await afterPump(tester);
  expect(tester.takeException(), isNull,
      reason: '$name rendered without framework errors');
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final data = await image.toByteData(format: ImageByteFormat.png);
      if (data == null) throw StateError('Flutter did not return PNG bytes');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  });
  expect(bytes, isNotNull);
  final file = File('$directory${Platform.pathSeparator}$name.png');
  final written =
      await tester.runAsync(() => file.writeAsBytes(bytes!, flush: true));
  expect(written, isNotNull);
  expect(await tester.runAsync(file.length), greaterThan(1000));
}
