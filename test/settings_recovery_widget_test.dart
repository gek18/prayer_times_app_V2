import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:prayer_times_app/core/theme/salat_theme.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/settings/app_settings_page.dart';
import 'package:prayer_times_app/presentation/widgets/location_flow_widgets.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_screen.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import 'settings_persistence_reliability_test.dart'
    show
        FaultSettingsStore,
        flushSettings,
        seededSettingsStore,
        ReadLocations,
        CountingSettingsNotifications,
        ImmediatePrayerSyncLock;

final settingsPreviewKey = GlobalKey();

class SettingsFailingEngine extends AdhanPrayerCalculationEngine {
  bool fail = false;
  @override
  PrayerDayResult calculatePartial({
    required PrayerCoordinates coordinates,
    required DateTime date,
    required String zoneId,
    required PrayerCalculationProfile profile,
  }) {
    if (fail) throw const PrayerCalculationFailure('controlled_failure');
    return super.calculatePartial(
        coordinates: coordinates, date: date, zoneId: zoneId, profile: profile);
  }
}

class SettingsPermissions extends NotificationService {
  @override
  Future<bool> areNotificationsEnabled() async => true;
  @override
  Future<bool> canScheduleExactAlarms() async => true;
}

Future<void> openSettings(WidgetTester tester,
    {String language = 'en',
    bool dark = true,
    Size size = const Size(1000, 2400),
    AppSettingsPage page = const AppSettingsPage()}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      notificationServiceProvider.overrideWithValue(SettingsPermissions()),
      prayerCalculationSettingsRepositoryProvider.overrideWithValue(
        PrayerCalculationSettingsRepository(
          syncLock: ImmediatePrayerSyncLock(),
        ),
      ),
    ],
    child: MaterialApp(
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: dark ? SalatTheme.dark() : SalatTheme.light(),
      home: RepaintBoundary(key: settingsPreviewKey, child: page),
    ),
  ));
  await flushSettings(tester);
}

AppLocalizations settingsStrings(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(AppSettingsPage)));

