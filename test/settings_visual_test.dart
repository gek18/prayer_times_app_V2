import 'dart:io';
import 'package:prayer_times_app/data/audio/adhan_preview.dart';
import 'helpers/fake_adhan_preview.dart';
import 'dart:ui' show ImageByteFormat;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/core/services/ads_consent_coordinator.dart';
import 'package:prayer_times_app/data/audio/audio_catalog.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/settings/app_settings_page.dart';
import 'package:prayer_times_app/presentation/settings/privacy_page.dart';
import 'package:prayer_times_app/presentation/settings/settings_widgets.dart';
import 'package:prayer_times_app/presentation/location_selection_page.dart';
import 'package:prayer_times_app/presentation/calculation_method_selection_page.dart';
import 'package:prayer_times_app/presentation/calculation_method_labels.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'prayer_viewmodel_refresh_test.dart'
    show FakeLocationRepository, FakePrayerNotifications;
import 'helpers/rtl_rendering_test_utils.dart';
import 'settings_persistence_reliability_test.dart'
    show ImmediatePrayerSyncLock;

class _Permissions extends NotificationService {
  int checks = 0;
  int requests = 0;
  int schedules = 0;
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

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {
    schedules++;
  }
}

class _NoopConsentPlatform implements AdsConsentPlatform {
  @override
  Future<bool> canRequestAds() async => false;

  @override
  Future<void> initializeAds() async {}

  @override
  Future<bool> privacyOptionsRequired() async => false;

  @override
  Future<void> refreshConsentAndShowRequiredForm() async {}

  @override
  Future<void> showPrivacyOptions() async {}
}

const _cairo = LocationData(
    latitude: 30.0444,
    longitude: 31.2357,
    city: 'القاهرة',
    countryCode: 'EG',
    zoneId: 'Africa/Cairo',
    isManual: true);

class _Notifications extends FakePrayerNotifications {
  bool fail = false;
  int requests = 0;
  @override
  Future<bool> requestPermissions() async {
    requests++;
    return false;
  }

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {
    await super.scheduleAllNotifications(coordinates);
    if (fail) throw StateError('deterministic scheduling failure');
  }
}

class _Locations extends FakeLocationRepository {
  _Locations()
      : super(
            location: const LocationData(
                latitude: 41.0082,
                longitude: 28.9784,
                city: 'إسطنبول — الفاتح',
                countryCode: 'TR',
                zoneId: 'Europe/Istanbul',
                isManual: true));
  LocationData? applied;
  int writes = 0;
  @override
  Future<LocationData?> loadCachedLocation() async => applied ?? location;
  @override
  Future<LocationData> resolveCurrentLocation(
          {double? oldLat,
          double? oldLon,
          bool forceFresh = false,
          bool requestPermission = true}) async =>
      applied ?? location;
  @override
  Future<List<LocationData>> resolveManualLocationCandidates(
          String query) async =>
      [_cairo];
  @override
  Future<void> persistAppliedLocation(LocationData candidate) async {
    writes++;
    applied = candidate;
  }
}

Future<void> _pump(WidgetTester tester) async {
  // Bounded animation frames also flush async route-return continuations.
  for (var frame = 0; frame < 12; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await _pump(tester);
}

Future<PrayerViewModel> _open(WidgetTester tester, Size size,
    {String language = 'ar',
    double scale = 1,
    bool light = false,
    bool launcher = false,
    bool safeInsets = false,
    _Locations? locations,
    _Notifications? notifications,
    _Permissions? permissions,
    AdsConsentCoordinator? consentCoordinator,
    Map<String, Object> preferences = const {}}) async {
  SharedPreferences.setMockInitialValues(preferences);
  final vm = PrayerViewModel(
      locations ?? _Locations(), notifications ?? _Notifications(),
      now: () => DateTime.utc(2026, 1, 1, 12));
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  if (safeInsets) {
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 20);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 20);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
  }
  await tester.pumpWidget(ProviderScope(
      overrides: [
        adhanPreviewProvider.overrideWithValue(FakeAdhanPreview()),
        notificationServiceProvider
            .overrideWithValue(permissions ?? _Permissions()),
        if (consentCoordinator != null)
          adsConsentCoordinatorProvider.overrideWithValue(consentCoordinator),
        prayerCalculationSettingsRepositoryProvider.overrideWithValue(
          PrayerCalculationSettingsRepository(
            syncLock: ImmediatePrayerSyncLock(),
          ),
        ),
      ],
      child: RepaintBoundary(
          key: const ValueKey('settings-capture'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: (light ? ThemeData.light() : ThemeData.dark()).copyWith(
                textTheme: GoogleFonts.tajawalTextTheme(
                    (light ? ThemeData.light() : ThemeData.dark()).textTheme),
                extensions: [
                  light ? SalatDesignTokens.light : SalatDesignTokens.dark
                ]),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: launcher
                ? Builder(
                    builder: (context) => Scaffold(
                        body: Center(
                            child: TextButton(
                                key: const ValueKey('open-settings'),
                                onPressed: () => Navigator.of(context)
                                    .push<void>(MaterialPageRoute<void>(
                                        builder: (_) =>
                                            AppSettingsPage(viewModel: vm))),
                                child: const Text('Open Settings fixture')))))
                : AppSettingsPage(viewModel: vm),
          ))));
  await _pump(tester);
  expect(vm.dayResult, isNotNull);
  return vm;
}

