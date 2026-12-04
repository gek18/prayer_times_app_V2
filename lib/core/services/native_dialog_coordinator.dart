import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';

final nativeDialogCoordinatorProvider = Provider<NativeDialogCoordinator>(
  (ref) => NativeDialogCoordinator(),
);

/// Serializes native permission prompts and consent forms by their real
/// presentation lifetime. Callers queue only immediately before showing UI.
class NativeDialogCoordinator {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(Future<T> Function() present) {
    final previous = _tail;
    final released = Completer<void>();
    _tail = released.future;
    return _run(previous, released, present);
  }

  Future<T> _run<T>(
    Future<void> previous,
    Completer<void> released,
    Future<T> Function() present,
  ) async {
    await previous;
    try {
      return await present();
    } finally {
      if (!released.isCompleted) released.complete();
    }
  }
}
