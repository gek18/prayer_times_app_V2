import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/services/prayer_notification_reconciler.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:prayer_times_app/data/services/prayer_sync_lock.dart';

class RecoveryGateway implements PrayerNotificationGateway {
  final cache = <int>{};
  final native = <int, PrayerNotification>{};
  final submitted = <int>[];
  final cancelled = <int>[];
  int? fail;
  void Function()? afterSchedule;

  @override
  Future<Set<int>> pendingIds() async => {...cache};
  @override
  Future<void> schedule(PrayerNotification n) async {
    submitted.add(n.id);
    if (fail == n.id) throw PlatformException(code: 'schedule_failed');
    cache.add(n.id);
    native[n.id] = n;
    afterSchedule?.call();
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    cache.remove(id);
    native.remove(id);
  }
}

void main() {
  final now = DateTime.utc(2026, 11, 29);
  PrayerNotification item(int id, {bool expired = false}) => PrayerNotification(
        id: 0x40000000 + id,
        when: now.add(Duration(minutes: expired ? -1 : id)),
        zoneId: 'Europe/Istanbul',
        title: id == 1 ? 'reminder' : 'prayer',
        body: 'body',
        soundId: id == 1 ? 'notification_pixabay_410276' : 'adhan_madinah',
        isReminder: id == 1,
      );
  final desired = [item(1), item(2), item(3)];
  PrayerNotificationReconciler recovery(RecoveryGateway g) =>
      PrayerNotificationReconciler(g,
          recoverCachedOnFirstReconcile: true, now: () => now);

  for (final survivors in [0, 1, 3]) {
    test('cold service restores cache with $survivors native survivors once',
        () async {
      final g = RecoveryGateway()..cache.addAll(desired.map((n) => n.id));
      for (final n in desired.take(survivors)) {
        g.native[n.id] = n;
      }
      final r = recovery(g);
      await r.reconcile(desired);
      expect(g.native.values, orderedEquals(desired));
      expect(g.native.length, 3);
      expect(g.cancelled, isEmpty);
      await r.reconcile(desired);
      await r.reconcile(desired);
      expect(g.submitted, desired.map((n) => n.id));
      // A fresh worker/service restores again; stable IDs replace, not append.
      await recovery(g).reconcile(desired);
      expect(g.native.length, 3);
      expect(
          g.native[desired.first.id]!.soundId, 'notification_pixabay_410276');
      expect(g.native[desired.last.id]!.soundId, 'adhan_madinah');
      expect(g.native[desired.first.id]!.isReminder, isTrue);
      expect(g.native[desired.first.id]!.zoneId, 'Europe/Istanbul');
    });
  }

  test('partial recovery preserves replacements and retries the whole pass',
      () async {
    final g = RecoveryGateway()
      ..cache.addAll(desired.take(2).map((n) => n.id))
      ..fail = desired[1].id;
    final r = recovery(g);
    await expectLater(r.reconcile(desired),
        throwsA(isA<PrayerNotificationTransientFailure>()));
    expect(g.native.keys, [desired.first.id]);
    expect(g.cancelled, [desired.last.id]);
    g.fail = null;
    await r.reconcile(desired);
    expect(g.native.length, 3);
    expect(g.submitted.where((id) => id == desired.first.id), hasLength(2));
    await r.reconcile(desired);
    expect(g.submitted, hasLength(6));
  });

  test('expired cached requests are removed without being restored', () async {
    final old = item(4, expired: true);
    final g = RecoveryGateway()..cache.add(old.id);
    await recovery(g).reconcile([old, ...desired]);
    expect(g.submitted, desired.map((n) => n.id));
    expect(g.cache, desired.map((n) => n.id).toSet());
  });

  test('time crossing during recovery remains retryable without expired submit',
      () async {
    var clock = now;
    final g = RecoveryGateway()..cache.addAll(desired.map((n) => n.id));
    g.afterSchedule = () => clock = now.add(const Duration(minutes: 4));
    final r = PrayerNotificationReconciler(g,
        recoverCachedOnFirstReconcile: true, now: () => clock);
    await expectLater(r.reconcile(desired),
        throwsA(isA<PrayerNotificationTransientFailure>()));
    expect(g.submitted, [desired.first.id]);
    await r.reconcile(desired);
    expect(g.native, isEmpty);
  });

  test('queued recovery does not repeat the full pass', () async {
    final g = RecoveryGateway()..cache.addAll(desired.map((n) => n.id));
    final r = recovery(g);
    await Future.wait([r.reconcile(desired), r.reconcile(desired)]);
    expect(g.submitted, desired.map((n) => n.id));
  });

  test('separate foreground and worker recovery use the shared file lock',
      () async {
    final directory = await Directory.systemTemp.createTemp('prayer-recovery-');
    try {
      final g = RecoveryGateway()..cache.addAll(desired.map((n) => n.id));
      final gate = Completer<void>();
      final entered = Completer<void>();
      final foreground =
          PrayerSyncLock(directory: directory).withLock(() async {
        entered.complete();
        await gate.future;
        await recovery(g).reconcile(desired);
      });
      await entered.future;
      var workerEntered = false;
      final worker = PrayerSyncLock(directory: directory).withLock(() async {
        workerEntered = true;
        await recovery(g).reconcile(desired);
      });
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(workerEntered, isFalse);
      gate.complete();
      await Future.wait([foreground, worker]);
      expect(g.native.length, 3);
      expect(g.cancelled, isEmpty);
    } finally {
      await directory.delete(recursive: true);
    }
  }, skip: !Platform.isWindows);

  test('iOS/default policy retains cached requests without replacement',
      () async {
    final g = RecoveryGateway()..cache.addAll(desired.map((n) => n.id));
    await PrayerNotificationReconciler(g).reconcile(desired);
    expect(g.submitted, isEmpty);
    expect(g.cancelled, isEmpty);
  });
}