Future<void> _dispose(WidgetTester tester, PrayerViewModel vm) async {
  await tester.pumpWidget(const SizedBox.shrink());
  vm.dispose();
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> _capture(WidgetTester tester, String path) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('settings-capture')));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ImageByteFormat.png);
    await File(path).writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
    image.dispose();
  });
}

Future<void> _applyCairo(WidgetTester tester, _Locations locations) async {
  await _tap(tester, 'settings-location-entry');
  await _tap(tester, 'location-choose-city');
  await tester.enterText(
      find.byKey(const ValueKey('location-search-field')), 'Cairo');
  await _tap(tester, 'location-find-candidates');
  await _tap(
      tester, 'location-candidate-${_cairo.latitude}-${_cairo.longitude}');
  expect(locations.writes, 0);
  await _tap(tester, 'location-continue-review');
  expect(locations.writes, 0);
  await _tap(tester, 'location-confirm-apply');
  expect(locations.writes, 1);
  expect(find.byType(LocationSelectionPage), findsOneWidget);
  await _tap(tester, 'location-back');
  expect(find.byType(AppSettingsPage), findsOneWidget);
}

void _assertTextFits(WidgetTester tester) {
  for (final element in find.byType(RichText).evaluate()) {
    final render = element.renderObject;
    if (render is RenderParagraph && render.hasSize) {
      expect(render.didExceedMaxLines, isFalse,
          reason: 'Text was truncated: ${render.text.toPlainText()}');
      final painter = TextPainter(
          text: render.text,
          textDirection: render.textDirection,
          textScaler: render.textScaler,
          strutStyle: render.strutStyle,
          textHeightBehavior: render.textHeightBehavior)
        ..layout(maxWidth: render.size.width);
      expect(painter.height, lessThanOrEqualTo(render.size.height + 1),
          reason: 'Text height clipped: ${render.text.toPlainText()}');
      painter.dispose();
    }
  }
}

void _assertTarget(WidgetTester tester, String key, Size screen) {
  final finder = find.byKey(ValueKey(key));
  final rect = tester.getRect(finder);
  expect(rect.width, greaterThanOrEqualTo(48), reason: key);
  expect(rect.height, greaterThanOrEqualTo(48), reason: key);
  expect(rect.left, greaterThanOrEqualTo(0), reason: key);
  expect(rect.right, lessThanOrEqualTo(screen.width), reason: key);
}

