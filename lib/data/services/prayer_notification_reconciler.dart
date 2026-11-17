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
  PrayerNotificationReconciler(this.gateway, {this.capacity = 500});

  final PrayerNotificationGateway gateway;
  final int capacity;
  Future<void> _tail = Future<void>.value();

  Future<void> reconcile(List<PrayerNotification> desired) {
    final snapshot = List<PrayerNotification>.unmodifiable(desired);
    return reconcileWith(() async => snapshot);
  }

  Future<void> reconcileWith(
    Future<List<PrayerNotification>> Function() computeDesired,
  ) {
    final result = _tail.then((_) async {
      final desired =
          List<PrayerNotification>.unmodifiable(await computeDesired());
      await _reconcile(desired);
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
    for (final notification in missing) {
      try {
        await gateway.schedule(notification);
        added.add(notification.id);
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