Future<void> tapSettings(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> chooseSettings(WidgetTester tester, String key, int index) async {
  await tapSettings(tester, key);
  await tapSettings(tester, 'settings-choice-$index');
  await tapSettings(tester, 'settings-choice-save');
}

Future<void> captureSettings(WidgetTester tester, String name) async {
  final dir = Platform.environment['SALAT_SETTINGS_SCREENSHOT_DIR'];
  if (dir == null) return;
  await tester.pump();
  final boundary = settingsPreviewKey.currentContext!.findRenderObject()!
      as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ImageByteFormat.png);
    await Directory(dir).create(recursive: true);
    await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  for (final kind in ['settings', 'location', 'partial', 'disposed', 'first']) {
    testWidgets('6B4 coordinated recovery $kind retains verification gate',
        (tester) async {
      final store = seededSettingsStore()..install();
      final locations = ReadLocations();
      var failSettings = kind == 'settings' || kind == 'disposed';
      locations.throwCached = kind == 'location';
      if (kind == 'first') {
        store.data.remove('flutter.applied_location_snapshot_v1');
      }
      Completer<void>? gate;
      final vm = PrayerViewModel(locations, CountingSettingsNotifications(),
          now: () => DateTime.utc(2026, 6, 1, 12),
          loadSettings: () async {
            await gate?.future;
            if (failSettings) throw StateError('recovery read');
            return PrayerCalculationSettingsRepository().load();
          });
      try {
        await flushSettings(tester);
        if (kind == 'disposed') gate = Completer<void>();
        await openSettings(tester, page: AppSettingsPage(viewModel: vm));
        if (kind == 'disposed') {
          await tester.pumpWidget(const SizedBox());
          gate!.complete();
          await flushSettings(tester);
          expect(tester.takeException(), isNull);
          expect(store.writes, isEmpty);
          return;
        }
        final l = settingsStrings(tester);
        if (kind == 'first') {
          expect(vm.dayResult, isNull);
          expect(vm.storageReadFailed, isFalse);
          expect(
              tester
                  .widget<LocationFlowAction>(
                      find.byKey(const ValueKey('settings-save')))
                  .onPressed,
              isNotNull);
          return;
        }
        if (kind == 'partial') {
          await chooseSettings(tester, 'settings-voice', 0);
          failSettings = true;
          store.failKey = 'flutter.$kPreFajrReminderEnabled';
          await tapSettings(tester, 'settings-save');
          expect(find.text(l.settingsSavePartial), findsOneWidget);
          expect(find.text(l.settingsPartialSyncWarning), findsOneWidget);
        }
        final writes = store.writes.length;
        for (var i = 0; i < 2; i++) {
          expect(vm.storageReadFailed, isTrue);
          expect(
              tester
                  .widget<LocationFlowAction>(
                      find.byKey(const ValueKey('settings-save')))
                  .onPressed,
              isNull);
          await tapSettings(tester, 'settings-storage-retry');
          expect(store.writes.length, writes);
        }
        failSettings = false;
        locations.throwCached = false;
        store.failKey = null;
        await tapSettings(tester, 'settings-storage-retry');
        expect(vm.storageReadFailed, isFalse);
        expect(
            tester
                .widget<LocationFlowAction>(
                    find.byKey(const ValueKey('settings-save')))
                .onPressed,
            isNotNull);
        expect(store.writes.length, writes);
        if (kind == 'partial') {
          expect(find.text(l.audioMadinah), findsOneWidget);
        }
      } finally {
        vm.dispose();
        await tester.pump(const Duration(milliseconds: 1));
      }
    });
  }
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
  setUp(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('D03 invalid voice type disables Save without unhandled errors',
      (tester) async {
    final store = FaultSettingsStore()..data['flutter.$kPrayerVoiceKey'] = 42;
    store.install();
    await openSettings(tester);
    expect(tester.takeException(), isNull);
    final save = tester.widget<LocationFlowAction>(
        find.byKey(const ValueKey('settings-save')));
    expect(save.onPressed, isNull);
    expect(store.writes, isEmpty);
  });

  testWidgets('AUDIO-05 chooser shows five adhans with Madinah first',
      (tester) async {
    final store = seededSettingsStore()..install();
    await openSettings(tester);
    final l = settingsStrings(tester);
    expect(find.text(l.audioMadinah), findsOneWidget);
    await tapSettings(tester, 'settings-voice');
    expect(find.text(l.audioMadinah), findsWidgets);
    expect(find.text(l.audioBasrawi), findsOneWidget);
    expect(find.text(l.audioKhawaj), findsOneWidget);
    expect(find.text(l.audioAbdulazizRais), findsOneWidget);
    expect(find.text(l.audioAbdullahRais), findsOneWidget);
    expect(find.text(l.audioShortNotification), findsNothing);
    expect(find.byKey(const ValueKey('settings-choice-4')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-choice-5')), findsNothing);
    expect(store.writes, isEmpty);
  });

  for (final language in ['ar', 'en']) {
    for (final failure in [
      'acquisition',
      'voice-type',
      'reminder-type',
      'calculation-type'
    ]) {
      testWidgets(
          'D03 $language $failure shows localized recovery and restores stored values',
          (tester) async {
        final store = seededSettingsStore();
        if (failure == 'acquisition') store.failRead = true;
        if (failure == 'voice-type') {
          store.data['flutter.$kPrayerVoiceKey'] = 17;
        }
        if (failure == 'reminder-type') {
          store.data['flutter.$kPreFajrReminderEnabled'] = 'wrong';
        }
        if (failure == 'calculation-type') {
          store.data['flutter.${PrayerCalculationSettingsRepository.key}'] =
              true;
        }
        store.install();
        await openSettings(tester,
            language: language,
            dark: language == 'ar',
            size: const Size(390, 844));
        final l = settingsStrings(tester);
        expect(find.text(l.settingsLoadFailed), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.byKey(const ValueKey('settings-voice')), findsNothing);
        expect(
            tester
                .widget<LocationFlowAction>(
                    find.byKey(const ValueKey('settings-save')))
                .onPressed,
            isNull);
        expect(store.writes, isEmpty);
        if (failure == 'acquisition') {
          await captureSettings(tester, 'settings-read-error-$language');
        }
        store.failRead = false;
        store.data['flutter.$kPrayerVoiceKey'] = 'yasir.mp3';
        store.data['flutter.$kPreFajrReminderEnabled'] = false;
        store.data['flutter.${PrayerCalculationSettingsRepository.key}'] =
            '{"asrSchool":"hanafi"}';
        await tapSettings(tester, 'settings-storage-retry');
        expect(find.text(l.settingsLoadFailed), findsNothing);
        expect(find.text(l.settingsAsrHanafi), findsOneWidget);
        expect(find.text(l.audioMadinah), findsOneWidget);
        expect(
            tester
                .widget<LocationFlowAction>(
                    find.byKey(const ValueKey('settings-save')))
                .onPressed,
            isNotNull);
        expect(store.writes, isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
      'D03 disposing settings during a held read causes no updates or writes',
      (tester) async {
    final gate = Completer<void>();
    final store = seededSettingsStore()..readGate = gate;
    store.install();
    await openSettings(tester);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    gate.complete();
    await flushSettings(tester);
    expect(tester.takeException(), isNull);
    expect(store.writes, isEmpty);
  });

  for (final key in [
    kPrayerVoiceKey,
    kPreFajrReminderEnabled,
    PrayerCalculationSettingsRepository.key
  ]) {
    for (final throws in [false, true]) {
      testWidgets(
          'D04 UI $key rejection throws=$throws keeps draft, no success and retry succeeds',
          (tester) async {
        final store = seededSettingsStore()..install();
        var synchronized = 0;
        await openSettings(tester,
            page:
                AppSettingsPage(onSettingsChanged: () async => synchronized++));
        final l = settingsStrings(tester);
        await chooseSettings(tester, 'settings-voice', 0);
        await chooseSettings(tester, 'settings-asr', 1);
        store.failKey = 'flutter.$key';
        store.throwWrite = throws;
        await tapSettings(tester, 'settings-save');
        expect(find.text(l.settingsSaved), findsNothing);
        expect(
            find.text(key == kPrayerVoiceKey
                ? l.settingsSaveFailed
                : l.settingsSavePartial),
            findsOneWidget);
        expect(find.text(l.settingsAsrHanafi), findsOneWidget);
        expect(find.text(l.audioMadinah), findsOneWidget);
        expect(synchronized, key == kPrayerVoiceKey ? 0 : 1);
        if (key == PrayerCalculationSettingsRepository.key && !throws) {
          await captureSettings(tester, 'settings-partial-save-en');
        }
        store.failKey = null;
        await tapSettings(tester, 'settings-storage-retry');
        expect(find.text(l.settingsSaved), findsOneWidget);
        expect((await PrayerCalculationSettingsRepository().load()).asrSchool,
            AsrSchool.hanafi);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
      'D04 indeterminate verification keeps draft disabled until explicit read retry',
      (tester) async {
    final store = seededSettingsStore()..install();
    var synchronized = 0;
    await openSettings(tester,
        page: AppSettingsPage(onSettingsChanged: () async => synchronized++));
    final l = settingsStrings(tester);
    await chooseSettings(tester, 'settings-voice', 0);
    await chooseSettings(tester, 'settings-asr', 1);
    store.failReadAfterWrite = true;
    await tapSettings(tester, 'settings-save');
    expect(find.text(l.settingsSaveIndeterminate), findsOneWidget);
    expect(find.text(l.settingsSaved), findsNothing);
    expect(synchronized, 0);
    expect(
        tester
            .widget<LocationFlowAction>(
                find.byKey(const ValueKey('settings-save')))
            .onPressed,
        isNull);
    store.failReadAfterWrite = false;
    // Prove verification preserves the draft, even if storage differs.
    store.data['flutter.$kPrayerVoiceKey'] = 'naseer.mp3';
    await tapSettings(tester, 'settings-storage-retry');
    expect(find.text(l.audioMadinah), findsOneWidget);
    expect(find.text(l.settingsAsrHanafi), findsOneWidget);
    expect(synchronized, 1);
    await tapSettings(tester, 'settings-save');
    expect(find.text(l.settingsSaved), findsOneWidget);
    expect(synchronized, 2);
  });

  testWidgets(
      'D04 save preflight read failure writes nothing and keeps editable draft after recovery',
      (tester) async {
    final store = seededSettingsStore()..install();
    await openSettings(tester);
    final l = settingsStrings(tester);
    await chooseSettings(tester, 'settings-voice', 0);
    store.failRead = true;
    await tapSettings(tester, 'settings-save');
    expect(find.text(l.settingsSaveNotStarted), findsOneWidget);
    expect(store.writes, isEmpty);
    store.failRead = false;
    await tapSettings(tester, 'settings-storage-retry');
    expect(find.text(l.audioMadinah), findsOneWidget);
    expect(store.writes, isEmpty);
  });

  testWidgets(
      'D04 repeated Save remains one write sequence and honors latest method',
      (tester) async {
    final store = seededSettingsStore()..install();
    await openSettings(tester);
    final l = settingsStrings(tester);
    await chooseSettings(tester, 'settings-asr', 1);
    store.data['flutter.${PrayerCalculationSettingsRepository.key}'] =
        '{"methodOverride":"karachi"}';
    final gate = Completer<void>();
    store.writeGate = gate;
    final save = find.byKey(const ValueKey('settings-save'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pump();
    await tester.tap(save);
    await flushSettings(tester);
    expect(store.writes.length, 1);
    gate.complete();
    await tester.pumpAndSettle();
    expect(store.writes.length, 3);
    expect(find.text(l.settingsSaved), findsOneWidget);
    expect((await PrayerCalculationSettingsRepository().load()).methodOverride,
        PrayerMethod.karachi);
  });

  testWidgets(
      'D04 confirmed persistence then notification failure retains warning',
      (tester) async {
    final store = seededSettingsStore()..install();
    final notifications = CountingSettingsNotifications();
    final vm = PrayerViewModel(ReadLocations(), notifications,
        now: () => DateTime.utc(2026, 6, 1, 12));
    try {
      await flushSettings(tester);
      await openSettings(tester, page: AppSettingsPage(viewModel: vm));
      final l = settingsStrings(tester);
      await chooseSettings(tester, 'settings-asr', 1);
      notifications.failSync = true;
      await tapSettings(tester, 'settings-save');
      expect(find.text(l.settingsSaved), findsNothing);
      expect(find.text(l.settingsSavedNotificationWarning), findsWidgets);
      expect(vm.notificationSyncPending, isTrue);
      expect(vm.dayResult!.profile.asrSchool, AsrSchool.hanafi);
      expect(store.writes.length, 3);
    } finally {
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets(
      'D04 successful persistence then calculation failure is a synchronization warning',
      (tester) async {
    final store = seededSettingsStore()..install();
    final engine = SettingsFailingEngine();
    final notifications = CountingSettingsNotifications();
    final vm = PrayerViewModel(ReadLocations(), notifications,
        calculationEngine: engine, now: () => DateTime.utc(2026, 6, 1, 12));
    try {
      await flushSettings(tester);
      await openSettings(tester, page: AppSettingsPage(viewModel: vm));
      final l = settingsStrings(tester);
      await chooseSettings(tester, 'settings-asr', 1);
      final scheduled = notifications.scheduledCoordinates.length;
      engine.fail = true;
      await tapSettings(tester, 'settings-save');
      expect(find.text(l.settingsSaved), findsNothing);
      expect(find.text(l.settingsSavedSyncWarning), findsWidgets);
      expect((await PrayerCalculationSettingsRepository().load()).asrSchool,
          AsrSchool.hanafi);
      expect(store.writes.length, 3);
      expect(vm.dayResult, isNull);
      expect(notifications.scheduledCoordinates.length, scheduled);
      engine.fail = false;
      ScaffoldMessenger.of(tester.element(find.byType(AppSettingsPage)))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tapSettings(tester, 'settings-save');
      expect(vm.dayResult!.profile.asrSchool, AsrSchool.hanafi);
      expect(notifications.scheduledCoordinates.length, scheduled + 1);
      expect(find.text(l.settingsSaved), findsOneWidget);
    } finally {
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets(
      'D04 partial persistence plus notification failure displays accurate warning',
      (tester) async {
    final store = seededSettingsStore()..install();
    final notifications = CountingSettingsNotifications();
    final vm = PrayerViewModel(ReadLocations(), notifications,
        now: () => DateTime.utc(2026, 6, 1, 12));
    try {
      await flushSettings(tester);
      await openSettings(tester, page: AppSettingsPage(viewModel: vm));
      final l = settingsStrings(tester);
      await chooseSettings(tester, 'settings-voice', 0);
      store.failKey = 'flutter.$kPreFajrReminderEnabled';
      notifications.failSync = true;
      await tapSettings(tester, 'settings-save');
      expect(find.text(l.settingsSavePartial), findsOneWidget);
      expect(find.text(l.settingsPartialSyncWarning), findsOneWidget);
      expect(find.text(l.settingsSavedNotificationWarning), findsNothing);
      expect(find.text(l.settingsSaved), findsNothing);
      expect(vm.notificationSyncPending, isTrue);
    } finally {
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets(
      'D03 home hides an unverified established day and retries stored settings',
      (tester) async {
    final store = seededSettingsStore()..install();
    final vm = PrayerViewModel(ReadLocations(), CountingSettingsNotifications(),
        now: () => DateTime.utc(2026, 6, 1, 12));
    try {
      await flushSettings(tester);
      store.failRead = true;
      await expectLater(vm.refreshNotifications(), throwsStateError);
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: SalatTheme.dark(),
        home: ListenableBuilder(
            listenable: vm,
            builder: (context, _) => SolarHomeScreen(
                  state: vm,
                  viewModel: vm,
                  bannerAdBuilder: null,
                  onSelectLocation: () {},
                  onUseCurrentLocation: () {},
                  onOpenSettings: () {},
                  onOpenQibla: () {},
                  onOpenHisn: () {},
                  onOpenDailyDetails: () {},
                )),
      ));
      await flushSettings(tester);
      final l =
          AppLocalizations.of(tester.element(find.byType(SolarHomeScreen)));
      expect(find.text(l.homeStorageReadFailed), findsOneWidget);
      expect(find.text(vm.calculationMethodName), findsNothing);
      store.failRead = false;
      await tapSettings(tester, 'home-storage-retry');
      expect(vm.storageReadFailed, isFalse);
      expect(find.text(l.homeStorageReadFailed), findsNothing);
      expect(store.writes, isEmpty);
    } finally {
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    }
  });
}
