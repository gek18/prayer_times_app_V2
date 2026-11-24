import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_notification_scheduler.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/calculation_method_impact_review_page.dart';
import 'package:prayer_times_app/presentation/calculation_method_selection_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/location_flow_widgets.dart';
import 'package:prayer_times_app/presentation/widgets/prayer_time_comparison.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;

const _istanbul = LocationData(
  latitude: 41.0082,
  longitude: 28.9784,
  city: 'إسطنبول',
  region: 'Istanbul',
  zoneId: 'Europe/Istanbul',
  countryCode: 'TR',
  isManual: true,
);

const _london = LocationData(
  latitude: 51.5072,
  longitude: -0.1276,
  city: 'لندن',
  region: 'Greater London',
  zoneId: 'Europe/London',
  countryCode: 'GB',
  isManual: true,
);

const _protectedPreferences = PrayerCalculationPreferences(
  methodOverride: null,
  asrSchool: AsrSchool.hanafi,
  latitudeRuleOverride: LatitudeRule.twilightAngle,
  minuteOffsets: {
    PrayerEvent.fajr: 3,
    PrayerEvent.isha: -2,
  },
);

class _LocationRepository extends LocationRepository {
  LocationData applied = _istanbul;

  @override
  Future<LocationData?> loadCachedLocation() async => applied;

  @override
  Future<void> persistAppliedLocation(LocationData candidate) async {
    applied = candidate;
  }
}

class _Notifications implements PrayerNotificationScheduler {
  int schedules = 0;
  bool failScheduling = false;

  @override
  Future<bool> requestPermissions() async => false;

  @override
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates) async {
    schedules++;
    if (failScheduling) throw StateError('injected_notification_failure');
  }
}

class _Clock {
  DateTime value = DateTime.utc(2026, 1, 1, 12);
}

class _Harness {
  _Harness({
    required this.viewModel,
    required this.locationRepository,
    required this.notifications,
    required this.settingsRepository,
    required this.clock,
  });

  final PrayerViewModel viewModel;
  final _LocationRepository locationRepository;
  final _Notifications notifications;
  final PrayerCalculationSettingsRepository settingsRepository;
  final _Clock clock;
  CalculationMethodFlowResult? result;
}

Future<_Harness> _createHarness({
  PrayerCalculationPreferences preferences = _protectedPreferences,
  Future<void> Function(PrayerCalculationPreferences)? saveSettings,
}) async {
  SharedPreferences.setMockInitialValues({});
  final settingsRepository = PrayerCalculationSettingsRepository();
  await settingsRepository.save(preferences);
  final notifications = _Notifications();
  final locationRepository = _LocationRepository();
  final clock = _Clock();
  final save = saveSettings ?? settingsRepository.saveVerified;
  final viewModel = PrayerViewModel(
    locationRepository,
    notifications,
    now: () => clock.value,
    loadSettings: settingsRepository.load,
    saveSettings: save,
  );
  return _Harness(
    viewModel: viewModel,
    locationRepository: locationRepository,
    notifications: notifications,
    settingsRepository: settingsRepository,
    clock: clock,
  );
}

Future<void> _pumpApp(
  WidgetTester tester,
  _Harness harness,
  Widget home, {
  Locale locale = const Locale('ar'),
  String mode = 'dark',
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey<String>('method-capture-root'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme:
            (mode == 'light' ? ThemeData.light() : ThemeData.dark()).copyWith(
          extensions: <ThemeExtension<dynamic>>[
            mode == 'light' ? SalatDesignTokens.light : SalatDesignTokens.dark,
          ],
        ),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: home,
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 20 && harness.viewModel.dayResult == null; i++) {
    await tester.pump(const Duration(milliseconds: 25));
  }
  expect(harness.viewModel.dayResult, isNotNull);
  await tester.pump(const Duration(milliseconds: 25));
}

Future<void> _dispose(WidgetTester tester, _Harness harness) async {
  await tester.pumpWidget(const SizedBox.shrink());
  harness.viewModel.dispose();
  await tester.pump(const Duration(milliseconds: 1));
}

class _FlowHost extends StatelessWidget {
  const _FlowHost({required this.harness});

  final _Harness harness;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: TextButton(
            key: const ValueKey<String>('open-method-selection'),
            onPressed: () async {
              harness.result =
                  await Navigator.of(context).push<CalculationMethodFlowResult>(
                MaterialPageRoute<CalculationMethodFlowResult>(
                  builder: (_) => CalculationMethodSelectionPage(
                    viewModel: harness.viewModel,
                  ),
                ),
              );
            },
            child: const Text('Open method selection'),
          ),
        ),
      );
}

