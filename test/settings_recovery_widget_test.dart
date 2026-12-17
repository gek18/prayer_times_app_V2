import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;
import 'package:prayer_times_app/data/audio/adhan_preview.dart';
import 'package:prayer_times_app/data/audio/audio_catalog.dart';
import 'helpers/fake_adhan_preview.dart';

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
    FakeAdhanPreview? player,
    bool dark = true,
    Size size = const Size(1000, 2400),
    AppSettingsPage page = const AppSettingsPage()}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      adhanPreviewProvider.overrideWithValue(player ?? FakeAdhanPreview()),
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
  testWidgets('a single change merges into the latest stored calculation',
      (tester) async {
    final store = seededSettingsStore()..install();
    await openSettings(tester);
    const key = 'flutter.${PrayerCalculationSettingsRepository.key}';
    await tapSettings(tester, 'settings-asr');
    final latest = {
      'methodOverride': 'muslimWorldLeague',
      'minuteOffsets': {'fajr': 7},
      'latitudeRuleOverride': 'seventhOfNight',
      'futureField': true,
    };
    store.data[key] = jsonEncode(latest);
    await tapSettings(tester, 'settings-choice-1');
    await tapSettings(tester, 'settings-choice-save');
    expect(jsonDecode(store.data[key] as String),
        {...latest, 'asrSchool': 'hanafi'});
    await chooseSettings(tester, 'settings-asr', 1);
    expect(store.writes, [key]);
  });

  testWidgets('switch, background, back and cancel never commit previews',
      (tester) async {
    final store = seededSettingsStore()..install();
    final player = FakeAdhanPreview();
    await openSettings(tester, player: player);
    await tapSettings(tester, 'settings-voice');
    await tapSettings(tester, 'settings-choice-0');
    await tapSettings(tester, 'settings-choice-1');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(player.events,
        [AudioCatalog.madinahId, AudioCatalog.basrawiId, 'stop']);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await tapSettings(tester, 'settings-choice-2');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(player.events.last, 'stop');
    await tapSettings(tester, 'settings-voice');
    await tapSettings(tester, 'settings-choice-3');
    await tapSettings(tester, 'settings-choice-cancel');
    expect(player.events.last, 'stop');
    expect(store.writes, isEmpty);
    expect(store.data['flutter.$kPrayerVoiceKey'], 'mishary.mp3');
  });

  testWidgets(
      'voice commits alone and schedules once without changing the live day',
      (tester) async {
    final store = seededSettingsStore()..install();
    final player = FakeAdhanPreview();
    final alerts = CountingSettingsNotifications();
    final vm = PrayerViewModel(ReadLocations(), alerts,
        now: () => DateTime.utc(2026, 6, 1, 12));
    await flushSettings(tester);
    await openSettings(tester,
        player: player, page: AppSettingsPage(viewModel: vm));
    await chooseSettings(tester, 'settings-asr', 1);
    await tapSettings(tester, 'settings-reminder');
    expect(store.writes, [
      'flutter.${PrayerCalculationSettingsRepository.key}',
      'flutter.$kPreFajrReminderEnabled'
    ]);
    store.writes.clear();
    final day = vm.dayResult;
    final count = alerts.scheduledCoordinates.length;
    await chooseSettings(tester, 'settings-voice', 1);
    expect(player.events, [AudioCatalog.basrawiId, 'stop']);
    expect(store.writes, ['flutter.$kPrayerVoiceKey']);
    expect(store.data['flutter.$kPrayerVoiceKey'], AudioCatalog.basrawiId);
    expect(store.data['flutter.$kPreFajrReminderEnabled'], isTrue);
    expect(
        find.text(settingsStrings(tester).settingsAsrHanafi), findsOneWidget);
    expect(vm.dayResult, same(day));
    expect(alerts.scheduledCoordinates.length, count + 1);
    await tester.pumpWidget(const SizedBox());
    vm.dispose();
  });

  for (final throws in [false, true]) {
    testWidgets(
        'voice save rejection throws=$throws keeps original and allows retry',
        (tester) async {
      final store = seededSettingsStore()..install();
      var syncs = 0;
      await openSettings(tester,
          page: AppSettingsPage(onSettingsChanged: () async => syncs++));
      final l = settingsStrings(tester);
      store.failKey = 'flutter.$kPrayerVoiceKey';
      store.throwWrite = throws;
      await chooseSettings(tester, 'settings-voice', 1);
      expect(find.text(l.settingsSaveFailed), findsOneWidget);
      expect(store.data['flutter.$kPrayerVoiceKey'], 'mishary.mp3');
      expect(syncs, 0);
      store.failKey = null;
      await tapSettings(tester, 'settings-choice-save');
      expect(store.data['flutter.$kPrayerVoiceKey'], AudioCatalog.basrawiId);
      expect(syncs, 1);
    });
  }

  testWidgets('double save commits once and reports a failed alert refresh',
      (tester) async {
    final store = seededSettingsStore()..install();
    final gate = Completer<void>();
    store.writeGate = gate;
    var syncs = 0;
    await openSettings(tester,
        page: AppSettingsPage(onSettingsChanged: () async {
      syncs++;
      throw StateError('schedule failed');
    }));
    final l = settingsStrings(tester);
    await tapSettings(tester, 'settings-voice');
    await tapSettings(tester, 'settings-choice-2');
    final save = find.byKey(const ValueKey('settings-choice-save'));
    await tester.tap(save);
    await tester.tap(save);
    await tester.pump();
    expect(store.writes, ['flutter.$kPrayerVoiceKey']);
    expect(syncs, 0);
    gate.complete();
    await tester.pumpAndSettle();
    expect(syncs, 1);
    expect(store.data['flutter.$kPrayerVoiceKey'], AudioCatalog.khawajId);
    expect(find.text(l.settingsSavedNotificationWarning), findsNWidgets(2));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(l.settingsSavedNotificationWarning), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-sync-retry')), findsOneWidget);
    expect(find.text(l.audioKhawaj), findsOneWidget);
  });

  testWidgets('a failed preview can be cancelled without changing storage',
      (tester) async {
    final store = seededSettingsStore()..install();
    await openSettings(tester, player: FakeAdhanPreview()..available = false);
    final l = settingsStrings(tester);
    await tapSettings(tester, 'settings-voice');
    await tapSettings(tester, 'settings-choice-4');
    expect(find.text(l.adhanPreviewFailed), findsOneWidget);
    await tapSettings(tester, 'location-back');
    expect(store.writes, isEmpty);
  });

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
                  .widget<Switch>(
                      find.byKey(const ValueKey('settings-reminder')))
                  .onChanged,
              isNotNull);
          return;
        }
        if (kind == 'partial') {
          await chooseSettings(tester, 'settings-voice', 0);
          await tapSettings(tester, 'settings-reminder');
          failSettings = true;
          await chooseSettings(tester, 'settings-asr', 1);
          expect(find.text(l.settingsSavedSyncWarning), findsWidgets);
        }
        final writes = store.writes.length;
        for (var i = 0; i < 2; i++) {
          expect(vm.storageReadFailed, isTrue);
          expect(find.byKey(const ValueKey('settings-storage-retry')),
              findsOneWidget);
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
                .widget<Switch>(find.byKey(const ValueKey('settings-reminder')))
                .onChanged,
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

  testWidgets('D03 invalid voice type blocks changes without unhandled errors',
      (tester) async {
    final store = FaultSettingsStore()..data['flutter.$kPrayerVoiceKey'] = 42;
    store.install();
    await openSettings(tester);
    expect(tester.takeException(), isNull);
    expect(
        find.byKey(const ValueKey('settings-storage-retry')), findsOneWidget);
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
        expect(find.byKey(const ValueKey('settings-storage-retry')),
            findsOneWidget);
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
                .widget<Switch>(find.byKey(const ValueKey('settings-reminder')))
                .onChanged,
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
    kPreFajrReminderEnabled,
    kSunriseReminderEnabled,
    PrayerCalculationSettingsRepository.key
  ]) {
    for (final throws in [false, true]) {
      testWidgets(
          'rejected direct update $key throws=$throws is isolated and retryable',
          (tester) async {
        final store = seededSettingsStore()..install();
        var syncs = 0;
        await openSettings(tester,
            page: AppSettingsPage(onSettingsChanged: () async => syncs++));
        final l = settingsStrings(tester);
        final asr = key == PrayerCalculationSettingsRepository.key;
        final control = key == kPreFajrReminderEnabled
            ? 'settings-reminder'
            : 'settings-sunrise';
        final previous = store.data['flutter.$key'];
        store.failKey = 'flutter.$key';
        store.throwWrite = throws;
        if (asr) {
          await chooseSettings(tester, 'settings-asr', 1);
        } else {
          await tapSettings(tester, control);
        }
        expect(find.text(l.settingsSaveFailed), findsWidgets);
        expect(store.data['flutter.$key'], previous);
        expect(syncs, 0);
        expect(store.writes, ['flutter.$key']);
        store.failKey = null;
        await tapSettings(tester, asr ? 'settings-choice-save' : control);
        expect(syncs, 1);
        expect(store.writes, ['flutter.$key', 'flutter.$key']);
        expect(store.data['flutter.$key'], isNot(previous));
      });
    }
  }
  testWidgets('uncertain toggle blocks changes until verified read and resync',
      (tester) async {
    final store = seededSettingsStore()..install();
    var syncs = 0;
    await openSettings(tester,
        page: AppSettingsPage(onSettingsChanged: () async => syncs++));
    final l = settingsStrings(tester);
    store.failReadAfterWrite = true;
    await tapSettings(tester, 'settings-reminder');
    expect(find.text(l.settingsSaveIndeterminate), findsWidgets);
    expect(syncs, 0);
    expect(
        tester
            .widget<Switch>(find.byKey(const ValueKey('settings-sunrise')))
            .onChanged,
        isNull);
    store.failReadAfterWrite = false;
    store.data['flutter.$kPrayerVoiceKey'] = AudioCatalog.basrawiId;
    await tapSettings(tester, 'settings-storage-retry');
    expect(find.text(l.audioBasrawi), findsOneWidget);
    expect(
        tester
            .widget<Switch>(find.byKey(const ValueKey('settings-reminder')))
            .value,
        isTrue);
    expect(syncs, 1);
    expect(store.writes, ['flutter.$kPreFajrReminderEnabled']);
  });
  testWidgets('preflight failure performs no write and permits recovery',
      (tester) async {
    final store = seededSettingsStore()..install();
    await openSettings(tester);
    store.failRead = true;
    await tapSettings(tester, 'settings-sunrise');
    expect(find.text(settingsStrings(tester).settingsSaveNotStarted),
        findsWidgets);
    expect(store.writes, isEmpty);
    store.failRead = false;
    await tapSettings(tester, 'settings-storage-retry');
    expect(
        tester
            .widget<Switch>(find.byKey(const ValueKey('settings-reminder')))
            .onChanged,
        isNotNull);
    expect(store.writes, isEmpty);
  });
  testWidgets('held toggle saves and synchronizes only once', (tester) async {
    final store = seededSettingsStore()..install();
    var syncs = 0;
    await openSettings(tester,
        page: AppSettingsPage(onSettingsChanged: () async => syncs++));
    final gate = Completer<void>();
    store.writeGate = gate;
    final toggle = find.byKey(const ValueKey('settings-reminder'));
    await tester.tap(toggle);
    await tester.pump();
    expect(tester.widget<Switch>(toggle).onChanged, isNull);
    await tester.tap(toggle);
    gate.complete();
    await tester.pumpAndSettle();
    expect(syncs, 1);
    expect(store.writes, ['flutter.$kPreFajrReminderEnabled']);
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
      await tapSettings(tester, 'settings-sunrise');
      expect(find.text(l.settingsSaved), findsNothing);
      expect(find.text(l.settingsSavedNotificationWarning), findsWidgets);
      expect(vm.notificationSyncPending, isTrue);
      expect(vm.dayResult!.profile.asrSchool, AsrSchool.hanafi);
      notifications.failSync = false;
      await tapSettings(tester, 'settings-sync-retry');
      expect(vm.notificationSyncPending, isFalse);
      expect(store.writes.length, 2);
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
      final scheduled = notifications.scheduledCoordinates.length;
      engine.fail = true;
      await chooseSettings(tester, 'settings-asr', 1);
      expect(find.text(l.settingsSaved), findsNothing);
      expect(find.text(l.settingsSavedSyncWarning), findsWidgets);
      expect((await PrayerCalculationSettingsRepository().load()).asrSchool,
          AsrSchool.hanafi);
      expect(store.writes.length, 1);
      expect(vm.dayResult, isNull);
      expect(notifications.scheduledCoordinates.length, scheduled);
      engine.fail = false;
      ScaffoldMessenger.of(tester.element(find.byType(AppSettingsPage)))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tapSettings(tester, 'settings-sync-retry');
      expect(vm.dayResult!.profile.asrSchool, AsrSchool.hanafi);
      expect(notifications.scheduledCoordinates.length, scheduled + 1);
      expect(store.writes.length, 1);
    } finally {
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    }
  });

  testWidgets('rejected write after persistence rolls back just that switch',
      (tester) async {
    final store = seededSettingsStore()..install();
    await openSettings(tester);
    final before = Map.of(store.data);
    store.failKey = 'flutter.$kPreFajrReminderEnabled';
    store.persistRejected = true;
    await tapSettings(tester, 'settings-reminder');
    expect(store.data, before);
    expect(find.text(settingsStrings(tester).settingsSaveFailed), findsWidgets);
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
