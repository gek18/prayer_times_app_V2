import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/core/services/ads_consent_coordinator.dart';

void main() {
  group('AdsConsentCoordinator', () {
    test('coalesces launch refresh and initializes only after consent',
        () async {
      final platform = _ConsentPlatform();
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);
      platform.refreshGate = Completer<void>();

      final first = coordinator.start();
      final second = coordinator.start();
      await Future<void>.delayed(Duration.zero);
      expect(platform.refreshCount, 1);
      expect(platform.initializeCount, 0);

      platform.refreshGate!.complete();
      expect(await first, isTrue);
      expect(await second, isTrue);
      expect(platform.initializeCount, 1);
      expect(coordinator.adsAuthorized, isTrue);
    });

    test('denial and refresh errors suppress ads when no cached consent exists',
        () async {
      for (final refreshError in [false, true]) {
        final platform = _ConsentPlatform()
          ..mayRequestAds = false
          ..throwOnRefresh = refreshError;
        final coordinator = AdsConsentCoordinator(platform: platform);
        expect(await coordinator.start(), isFalse);
        expect(platform.initializeCount, 0);
        expect(coordinator.adsAuthorized, isFalse);
        coordinator.dispose();
      }
    });

    test('refresh failure may use UMP cached authorization with NPA requests',
        () async {
      final platform = _ConsentPlatform()
        ..throwOnRefresh = true
        ..mayRequestAds = true;
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);

      expect(await coordinator.start(), isTrue);
      expect(platform.initializeCount, 1);
    });

    test('privacy options are available and coalesced; revocation closes gate',
        () async {
      final platform = _ConsentPlatform()..privacyRequired = true;
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);
      await coordinator.start();
      expect(coordinator.privacyOptionsAvailable, isTrue);

      platform.optionsGate = Completer<void>();
      final first = coordinator.showPrivacyOptions();
      final second = coordinator.showPrivacyOptions();
      await Future<void>.delayed(Duration.zero);
      expect(platform.optionsCount, 1);
      platform.optionsGate!.complete();
      platform.mayRequestAds = false;
      await Future.wait([first, second]);

      expect(coordinator.adsAuthorized, isFalse);
      expect(platform.initializeCount, 1);
    });

    test('initialization failure keeps ad requests disabled', () async {
      final platform = _ConsentPlatform()..throwOnInitialize = true;
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);

      expect(await coordinator.start(), isFalse);
      expect(coordinator.adsAuthorized, isFalse);
      expect(platform.initializeCount, 1);
    });
  });
}

class _ConsentPlatform implements AdsConsentPlatform {
  bool mayRequestAds = true;
  bool privacyRequired = false;
  bool throwOnRefresh = false;
  bool throwOnInitialize = false;
  int refreshCount = 0;
  int initializeCount = 0;
  int optionsCount = 0;
  Completer<void>? refreshGate;
  Completer<void>? optionsGate;

  @override
  Future<bool> canRequestAds() async => mayRequestAds;

  @override
  Future<void> initializeAds() async {
    initializeCount++;
    if (throwOnInitialize) throw StateError('SDK initialization failed');
  }

  @override
  Future<bool> privacyOptionsRequired() async => privacyRequired;

  @override
  Future<void> refreshConsentAndShowRequiredForm() async {
    refreshCount++;
    if (throwOnRefresh) throw StateError('offline');
    await refreshGate?.future;
  }

  @override
  Future<void> showPrivacyOptions() async {
    optionsCount++;
    await optionsGate?.future;
  }
}
