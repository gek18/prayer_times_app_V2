import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/settings/app_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Permissions extends NotificationService {
  _Permissions(this.notifications, this.exact);
  final bool notifications;
  bool exact;
  int exactAccessRequests = 0;
  @override
  Future<bool> areNotificationsEnabled() async => notifications;
  @override
  Future<bool> canScheduleExactAlarms() async => exact;

  @override
  Future<bool> requestExactAlarmsPermission() async {
    exactAccessRequests++;
    exact = true;
    return true;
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
      notificationServiceProvider.overrideWithValue(
          notificationService ?? _Permissions(notifications, exact))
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
      expect(find.text(l10n.settingsVoiceMishary), findsOneWidget);
      for (final choice in [
        ('settings-asr', 1),
        ('settings-latitude', 2),
        ('settings-voice', 0)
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
      await tester.tap(find.byKey(const ValueKey('location-back')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(l10n.settingsSave));
      await tester.tap(find.text(l10n.settingsSave));
      await tester.pumpAndSettle();
      expect(find.text(l10n.settingsOffsetValidation), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      ScaffoldMessenger.of(tester.element(find.byType(AppSettingsPage)))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester
          .ensureVisible(find.byKey(const ValueKey('settings-offsets')));
      await tester.tap(find.byKey(const ValueKey('settings-offsets')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(first).controller!.text, '181');
      await tester.enterText(first, '-180');
      await tester.tap(find.byKey(const ValueKey('location-back')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(l10n.settingsSave));
      await tester.tap(find.text(l10n.settingsSave));
      await tester.pumpAndSettle();
      expect(find.text(l10n.settingsSaved), findsOneWidget);
      final saved = await PrayerCalculationSettingsRepository().load();
      expect(saved.asrSchool, AsrSchool.hanafi);
      expect(saved.latitudeRuleOverride, LatitudeRule.seventhOfNight);
      expect(saved.minuteOffsets[PrayerEvent.fajr], -180);
      expect((await SharedPreferences.getInstance()).getString(kPrayerVoiceKey),
          'yasir.mp3');
      expect(tester.takeException(), isNull);
    });

    for (final permissions in [(false, false), (false, true), (true, false)]) {
      testWidgets('$language permission dialog $permissions', (tester) async {
        final l10n = await _open(tester, language,
            notifications: permissions.$1, exact: permissions.$2);
        expect(find.text(l10n.settingsPermissionsTitle), findsOneWidget);
        final message = !permissions.$1 && !permissions.$2
            ? l10n.settingsPermissionsBothBody
            : !permissions.$1
                ? l10n.settingsPermissionsNotificationsBody
                : l10n.settingsPermissionsExactBody;
        expect(find.text(message), findsOneWidget);
        await tester.tap(find.text(l10n.settingsOkay));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      });
    }
  }

  testWidgets('exact alarm access opens only from the settings action',
      (tester) async {
    final service = _Permissions(true, false);
    final l10n = await _open(tester, 'en', notificationService: service);
    expect(service.exactAccessRequests, 0);
    await tester.tap(find.text(l10n.settingsOkay));
    await tester.pumpAndSettle();

    final action = find.byKey(const ValueKey('settings-exact-alarm-access'));
    await tester.ensureVisible(action);
    expect(action, findsOneWidget);
    await tester.tap(action);
    await tester.pumpAndSettle();

    expect(service.exactAccessRequests, 1);
    expect(find.byKey(const ValueKey('settings-exact-alarm-access')),
        findsNothing);
  });
}
