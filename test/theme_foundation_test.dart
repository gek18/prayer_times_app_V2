import 'package:prayer_times_app/presentation/qubla_finder.dart';
import 'package:prayer_times_app/presentation/hisn_page.dart';
import 'package:flutter_qiblah/flutter_qiblah.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageByteFormat, SemanticsAction, Tristate;
import 'package:flutter/rendering.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/settings/appearance_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:prayer_times_app/core/services/interstitial_ad_manager.dart';
import 'package:prayer_times_app/core/services/notification_permission_coordinator.dart';
import 'package:prayer_times_app/core/theme/appearance_controller.dart';
import 'package:prayer_times_app/core/theme/appearance_preference.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/core/theme/salat_theme.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/main.dart';
import 'package:prayer_times_app/presentation/home_page.dart';
import 'package:prayer_times_app/presentation/settings/app_settings_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/prayer_banner_ad.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import 'prayer_viewmodel_refresh_test.dart'
    show FakeLocationRepository, FakePrayerNotifications;

class _Locations extends FakeLocationRepository {
  int reads = 0;
  int resolutions = 0;

  @override
  Future<LocationData?> loadCachedLocation() async {
    reads++;
    return location;
  }

  @override
  Future<LocationData> resolveCurrentLocation(
      {double? oldLat,
      double? oldLon,
      bool forceFresh = false,
      bool requestPermission = true}) async {
    resolutions++;
    return location;
  }
}

class _PrayerNotifications extends FakePrayerNotifications {
  int requests = 0;
  @override
  Future<bool> requestPermissions() async {
    requests++;
    return false;
  }
}

class _Notifications extends NotificationService {
  int checks = 0;
  int requests = 0;
  @override
  Future<bool> areNotificationsEnabled() async {
    checks++;
    return true;
  }

  @override
  Future<bool> canScheduleExactAlarms() async {
    checks++;
    return true;
  }

  @override
  Future<bool> requestPermissions() async {
    requests++;
    return false;
  }
}

class _Loader implements InterstitialAdLoader {
  int loads = 0;
  @override
  Future<InterstitialAdHandle?> load(String adUnitId) async {
    loads++;
    return null;
  }
}

class _Manager extends InterstitialAdManager {
  _Manager(_Loader loader)
      : super(readiness: Future.value(false), loader: loader, adUnitId: null);
  int starts = 0;
  int disposals = 0;
  @override
  Future<void> start() {
    starts++;
    return super.start();
  }

  @override
  void dispose() {
    disposals++;
    super.dispose();
  }
}

