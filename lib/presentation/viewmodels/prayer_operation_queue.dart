import 'dart:async';

enum PrayerRefresh {
  storageRecovery,
  resume,
  location,
  settingsRefresh,
  date,
  notificationRetry
}

/// Serializes commits, coalesces refreshes and rejects overlapping user actions.
class PrayerOperationQueue {
  bool _isDisposed = false;
  Future<void> _operationTail = Future<void>.value();
  final Map<PrayerRefresh, Future<void>> _pendingRefreshes = {};
  bool _explicitPending = false;

  // Entry points acquire the boundary; internal steps do not reacquire it.
  Future<T> run<T>(Future<T> Function() action) {
    final result = _operationTail.then((_) => action());
    _operationTail =
        result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<void> refresh(PrayerRefresh key, Future<void> Function() action) {
    if (_isDisposed) return Future<void>.value();
    final pending = _pendingRefreshes[key];
    if (pending != null) return pending;

    final refresh = run(() async {
      if (!_isDisposed) await action();
    });
    _pendingRefreshes[key] = refresh;
    unawaited(refresh.then<void>(
      (_) => _clearPendingRefresh(key, refresh),
      onError: (Object _, StackTrace __) => _clearPendingRefresh(key, refresh),
    ));
    return refresh;
  }

  void _clearPendingRefresh(PrayerRefresh key, Future<void> refresh) {
    if (identical(_pendingRefreshes[key], refresh)) {
      _pendingRefreshes.remove(key);
    }
  }

  Future<T> submit<T>(Future<T> Function() action, T rejected) async {
    if (_isDisposed || _explicitPending) return rejected;
    _explicitPending = true;
    try {
      return await run(() async => _isDisposed ? rejected : await action());
    } finally {
      _explicitPending = false;
    }
  }

  void dispose() => _isDisposed = true;
}
