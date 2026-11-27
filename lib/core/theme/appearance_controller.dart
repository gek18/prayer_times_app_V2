import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import 'appearance_preference.dart';

enum AppearanceFailure { read, write }

final appearanceStoreProvider = Provider<AppearanceStore>(
  (ref) => SharedPreferencesAppearanceStore(),
);

/// Production bootstrap restores once before runApp and supplies the controller
/// to the existing ProviderScope, which owns its disposal.
final appearanceControllerProvider =
    ChangeNotifierProvider<AppearanceController>(
  (ref) => AppearanceController(ref.read(appearanceStoreProvider)),
);

/// A small serial queue for appearance only, independent of prayer operations.
/// The displayed preference changes after acknowledged writes, never optimistically.
class AppearanceController extends ChangeNotifier {
  AppearanceController(this._store);

  final AppearanceStore _store;
  Future<void> _tail = Future<void>.value();
  AppearancePreference _preference = AppearancePreference.dark;
  AppearancePreference? _lastConfirmedPreference;
  AppearanceFailure? _failure;
  bool _restored = false;
  bool _disposed = false;
  int _pending = 0;

  AppearancePreference get preference => _preference;

  /// Historical acknowledgement, not a claim of current disk state after failure.
  AppearancePreference? get lastConfirmedPreference => _lastConfirmedPreference;
  AppearanceFailure? get failure => _failure;
  bool get restored => _restored;
  bool get isBusy => _pending != 0;

  static Future<AppearanceController> load(AppearanceStore store) async {
    final controller = AppearanceController(store);
    await controller.restore();
    return controller;
  }

  Future<void> restore() => _enqueue(() async {
        try {
          final decoded = AppearancePreference.decode(await _store.read());
          _preference = decoded ?? AppearancePreference.dark;
          _lastConfirmedPreference = decoded;
          _failure = null;
        } catch (_) {
          _failure = AppearanceFailure.read;
        }
        // Restoration has completed even on failure; callers inspect failure.
        _restored = true;
      });

  Future<void> select(AppearancePreference choice) => _enqueue(() async {
        if (_failure == null && _lastConfirmedPreference == choice) return;
        try {
          if (await _store.write(choice)) {
            _preference = choice;
            _lastConfirmedPreference = choice;
            _failure = null;
          } else {
            _failure = AppearanceFailure.write;
          }
        } catch (_) {
          _failure = AppearanceFailure.write;
        }
      });

  Future<void> _enqueue(Future<void> Function() operation) {
    if (_disposed) {
      return Future<void>.error(StateError('AppearanceController disposed'));
    }
    _pending++;
    final completion = _tail.then((_) async {
      try {
        await operation();
      } finally {
        _pending--;
        if (!_disposed) notifyListeners();
      }
    });
    // Assign before notifying so listener-triggered selections join the queue.
    _tail = completion;
    if (_pending == 1) notifyListeners();
    return completion;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
