import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import 'prayer_state_coordination_test.dart'
    show BarrierNotifications, HeldLocation, london;
import 'prayer_viewmodel_refresh_test.dart' show FakeLocationRepository;

Future<void> _flush(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump();
  }
}

void main() {
  setUp(() {
    tzdata.initializeTimeZones();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_timezone'),
            (_) async => 'Europe/Istanbul');
  });

  for (final next in ['resume-rollover', 'location', 'method']) {
    testWidgets('held Settings save serializes $next with latest context',
        (tester) async {
      final notifications = BarrierNotifications();
      final locations = HeldLocation();
      // This test holds Settings persistence, not location persistence.
      locations.release.complete();
      var now = DateTime.utc(2026, 6, 1, 20, 59);
      final vm = PrayerViewModel(locations, notifications, now: () => now);
      await _flush(tester);
      final preview =
          await vm.prepareCalculationMethodImpact(PrayerMethod.egyptian);
      final entered = Completer<void>();
      final release = Completer<void>();
      final saving = vm.runSettingsUpdate(() async {
        entered.complete();
        await release.future;
        await PrayerCalculationSettingsRepository().save(
            const PrayerCalculationPreferences(asrSchool: AsrSchool.hanafi));
      });
      await _flush(tester);
      expect(entered.isCompleted, isTrue);
      final schedules = notifications.scheduledCoordinates.length;
      var completed = false;
      Future<Object?> pending;
      if (next == 'resume-rollover') {
        now = DateTime.utc(2026, 6, 1, 21, 1);
        for (var i = 0; i < 5; i++) {
          vm.didChangeAppLifecycleState(AppLifecycleState.resumed);
        }
        await tester.pump(const Duration(seconds: 1));
        pending = vm.refreshNotifications();
      } else if (next == 'location') {
        pending = vm.applyLocationCandidate(london);
      } else {
        pending = vm.applyCalculationMethodImpact(preview);
      }
      final observed = pending.then((value) {
        completed = true;
        return value;
      });
      await _flush(tester);
      expect(completed, isFalse);
      expect(notifications.scheduledCoordinates.length, schedules);
      expect(locations.entered.isCompleted, isFalse);
      release.complete();
      await saving;
      final result = await observed;
      await _flush(tester);
      expect(vm.dayResult!.profile.asrSchool, AsrSchool.hanafi);
      if (next == 'resume-rollover') {
        expect(vm.dayResult!.date, DateTime.utc(2026, 6, 2));
        // Settings, the coalesced resume request, and the explicit date refresh
        // retain their distinct queue keys. Repeated resume events coalesce.
        expect(notifications.scheduledCoordinates.length, schedules + 3);
      } else if (next == 'location') {
        expect(vm.dayResult!.zoneId, london.zoneId);
        expect(
            notifications.scheduledCoordinates.last.latitude, london.latitude);
      } else {
        final application = result as CalculationMethodApplyResult;
        expect(application.status, CalculationMethodApplyStatus.reviewRequired);
        expect(application.updatedPreview!.proposedDay.profile.asrSchool,
            AsrSchool.hanafi);
        final confirmed =
            await vm.applyCalculationMethodImpact(application.updatedPreview!);
        expect(confirmed.status, CalculationMethodApplyStatus.applied);
        expect(vm.dayResult!.profile.method, PrayerMethod.egyptian);
        expect(vm.dayResult!.profile.asrSchool, AsrSchool.hanafi);
      }
      expect(notifications.maximum, 1);
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    });
  }

  for (final first in ['location', 'method']) {
    testWidgets(
        'Settings save queued after $first reads latest applied context',
        (tester) async {
      final locations = HeldLocation();
      final notifications = BarrierNotifications();
      final releaseMethod = Completer<void>();
      var methodEntered = false;
      final repository = PrayerCalculationSettingsRepository();
      final vm = PrayerViewModel(locations, notifications,
          now: () => DateTime.utc(2026, 6, 1, 12),
          saveSettings: (value) async {
            methodEntered = true;
            await releaseMethod.future;
            await repository.save(value);
          });
      await _flush(tester);
      final preview =
          await vm.prepareCalculationMethodImpact(PrayerMethod.egyptian);
      final Future<Object?> apply = first == 'location'
          ? vm.applyLocationCandidate(london)
          : vm.applyCalculationMethodImpact(preview);
      await _flush(tester);
      expect(
          first == 'location' ? locations.entered.isCompleted : methodEntered,
          isTrue);
      var wrote = false;
      final save = vm.runSettingsUpdate(() async {
        wrote = true;
        final current = await repository.load();
        await repository.save(PrayerCalculationPreferences(
            methodOverride: current.methodOverride,
            asrSchool: AsrSchool.hanafi));
      });
      await _flush(tester);
      expect(wrote, isFalse);
      locations.release.complete();
      releaseMethod.complete();
      await apply;
      await save;
      expect(vm.dayResult!.profile.asrSchool, AsrSchool.hanafi);
      expect(vm.dayResult!.zoneId,
          first == 'location' ? london.zoneId : 'Europe/Istanbul');
      expect(
          vm.dayResult!.profile.method,
          first == 'location'
              ? PrayerMethod.muslimWorldLeague
              : PrayerMethod.egyptian);
      expect(notifications.maximum, 1);
      expect(notifications.scheduledCoordinates.last.latitude,
          vm.dayResult!.coordinates.latitude);
      vm.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    });
  }

  testWidgets(
      'Settings persistence exception releases boundary and drains refresh',
      (tester) async {
    final notifications = BarrierNotifications();
    final vm = PrayerViewModel(FakeLocationRepository(), notifications,
        now: () => DateTime.utc(2026, 6, 1, 12));
    await _flush(tester);
    final release = Completer<void>();
    final failed = vm.runSettingsUpdate(() async {
      await release.future;
      throw StateError('controlled Settings persistence failure');
    });
    final assertion = expectLater(failed, throwsStateError);
    var refreshed = false;
    final refresh = vm.refreshNotifications().then((_) => refreshed = true);
    await _flush(tester);
    expect(refreshed, isFalse);
    release.complete();
    await assertion;
    await refresh;
    await vm.runSettingsUpdate(() => PrayerCalculationSettingsRepository()
        .save(const PrayerCalculationPreferences(asrSchool: AsrSchool.hanafi)));
    expect(vm.dayResult!.profile.asrSchool, AsrSchool.hanafi);
    expect(refreshed, isTrue);
    expect(notifications.maximum, 1);
    vm.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  });
}
