import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/presentation/widgets/prayer_banner_ad.dart';

void main() {
  group('BannerRetryController', () {
    test('uses bounded backoff and resets after success', () async {
      var retries = 0;
      final retry = BannerRetryController(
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
  });
}
