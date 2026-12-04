import 'dart:async';

/// Schedules bounded fast retries followed by foreground recovery attempts.
class ForegroundAdRecovery {
  ForegroundAdRecovery({
    required this.canRetry,
    required this.onRetry,
    List<Duration> fastDelays = const <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
    ],
    this.recoveryInterval = const Duration(seconds: 60),
  }) : _fastDelays = fastDelays;

  final bool Function() canRetry;
  final void Function() onRetry;
  final List<Duration> _fastDelays;
  final Duration recoveryInterval;
  Timer? _timer;
  int _fastAttempt = 0;
  bool _foreground = true;
  bool _pending = false;
  bool _disposed = false;

  bool get isPending => _pending;

  void schedule() {
    if (_disposed) return;
    _pending = true;
    _scheduleNext();
  }

  void setForeground(bool value) {
    if (_disposed || _foreground == value) return;
    _foreground = value;
    if (!value) {
      _timer?.cancel();
      _timer = null;
    } else if (_pending) {
      _scheduleNext();
    }
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    _pending = false;
  }

  void retryNow() {
    if (_disposed || !_pending || !_foreground || !canRetry()) return;
    _timer?.cancel();
    _timer = null;
    onRetry();
  }

  void _scheduleNext() {
    if (_disposed || !_foreground || !canRetry() || _timer != null) return;
    final delay = _fastAttempt < _fastDelays.length
        ? _fastDelays[_fastAttempt++]
        : recoveryInterval;
    _timer = Timer(delay, () {
      _timer = null;
      if (_disposed || !_foreground || !_pending || !canRetry()) return;
      onRetry();
    });
  }

  void reset() {
    _timer?.cancel();
    _timer = null;
    _fastAttempt = 0;
    _pending = false;
  }

  void dispose() {
    reset();
    _disposed = true;
  }
}

/// Invalid AdMob requests are configuration errors and should not be retried.
bool isTransientAdLoadError(int code) => code != 1;

class PermanentAdLoadFailure implements Exception {
  const PermanentAdLoadFailure(this.message);

  final String message;

  @override
  String toString() => message;
}
