import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_notification_scheduler.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/daily_prayer_details_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

class _CaptureLocationRepository extends LocationRepository {
  final _location = LocationData(
    latitude: 41.0082,
    longitude: 28.9784,
    city: 'إسطنبول',
    zoneId: 'Europe/Istanbul',
    countryCode: 'TR',
  );

  @override
  Future<LocationData?> loadCachedLocation() async => _location;

  @override
  Future<LocationData> resolveCurrentLocation({
    double? oldLat,
    double? oldLon,
    bool forceFresh = false,
    bool requestPermission = true,
  }) async =>
      _location;
}

class _CaptureNotificationScheduler implements PrayerNotificationScheduler {
  @override
  Future<bool> requestPermissions() async => false;

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {}
}

void main() {
  final outputDirectory = Platform.environment['SALAT_DETAILS_SCREENSHOT_DIR'];
  if (outputDirectory == null || outputDirectory.isEmpty) {
    test('Screenshot capture is opt-in through SALAT_DETAILS_SCREENSHOT_DIR',
        () {});
    return;
  }

  setUpAll(() async {
    timezone_data.initializeTimeZones();
    HijriCalendar.setLocal('ar');
    GoogleFonts.config.allowRuntimeFetching = false;
    final materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await materialIcons.load();
    await GoogleFonts.pendingFonts([
      GoogleFonts.tajawal(fontWeight: FontWeight.w300),
      GoogleFonts.tajawal(fontWeight: FontWeight.w400),
      GoogleFonts.tajawal(fontWeight: FontWeight.w500),
      GoogleFonts.tajawal(fontWeight: FontWeight.w600),
      GoogleFonts.tajawal(fontWeight: FontWeight.w700),
      GoogleFonts.robotoMono(fontWeight: FontWeight.w700),
    ]);
  });

  setUp(() {
    timezone.setLocalLocation(timezone.getLocation('Europe/Istanbul'));
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('captures deterministic Daily Prayer Details fixtures',
      (tester) async {
    const sizes = <Size>[
      Size(320, 568),
      Size(390, 844),
      Size(430, 932),
      Size(834, 1194),
      Size(1194, 834),
    ];
    final viewModel = PrayerViewModel(
      _CaptureLocationRepository(),
      _CaptureNotificationScheduler(),
      now: () => DateTime.utc(2026, 6, 1, 8),
    );
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var isDisposed = false;
    void disposeViewModel() {
      if (isDisposed) return;
      viewModel.dispose();
      isDisposed = true;
    }

    addTearDown(disposeViewModel);

    await _waitForPrayerData(tester, viewModel);
    final day = viewModel.dayResult!;
    await tester
        .runAsync(() => Directory(outputDirectory).create(recursive: true));

    for (final mode in const ['dark', 'light']) {
      for (final size in sizes) {
        final boundaryKey = GlobalKey();
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: _captureApp(viewModel, day, mode: mode),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$mode $size');
        final screenContext = tester.element(
          find.byType(DailyPrayerDetailsPage),
        );
        final actualPalette =
            Theme.of(screenContext).extension<SalatDesignTokens>()?.palette;
        expect(
          actualPalette?.background,
          mode == 'dark'
              ? SalatPalette.dark.background
              : SalatPalette.light.background,
        );

        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(boundaryKey),
        );
        final bytes = await tester.runAsync<Uint8List>(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          try {
            final data = await image.toByteData(format: ImageByteFormat.png);
            if (data == null) throw StateError('Flutter returned no PNG data.');
            return data.buffer.asUint8List(
              data.offsetInBytes,
              data.lengthInBytes,
            );
          } finally {
            image.dispose();
          }
        });
        expect(bytes, isNotNull);

        final width = size.width.toInt();
        final height = size.height.toInt();
        final file = File(
          '$outputDirectory${Platform.pathSeparator}daily_details_${mode}_${width}x$height.png',
        );
        final written = await tester.runAsync(
          () => file.writeAsBytes(bytes!, flush: true),
        );
        expect(written, isNotNull);
        expect(await tester.runAsync(file.length), greaterThan(8));
      }
    }

    await tester.pumpWidget(const SizedBox.shrink());
    disposeViewModel();
    await tester.pump(const Duration(milliseconds: 1));
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Widget _captureApp(
  PrayerViewModel viewModel,
  PrayerDayResult day, {
  required String mode,
}) {
  final isDark = mode == 'dark';
  final baseTheme = isDark ? ThemeData.dark() : ThemeData.light();
  final tokens = isDark ? SalatDesignTokens.dark : SalatDesignTokens.light;
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar', 'SA'),
    supportedLocales: const [Locale('ar', 'SA')],
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    theme: baseTheme.copyWith(
      extensions: <ThemeExtension<dynamic>>[tokens],
    ),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: DailyPrayerDetailsPage(
        viewModel: viewModel,
        initialDay: day,
      ),
    ),
  );
}

Future<void> _waitForPrayerData(
  WidgetTester tester,
  PrayerViewModel viewModel,
) async {
  await tester.pump(const Duration(milliseconds: 1));
  for (var attempt = 0;
      attempt < 20 && viewModel.dayResult == null;
      attempt++) {
    await tester.pump();
  }
  expect(viewModel.dayResult, isNotNull);
}
