import 'dart:async';
import 'package:prayer_times_app/data/audio/adhan_preview.dart';
import 'helpers/fake_adhan_preview.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/core/services/notification_permission_coordinator.dart';
import 'package:prayer_times_app/data/audio/audio_catalog.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/settings/app_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings_persistence_reliability_test.dart'
    show ImmediatePrayerSyncLock;

class _Permissions extends NotificationService {
  _Permissions(this.notifications, this.exact);
  bool notifications;
  bool exact;
  int exactAccessRequests = 0;
  bool grantExactRequest = true;
  int notificationPermissionRequests = 0;
  int notificationSettingsOpens = 0;
  bool grantNotificationRequest = true;
  @override
  Future<bool> areNotificationsEnabled() async => notifications;
  @override
  Future<bool> canScheduleExactAlarms() async => exact;

  @override
  Future<bool> requestPermissions() async {
    notificationPermissionRequests++;
    notifications = grantNotificationRequest;
    return notifications;
  }

  @override
  Future<bool> openNotificationSettings() async {
    notificationSettingsOpens++;
    notifications = true;
    return true;
  }

  @override
  Future<bool> requestExactAlarmsPermission() async {
    exactAccessRequests++;
    exact = grantExactRequest;
    return exact;
  }
}

Future<AppLocalizations> _open(WidgetTester tester, String language,
    {bool notifications = true,
    bool exact = true,
    NotificationService? notificationService}) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      adhanPreviewProvider.overrideWithValue(FakeAdhanPreview()),
      notificationServiceProvider.overrideWithValue(
          notificationService ?? _Permissions(notifications, exact)),
      prayerCalculationSettingsRepositoryProvider.overrideWithValue(
        PrayerCalculationSettingsRepository(
          syncLock: ImmediatePrayerSyncLock(),
        ),
      ),
    ],
    child: MaterialApp(
      locale: Locale(language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData(
        extensions: const [SalatDesignTokens.dark],
        splashFactory: NoSplash.splashFactory,
      ),
      home: const AppSettingsPage(),
    ),
  ));
  await tester.pumpAndSettle();
  return AppLocalizations.of(tester.element(find.byType(AppSettingsPage)));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  test('ARB settings keys and typed placeholders match in both languages', () {
    final ar = jsonDecode(File('lib/l10n/app_ar.arb').readAsStringSync())
        as Map<String, dynamic>;
    final en = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync())
        as Map<String, dynamic>;
    expect(ar.keys.where((key) => !key.startsWith('@')).toSet(),
        en.keys.where((key) => !key.startsWith('@')).toSet());
    for (final key in en.keys.where((key) => key.startsWith('settings'))) {
      expect(ar[key], isNotEmpty, reason: key);
      expect(ar['@$key']?['placeholders'], en['@$key']?['placeholders'],
          reason: key);
    }
    final source = File('lib/presentation/settings/app_settings_page.dart')
        .readAsStringSync();
    expect(RegExp(r'[\u0600-\u06ff]').hasMatch(source), isFalse,
        reason:
            'Settings display copy belongs in ARB, including debug and dialog messages.');
  });

  for (final language in ['ar', 'en']) {
    testWidgets('$language labels, choices, validation and stored values',
        (tester) async {
      final l10n = await _open(tester, language);
      expect(find.text(l10n.settingsTitle), findsOneWidget);
      expect(find.text(l10n.settingsLocation), findsOneWidget);
      expect(find.text(l10n.settingsAdhanVoice), findsOneWidget);
      expect(find.text(l10n.settingsPreFajrDescription), findsOneWidget);
      expect(find.text(l10n.settingsLicenses), findsOneWidget);
      expect(find.text(l10n.privacyTitle), findsOneWidget);
      expect(find.text(l10n.supportTitle), findsOneWidget);
      expect(find.text(l10n.privacySupportGroup), findsOneWidget);
      expect(find.text('StructaCode'), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      expect(find.text(l10n.settingsAsr), findsOneWidget);
      expect(find.text(l10n.settingsHighLatitude), findsOneWidget);
      expect(find.text(l10n.settingsAsrStandard), findsOneWidget);
      expect(find.text(l10n.audioMadinah), findsOneWidget);
      for (final choice in [
        ('settings-asr', 1),
        ('settings-latitude', 2),
        ('settings-voice', 1)
      ]) {
        await tester.ensureVisible(find.byKey(ValueKey(choice.$1)));
        await tester.tap(find.byKey(ValueKey(choice.$1)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('settings-choice-${choice.$2}')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('settings-choice-save')));
        await tester.pumpAndSettle();
      }
      await tester
          .ensureVisible(find.byKey(const ValueKey('settings-offsets')));
      await tester.tap(find.byKey(const ValueKey('settings-offsets')));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(6));
      final first = find.byType(TextField).first;
      await tester.enterText(first, '181');
      await tester.ensureVisible(find.text(l10n.settingsSave));
      await tester.tap(find.text(l10n.settingsSave));
      await tester.pumpAndSettle();
      expect(find.text(l10n.settingsOffsetValidation), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getKeys(),
          {kPrayerVoiceKey, PrayerCalculationSettingsRepository.key});
      expect((await SharedPreferences.getInstance()).getString(kPrayerVoiceKey),
          AudioCatalog.basrawiId);
      ScaffoldMessenger.of(tester.element(first)).removeCurrentSnackBar();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(first).controller!.text, '181');
      await tester.enterText(first, '-180');
      await tester.ensureVisible(find.text(l10n.settingsSave));
      await tester.tap(find.text(l10n.settingsSave));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      final saved = await PrayerCalculationSettingsRepository().load();
      expect(saved.asrSchool, AsrSchool.hanafi);
      expect(saved.latitudeRuleOverride, LatitudeRule.seventhOfNight);
      expect(saved.minuteOffsets[PrayerEvent.fajr], -180);
      expect((await SharedPreferences.getInstance()).getString(kPrayerVoiceKey),
          AudioCatalog.basrawiId);
      expect(tester.takeException(), isNull);
    });

    for (final permissions in [(false, false), (false, true), (true, false)]) {
      testWidgets('$language permission dialog $permissions', (tester) async {
        final l10n = await _open(tester, language,
            notifications: permissions.$1, exact: permissions.$2);
        if (permissions.$2) {
          expect(find.byType(AlertDialog), findsNothing);
        } else {
          expect(find.text(l10n.settingsPermissionsTitle), findsOneWidget);
          expect(find.text(l10n.settingsPermissionsExactBody), findsOneWidget);
          expect(find.text(l10n.settingsPermissionActivate), findsOneWidget);
          expect(find.text(l10n.settingsPermissionLater), findsOneWidget);
          await tester.tap(find.text(l10n.settingsPermissionLater));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
        }
        if (!permissions.$1) {
          expect(find.byKey(const ValueKey('settings-notification-access')),
              findsOneWidget);
        }
        expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      });
    }
  }

  testWidgets('exact alarm access opens only from the settings action',
      (tester) async {
    final service = _Permissions(true, false);
    final l10n = await _open(tester, 'en', notificationService: service);
    expect(service.exactAccessRequests, 0);
    await tester.tap(find.text(l10n.settingsPermissionLater));
    await tester.pumpAndSettle();

    final action = find.byKey(const ValueKey('settings-exact-alarm-access'));
    await tester.ensureVisible(action);
    expect(action, findsOneWidget);
    await tester.tap(action);
    await tester.pumpAndSettle();

    expect(service.exactAccessRequests, 1);
    expect(find.byKey(const ValueKey('settings-exact-alarm-access')),
        findsNothing);
    expect(find.byType(AlertDialog), findsNothing,
        reason: 'returning without another permission prompt must not loop');
  });

  testWidgets('exact alarm explanation waits for launch notification request',
      (tester) async {
    final service = _Permissions(false, false)
      ..grantNotificationRequest = false;
    final coordinator = NotificationPermissionCoordinator();
    final appReady = Completer<void>();
    final launchRequest = coordinator.requestAtFirstLaunch(
      waitUntilReady: () => appReady.future,
      notificationsEnabled: service.areNotificationsEnabled,
      requestPermissions: service.requestPermissions,
      onGranted: () async {},
    );
    await tester.pump();

    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        notificationServiceProvider.overrideWithValue(service),
        notificationPermissionCoordinatorProvider
            .overrideWithValue(coordinator),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const AppSettingsPage(),
      ),
    ));
    await tester.pump();
    expect(find.byType(AlertDialog), findsNothing,
        reason:
            'exact alarm UI waits while the native notification request is pending');
    expect(service.notificationPermissionRequests, 0);

    appReady.complete();
    await launchRequest;
    await tester.pumpAndSettle();
    expect(service.notificationPermissionRequests, 1);
    expect(find.text('Allow exact alarms'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('denied exact access does not reopen the warning on return',
      (tester) async {
    final service = _Permissions(true, false)..grantExactRequest = false;
    final l10n = await _open(tester, 'ar', notificationService: service);
    await tester.tap(find.text(l10n.settingsPermissionActivate));
    await tester.pumpAndSettle();
    expect(service.exactAccessRequests, 1);
    expect(find.byType(AlertDialog), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byKey(const ValueKey('settings-exact-alarm-access')),
        findsOneWidget);
  });

  testWidgets('declined notification prompt opens app settings on demand',
      (tester) async {
    final service = _Permissions(false, true)..grantNotificationRequest = false;
    final l10n = await _open(tester, 'en', notificationService: service);
    await tester.tap(find.byKey(const ValueKey('settings-notification-access')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsPermissionsNotificationsBody), findsOneWidget);
    expect(service.notificationSettingsOpens, 0);
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(l10n.settingsNotificationSettingsAction),
    ));
    await tester.pumpAndSettle();
    expect(service.notificationSettingsOpens, 1);
    expect(find.text(l10n.settingsPermissionsNotificationsBody), findsNothing);
  });

  testWidgets(
      'notification access requests once, then offers settings recovery',
      (tester) async {
    final service = _Permissions(false, true)..grantNotificationRequest = false;
    final l10n = await _open(tester, 'ar', notificationService: service);
    final action = find.byKey(const ValueKey('settings-notification-access'));
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(service.notificationPermissionRequests, 1);
    expect(find.text(l10n.settingsPermissionsNotificationsBody), findsOneWidget);
    await tester.tap(find.text(l10n.settingsPermissionLater));
    await tester.pumpAndSettle();
    expect(service.notificationSettingsOpens, 0);
    expect(find.text(l10n.settingsNotificationSettingsAction), findsOneWidget);

    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(service.notificationPermissionRequests, 1,
        reason: 'a declined permission must not be requested repeatedly');
    expect(service.notificationSettingsOpens, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-notification-access')),
        findsNothing,
        reason: 'status refresh reflects the change made in system settings');
  });
}
