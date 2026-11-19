import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/core/services/interstitial_ad_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('InterstitialAdManager', () {
    test('waits for SDK readiness and coalesces startup and load requests',
        () async {
      final readiness = Completer<bool>();
      final loader = _FakeInterstitialAdLoader();
      final manager = InterstitialAdManager(
        readiness: readiness.future,
        loader: loader,
        adUnitId: 'test-unit',
      );
      addTearDown(manager.dispose);

      final firstStart = manager.start();
      final secondStart = manager.start();
      await Future<void>.delayed(Duration.zero);
      expect(loader.loadCount, 0);

      readiness.complete(true);
      await Future.wait([firstStart, secondStart]);

      expect(loader.loadCount, 1);
    });

    test('navigates immediately when no ad is available', () async {
      final loader = _FakeInterstitialAdLoader(returnAd: false);
      final manager = _manager(loader);
      addTearDown(manager.dispose);
      await manager.start();
      var navigationCount = 0;

      await manager.navigate(pushPage: () async => navigationCount++);

      expect(navigationCount, 1);
      expect(loader.handles, isEmpty);
    });

    test('does not show an ad that loads after navigation starts', () async {
      final loader = _FakeInterstitialAdLoader(deferLoad: true);
      final manager = _manager(loader);
      addTearDown(manager.dispose);
      final start = manager.start();
      await Future<void>.delayed(Duration.zero);
      var navigationCount = 0;

      await manager.navigate(pushPage: () async => navigationCount++);
      final lateAd = _FakeInterstitialAdHandle();
      loader.loadCompleter!.complete(lateAd);
      await start;

      expect(navigationCount, 1);
      expect(lateAd.showCount, 0);
    });

    test('ignores repeated navigation while an ad transition is active',
        () async {
      final loader = _FakeInterstitialAdLoader();
      final manager = _manager(loader);
      addTearDown(manager.dispose);
      await manager.start();
      final handle = loader.handles.single;
      final navigationReturned = Completer<void>();
      var firstNavigationCount = 0;
      var secondNavigationCount = 0;

      final firstNavigation = manager.navigate(
        pushPage: () {
          firstNavigationCount++;
          return navigationReturned.future;
        },
      );
      await handle.showStarted.future;
      await manager.navigate(
        pushPage: () async => secondNavigationCount++,
      );

      handle.finishShowing();
      await Future<void>.delayed(Duration.zero);
      expect(firstNavigationCount, 1);
      expect(secondNavigationCount, 0);

      navigationReturned.complete();
      await firstNavigation;
    });

    test('reloads after use and skips the next transition', () async {
      final loader = _FakeInterstitialAdLoader();
      final manager = _manager(loader);
      addTearDown(manager.dispose);
      await manager.start();

      final firstAd = loader.handles[0];
      final firstNavigation = manager.navigate(pushPage: () async {});
      await firstAd.showStarted.future;
      firstAd.finishShowing();
      await firstNavigation;
      await Future<void>.delayed(Duration.zero);

      expect(loader.loadCount, 2);
      final secondAd = loader.handles[1];
      await manager.navigate(pushPage: () async {});
      expect(secondAd.showCount, 0);

      final thirdNavigation = manager.navigate(pushPage: () async {});
      await secondAd.showStarted.future;
      expect(secondAd.showCount, 1);
      secondAd.finishShowing();
      await thirdNavigation;
    });
  });
}

InterstitialAdManager _manager(_FakeInterstitialAdLoader loader) {
  return InterstitialAdManager(
    readiness: Future<bool>.value(true),
    loader: loader,
    adUnitId: 'test-unit',
  );
}

class _FakeInterstitialAdLoader implements InterstitialAdLoader {
  _FakeInterstitialAdLoader({this.returnAd = true, this.deferLoad = false});

  final bool returnAd;
  final bool deferLoad;
  final handles = <_FakeInterstitialAdHandle>[];
  Completer<InterstitialAdHandle?>? loadCompleter;
  int loadCount = 0;

  @override
  Future<InterstitialAdHandle?> load(String adUnitId) {
    loadCount++;
    if (deferLoad) {
      loadCompleter = Completer<InterstitialAdHandle?>();
      return loadCompleter!.future;
    }
    if (!returnAd) return Future<InterstitialAdHandle?>.value();
    final handle = _FakeInterstitialAdHandle();
    handles.add(handle);
    return Future<InterstitialAdHandle?>.value(handle);
  }
}

class _FakeInterstitialAdHandle implements InterstitialAdHandle {
  final showStarted = Completer<void>();
  final _showFinished = Completer<void>();
  int showCount = 0;
  bool disposed = false;

  @override
  Future<void> show() {
    showCount++;
    showStarted.complete();
    return _showFinished.future;
  }

  void finishShowing() => _showFinished.complete();

  @override
  void dispose() => disposed = true;
}