Future<void> _openSelection(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('open-method-selection')));
  await tester.pumpAndSettle();
  expect(find.byType(CalculationMethodSelectionPage), findsOneWidget);
}

Future<void> _selectMethod(
  WidgetTester tester,
  PrayerMethod? method,
) async {
  final key = ValueKey<String>(
    'method-option-${method?.name ?? 'automatic'}',
  );
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pump();
}

Future<void> _continueToReview(WidgetTester tester) async {
  final button = find.byKey(const ValueKey<String>('method-continue-review'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
  expect(find.byType(CalculationMethodImpactReviewPage), findsOneWidget);
}

void main() {
  final screenshotDirectory =
      Platform.environment['SALAT_METHOD_SCREENSHOT_DIR'];

  setUpAll(() async {
    timezone_data.initializeTimeZones();
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('draft, review back, and cancellation leave applied data alone',
      (tester) async {
    final harness = await _createHarness();
    await _pumpApp(tester, harness, _FlowHost(harness: harness));
    final activeDay = harness.viewModel.dayResult;
    final schedules = harness.notifications.schedules;

    await _openSelection(tester);
    await _selectMethod(tester, PrayerMethod.muslimWorldLeague);
    expect(
      (await harness.settingsRepository.load()).methodOverride,
      isNull,
    );
    expect(identical(harness.viewModel.dayResult, activeDay), isTrue);
    expect(harness.notifications.schedules, schedules);

    await _continueToReview(tester);
    final review = tester.widget<CalculationMethodImpactReviewPage>(
      find.byType(CalculationMethodImpactReviewPage),
    );
    expect(review.preview.currentDay.profile.method, PrayerMethod.turkey);
    expect(review.preview.proposedDay.profile.method,
        PrayerMethod.muslimWorldLeague);
    expect(review.preview.currentPreferences.asrSchool, AsrSchool.hanafi);
    expect(review.preview.proposedPreferences.asrSchool, AsrSchool.hanafi);
    expect(review.preview.currentPreferences.minuteOffsets,
        _protectedPreferences.minuteOffsets);
    expect(review.preview.proposedPreferences.minuteOffsets,
        _protectedPreferences.minuteOffsets);
    expect(review.preview.comparisonDate, DateTime.utc(2026, 1, 1));
    expect(identical(harness.viewModel.dayResult, activeDay), isTrue);
    expect(harness.notifications.schedules, schedules);

    await tester.tap(find.byKey(const ValueKey<String>('location-back')));
    await tester.pumpAndSettle();
    expect(find.byType(CalculationMethodSelectionPage), findsOneWidget);
    final selected = find.descendant(
      of: find.byKey(const ValueKey<String>('method-option-muslimWorldLeague')),
      matching: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.selected == true,
      ),
    );
    expect(selected, findsOneWidget);

    await tester
        .tap(find.byKey(const ValueKey<String>('method-selection-cancel')));
    await tester.pumpAndSettle();
    expect(harness.result, isNull);
    expect((await harness.settingsRepository.load()).methodOverride, isNull);
    expect(identical(harness.viewModel.dayResult, activeDay), isTrue);
    expect(harness.notifications.schedules, schedules);
    await _dispose(tester, harness);
  });

  testWidgets('all supported choices and the review render in English LTR',
      (tester) async {
    final harness = await _createHarness();
    await _pumpApp(
      tester,
      harness,
      _FlowHost(harness: harness),
      locale: const Locale('en'),
    );
    await _openSelection(tester);
    expect(
      Directionality.of(
          tester.element(find.byType(CalculationMethodSelectionPage))),
      TextDirection.ltr,
    );
    for (final method in PrayerMethod.values) {
      expect(
        find.byKey(ValueKey<String>('method-option-${method.name}')),
        findsOneWidget,
      );
    }
    await _selectMethod(tester, PrayerMethod.egyptian);
    await _continueToReview(tester);
    expect(
      Directionality.of(
          tester.element(find.byType(CalculationMethodImpactReviewPage))),
      TextDirection.ltr,
    );
    expect(tester.takeException(), isNull);
    await _dispose(tester, harness);
  });

  testWidgets(
      'confirm applies the reviewed method and preserves other settings',
      (tester) async {
    final harness = await _createHarness();
    await _pumpApp(tester, harness, _FlowHost(harness: harness));
    harness.notifications.failScheduling = true;
    final initialDay = harness.viewModel.dayResult;

    await _openSelection(tester);
    await _selectMethod(tester, PrayerMethod.egyptian);
    await _continueToReview(tester);
    final review = tester.widget<CalculationMethodImpactReviewPage>(
      find.byType(CalculationMethodImpactReviewPage),
    );
    expect(review.preview.proposedDay.profile.method, PrayerMethod.egyptian);
    expect(review.preview.currentDay.profile.method, PrayerMethod.turkey);
    expect(
        review.preview.proposedDay.times.keys, containsAll(PrayerEvent.values));
    final comparison = tester.widget<PrayerTimeComparison>(
      find.byKey(const ValueKey<String>('method-prayer-comparison')),
    );
    expect(comparison.data.rows, hasLength(PrayerEvent.values.length));
    expect(comparison.data.rows.where((row) => row.isSunrise), hasLength(1));
    expect(
      comparison.data.rows.any((row) => row.currentTime != row.proposedTime),
      isTrue,
    );
    expect(identical(harness.viewModel.dayResult, initialDay), isTrue);

    await tester.ensureVisible(
        find.byKey(const ValueKey<String>('method-confirm-apply')));
    await tester
        .tap(find.byKey(const ValueKey<String>('method-confirm-apply')));
    await tester.pumpAndSettle();

    final persisted = await harness.settingsRepository.load();
    expect(persisted.methodOverride, PrayerMethod.egyptian);
    expect(persisted.asrSchool, _protectedPreferences.asrSchool);
    expect(persisted.latitudeRuleOverride,
        _protectedPreferences.latitudeRuleOverride);
    expect(persisted.minuteOffsets, _protectedPreferences.minuteOffsets);
    expect(harness.viewModel.dayResult?.profile.method, PrayerMethod.egyptian);
    expect(harness.viewModel.dayResult?.profile.asrSchool, AsrSchool.hanafi);
    expect(
        harness.viewModel.dayResult?.coordinates.latitude, _istanbul.latitude);
    expect(harness.viewModel.dayResult?.zoneId, _istanbul.zoneId);
    expect(harness.result?.methodOverride, PrayerMethod.egyptian);
    expect(harness.result?.notificationWarning, isTrue);
    expect(harness.viewModel.notificationSyncPending, isTrue);
    expect(harness.notifications.schedules, greaterThan(0));
    await _dispose(tester, harness);
  });

  testWidgets('automatic to same effective manual method remains confirmable',
      (tester) async {
    final harness = await _createHarness();
    await _pumpApp(tester, harness, _FlowHost(harness: harness));
    final before = harness.viewModel.dayResult;
    final schedules = harness.notifications.schedules;

    await _openSelection(tester);
    await _selectMethod(tester, PrayerMethod.turkey);
    await _continueToReview(tester);
    final review = tester.widget<CalculationMethodImpactReviewPage>(
      find.byType(CalculationMethodImpactReviewPage),
    );
    expect(review.preview.currentIsAutomatic, isTrue);
    expect(review.preview.proposedIsAutomatic, isFalse);
    expect(review.preview.timesUnchanged, isTrue);
    expect(
        find.text(AppLocalizations.of(
          tester.element(find.byType(CalculationMethodImpactReviewPage)),
        ).methodReviewTimesUnchanged),
        findsOneWidget);
    expect(
      tester
          .widget<LocationFlowAction>(
            find.byKey(const ValueKey<String>('method-confirm-apply')),
          )
          .onPressed,
      isNotNull,
    );

    await tester.ensureVisible(
        find.byKey(const ValueKey<String>('method-confirm-apply')));
    await tester
        .tap(find.byKey(const ValueKey<String>('method-confirm-apply')));
    await tester.pumpAndSettle();
    expect(harness.result?.methodOverride, PrayerMethod.turkey);
    expect((await harness.settingsRepository.load()).methodOverride,
        PrayerMethod.turkey);
    expect(harness.viewModel.dayResult?.profile.method, PrayerMethod.turkey);
    expect(harness.viewModel.dayResult?.profile.isAutomaticMethod, isFalse);
    expect(harness.notifications.schedules, greaterThan(schedules));
    expect(harness.viewModel.dayResult, isNot(same(before)));
    await _dispose(tester, harness);
  });

  testWidgets('duplicate confirmation is ignored while persistence is pending',
      (tester) async {
    final gate = Completer<void>();
    var saveCalls = 0;
    final harness = await _createHarness(saveSettings: (_) async {
      saveCalls++;
      await gate.future;
    });
    await _pumpApp(tester, harness, _FlowHost(harness: harness));
    await _openSelection(tester);
    await _selectMethod(tester, PrayerMethod.muslimWorldLeague);
    await _continueToReview(tester);
    final confirm = find.byKey(const ValueKey<String>('method-confirm-apply'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    for (var i = 0; i < 20 && saveCalls == 0; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pump();
    expect(saveCalls, 1);
    expect(tester.widget<LocationFlowAction>(confirm).onPressed, isNull);
    await tester.tap(confirm, warnIfMissed: false);
    await tester.pump();
    expect(saveCalls, 1);

    gate.complete();
    await tester.pumpAndSettle();
    expect(harness.result?.methodOverride, PrayerMethod.muslimWorldLeague);
    await _dispose(tester, harness);
  });

  for (final failureCode in [
    'write_not_verified',
    'verification_indeterminate',
  ]) {
    testWidgets('persistence $failureCode never publishes success',
        (tester) async {
      final harness = await _createHarness(
        saveSettings: (_) async =>
            throw CalculationSettingsPersistenceFailure(failureCode),
      );
      await _pumpApp(tester, harness, _FlowHost(harness: harness));
      final initialDay = harness.viewModel.dayResult;
      final schedules = harness.notifications.schedules;
      await _openSelection(tester);
      await _selectMethod(tester, PrayerMethod.egyptian);
      await _continueToReview(tester);
      await tester.ensureVisible(
          find.byKey(const ValueKey<String>('method-confirm-apply')));
      await tester
          .tap(find.byKey(const ValueKey<String>('method-confirm-apply')));
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(CalculationMethodImpactReviewPage)),
      );
      expect(
        find.text(failureCode == 'write_not_verified'
            ? l10n.methodReviewApplyRejected
            : l10n.methodReviewPersistenceIndeterminate),
        findsOneWidget,
      );
      expect(harness.result, isNull);
      expect(identical(harness.viewModel.dayResult, initialDay), isTrue);
      expect(harness.notifications.schedules, schedules);
      expect((await harness.settingsRepository.load()).methodOverride, isNull);
      await _dispose(tester, harness);
    });
  }

  testWidgets('date rollover invalidates preview and requires another review',
      (tester) async {
    var saves = 0;
    final harness = await _createHarness(saveSettings: (_) async {
      saves++;
    });
    await _pumpApp(tester, harness, const SizedBox.shrink());
    final preview = await harness.viewModel
        .prepareCalculationMethodImpact(PrayerMethod.egyptian);
    harness.clock.value = DateTime.utc(2026, 1, 2, 12);

    final result =
        await harness.viewModel.applyCalculationMethodImpact(preview);
    expect(result.status, CalculationMethodApplyStatus.reviewRequired);
    expect(result.updatedPreview?.comparisonDate, DateTime.utc(2026, 1, 2));
    expect(saves, 0);
    expect((await harness.settingsRepository.load()).methodOverride, isNull);
    expect(harness.viewModel.dayResult?.profile.method, PrayerMethod.turkey);
    await _dispose(tester, harness);
  });

  testWidgets('location and Asr changes invalidate the reviewed context',
      (tester) async {
    var methodSaves = 0;
    final harness = await _createHarness(saveSettings: (_) async {
      methodSaves++;
    });
    await _pumpApp(tester, harness, const SizedBox.shrink());

    final locationPreview = await harness.viewModel
        .prepareCalculationMethodImpact(PrayerMethod.egyptian);
    final locationResult =
        await harness.viewModel.applyLocationCandidate(_london);
    expect(locationResult, LocationApplicationResult.applied);
    final staleLocation =
        await harness.viewModel.applyCalculationMethodImpact(locationPreview);
    expect(staleLocation.status, CalculationMethodApplyStatus.reviewRequired);
    expect(staleLocation.updatedPreview?.currentDay.zoneId, 'Europe/London');
    expect(methodSaves, 0);

    final asrPreview = await harness.viewModel
        .prepareCalculationMethodImpact(PrayerMethod.egyptian);
    final current = await harness.settingsRepository.load();
    await harness.settingsRepository.save(PrayerCalculationPreferences(
      methodOverride: current.methodOverride,
      asrSchool: AsrSchool.standard,
      latitudeRuleOverride: current.latitudeRuleOverride,
      minuteOffsets: current.minuteOffsets,
    ));
    await harness.viewModel.refreshNotifications();
    final schedules = harness.notifications.schedules;
    final staleAsr =
        await harness.viewModel.applyCalculationMethodImpact(asrPreview);
    expect(staleAsr.status, CalculationMethodApplyStatus.reviewRequired);
    expect(staleAsr.updatedPreview?.currentPreferences.asrSchool,
        AsrSchool.standard);
    expect(methodSaves, 0);
    expect(harness.notifications.schedules, schedules);
    await _dispose(tester, harness);
  });

  testWidgets('method comparison fits supported phones and tablets',
      (tester) async {
    final harness = await _createHarness();
    final preview = await _prepareEgyptianReview(tester, harness);
    const sizes = <Size>[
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
    for (final size in sizes) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await _pumpApp(
        tester,
        harness,
        CalculationMethodImpactReviewPage(
          viewModel: harness.viewModel,
          preview: preview,
        ),
      );
      expect(tester.takeException(), isNull, reason: '$size');
      expect(find.byKey(const ValueKey<String>('method-prayer-comparison')),
          findsOneWidget);
    }
    tester.view.physicalSize = const Size(320, 568);
    await _pumpApp(
      tester,
      harness,
      CalculationMethodImpactReviewPage(
        viewModel: harness.viewModel,
        preview: preview,
      ),
      textScale: 2,
    );
    expect(tester.takeException(), isNull, reason: '320x568 at 200% text');
    await _dispose(tester, harness);
  });

  if (screenshotDirectory == null || screenshotDirectory.isEmpty) {
    test('Flutter method screenshots are opt-in through environment', () {});
  } else {
    testWidgets('captures calculation method screens and failure states',
        (tester) async {
      final materialIcons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await materialIcons.load();
      final output = Directory(screenshotDirectory);
      if (!output.existsSync()) output.createSync(recursive: true);

      final selectionHarness = await _createHarness();
      await _pumpApp(
        tester,
        selectionHarness,
        CalculationMethodSelectionPage(viewModel: selectionHarness.viewModel),
        mode: 'dark',
      );
      await _capture(tester, output,
          name: 'method_selection_automatic_390x844_dark.png',
          size: const Size(390, 844));
      await _selectMethod(tester, PrayerMethod.muslimWorldLeague);
      await _capture(tester, output,
          name: 'method_selection_manual_draft_390x844_dark.png',
          size: const Size(390, 844));
      await _dispose(tester, selectionHarness);

      final lightHarness = await _createHarness();
      await _pumpApp(
        tester,
        lightHarness,
        CalculationMethodSelectionPage(viewModel: lightHarness.viewModel),
        mode: 'light',
      );
      await _capture(tester, output,
          name: 'method_selection_automatic_390x844_light.png',
          size: const Size(390, 844),
          mode: 'light');
      tester.view.physicalSize = const Size(320, 568);
      await _pumpApp(
        tester,
        lightHarness,
        CalculationMethodSelectionPage(viewModel: lightHarness.viewModel),
        mode: 'light',
        textScale: 2,
      );
      await _selectMethod(tester, PrayerMethod.karachi);
      await _capture(tester, output,
          name: 'method_selection_manual_320x568_200pct.png',
          size: const Size(320, 568),
          mode: 'light');
      await _dispose(tester, lightHarness);

      for (final entry in <(Size, String)>[
        (const Size(430, 932), 'method_review_phone_430x932.png'),
        (const Size(834, 1194), 'method_review_tablet_834x1194.png'),
        (const Size(1194, 834), 'method_review_tablet_1194x834.png'),
      ]) {
        final harness = await _createHarness();
        final preview = await _prepareEgyptianReview(tester, harness);
        await _pumpApp(
          tester,
          harness,
          CalculationMethodImpactReviewPage(
            viewModel: harness.viewModel,
            preview: preview,
          ),
        );
        await _capture(tester, output, name: entry.$2, size: entry.$1);
        await _dispose(tester, harness);
      }

      final unchangedHarness = await _createHarness();
      await _pumpApp(tester, unchangedHarness, const SizedBox.shrink());
      final unchanged = await unchangedHarness.viewModel
          .prepareCalculationMethodImpact(PrayerMethod.turkey);
      await _pumpApp(
        tester,
        unchangedHarness,
        CalculationMethodImpactReviewPage(
          viewModel: unchangedHarness.viewModel,
          preview: unchanged,
        ),
      );
      expect(unchanged.timesUnchanged, isTrue);
      await _capture(tester, output,
          name: 'method_review_same_times_mode_change_390x844.png',
          size: const Size(390, 844));
      await _dispose(tester, unchangedHarness);

      final staleHarness = await _createHarness();
      await _pumpApp(tester, staleHarness, const SizedBox.shrink());
      final stalePreview = await staleHarness.viewModel
          .prepareCalculationMethodImpact(PrayerMethod.egyptian);
      await _pumpApp(
        tester,
        staleHarness,
        CalculationMethodImpactReviewPage(
          viewModel: staleHarness.viewModel,
          preview: stalePreview,
        ),
      );
      await staleHarness.viewModel.refreshNotifications();
      await tester.pumpAndSettle();
      await tester.ensureVisible(
          find.byKey(const ValueKey<String>('method-confirm-apply')));
      await tester
          .tap(find.byKey(const ValueKey<String>('method-confirm-apply')));
      await tester.pumpAndSettle();
      await _capture(tester, output,
          name: 'method_review_stale_refreshed_390x844.png',
          size: const Size(390, 844));
      await _dispose(tester, staleHarness);

      final failedHarness = await _createHarness(
        saveSettings: (_) async =>
            throw const CalculationSettingsPersistenceFailure(
          'write_not_verified',
        ),
      );
      final failedPreview = await _prepareEgyptianReview(tester, failedHarness);
      await _pumpApp(
        tester,
        failedHarness,
        CalculationMethodImpactReviewPage(
          viewModel: failedHarness.viewModel,
          preview: failedPreview,
        ),
      );
      await tester.ensureVisible(
          find.byKey(const ValueKey<String>('method-confirm-apply')));
      await tester
          .tap(find.byKey(const ValueKey<String>('method-confirm-apply')));
      await tester.pumpAndSettle();
      await _capture(tester, output,
          name: 'method_review_write_rejected_390x844.png',
          size: const Size(390, 844));
      await _dispose(tester, failedHarness);
    });
  }
}

Future<CalculationMethodImpactPreview> _prepareEgyptianReview(
  WidgetTester tester,
  _Harness harness,
) async {
  await _pumpApp(tester, harness, const SizedBox.shrink());
  return harness.viewModel
      .prepareCalculationMethodImpact(PrayerMethod.egyptian);
}

Future<void> _capture(
  WidgetTester tester,
  Directory output, {
  required String name,
  required Size size,
  String mode = 'dark',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  await tester.pump(const Duration(milliseconds: 1));
  expect(tester.takeException(), isNull, reason: name);
  final context = tester.element(find.byType(Scaffold).first);
  final palette = Theme.of(context).extension<SalatDesignTokens>()?.palette;
  expect(
    palette?.background,
    mode == 'light'
        ? SalatPalette.light.background
        : SalatPalette.dark.background,
  );
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey<String>('method-capture-root')),
  );
  final bytes = await tester.runAsync<Uint8List>(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final data = await image.toByteData(format: ImageByteFormat.png);
      if (data == null) throw StateError('No screenshot bytes returned.');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  });
  expect(bytes, isNotNull);
  final file = File('${output.path}${Platform.pathSeparator}$name');
  await tester.runAsync(() => file.writeAsBytes(bytes!, flush: true));
  expect(await tester.runAsync(file.length), greaterThan(8));
}
