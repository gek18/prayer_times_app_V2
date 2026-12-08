import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prayer_times_app/core/services/ads_consent_coordinator.dart';
import 'package:prayer_times_app/core/services/foreground_ad_recovery.dart';
import 'package:prayer_times_app/core/services/interstitial_ad_manager.dart';
import 'package:prayer_times_app/core/services/native_dialog_coordinator.dart';
import 'package:prayer_times_app/core/services/notification_permission_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('InterstitialAdManager', () {
    test('readiness provider refreshes when authorization changes', () async {
      final consentPlatform = _TestConsentPlatform()..mayRequestAds = false;
      final coordinator = AdsConsentCoordinator(platform: consentPlatform);
      final container = ProviderContainer(
        overrides: [
          adsConsentCoordinatorProvider.overrideWith((ref) => coordinator),
        ],
      );
      addTearDown(coordinator.dispose);
      addTearDown(container.dispose);
      final subscription = container.listen(
        mobileAdsReadinessProvider,
        (previous, next) {},
        fireImmediately: true,
      );
      addTearDown(subscription.close);

      expect(await container.read(mobileAdsReadinessProvider.future), isFalse);
      consentPlatform.mayRequestAds = true;
      await coordinator.showPrivacyOptions();
      expect(coordinator.adsAuthorized, isTrue);
      expect(await container.read(mobileAdsReadinessProvider.future), isTrue);

      consentPlatform.mayRequestAds = false;
      await coordinator.showPrivacyOptions();
      expect(await container.read(mobileAdsReadinessProvider.future), isFalse);
    });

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

    test('notification authorization proceeds while the ad loader is stalled',
        () async {
      SharedPreferences.setMockInitialValues({});
      final loader = _FakeInterstitialAdLoader(deferLoad: true);
      final manager = _manager(loader);
      addTearDown(manager.dispose);
      final adsStartup = manager.start();
      await Future<void>.delayed(Duration.zero);
      expect(loader.loadCount, 1);

      final permission = NotificationPermissionCoordinator(
        dialogCoordinator: NativeDialogCoordinator(),
      );
      final granted = await permission
          .requestAtFirstLaunch(
            notificationsEnabled: () async => false,
            requestPermissions: () async => true,
            onGranted: () async {},
          )
          .timeout(const Duration(milliseconds: 100));

      expect(granted, isTrue);
      expect(loader.loadCompleter!.isCompleted, isFalse);
      loader.loadCompleter!.complete(null);
      await adsStartup;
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

    test('disposes a load that completes after consent revocation', () async {
      final consentPlatform = _TestConsentPlatform();
      final coordinator = AdsConsentCoordinator(platform: consentPlatform);
      await coordinator.start();
      final loader = _FakeInterstitialAdLoader(deferLoad: true);
      final manager = InterstitialAdManager(
        readinessCheck: coordinator.start,
        recoveryReadinessCheck: coordinator.recover,
        coordinator: coordinator,
        loader: loader,
        adUnitId: 'test-unit',
      );
      addTearDown(manager.dispose);

      final pendingStart = manager.start();
      await Future<void>.delayed(Duration.zero);
      consentPlatform.mayRequestAds = false;
      await coordinator.showPrivacyOptions();
      final lateAd = _FakeInterstitialAdHandle();
      loader.loadCompleter!.complete(lateAd);
      await pendingStart;

      expect(lateAd.disposed, isTrue);
      expect(lateAd.showCount, 0);
      coordinator.dispose();
    });

    test('does not duplicate an in-flight load across consent changes',
        () async {
      final consentPlatform = _TestConsentPlatform();
      final coordinator = AdsConsentCoordinator(platform: consentPlatform);
      await coordinator.start();
      final loader = _FakeInterstitialAdLoader(deferLoad: true);
      final manager = InterstitialAdManager(
        readinessCheck: coordinator.start,
        coordinator: coordinator,
        loader: loader,
        adUnitId: 'test-unit',
      );
      addTearDown(manager.dispose);
      final pendingStart = manager.start();
      await Future<void>.delayed(Duration.zero);

      consentPlatform.mayRequestAds = false;
      await coordinator.showPrivacyOptions();
      consentPlatform.mayRequestAds = true;
      await coordinator.showPrivacyOptions();
      expect(loader.loadCount, 1);

      loader.deferLoad = false;
      loader.loadCompleter!.complete(_FakeInterstitialAdHandle());
      await pendingStart;
      await Future<void>.delayed(Duration.zero);

      expect(loader.loadCount, 2);
      coordinator.dispose();
    });

    test('disposes a load that completes after manager disposal', () async {
      final loader = _FakeInterstitialAdLoader(deferLoad: true);
      final manager = _manager(loader);
      final pendingStart = manager.start();
      await Future<void>.delayed(Duration.zero);
      manager.dispose();
      final lateAd = _FakeInterstitialAdHandle();
      loader.loadCompleter!.complete(lateAd);
      await pendingStart;

      expect(lateAd.disposed, isTrue);
      expect(lateAd.showCount, 0);
    });

    testWidgets('cancels pending readiness retries on disposal',
        (tester) async {
      var readinessCalls = 0;
      final manager = InterstitialAdManager(
        readinessCheck: () async {
          readinessCalls++;
          return false;
        },
        loader: _FakeInterstitialAdLoader(),
        adUnitId: 'test-unit',
      );

      await manager.start();
      expect(readinessCalls, 1);

      manager.dispose();
      await tester.pump(const Duration(seconds: 1));

      expect(readinessCalls, 1);
    });

    testWidgets('keeps bounded readiness retries while manager is active',
        (tester) async {
      var readinessCalls = 0;
      final manager = InterstitialAdManager(
        readinessCheck: () async {
          readinessCalls++;
          return false;
        },
        loader: _FakeInterstitialAdLoader(),
        adUnitId: 'test-unit',
      );

      await manager.start();
      expect(readinessCalls, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(readinessCalls, 2);
      await tester.pump(const Duration(seconds: 2));
      expect(readinessCalls, 3);
      await tester.pump(const Duration(seconds: 4));
      expect(readinessCalls, 4);
      await tester.pump(const Duration(seconds: 8));
      expect(readinessCalls, 4);

      manager.dispose();
    });

    testWidgets(
        'recovers a failed preload after the 60-second foreground interval',
        (tester) async {
      final loader = _FakeInterstitialAdLoader(returnAd: false);
      final manager = InterstitialAdManager(
        readiness: Future<bool>.value(true),
        loader: loader,
        adUnitId: 'test-unit',
      );
      addTearDown(manager.dispose);

      await manager.start();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 4));
      expect(loader.loadCount, 4);

      loader.returnAd = true;
      await tester.pump(const Duration(seconds: 60));
      expect(loader.loadCount, 5);
      expect(loader.handles, hasLength(1));

      await tester.pump(const Duration(seconds: 60));
      expect(loader.loadCount, 5);
    });

    testWidgets('does not retry permanent load configuration failures',
        (tester) async {
      final loader = _FakeInterstitialAdLoader(permanentFailure: true);
      final manager = InterstitialAdManager(
        readiness: Future<bool>.value(true),
        loader: loader,
        adUnitId: 'test-unit',
      );
      addTearDown(manager.dispose);

      await manager.start();
      await tester.pump(const Duration(seconds: 67));

      expect(loader.loadCount, 1);
    });

    testWidgets('recovers transient SDK readiness after fast retries',
        (tester) async {
      var networkAvailable = false;
      var readinessCalls = 0;
      final loader = _FakeInterstitialAdLoader();
      final manager = InterstitialAdManager(
        readinessCheck: () async {
          readinessCalls++;
          return networkAvailable;
        },
        loader: loader,
        adUnitId: 'test-unit',
      );
      addTearDown(manager.dispose);

      await manager.start();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 4));
      expect(readinessCalls, 4);
      expect(loader.loadCount, 0);

      networkAvailable = true;
      await tester.pump(const Duration(seconds: 60));
      await tester.pump();
      expect(readinessCalls, 5);
      expect(loader.loadCount, 1);
    });

    testWidgets(
        'cancels recovery while paused and retries immediately on resume',
        (tester) async {
      final loader = _FakeInterstitialAdLoader(returnAd: false);
      final manager = InterstitialAdManager(
        readiness: Future<bool>.value(true),
        loader: loader,
        adUnitId: 'test-unit',
      );
      addTearDown(manager.dispose);

      await manager.start();
      WidgetsBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.paused,
      );
      await tester.pump(const Duration(seconds: 60));
      expect(loader.loadCount, 1);

      loader.returnAd = true;
      WidgetsBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await tester.pump();
      expect(loader.loadCount, 2);
      expect(loader.handles, hasLength(1));
    });

    testWidgets('cancels recovery when UMP authorization is restricted',
        (tester) async {
      final consentPlatform = _TestConsentPlatform();
      final coordinator = AdsConsentCoordinator(platform: consentPlatform);
      await coordinator.start();
      final loader = _FakeInterstitialAdLoader(returnAd: false);
      final manager = InterstitialAdManager(
        readinessCheck: coordinator.start,
        recoveryReadinessCheck: coordinator.recover,
        coordinator: coordinator,
        loader: loader,
        adUnitId: 'test-unit',
      );
      addTearDown(manager.dispose);
      addTearDown(coordinator.dispose);

      await manager.start();
      expect(loader.loadCount, 1);
      consentPlatform.mayRequestAds = false;
      await coordinator.showPrivacyOptions();
      await tester.pump(const Duration(seconds: 60));

      expect(coordinator.canRecoverAds, isFalse);
      expect(loader.loadCount, 1);
    });

    testWidgets('recovers unresolved consent on app resume', (tester) async {
      final consentPlatform = _TestConsentPlatform()
        ..throwOnRefresh = true
        ..mayRequestAds = false;
      final coordinator = AdsConsentCoordinator(platform: consentPlatform);
      final loader = _FakeInterstitialAdLoader();
      final manager = InterstitialAdManager(
        readinessCheck: coordinator.start,
        recoveryReadinessCheck: coordinator.recover,
        coordinator: coordinator,
        loader: loader,
        adUnitId: 'test-unit',
      );
      addTearDown(manager.dispose);
      addTearDown(coordinator.dispose);

      await manager.start();
      expect(loader.loadCount, 0);
      expect(coordinator.canRecoverAds, isTrue);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 4));
      expect(loader.loadCount, 0);

      consentPlatform
        ..throwOnRefresh = false
        ..mayRequestAds = true;
      coordinator.didChangeAppLifecycleState(AppLifecycleState.inactive);
      coordinator.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      expect(coordinator.adsAuthorized, isTrue);
      expect(loader.loadCount, 1);
    });

    testWidgets('late retry completion after disposal schedules no retry',
        (tester) async {
      var readinessCalls = 0;
      final lateReadiness = Completer<bool>();
      final manager = InterstitialAdManager(
        readinessCheck: () {
          readinessCalls++;
          if (readinessCalls == 2) return lateReadiness.future;
          return Future<bool>.value(false);
        },
        loader: _FakeInterstitialAdLoader(),
        adUnitId: 'test-unit',
      );

      await manager.start();
      await tester.pump(const Duration(seconds: 1));
      expect(readinessCalls, 2);

      manager.dispose();
      lateReadiness.complete(false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      expect(readinessCalls, 2);
    });
  });
}

