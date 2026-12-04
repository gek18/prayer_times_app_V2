import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/core/services/foreground_ad_recovery.dart';
import 'package:prayer_times_app/presentation/widgets/prayer_banner_ad.dart';

void main() {
  group('BannerRetryController', () {
    test('uses bounded backoff and resets after success', () async {
      var retries = 0;
      late final BannerRetryController retry;
      retry = BannerRetryController(
        canRetry: () => true,
        onRetry: () => retries++,
        delays: const [
          Duration.zero,
          Duration.zero,
          Duration.zero,
        ],
      );
      addTearDown(retry.dispose);

      for (var attempt = 0; attempt < 3; attempt++) {
        retry.schedule();
        await Future<void>.delayed(Duration.zero);
      }
      retry.schedule();
      await Future<void>.delayed(Duration.zero);
      expect(retries, 3);

      retry.reset();
      retry.schedule();
      await Future<void>.delayed(Duration.zero);
      expect(retries, 4);
    });

    test('cancels scheduled work when paused or disposed', () async {
      var allowed = true;
      var retries = 0;
      final retry = BannerRetryController(
        canRetry: () => allowed,
        onRetry: () => retries++,
        delays: const [Duration.zero],
      );

      retry.schedule();
      retry.cancel();
      await Future<void>.delayed(Duration.zero);
      expect(retries, 0);

      allowed = false;
      retry.schedule();
      await Future<void>.delayed(Duration.zero);
      expect(retries, 0);

      allowed = true;
      retry.schedule();
      retry.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(retries, 0);
    });

    testWidgets(
        'recovers after fast retries when network returns in foreground',
        (tester) async {
      var networkAvailable = false;
      var loads = 0;
      late final BannerRetryController retry;
      retry = BannerRetryController(
        canRetry: () => true,
        onRetry: () {
          loads++;
          if (networkAvailable) retry.reset();
          if (!networkAvailable) retry.schedule();
        },
        delays: const [
          Duration(seconds: 1),
          Duration(seconds: 2),
          Duration(seconds: 4),
        ],
        recoveryInterval: const Duration(seconds: 60),
      );
      addTearDown(retry.dispose);

      retry.schedule();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 4));
      expect(loads, 3);

      networkAvailable = true;
      await tester.pump(const Duration(seconds: 60));
      expect(loads, 4);
      expect(retry.isPending, isFalse);
    });

    testWidgets(
        'retains recovery while paused and retries immediately on resume',
        (tester) async {
      var retries = 0;
      final retry = BannerRetryController(
        canRetry: () => true,
        onRetry: () => retries++,
        delays: const [Duration(seconds: 1)],
        recoveryInterval: const Duration(seconds: 60),
      );
      addTearDown(retry.dispose);

      retry.schedule();
      retry.setForeground(false);
      await tester.pump(const Duration(seconds: 61));
      expect(retries, 0);

      retry.setForeground(true);
      retry.retryNow();
      expect(retries, 1);
    });

    testWidgets('stops recurring recovery after success and on disposal',
        (tester) async {
      var retries = 0;
      final retry = ForegroundAdRecovery(
        canRetry: () => true,
        onRetry: () => retries++,
        fastDelays: const [Duration(milliseconds: 1)],
        recoveryInterval: const Duration(seconds: 60),
      );

      retry.schedule();
      await tester.pump(const Duration(milliseconds: 1));
      expect(retries, 1);
      retry.reset();
      retry.schedule();
      retry.dispose();
      await tester.pump(const Duration(seconds: 60));
      expect(retries, 1);
    });

    test('only invalid request errors are permanent', () {
      expect(isTransientAdLoadError(1), isFalse);
      expect(isTransientAdLoadError(0), isTrue);
      expect(isTransientAdLoadError(2), isTrue);
      expect(isTransientAdLoadError(3), isTrue);
    });
  });
}