void main() {
  final captureDir = Platform.environment['SALAT_SETTINGS_SCREENSHOT_DIR'];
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
    ]);
  });
  tearDown(() {
    final binding = TestWidgetsFlutterBinding.instance;
    binding.platformDispatcher.clearAllTestValues();
  });

  testWidgets(
      'Arabic settings and privacy disclosures render forward and keep back navigation',
      (tester) async {
    const size = Size(390, 844);
    final consentCoordinator =
        AdsConsentCoordinator(platform: _NoopConsentPlatform());
    addTearDown(consentCoordinator.dispose);
    final vm = await _open(
      tester,
      size,
      consentCoordinator: consentCoordinator,
    );
    final settingsRows = find.byType(SettingsRow);
    expect(settingsRows, findsAtLeastNWidgets(1));
    for (var index = 0; index < settingsRows.evaluate().length; index++) {
      expectRtlDirectionalIconRendered(
        tester,
        settingsRows.at(index),
        logicalIcon: Icons.chevron_right,
      );
    }

    await _tap(tester, 'settings-privacy');
    expect(find.byType(PrivacyPage), findsOneWidget);
    final privacyL10n =
        AppLocalizations.of(tester.element(find.byType(PrivacyPage)));
    expect(find.text(privacyL10n.privacyPolicy), findsOneWidget);
    final privacyRows = find.byType(SettingsRow);
    for (var index = 0; index < privacyRows.evaluate().length; index++) {
      expectRtlDirectionalIconRendered(
        tester,
        privacyRows.at(index),
        logicalIcon: Icons.chevron_right,
      );
    }

    expectRtlDirectionalIconRendered(
      tester,
      find.byKey(const ValueKey('location-back')),
      logicalIcon: Icons.arrow_back,
    );
    _assertTarget(tester, 'location-back', size);
    await _tap(tester, 'location-back');
    expect(find.byType(PrivacyPage), findsNothing);
    expect(find.byType(AppSettingsPage), findsOneWidget);
    await _dispose(tester, vm);
  });

  testWidgets(
      'settings routes preserve confirmed Asr after independent method apply',
      (tester) async {
    final vm = await _open(tester, const Size(390, 844));
    await _tap(tester, 'settings-asr');
    await _tap(tester, 'settings-choice-1');
    await _tap(tester, 'settings-choice-save');
    await _tap(tester, 'settings-location-entry');
    expect(find.byType(LocationSelectionPage), findsOneWidget);
    await _tap(tester, 'location-back');
    expect(vm.currentLocationData!.city, 'إسطنبول — الفاتح');
    await _tap(tester, 'settings-method-entry');
    expect(find.byType(CalculationMethodSelectionPage), findsOneWidget);
    await _tap(tester, 'method-option-egyptian');
    await _tap(tester, 'method-continue-review');
    await _tap(tester, 'method-confirm-apply');
    expect(find.byType(AppSettingsPage), findsOneWidget);
    expect(vm.dayResult!.profile.method, PrayerMethod.egyptian);
    expect(
        find.text(
            AppLocalizations.of(tester.element(find.byType(AppSettingsPage)))
                .settingsAsrHanafi),
        findsOneWidget);
    expect(find.byKey(const ValueKey('settings-save')), findsNothing);
    final saved = await PrayerCalculationSettingsRepository().load();
    expect(saved.methodOverride, PrayerMethod.egyptian);
    expect(saved.asrSchool, AsrSchool.hanafi);
    expect(vm.dayResult!.profile.asrSchool, AsrSchool.hanafi);
    expect(tester.takeException(), isNull);
    await _dispose(tester, vm);
  });

  testWidgets(
      'applied location summary updates without losing confirmed Asr',
      (tester) async {
    final vm = await _open(tester, const Size(390, 844));
    await _tap(tester, 'settings-asr');
    await _tap(tester, 'settings-choice-1');
    await _tap(tester, 'settings-choice-save');
    await _tap(tester, 'settings-location-entry');
    // Exercise the existing coordinator while the independent route is open.
    // Location search/confirmation itself is covered by its dedicated tests.
    await vm.applyLocationCandidate(const LocationData(
        latitude: 30.0444,
        longitude: 31.2357,
        city: 'القاهرة',
        countryCode: 'EG',
        zoneId: 'Africa/Cairo',
        isManual: true));
    await _pump(tester);
    await _tap(tester, 'location-back');
    final l = AppLocalizations.of(tester.element(find.byType(AppSettingsPage)));
    expect(find.text('القاهرة'), findsOneWidget);
    expect(find.text(l.settingsAsrHanafi), findsOneWidget);
    expect(
        find.text(l.settingsMethodSummary(l.settingsMethodEntryAutomatic,
            calculationMethodLabel(l, vm.dayResult!.profile.method))),
        findsOneWidget);
    expect((await PrayerCalculationSettingsRepository().load()).asrSchool,
        AsrSchool.hanafi);
    expect(vm.currentLocationData!.city, 'القاهرة');
    expect(vm.dayResult!.profile.asrSchool, AsrSchool.hanafi);
    expect(vm.dayResult!.profile.isAutomaticMethod, isTrue);
    expect(tester.takeException(), isNull);
    await _dispose(tester, vm);
  });

  testWidgets('offset draft survives resizing and is discarded on back',
      (tester) async {
    final vm = await _open(tester, const Size(390, 844));
    await _tap(tester, 'settings-voice');
    await _tap(tester, 'settings-choice-cancel');
    await _tap(tester, 'settings-offsets');
    expect(find.byType(TextField), findsNWidgets(6));
    await tester.enterText(find.byKey(const ValueKey('offset-fajr')), '12');
    tester.view.physicalSize = const Size(1194, 834);
    await _pump(tester);
    expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('offset-fajr')))
            .controller!
            .text,
        '12');
    await _tap(tester, 'location-back');
    await _tap(tester, 'settings-offsets');
    expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('offset-fajr')))
            .controller!
            .text,
        '');
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    await _dispose(tester, vm);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });

  for (final confirmAsr in [false, true]) {
    testWidgets(
        'real location confirmation respects Asr confirmation=$confirmAsr',
        (tester) async {
      final locations = _Locations();
      final notifications = _Notifications();
      final vm = await _open(tester, const Size(390, 844),
          launcher: true, locations: locations, notifications: notifications);
      await _tap(tester, 'open-settings');
      await _tap(tester, 'settings-asr');
      await _tap(tester, 'settings-choice-1');
      await _tap(tester,
          confirmAsr ? 'settings-choice-save' : 'settings-choice-cancel');
      await _applyCairo(tester, locations);
      final l =
          AppLocalizations.of(tester.element(find.byType(AppSettingsPage)));
      expect(find.text(_cairo.city), findsOneWidget);
      expect(
          find.text(confirmAsr ? l.settingsAsrHanafi : l.settingsAsrStandard),
          findsOneWidget);
      expect(vm.dayResult!.zoneId, _cairo.zoneId);
      // The production regional policy maps EG to MWL, not Egyptian.
      expect(vm.dayResult!.profile.method, PrayerMethod.muslimWorldLeague);
      expect(
          find.text(l.settingsMethodSummary(l.settingsMethodEntryAutomatic,
              calculationMethodLabel(l, PrayerMethod.muslimWorldLeague))),
          findsOneWidget);
      expect(vm.nextPrayerTime, isNotNull);
      await _tap(tester, 'location-back');
      expect(find.byKey(const ValueKey('open-settings')), findsOneWidget);
      expect(locations.applied!.city, _cairo.city);
      expect(vm.dayResult!.zoneId, _cairo.zoneId);
      final prefs = await PrayerCalculationSettingsRepository().load();
      expect(prefs.methodOverride, isNull);
      expect(
          prefs.asrSchool, confirmAsr ? AsrSchool.hanafi : AsrSchool.standard);
      expect(vm.dayResult!.profile.asrSchool, prefs.asrSchool);
      expect(notifications.scheduledCoordinates.last.latitude, _cairo.latitude);
      await _tap(tester, 'open-settings');
      expect(find.text(_cairo.city), findsOneWidget);
      expect(
          find.text(confirmAsr ? l.settingsAsrHanafi : l.settingsAsrStandard),
          findsOneWidget);
      await _dispose(tester, vm);
    });
  }

  testWidgets('confirmed method and reminder persist independently on back',
      (tester) async {
    final vm = await _open(tester, const Size(390, 844), launcher: true);
    await _tap(tester, 'open-settings');
    await _tap(tester, 'settings-reminder');
    await _tap(tester, 'settings-method-entry');
    await _tap(tester, 'method-option-egyptian');
    await _tap(tester, 'method-continue-review');
    await _tap(tester, 'method-confirm-apply');
    await _tap(tester, 'location-back');
    expect((await PrayerCalculationSettingsRepository().load()).methodOverride,
        PrayerMethod.egyptian);
    expect(
        (await SharedPreferences.getInstance())
            .getBool(kPreFajrReminderEnabled),
        isFalse);
    expect(vm.dayResult!.profile.method, PrayerMethod.egyptian);
    await _tap(tester, 'open-settings');
    expect(
        tester
            .widget<Switch>(find.byKey(const ValueKey('settings-reminder')))
            .value,
        isFalse);
    await _dispose(tester, vm);
  });

  testWidgets(
      'opening and rebuilding Settings only reads permission status; notification failure warns after save',
      (tester) async {
    final permissions = _Permissions();
    final notifications = _Notifications();
    final vm = await _open(tester, const Size(390, 844),
        launcher: true, permissions: permissions, notifications: notifications);
    final before = notifications.scheduledCoordinates.length;
    final startupRequests = notifications.requests;
    await _tap(tester, 'open-settings');
    expect(permissions.checks, 2);
    expect(permissions.requests, 0);
    expect(permissions.schedules, 0);
    expect(notifications.requests, startupRequests);
    expect(notifications.scheduledCoordinates.length, before);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    tester.view.physicalSize = const Size(834, 1194);
    await _pump(tester);
    expect(notifications.scheduledCoordinates.length, before);
    notifications.fail = true;
    await _tap(tester, 'settings-reminder');
    final l = AppLocalizations.of(tester.element(find.byType(AppSettingsPage)));
    expect(find.text(l.settingsSavedNotificationWarning), findsWidgets);
    expect(vm.notificationSyncPending, isTrue);
    expect(
        (await SharedPreferences.getInstance())
            .getBool(kPreFajrReminderEnabled),
        isFalse);
    expect(notifications.scheduledCoordinates.length, before + 1);
    notifications.fail = false;
    await _tap(tester, 'settings-sync-retry');
    expect(vm.notificationSyncPending, isFalse);
    await _dispose(tester, vm);
  });

  testWidgets(
      'all six offsets persist integers, reject invalid input, and blank removes a stored value',
      (tester) async {
    final vm = await _open(tester, const Size(390, 844),
        preferences: {'unrelated': 'keep'});
    await _tap(tester, 'settings-offsets');
    const values = ['180', '-180', '15', '-9', '0', '1'];
    for (var i = 0; i < PrayerEvent.values.length; i++) {
      final field =
          find.byKey(ValueKey('offset-${PrayerEvent.values[i].name}'));
      await tester.ensureVisible(field);
      await tester.enterText(field, values[i]);
    }
    expect((await PrayerCalculationSettingsRepository().load()).minuteOffsets,
        isEmpty);
    await _tap(tester, 'settings-offsets-save');
    var prefs = await PrayerCalculationSettingsRepository().load();
    expect(prefs.minuteOffsets, {
      for (var i = 0; i < PrayerEvent.values.length; i++)
        PrayerEvent.values[i]: int.parse(values[i])
    });
    await _tap(tester, 'settings-offsets');
    final fajr = find.byKey(const ValueKey('offset-fajr'));
    await tester.enterText(fajr, '');
    await _tap(tester, 'settings-offsets-save');
    prefs = await PrayerCalculationSettingsRepository().load();
    expect(prefs.minuteOffsets.containsKey(PrayerEvent.fajr), isFalse);
    expect(prefs.minuteOffsets.length, 5);
    for (final invalid in ['-181', '1.5', 'bad']) {
      await _tap(tester, 'settings-offsets');
      await tester.enterText(fajr, invalid);
      final l = AppLocalizations.of(tester.element(fajr));
      ScaffoldMessenger.of(tester.element(fajr)).removeCurrentSnackBar();
      await _pump(tester);
      await _tap(tester, 'settings-offsets-save');
      expect(find.text(l.settingsOffsetValidation), findsOneWidget);
      expect((await PrayerCalculationSettingsRepository().load()).minuteOffsets,
          prefs.minuteOffsets);
      await _tap(tester, 'location-back');
    }
    expect(
        (await SharedPreferences.getInstance()).getString('unrelated'), 'keep');
    await _dispose(tester, vm);
  });

  testWidgets('sunrise is on by default and saves independently of Fajr',
      (tester) async {
    final vm = await _open(tester, const Size(390, 844), launcher: true);
    final prefs = await SharedPreferences.getInstance();
    final sunrise = find.byKey(const ValueKey('settings-sunrise'));
    final fajr = find.byKey(const ValueKey('settings-reminder'));
    await _tap(tester, 'open-settings');
    expect(tester.widget<Switch>(sunrise).value, isTrue);
    expect(
        tester.getTopLeft(sunrise).dy, greaterThan(tester.getTopLeft(fajr).dy));
    await _tap(tester, 'settings-sunrise');
    expect(prefs.getBool(kSunriseReminderEnabled), isFalse);
    expect(prefs.containsKey(kPreFajrReminderEnabled), isFalse);
    await _tap(tester, 'location-back');
    await _tap(tester, 'open-settings');
    expect(tester.widget<Switch>(sunrise).value, isFalse);
    await _tap(tester, 'settings-sunrise');
    expect(prefs.getBool(kSunriseReminderEnabled), isTrue);
    await _dispose(tester, vm);
  });

  testWidgets(
      'all five voice identifiers persist directly before reminder changes',
      (tester) async {
    final vm = await _open(tester, const Size(390, 844));
    const ids = [
      AudioCatalog.madinahId,
      AudioCatalog.basrawiId,
      AudioCatalog.khawajId,
      AudioCatalog.abdulazizRaisId,
      AudioCatalog.abdullahRaisId,
    ];
    for (var i = 0; i < ids.length; i++) {
      await _tap(tester, 'settings-voice');
      expect(find.byKey(const ValueKey('settings-choice-4')), findsOneWidget);
      await _tap(tester, 'settings-choice-$i');
      await _tap(tester, 'settings-choice-save');
      expect((await SharedPreferences.getInstance()).getString(kPrayerVoiceKey),
          ids[i]);
      expect(
          (await SharedPreferences.getInstance()).getKeys(), {kPrayerVoiceKey});
    }
    await _tap(tester, 'settings-reminder');
    expect(
        (await SharedPreferences.getInstance())
            .getBool(kPreFajrReminderEnabled),
        isFalse);
    await _dispose(tester, vm);
  });

  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(430, 932),
    const Size(600, 900),
    const Size(744, 1133),
    const Size(834, 1194),
    const Size(1024, 1366),
    const Size(1194, 834),
    const Size(1366, 1024),
  ]) {
    for (final language in ['ar', 'en']) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
            'settings $size $language at ${scale * 100} percent remains usable',
            (tester) async {
          final semantics = tester.ensureSemantics();
          final vm = await _open(tester, size,
              language: language, scale: scale, safeInsets: true);
          expect(tester.takeException(), isNull);
          expect(
              tester.getRect(find.byKey(const ValueKey('location-back'))).top,
              greaterThanOrEqualTo(24));
          _assertTextFits(tester);
          for (final key in [
            'settings-asr',
            'settings-latitude',
            'settings-voice'
          ]) {
            await tester.ensureVisible(find.byKey(ValueKey(key)));
            _assertTarget(tester, key, size);
            await _tap(tester, key);
            expect(tester.takeException(), isNull);
            _assertTextFits(tester);
            final node = tester
                .getSemantics(find.byKey(const ValueKey('settings-choice-0')))
                .getSemanticsData();
            expect(node.label, isNotEmpty);
            expect(node.flagsCollection.toStrings(), contains('isButton'));
            if (key != 'settings-voice') {
              expect(node.flagsCollection.toStrings(), contains('isSelected'));
            }
            _assertTarget(tester, 'settings-choice-0', size);
            await _tap(tester, 'settings-choice-0');
            await _tap(tester, 'settings-choice-save');
          }
          await _tap(tester, 'settings-offsets');
          _assertTarget(tester, 'location-back', size);
          await tester.ensureVisible(find.byKey(const ValueKey('offset-isha')));
          final field = find.byKey(const ValueKey('offset-isha'));
          expect(
              tester.widget<TextField>(field).textDirection, TextDirection.ltr);
          expect(tester.widget<TextField>(field).keyboardType,
              const TextInputType.numberWithOptions(signed: true));
          await tester.tap(field);
          tester.view.viewInsets = const FakeViewPadding(bottom: 240);
          addTearDown(tester.view.resetViewInsets);
          await _pump(tester);
          await tester.ensureVisible(field);
          expect(tester.getRect(field).bottom,
              lessThanOrEqualTo(size.height - 240 + 1));
          await tester.enterText(field, '-12');
          await _pump(tester);
          final editable =
              find.descendant(of: field, matching: find.byType(EditableText));
          expect(tester.getSemantics(editable).getSemanticsData().label,
              isNotEmpty);
          tester.view.resetViewInsets();
          FocusManager.instance.primaryFocus?.unfocus();
          await _pump(tester);
          _assertTextFits(tester);
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(
              find.byKey(const ValueKey('settings-offsets-save')));
          _assertTarget(tester, 'settings-offsets-save', size);
          expect(
              tester
                  .getRect(find.byKey(const ValueKey('settings-offsets-save')))
                  .bottom,
              lessThanOrEqualTo(size.height - 20));
          final saveNode = tester
              .getSemantics(find.byKey(const ValueKey('settings-offsets-save')))
              .getSemanticsData();
          expect(saveNode.flagsCollection.toStrings(), contains('isButton'));
          expect(saveNode.label, isNotEmpty);
          expect(tester.takeException(), isNull);
          semantics.dispose();
          await _dispose(tester, vm);
        });
      }
    }
  }

  if (captureDir != null) {
    testWidgets('captures representative Settings Flutter screens',
        (tester) async {
      Directory(captureDir).createSync(recursive: true);
      for (final size in [
        const Size(390, 844),
        const Size(320, 568),
        const Size(834, 1194),
        const Size(1194, 834)
      ]) {
        final vm = await _open(tester, size);
        await _capture(tester,
            '$captureDir/settings_${size.width.toInt()}x${size.height.toInt()}.png');
        await _dispose(tester, vm);
      }
      final privacyCoordinator =
          AdsConsentCoordinator(platform: _NoopConsentPlatform());
      final privacyVm = await _open(
        tester,
        const Size(390, 844),
        consentCoordinator: privacyCoordinator,
      );
      await _tap(tester, 'settings-privacy');
      await _capture(tester, '$captureDir/settings_privacy_390x844.png');
      await _dispose(tester, privacyVm);
      privacyCoordinator.dispose();
      var vm = await _open(tester, const Size(390, 844));
      await _tap(tester, 'settings-offsets');
      await tester.enterText(find.byKey(const ValueKey('offset-fajr')), '12');
      await tester.enterText(find.byKey(const ValueKey('offset-isha')), '-8');
      FocusManager.instance.primaryFocus?.unfocus();
      await _pump(tester);
      await _capture(tester, '$captureDir/settings_offsets_390x844.png');
      await tester.enterText(find.byKey(const ValueKey('offset-fajr')), '181');
      await _tap(tester, 'settings-offsets-save');
      await _capture(tester, '$captureDir/settings_offset_validation_ar.png');
      await _dispose(tester, vm);
      vm = await _open(tester, const Size(390, 844), light: true);
      await _capture(tester, '$captureDir/settings_light_preview_390x844.png');
      await _dispose(tester, vm);
      for (final language in ['ar', 'en']) {
        for (final scale in [1.0, 2.0]) {
          vm = await _open(tester, const Size(390, 844),
              language: language, scale: scale);
          await _capture(
              tester, '$captureDir/settings_${language}_${scale.toInt()}x.png');
          await _tap(tester, 'settings-asr');
          await _tap(tester, 'settings-choice-1');
          await _tap(tester, 'settings-choice-save');
          await _pump(tester);
          await _capture(tester,
              '$captureDir/settings_save_draft_${language}_${scale.toInt()}x.png');
          await _dispose(tester, vm);
        }
      }
      vm = await _open(tester, const Size(390, 844), language: 'en');
      await _tap(tester, 'settings-offsets');
      await tester.enterText(find.byKey(const ValueKey('offset-fajr')), '-181');
      await _tap(tester, 'settings-offsets-save');
      await _capture(tester, '$captureDir/settings_offset_validation_en.png');
      await _dispose(tester, vm);
      for (final key in [
        'settings-asr',
        'settings-latitude',
        'settings-voice'
      ]) {
        vm = await _open(tester, const Size(390, 844));
        await _tap(tester, key);
        await _capture(tester, '$captureDir/$key-dialog.png');
        await _dispose(tester, vm);
      }
      final locations = _Locations();
      vm = await _open(tester, const Size(390, 844), locations: locations);
      await _applyCairo(tester, locations);
      await tester.ensureVisible(find.byKey(const ValueKey('location-back')));
      await _pump(tester);
      await _capture(tester, '$captureDir/settings_applied_cairo.png');
      await _tap(tester, 'settings-method-entry');
      await _tap(tester, 'method-option-karachi');
      await _tap(tester, 'method-continue-review');
      await _tap(tester, 'method-confirm-apply');
      ScaffoldMessenger.of(tester.element(find.byType(AppSettingsPage)))
          .removeCurrentSnackBar();
      await _pump(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('location-back')));
      await _pump(tester);
      await _capture(tester, '$captureDir/settings_applied_method.png');
      await _dispose(tester, vm);
    });
  }
}