Future<void> _pump(WidgetTester tester) async {
  for (var frame = 0; frame < 12; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await _pump(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    tzdata.initializeTimeZones();
    GoogleFonts.config.allowRuntimeFetching = false;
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
  });

  for (final brightness in Brightness.values) {
    test(
        '${brightness.name} installs matching tokens, typography and semantic Material defaults',
        () {
      final theme = brightness == Brightness.dark
          ? SalatTheme.dark()
          : SalatTheme.light();
      final tokens = brightness == Brightness.dark
          ? SalatDesignTokens.dark
          : SalatDesignTokens.light;
      final palette = tokens.palette;
      expect(theme.brightness, brightness);
      expect(theme.colorScheme.brightness, brightness);
      expect(theme.extension<SalatDesignTokens>(), same(tokens));
      for (final style in [
        theme.textTheme.displayLarge,
        theme.textTheme.headlineSmall,
        theme.textTheme.titleLarge,
        theme.textTheme.bodyLarge,
        theme.textTheme.bodyMedium,
        theme.textTheme.labelLarge,
        theme.primaryTextTheme.bodyLarge
      ]) {
        expect(style?.fontFamily, startsWith('Tajawal'));
      }
      expect(theme.textTheme.bodyLarge?.color, palette.text);
      expect(theme.colorScheme.primary, palette.accentText);
      expect(theme.colorScheme.outline, palette.outline);
      expect(theme.colorScheme.outlineVariant, palette.line);
      expect(theme.dialogTheme.backgroundColor, palette.surface);
      expect(theme.bottomSheetTheme.backgroundColor, palette.surface);
      expect(theme.appBarTheme.foregroundColor, palette.text);
      expect(theme.snackBarTheme.contentTextStyle?.fontFamily,
          startsWith('Tajawal'));
      expect(theme.snackBarTheme.actionTextColor, palette.accentText);
      expect(theme.progressIndicatorTheme.color, palette.accentText);
      expect(theme.textSelectionTheme.cursorColor, palette.accentText);
      expect(theme.textSelectionTheme.selectionHandleColor, palette.accentText);
      expect(theme.textSelectionTheme.selectionColor,
          palette.accentText.withValues(alpha: 0.24));
      expect(theme.focusColor, palette.focus.withValues(alpha: 0.16));
      expect(theme.disabledColor, palette.textMuted);
      expect(theme.inputDecorationTheme.enabledBorder, isNull);
      expect(theme.inputDecorationTheme.focusedBorder, isNull);
      expect(theme.switchTheme.trackColor?.resolve({WidgetState.selected}),
          palette.accentText);
      expect(theme.switchTheme.trackColor?.resolve({WidgetState.disabled}),
          palette.surfaceRaised);
      expect(theme.switchTheme.thumbColor?.resolve({WidgetState.disabled}),
          palette.textMuted);
      expect(theme.switchTheme.thumbColor?.resolve({}), palette.outline);
      expect(theme.switchTheme.trackOutlineColor?.resolve({}), palette.outline);
      expect(theme.inputDecorationTheme.contentPadding, isNull);
      expect(theme.dialogTheme.shape, isNull);
      expect(theme.appBarTheme.toolbarHeight, isNull);
    });
  }

  for (final production in [true, false]) {
    testWidgets(
        production
            ? 'production restores light and follows saved system brightness'
            : 'production theme changes preserve actual Home, banner, providers, routes and Settings draft',
        (tester) async {
      SharedPreferences.setMockInitialValues(
          {SharedPreferencesAppearanceStore.key: 'light'});
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final locations = _Locations();
      final notifications = _PrayerNotifications();
      final permissions = _Notifications();
      final vm = PrayerViewModel(locations, notifications,
          now: () => DateTime.utc(2026, 1, 1, 12));
      final appearance = await tester.runAsync(
          () => AppearanceController.load(SharedPreferencesAppearanceStore()));
      final loader = _Loader();
      final manager = _Manager(loader);
      var vmCreations = 0;
      var sdkReads = 0;
      await tester.pumpWidget(ProviderScope(overrides: [
        appearanceControllerProvider.overrideWith((ref) => appearance!),
        prayerViewModelProvider.overrideWith((ref) {
          vmCreations++;
          return vm;
        }),
        notificationServiceProvider.overrideWithValue(permissions),
        mobileAdsReadinessProvider.overrideWith((ref) async {
          sdkReads++;
          return false;
        }),
        interstitialAdManagerProvider.overrideWith((ref) {
          ref.onDispose(manager.dispose);
          return manager;
        }),
      ], child: const PrayerApp()));
      await _pump(tester);
      expect(vm.dayResult, isNotNull);
      final homeFinder = find.byType(HomePage, skipOffstage: false);
      final bannerFinder = find.byType(PrayerBannerAd, skipOffstage: false);
      final homeState = tester.state(homeFinder);
      final bannerState = tester.state(bannerFinder);
      final scopeState = tester.state(find.byType(ProviderScope));
      final container = ProviderScope.containerOf(tester.element(homeFinder));
      final navigator = Navigator.of(tester.element(homeFinder));
      final day = vm.dayResult;
      final scheduleCount = notifications.scheduledCoordinates.length;
      final initialSdkReads = sdkReads;
      final initialLocationReads = locations.reads;
      final initialResolutions = locations.resolutions;
      final initialPermissionRequests = notifications.requests;

      if (production) {
        expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
            ThemeMode.light);
        expect(
            Theme.of(tester.element(homeFinder)).brightness, Brightness.light);
        await tester
            .runAsync(() => appearance!.select(AppearancePreference.system));
        await _pump(tester);
        expect(
            Theme.of(tester.element(homeFinder)).brightness, Brightness.light);
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        await _pump(tester);
        expect(
            Theme.of(tester.element(homeFinder)).brightness, Brightness.dark);
        expect(tester.state(homeFinder), same(homeState));
        expect(container.read(appearanceControllerProvider), same(appearance));
      } else {
        expect(
            Theme.of(tester.element(homeFinder)).brightness, Brightness.light);
        await _tap(tester, 'action-open-settings');
        final settingsState = tester.state(find.byType(AppSettingsPage));
        await _tap(tester, 'settings-offsets');
        final field = find.byKey(const ValueKey('offset-fajr'));
        await tester.enterText(field, '12');
        final controller = tester.widget<TextField>(field).controller;
        final route = ModalRoute.of(tester.element(field));
        final checkCount = permissions.checks;
        for (final choice in [
          AppearancePreference.dark,
          AppearancePreference.light,
          AppearancePreference.system
        ]) {
          await tester.runAsync(() => appearance!.select(choice));
          await _pump(tester);
          expect(
              Theme.of(tester.element(field)).brightness,
              choice == AppearancePreference.dark
                  ? Brightness.dark
                  : Brightness.light);
          expect(tester.widget<TextField>(field).controller, same(controller));
          expect(controller?.text, '12');
          expect(ModalRoute.of(tester.element(field)), same(route));
          expect(tester.state(homeFinder), same(homeState));
          expect(tester.state(bannerFinder), same(bannerState));
          expect(
              tester.state(find.byType(AppSettingsPage, skipOffstage: false)),
              same(settingsState));
          expect(tester.state(find.byType(ProviderScope)), same(scopeState));
          expect(ProviderScope.containerOf(tester.element(field)),
              same(container));
          expect(Navigator.of(tester.element(field)), same(navigator));
          expect(container.read(prayerViewModelProvider), same(vm));
          expect(container.read(interstitialAdManagerProvider), same(manager));
        }
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        await _pump(tester);
        expect(Theme.of(tester.element(field)).brightness, Brightness.dark);
        expect(
            (await SharedPreferences.getInstance())
                .get(SharedPreferencesAppearanceStore.key),
            'system');
        expect((await SharedPreferences.getInstance()).getKeys(), {
          SharedPreferencesAppearanceStore.key,
          NotificationPermissionCoordinator.permissionAttemptedKey,
        });
        expect(permissions.checks, checkCount);
      }
      expect(vm.dayResult, same(day));
      expect(vmCreations, 1);
      expect(notifications.scheduledCoordinates.length, scheduleCount);
      expect(locations.reads, initialLocationReads);
      expect(locations.resolutions, initialResolutions);
      expect(notifications.requests, initialPermissionRequests);
      expect(permissions.requests, 0);
      expect(manager.starts, 1);
      expect(manager.disposals, 0);
      expect(loader.loads, 0);
      expect(sdkReads, initialSdkReads);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(manager.disposals, 1);
    });
  }
  testWidgets(
      'production restores every preference and respects system brightness',
      (tester) async {
    for (final raw in [null, 'invalid', 'dark', 'light', 'system', 'error']) {
      final store = _AppearanceStore(raw);
      final controller = await _openProduction(tester, store);
      expect(store.reads, 1);
      expect(store.writes, isEmpty);
      final mode = raw == 'light'
          ? ThemeMode.light
          : raw == 'system'
              ? ThemeMode.system
              : ThemeMode.dark;
      expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, mode);
      if (raw == null) await _captureAppearance(tester, 'runtime-home-dark');
      for (final brightness in Brightness.values) {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        await _pump(tester);
        expect(
            Theme.of(tester.element(find.byType(HomePage))).brightness,
            mode == ThemeMode.system
                ? brightness
                : mode == ThemeMode.light
                    ? Brightness.light
                    : Brightness.dark);
        if (raw == 'system') {
          await _captureAppearance(
              tester, 'system-effective-${brightness.name}');
        }
      }
      if (raw == 'error') expect(controller.failure, AppearanceFailure.read);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
    tester.platformDispatcher.clearAllTestValues();
  });
  testWidgets(
      'Settings selection acknowledgement failure retry and route preservation',
      (tester) async {
    final store = _AppearanceStore('dark');
    final c = await _openProduction(tester, store);
    await _tap(tester, 'action-open-settings');
    final state = tester.state(find.byType(AppSettingsPage));
    final nav = Navigator.of(tester.element(find.byType(AppSettingsPage)));
    await _tap(tester, 'settings-offsets');
    await tester.enterText(find.byKey(const ValueKey('offset-fajr')), '12');
    nav.pop();
    await _pump(tester);
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await _pump(tester);
    await _captureAppearance(tester, 'entry-dark');
    await _tap(tester, 'settings-appearance');
    await _captureAppearance(tester, 'selected-dark');
    final gate = Completer<bool>();
    store.gate = gate;
    await _tap(tester, 'appearance-light');
    expect(c.isBusy, isTrue);
    expect(c.preference, AppearancePreference.dark);
    expect(
        tester
            .getSemantics(find.byKey(const ValueKey('appearance-system')))
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isFalse);
    gate.complete(false);
    await _pump(tester);
    expect(find.byKey(const ValueKey('appearance-failure')), findsOneWidget);
    await _captureAppearance(tester, 'write-failure');
    await _tap(tester, 'appearance-light');
    expect(c.preference, AppearancePreference.light);
    expect(store.value, 'light');
    expect(find.byKey(const ValueKey('appearance-failure')), findsNothing);
    await _captureAppearance(tester, 'selected-light');
    await _tap(tester, 'appearance-system');
    expect(store.value, 'system');
    await _captureAppearance(tester, 'selected-system');
    tester.view.physicalSize = const Size(834, 1194);
    await _pump(tester);
    await _captureAppearance(tester, 'tablet-system');
    tester.view.physicalSize = const Size(390, 844);
    await _pump(tester);
    await _tap(tester, 'appearance-light');
    await _tap(tester, 'location-back');
    await _captureAppearance(tester, 'entry-light');
    expect(tester.state(find.byType(AppSettingsPage)), same(state));
    await _tap(tester, 'settings-offsets');
    expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('offset-fajr')))
            .controller!
            .text,
        '12');
    await _captureAppearance(tester, 'offsets-light');
    nav.pop();
    await _pump(tester);
    nav.pop();
    await _pump(tester);
    expect(find.byType(HomePage), findsOneWidget);
    expect(c.preference, AppearancePreference.light);
    expect(
      (await SharedPreferences.getInstance()).getKeys(),
      {NotificationPermissionCoordinator.permissionAttemptedKey},
    );
    await _captureAppearance(tester, 'runtime-home-light');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  testWidgets('selector phone tablet RTL LTR and 200 percent scaling',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _openProduction(tester, _AppearanceStore('light'));
    final context = tester.element(find.byType(HomePage));
    for (final size in [
      const Size(320, 568),
      const Size(390, 844),
      const Size(834, 1194),
      const Size(1194, 834)
    ]) {
      for (final locale in [const Locale('ar'), const Locale('en')]) {
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        showDialog<void>(
            context: context,
            builder: (c) => Localizations.override(
                context: c,
                locale: locale,
                delegates: AppLocalizations.localizationsDelegates,
                child: const AppearanceDialog()));
        await _pump(tester);
        final l =
            AppLocalizations.of(tester.element(find.byType(AppearanceDialog)));
        expect(find.text(l.appearanceSystem), findsOneWidget);
        await tester
            .ensureVisible(find.byKey(const ValueKey('appearance-light')));
        await tester.pump();
        final selected =
            tester.getSemantics(find.byKey(const ValueKey('appearance-light')));
        expect(selected.flagsCollection.isSelected, Tristate.isTrue);
        expect(
            selected.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        expect(
            Directionality.of(tester.element(find.byType(AppearanceDialog))),
            locale.languageCode == 'ar'
                ? TextDirection.rtl
                : TextDirection.ltr);
        await tester
            .ensureVisible(find.byKey(const ValueKey('appearance-system')));
        expect(tester.takeException(), isNull, reason: '$size $locale');
        await _tap(tester, 'appearance-close');
      }
    }
    semantics.dispose();
    tester.platformDispatcher.clearAllTestValues();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  testWidgets(
      'production appearance page has a centered three-choice layout and back-only header',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final controller = await _openProduction(tester, _AppearanceStore('dark'));
    final l = AppLocalizations.of(tester.element(find.byType(HomePage)));
    await _tap(tester, 'action-open-settings');

    for (final (size, scale) in [
      (const Size(320, 568), 1.0),
      (const Size(390, 844), 1.0),
      (const Size(834, 1194), 1.0),
      (const Size(844, 390), 1.0),
      (const Size(320, 568), 2.0),
      (const Size(390, 844), 2.0),
      (const Size(844, 390), 2.0),
    ]) {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await _tap(tester, 'settings-appearance');

      expect(find.text(l.appearanceTitle), findsOneWidget);
      expect(find.text(l.appearanceIndependent), findsNothing);
      expect(find.byKey(const ValueKey('appearance-close')), findsNothing);
      expect(find.byKey(const ValueKey('location-back')), findsOneWidget);

      final cards = [
        for (final key in [
          'appearance-dark',
          'appearance-light',
          'appearance-system',
        ])
          find.byKey(ValueKey(key)),
      ];
      final rects = cards.map(tester.getRect).toList();
      final contentArea =
          tester.getRect(find.byKey(const ValueKey('appearance-content-area')));
      final cardGroup = rects
          .skip(1)
          .fold(rects.first, (group, rect) => group.expandToInclude(rect));
      expect(cardGroup.center.dx, closeTo(contentArea.center.dx, 0.1));
      expect(cardGroup.center.dy, closeTo(contentArea.center.dy, 0.1));
      expect(rects[0].width, closeTo(rects[1].width, 0.01));
      expect(rects[1].width, closeTo(rects[2].width, 0.01));
      final wrappedForScale = scale == 2 && size.width < 700;
      if (!wrappedForScale) {
        expect(rects[0].top, closeTo(rects[1].top, 0.01));
        expect(rects[1].top, closeTo(rects[2].top, 0.01));
        expect(rects[0].height, closeTo(rects[1].height, 0.01));
        expect(rects[1].height, closeTo(rects[2].height, 0.01));
        expect(rects[0].height, greaterThanOrEqualTo(150));
      } else {
        expect(rects[0].top, lessThan(rects[1].top));
        expect(rects[1].top, lessThan(rects[2].top));
        for (final rect in rects) {
          expect(rect.center.dx, closeTo(size.width / 2, 0.01));
        }
      }
      if (size.width == 390 && scale == 1) {
        for (final brightness in Brightness.values) {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          await _pump(tester);
          final preview = tester.widget<DecoratedBox>(
            find.byKey(const ValueKey('appearance-preview-system')),
          );
          expect(
            (preview.decoration as BoxDecoration).color,
            brightness == Brightness.light
                ? SalatPalette.light.background
                : SalatPalette.dark.background,
          );
        }
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        await _pump(tester);
      }
      if (scale == 2 && size.width == 320) {
        final scrollable = find.descendant(
          of: find.byType(AppearanceSettingsPage),
          matching: find.byType(Scrollable),
        );
        expect(
          tester
              .state<ScrollableState>(scrollable.first)
              .position
              .maxScrollExtent,
          greaterThan(0),
        );
      }
      expect(tester.takeException(), isNull, reason: '$size x$scale');

      final name = switch ((size.width, size.height, scale)) {
        (320, 568, 1) => 'appearance-dark-320',
        (390, 844, 1) => 'appearance-dark-390x844',
        (834, 1194, 1) => 'appearance-tablet',
        (844, 390, 1) => 'appearance-landscape',
        (320, 568, 2) => 'appearance-320-200pct',
        (390, 844, 2) => 'appearance-390-200pct',
        _ => 'appearance-landscape-200pct',
      };
      await _captureAppearance(tester, name);

      await _tap(tester, 'location-back');
      expect(find.byType(AppSettingsPage), findsOneWidget);
    }

    await controller.select(AppearancePreference.light);
    await _pump(tester);
    tester.view.physicalSize = const Size(390, 844);
    tester.platformDispatcher.textScaleFactorTestValue = 1;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await _tap(tester, 'settings-appearance');
    await _captureAppearance(tester, 'appearance-light-390x844');
    await _tap(tester, 'location-back');

    semantics.dispose();
    tester.platformDispatcher.clearAllTestValues();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  const themeMatrixSizes = <Size>[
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
  for (final size in themeMatrixSizes) {
    for (final preference in [
      AppearancePreference.dark,
      AppearancePreference.light,
    ]) {
      for (final locale in [const Locale('ar'), const Locale('en')]) {
        for (final scale in [1.0, 2.0]) {
          testWidgets(
              'appearance dialog matrix ${size.width.toInt()}x${size.height.toInt()} '
              '${preference.storageValue} ${locale.languageCode} ${scale.toInt()}x',
              (tester) async {
            await _openProduction(
                tester, _AppearanceStore(preference.storageValue));
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = size;
            tester.platformDispatcher.platformBrightnessTestValue =
                preference == AppearancePreference.dark
                    ? Brightness.light
                    : Brightness.dark;
            tester.platformDispatcher.textScaleFactorTestValue = scale;

            final homeContext = tester.element(find.byType(HomePage));
            showDialog<void>(
              context: homeContext,
              builder: (dialogContext) => Localizations.override(
                context: dialogContext,
                locale: locale,
                delegates: AppLocalizations.localizationsDelegates,
                child: const AppearanceDialog(),
              ),
            );
            await _pump(tester);
            final dialog = find.byType(AppearanceDialog);
            final l = AppLocalizations.of(tester.element(dialog));
            expect(
                Theme.of(tester.element(dialog)).brightness,
                preference == AppearancePreference.dark
                    ? Brightness.dark
                    : Brightness.light);
            expect(find.text(l.appearanceTitle), findsOneWidget);
            expect(find.text(l.appearanceDark), findsOneWidget);
            expect(find.text(l.appearanceLight), findsOneWidget);
            expect(find.text(l.appearanceSystem), findsOneWidget);
            expect(
                tester
                    .widget<ListTile>(find.byKey(
                        ValueKey('appearance-${preference.storageValue}')))
                    .selected,
                isTrue);
            final close = find.byKey(const ValueKey('appearance-close'));
            await tester.ensureVisible(close);
            expect(tester.getSize(close).height, greaterThanOrEqualTo(48));
            await _tap(tester, 'appearance-close');
            expect(tester.takeException(), isNull,
                reason: '$size $preference $locale x$scale');
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump();
          });
        }
      }
    }
  }
  testWidgets(
      'explicit fallback Dark saves once and repeated selection is ignored',
      (tester) async {
    final store = _AppearanceStore(null);
    await _openProduction(tester, store);
    await _tap(tester, 'action-open-settings');
    await _tap(tester, 'settings-appearance');
    await _tap(tester, 'appearance-dark');
    expect(store.value, 'dark');
    await _tap(tester, 'appearance-dark');
    expect(store.writes, [AppearancePreference.dark]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  testWidgets('pending appearance write survives closing Settings',
      (tester) async {
    final store = _AppearanceStore('dark');
    final c = await _openProduction(tester, store);
    await _tap(tester, 'action-open-settings');
    await _tap(tester, 'settings-appearance');
    final gate = Completer<bool>();
    store.gate = gate;
    await _tap(tester, 'appearance-light');
    await _tap(tester, 'location-back');
    Navigator.of(tester.element(find.byType(AppSettingsPage))).pop();
    await _pump(tester);
    gate.complete(true);
    await _pump(tester);
    expect(c.preference, AppearancePreference.light);
    expect(find.byType(HomePage), findsOneWidget);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  testWidgets('production theme switch preserves Qibla subscription',
      (tester) async {
    final c = await _openProduction(tester, _AppearanceStore('dark'));
    final nav = Navigator.of(tester.element(find.byType(HomePage)));
    var subscriptions = 0;
    var permissions = 0;
    final stream =
        StreamController<QiblahDirection>(onListen: () => subscriptions++);
    nav.push<void>(MaterialPageRoute(
        builder: (_) => QiblaFinder(
            requestLocationPermission: () async {
              permissions++;
              return true;
            },
            sensorSupported: true,
            directionStream: stream.stream)));
    await _pump(tester);
    stream.add(const QiblahDirection(45, 0, 0));
    await _pump(tester);
    final qiblaState = tester.state(find.byType(QiblaFinder));
    await c.select(AppearancePreference.light);
    await _pump(tester);
    expect(tester.state(find.byType(QiblaFinder)), same(qiblaState));
    expect(subscriptions, 1);
    expect(permissions, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.runAsync(() => stream.close());
  });
  testWidgets('production theme switch preserves Hisn expansion',
      (tester) async {
    final c = await _openProduction(tester, _AppearanceStore('light'));
    final nav = Navigator.of(tester.element(find.byType(HomePage)));
    await tester.runAsync(() => precacheImage(
        const AssetImage('assets/images/back.png'),
        tester.element(find.byType(HomePage))));
    nav.push<void>(MaterialPageRoute(
        builder: (_) => HisnPage(
            loadData: () async =>
                '[{"title":"قسم تجريبي","azkar":[{"text":"نص تجريبي","repeat":1}]}]')));
    await _pump(tester);
    await tester.tap(find.text('قسم تجريبي'));
    await _pump(tester);
    final hisnState = tester.state(find.byType(HisnPage));
    await c.select(AppearancePreference.dark);
    await _pump(tester);
    expect(tester.state(find.byType(HisnPage)), same(hisnState));
    expect(find.text('نص تجريبي'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

class _AppearanceStore implements AppearanceStore {
  _AppearanceStore(this.value);
  Object? value;
  int reads = 0;
  final writes = <AppearancePreference>[];
  Completer<bool>? gate;
  @override
  Future<Object?> read() async {
    reads++;
    if (value == 'error') throw StateError('read');
    return value;
  }

  @override
  Future<bool> write(AppearancePreference p) async {
    writes.add(p);
    final g = gate;
    gate = null;
    final ok = g == null ? true : await g.future;
    if (ok) value = p.storageValue;
    return ok;
  }
}

final _captureKey = GlobalKey();
Future<AppearanceController> _openProduction(
    WidgetTester tester, _AppearanceStore store) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final c = await AppearanceController.load(store);
  final vm = PrayerViewModel(_Locations(), _PrayerNotifications(),
      now: () => DateTime.utc(2026, 1, 1, 12));
  final manager = _Manager(_Loader());
  await tester.pumpWidget(RepaintBoundary(
      key: _captureKey,
      child: ProviderScope(overrides: [
        appearanceControllerProvider.overrideWith((ref) => c),
        prayerViewModelProvider.overrideWith((ref) => vm),
        notificationServiceProvider.overrideWithValue(_Notifications()),
        mobileAdsReadinessProvider.overrideWith((ref) async => false),
        interstitialAdManagerProvider.overrideWith((ref) {
          ref.onDispose(manager.dispose);
          return manager;
        }),
      ], child: const PrayerApp())));
  await _pump(tester);
  return c;
}

Future<void> _captureAppearance(WidgetTester tester, String name) async {
  final directory = Platform.environment['SALAT_APPEARANCE_SCREENSHOTS'];
  if (directory == null) return;
  final boundary =
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_captureKey));
  await tester.runAsync(() async {
    await Directory(directory).create(recursive: true);
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ImageByteFormat.png);
    await File('$directory/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}
