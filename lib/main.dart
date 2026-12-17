import 'dart:io' show Platform;
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'data/audio/adhan_preview.dart';
import 'native/adhan_preview_channel.dart';

import 'package:timezone/timezone.dart' as tz;

import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:prayer_times_app/data/services/local_timezone.dart';
import 'package:prayer_times_app/data/services/prayer_background_work.dart';
import 'package:prayer_times_app/data/services/timezone_boundary_license.dart';
import 'package:prayer_times_app/data/services/bundled_asset_licenses.dart';
import 'package:prayer_times_app/core/theme/salat_theme.dart';
import 'package:prayer_times_app/core/theme/appearance_controller.dart';
import 'package:prayer_times_app/core/theme/appearance_preference.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  registerTimezoneBoundaryLicense();
  registerBundledAssetLicenses();

  HijriCalendar.setLocal('ar');

  try {
    await LocalTimezone.refresh();

    developer.log('✅ Timezone set to: ${tz.local.name}');
  } catch (e) {
    developer.log('⚠️ Timezone error: $e');

    try {
      LocalTimezone.useFallbackIfNeeded();
      developer.log('⚠️ Device timezone unavailable; using UTC for device UI');
    } catch (fallbackError) {
      developer.log('❌ Critical timezone error: $fallbackError');
    }
  }

  final now = tz.TZDateTime.now(tz.local);
  developer.log('⏰ Current local time: $now');

  if (Platform.isAndroid) {
    try {
      await PrayerBackgroundWorkRegistrar().registerAndroid();
    } catch (error) {
      developer.log('Prayer background work registration failed: '
          '${error.runtimeType}');
    }
  }

  final appearance = await AppearanceController.load(
    SharedPreferencesAppearanceStore(),
  );
  // The existing ProviderScope owns and disposes the restored controller.
  // Keep this widget stable across ScreenUtil rebuilds.
  final app = ProviderScope(
    overrides: [
      appearanceControllerProvider.overrideWith((ref) => appearance),
      adhanPreviewProvider.overrideWithValue(const AdhanPreviewChannel()),
    ],
    child: const PrayerApp(),
  );
  runApp(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) => app,
    ),
  );
}

class PrayerApp extends ConsumerWidget {
  const PrayerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preference = ref.watch(
      appearanceControllerProvider
          .select((controller) => controller.preference),
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'أوقات الصلاة',
      locale: const Locale('ar', 'SA'),
      supportedLocales: const [Locale('ar', 'SA')],
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: SalatTheme.light(),
      darkTheme: SalatTheme.dark(),
      themeMode: switch (preference) {
        AppearancePreference.dark => ThemeMode.dark,
        AppearancePreference.light => ThemeMode.light,
        AppearancePreference.system => ThemeMode.system,
      },
      home: const HomePage(),
    );
  }
}
