import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_notification_reconciler.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

class FakeGateway implements PrayerNotificationGateway {
  final pending = <int>{};
  final calls = <String>[];
  int? failingId;
  Completer<void>? scheduleGate;

  @override
  Future<Set<int>> pendingIds() async => {...pending};

  @override
  Future<void> schedule(PrayerNotification notification) async {
    calls.add('schedule:${notification.id}');
    if (scheduleGate case final gate?) await gate.future;
    if (notification.id == failingId) {
      throw PlatformException(code: 'schedule_failed');
    }
    pending.add(notification.id);
  }

  @override
  Future<void> cancel(int id) async {
    calls.add('cancel:$id');
    pending.remove(id);
  }
}

PrayerNotification notification(int id) => PrayerNotification(
      id: id,
      when: DateTime(2026, 1, 1),
      zoneId: 'Europe/Istanbul',
      title: 'prayer',
      body: 'body',
      soundFileName: 'mishary.mp3',
      isReminder: false,
    );

void main() {
  tzdata.initializeTimeZones();
  const firstId = 0x40000001;
  const secondId = 0x40000002;

  test('installs replacements before removing old and legacy requests',
      () async {
    final gateway = FakeGateway()..pending.addAll({0, firstId, 77});
    final reconciler = PrayerNotificationReconciler(gateway);

    await reconciler.reconcile([notification(secondId)]);

    expect(gateway.calls.first, 'schedule:$secondId');
    expect(gateway.pending, {secondId, 77});
    expect(gateway.calls, contains('cancel:0'));
    expect(gateway.calls, contains('cancel:$firstId'));
    expect(gateway.calls, isNot(contains('cancel:77')));
  });

  test('new location and method replace stale requests across partial days',
      () async {
    final gateway = FakeGateway();
    final reconciler = PrayerNotificationReconciler(gateway, capacity: 100);
    final old = PrayerSchedule.upcoming(
      coordinates: const PrayerCoordinates(67.8558, 20.2253),
      now: DateTime.utc(2025, 5, 20),
      zoneId: 'Europe/Stockholm',
      voice: 'mishary.mp3',
      preFajrReminder: false,
    );
    final changed = PrayerSchedule.upcoming(
      coordinates: const PrayerCoordinates(69.6492, 18.9553),
      now: DateTime.utc(2025, 5, 20),
      zoneId: 'Europe/Oslo',
      voice: 'mishary.mp3',
      preFajrReminder: false,
      preferences: const PrayerCalculationPreferences(
          methodOverride: PrayerMethod.turkey),
    );
    await reconciler.reconcile(old);
    await reconciler.reconcile(changed);
    expect(gateway.pending, changed.map((item) => item.id).toSet());
    expect(gateway.pending.intersection(old.map((item) => item.id).toSet()),
        isEmpty);
  });

  test('partial failure rolls back new requests and preserves old requests',
      () async {
    final gateway = FakeGateway()
      ..pending.add(firstId)
      ..failingId = secondId;
    final reconciler = PrayerNotificationReconciler(gateway);
    final desired = [notification(secondId), notification(0x40000003)];

    await expectLater(reconciler.reconcile(desired),
        throwsA(isA<PrayerNotificationTransientFailure>()));
    expect(gateway.pending, {firstId});
    expect(gateway.calls, isNot(contains('cancel:$firstId')));

    gateway.failingId = null;
    await reconciler.reconcile(desired);
    expect(gateway.pending, {secondId, 0x40000003});
    expect(gateway.calls.where((call) => call == 'schedule:${0x40000003}'),
        hasLength(2));
  });

  test('capacity check leaves pending requests untouched', () async {
    final gateway = FakeGateway()..pending.add(firstId);
    final reconciler = PrayerNotificationReconciler(gateway, capacity: 1);

    await expectLater(
        reconciler.reconcile([notification(secondId)]), throwsStateError);
    expect(gateway.pending, {firstId});
    expect(gateway.calls, isEmpty);
  });

  test('concurrent requests run in order and settle on the latest schedule',
      () async {
    final gateway = FakeGateway()..scheduleGate = Completer<void>();
    final reconciler = PrayerNotificationReconciler(gateway);

    final first = reconciler.reconcile([notification(firstId)]);
    final second = reconciler.reconcile([notification(secondId)]);
    await Future<void>.delayed(Duration.zero);
    expect(gateway.calls, ['schedule:$firstId']);

    gateway.scheduleGate!.complete();
    await Future.wait([first, second]);

    expect(gateway.pending, {secondId});
    expect(gateway.calls.indexOf('schedule:$secondId'),
        lessThan(gateway.calls.indexOf('cancel:$firstId')));
  });

  test('serializes desired-state calculation as well as platform writes',
      () async {
    final gateway = FakeGateway();
    final reconciler = PrayerNotificationReconciler(gateway);
    final gate = Completer<void>();
    final calculations = <int>[];

    final first = reconciler.reconcileWith(() async {
      calculations.add(firstId);
      await gate.future;
      return [notification(firstId)];
    });
    final second = reconciler.reconcileWith(() async {
      calculations.add(secondId);
      return [notification(secondId)];
    });
    await Future<void>.delayed(Duration.zero);
    expect(calculations, [firstId]);

    gate.complete();
    await Future.wait([first, second]);
    expect(calculations, [firstId, secondId]);
    expect(gateway.pending, {secondId});
  });

  test('unchanged requests cause no scheduling or cancellation', () async {
    final gateway = FakeGateway()..pending.add(firstId);
    final reconciler = PrayerNotificationReconciler(gateway);

    await reconciler.reconcile([notification(firstId)]);
    expect(gateway.calls, isEmpty);
  });

  test('zone change installs new requests before cancelling the old window',
      () async {
    final now = DateTime.utc(2025, 6, 21, 4);
    List<PrayerNotification> window(
            PrayerCoordinates coordinates, String zoneId) =>
        PrayerSchedule.upcoming(
          coordinates: coordinates,
          now: now,
          voice: 'mishary.mp3',
          preFajrReminder: false,
          zoneId: zoneId,
        );
    final old = window(
      const PrayerCoordinates(42.3314, -83.0458, countryCode: 'US'),
      'America/Detroit',
    );
    final updated = window(
      const PrayerCoordinates(42.3174, -83.0364, countryCode: 'CA'),
      'America/Toronto',
    );
    final gateway = FakeGateway()..pending.addAll(old.map((n) => n.id));
    await PrayerNotificationReconciler(gateway).reconcile(updated);
    expect(gateway.pending, updated.map((n) => n.id).toSet());
    expect(
        gateway.calls.indexWhere((call) => call.startsWith('schedule:')),
        lessThan(
            gateway.calls.indexWhere((call) => call.startsWith('cancel:'))));
  });
}
