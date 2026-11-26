import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/settings/app_settings_page.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EnabledNotifications extends NotificationService {
  @override
  Future<bool> areNotificationsEnabled() async => true;

  @override
  Future<bool> canScheduleExactAlarms() async => true;
}

void main() {
  testWidgets('settings exposes optional calculation controls', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationServiceProvider
              .overrideWithValue(_EnabledNotifications()),
        ],
        child: MaterialApp(
          locale: Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: ThemeData(extensions: [SalatDesignTokens.dark]),
          home: AppSettingsPage(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('إعدادات الصلاة'), findsOneWidget);
    expect(find.text('الموقع'), findsOneWidget);
    expect(find.text('اختيار المؤذن'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-offsets')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('settings-method-entry')),
        findsOneWidget);
    expect(find.text('حساب العصر'), findsOneWidget);
    expect(find.text('قاعدة خطوط العرض المرتفعة'), findsOneWidget);
    expect(find.text('التراخيص ومصدر المناطق الزمنية'), findsOneWidget);
  });
}
