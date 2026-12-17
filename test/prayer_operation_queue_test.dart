import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_operation_queue.dart';

void main() {
  test('a failed shared refresh releases its key and the queue', () async {
    final queue = PrayerOperationQueue();
    final first = queue.refresh(
        PrayerRefresh.resume, () async => throw StateError('failed'));
    expect(queue.refresh(PrayerRefresh.resume, () async => fail('duplicate')),
        same(first));
    await expectLater(first, throwsStateError);
    var ran = false;
    await queue.refresh(PrayerRefresh.resume, () async {
      ran = true;
    });
    expect(ran, isTrue);
  });

  test('dispose skips queued refreshes and rejects pending user actions',
      () async {
    final queue = PrayerOperationQueue();
    final gate = Completer<void>();
    final running = queue.run(() => gate.future);
    final refresh =
        queue.refresh(PrayerRefresh.date, () async => fail('stale'));
    final action = queue.submit(() async => true, false);
    expect(await queue.submit(() async => true, false), isFalse);
    queue.dispose();
    gate.complete();
    await running;
    await refresh;
    expect(await action, isFalse);
  });
}
