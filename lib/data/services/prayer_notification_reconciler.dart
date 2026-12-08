import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'prayer_schedule.dart';

class PrayerNotificationTransientFailure implements Exception {
  const PrayerNotificationTransientFailure(this.cause);

  final Object cause;
}

abstract class PrayerNotificationGateway {
  Future<Set<int>> pendingIds();
  Future<void> schedule(PrayerNotification notification);
  Future<void> cancel(int id);
}

/// Serializes updates and keeps old requests until every replacement is pending.
class PrayerNotificationReconciler {
  PrayerNotificationReconciler(
    this.gateway, {
    this.capacity = 500,
    bool recoverCachedOnFirstReconcile = false,
    DateTime Function()? now,
  })  : _recoveryPending = recoverCachedOnFirstReconcile,
        _futureOnly = recoverCachedOnFirstReconcile,
        _now = now ?? DateTime.now;

  final PrayerNotificationGateway gateway;
  final int capacity;
  // Android's pending list is a persisted cache, not an AlarmManager query.
  // A new foreground service or background refresh restores the window once.
  // The caller's PrayerSyncLock also serializes separate engines/processes.
  bool _recoveryPending;
  final bool _futureOnly;
  final DateTime Function() _now;
  Future<void> _tail = Future<void>.value();

  /// Makes the next reconcile replace every request, not only missing ones.
  void resubmitOnNextReconcile() => _recoveryPending = true;

  Future<void> reconcile(List<PrayerNotification> desired) {
    final snapshot = List<PrayerNotification>.unmodifiable(desired);
    return reconcileWith(() async => snapshot);
  }

  Future<void> reconcileWith(
    Future<List<PrayerNotification>> Function() computeDesired,
  ) {
    final result = _tail.then((_) async {
      final computed = await computeDesired();
      final now = _now();
      final desired = List<PrayerNotification>.unmodifiable(
          computed.where((item) => !_futureOnly || item.when.isAfter(now)));
      await _reconcile(desired);
      _recoveryPending = false;
    });
    _tail = result.catchError((Object _, StackTrace __) {});
    return result;
  }

  Future<void> _reconcile(List<PrayerNotification> desired) async {
    final desiredIds = desired.map((n) => n.id).toSet();
    if (desiredIds.length != desired.length) {
      throw StateError('Duplicate prayer notification IDs');
    }

    final before = await gateway.pendingIds();
    final missing = desired.where((n) => !before.contains(n.id)).toList();
    if (before.length + missing.length > capacity) {
      throw StateError('Not enough pending notification slots');
    }

    final errors = <Object>[];
    final added = <int>[];
    final submissions = _recoveryPending ? desired : missing;
    for (final notification in submissions) {
      try {
        // Calculation/platform work can cross a prayer boundary. Retry with a
        // fresh window instead of submitting an already expired notification.
        if (_futureOnly && !notification.when.isAfter(_now())) {
          throw const PrayerNotificationTransientFailure('Prayer time elapsed');
        }
        await gateway.schedule(notification);
        // Never roll back an idempotent replacement: it may be the only live
        // native alarm for a pre-existing cached request.
        if (!before.contains(notification.id)) added.add(notification.id);
      } catch (error) {
        errors.add(error);
      }
    }

    // A partial update is retryable. In particular, do not remove the former
    // schedule while one or more replacements could not be installed.
    if (errors.isNotEmpty) {
      await _rollback(added);
      final cause = errors.first;
      if (cause is PlatformException ||
          cause is IOException ||
          cause is TimeoutException) {
        throw PrayerNotificationTransientFailure(cause);
      }
      throw cause;
    }

    Set<int> after;
    try {
      after = await gateway.pendingIds();
    } catch (_) {
      await _rollback(added);
      rethrow;
    }
    if (!after.containsAll(desiredIds)) {
      await _rollback(added);
      throw const PrayerNotificationTransientFailure(
          'Some prayer notifications are not pending');
    }

    for (final id in after) {
      if ((PrayerNotification.ownsId(id) || (id >= 0 && id <= 5)) &&
          !desiredIds.contains(id)) {
        await gateway.cancel(id);
      }
    }
  }

  Future<void> _rollback(List<int> added) async {
    for (final id in added) {
      await gateway.cancel(id);
    }
  }
}
