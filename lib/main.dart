import 'dart:async';
import 'dart:io' show Platform;
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:timezone/timezone.dart' as tz;

import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'package:prayer_times_app/data/services/local_timezone.dart';
import 'package:prayer_times_app/data/services/prayer_background_work.dart';
import 'package:prayer_times_app/data/services/timezone_boundary_license.dart';
import 'package:prayer_times_app/presentation/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  registerTimezoneBoundaryLicense();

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

  runApp(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) => const ProviderScope(child: PrayerApp()),
    ),
  );
  unawaited(_initializeMobileAds());
}

Future<void> _initializeMobileAds() async {
  try {
    await MobileAds.instance.initialize().timeout(const Duration(seconds: 8));
    developer.log('✅ MobileAds initialized');
  } on TimeoutException {
    developer.log('⚠️ MobileAds initialization timed out; UI is available');
  } catch (error) {
    developer.log('⚠️ MobileAds init error: $error');
  }
}

class PrayerApp extends StatelessWidget {
  const PrayerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final tajawalTheme = GoogleFonts.tajawalTextTheme(
      Theme.of(context).textTheme,
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'أوقات الصلاة',
      locale: const Locale('ar', 'SA'),
      supportedLocales: const [Locale('ar', 'SA')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.transparent,
        primaryColor: Colors.tealAccent,
        textTheme: tajawalTheme.copyWith(
          bodyLarge: const TextStyle(color: Color.fromARGB(222, 255, 255, 255)),
          titleLarge: tajawalTheme.titleLarge?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}