class _TestConsentPlatform implements AdsConsentPlatform {
  bool mayRequestAds = true;
  bool throwOnRefresh = false;

  @override
  Future<bool> canRequestAds() async => mayRequestAds;

  @override
  Future<void> initializeAds() async {}

  @override
  Future<bool> privacyOptionsRequired() async => true;

  @override
  Future<void> refreshConsentAndShowRequiredForm() async {
    if (throwOnRefresh) throw StateError('offline');
  }

  @override
  Future<void> showPrivacyOptions() async {}
}

InterstitialAdManager _manager(_FakeInterstitialAdLoader loader) {
  return InterstitialAdManager(
    readiness: Future<bool>.value(true),
    loader: loader,
    adUnitId: 'test-unit',
  );
}

class _FakeInterstitialAdLoader implements InterstitialAdLoader {
  _FakeInterstitialAdLoader({
    this.returnAd = true,
    this.deferLoad = false,
    this.permanentFailure = false,
  });

  bool returnAd;
  bool deferLoad;
  final bool permanentFailure;
  final handles = <_FakeInterstitialAdHandle>[];
  Completer<InterstitialAdHandle?>? loadCompleter;
  int loadCount = 0;

  @override
  Future<InterstitialAdHandle?> load(String adUnitId) {
    loadCount++;
    if (permanentFailure) {
      return Future<InterstitialAdHandle?>.error(
        const PermanentAdLoadFailure('Invalid ad unit'),
      );
    }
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
