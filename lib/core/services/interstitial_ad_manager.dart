import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io' show Platform;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:prayer_times_app/core/config/ad_config.dart';
import 'package:prayer_times_app/core/services/ads_consent_coordinator.dart';

final mobileAdsReadinessProvider = FutureProvider<bool>(
  (ref) => ref.read(adsConsentCoordinatorProvider).start(),
);

final interstitialAdManagerProvider = Provider<InterstitialAdManager>((ref) {
  final coordinator = ref.read(adsConsentCoordinatorProvider);
  final manager = InterstitialAdManager(
    readiness: ref.read(mobileAdsReadinessProvider.future),
    coordinator: coordinator,
    loader: GoogleInterstitialAdLoader(),
    adUnitId: AdConfig.interstitialUnitIdFor(AdPlacement.hisnAlMuslim),
  );
  ref.onDispose(manager.dispose);
  return manager;
});

abstract interface class InterstitialAdHandle {
  Future<void> show();

  void dispose();
}

abstract interface class InterstitialAdLoader {
  Future<InterstitialAdHandle?> load(String adUnitId);
}

class InterstitialAdManager with WidgetsBindingObserver {
  InterstitialAdManager({
    required Future<bool> readiness,
    AdsConsentCoordinator? coordinator,
    required InterstitialAdLoader loader,
    required String? adUnitId,
  })  : _readiness = readiness,
        _loader = loader,
        _adUnitId = adUnitId,
        _coordinator = coordinator {
    WidgetsBinding.instance.addObserver(this);
    _coordinator?.addListener(_authorizationChanged);
  }

  final Future<bool> _readiness;
  final InterstitialAdLoader _loader;
  final String? _adUnitId;
  final AdsConsentCoordinator? _coordinator;
  Future<void>? _startOperation;
  InterstitialAdHandle? _readyAd;
  InterstitialAdHandle? _activeAd;
  bool _started = false;
  bool _sdkReady = false;
  bool _loading = false;
  bool _handlingNavigation = false;
  bool _skipNextReadyAd = false;
  bool _disposed = false;
  bool get _adsAuthorized => _coordinator?.adsAuthorized ?? true;

  void _authorizationChanged() {
    if (!_adsAuthorized) {
      _readyAd?.dispose();
      _readyAd = null;
      _activeAd?.dispose();
      _activeAd = null;
      return;
    }
    _sdkReady = true;
    if (_started) unawaited(_preload());
  }

  Future<void> start() => _startOperation ??= _start();

  Future<void> _start() async {
    _started = true;
    _sdkReady = await _readiness;
    if (!_sdkReady || !_adsAuthorized || _disposed) return;
    await _preload();
  }

  Future<void> _preload() async {
    final adUnitId = _adUnitId;
    if (_disposed ||
        !_sdkReady ||
        !_adsAuthorized ||
        _loading ||
        _readyAd != null) {
      return;
    }
    if (adUnitId == null) {
      developer.log(
        '[AdMob] interstitial platform=${Platform.operatingSystem} unavailable',
      );
      return;
    }

    _loading = true;
    try {
      final ad = await _loader.load(adUnitId);
      if (_disposed || !_adsAuthorized) {
        ad?.dispose();
      } else {
        _readyAd = ad;
      }
    } catch (error, stackTrace) {
      developer.log(
        '[AdMob] interstitial platform=${Platform.operatingSystem} load_failed: $error',
        stackTrace: stackTrace,
      );
    } finally {
      _loading = false;
    }
  }

  Future<void> navigate({required Future<void> Function() pushPage}) async {
    if (_disposed || _handlingNavigation) return;
    _handlingNavigation = true;
    try {
      final ad = _readyAd;
      if (ad != null && _adsAuthorized && !_skipNextReadyAd) {
        _readyAd = null;
        _activeAd = ad;
        try {
          await ad.show();
        } catch (error, stackTrace) {
          developer.log(
            '[AdMob] interstitial platform=${Platform.operatingSystem} show_failed: $error',
            stackTrace: stackTrace,
          );
        } finally {
          ad.dispose();
          if (identical(_activeAd, ad)) _activeAd = null;
          _skipNextReadyAd = true;
          if (_adsAuthorized) unawaited(_preload());
        }
      } else if (_skipNextReadyAd && ad != null) {
        _skipNextReadyAd = false;
      }

      await pushPage();
    } finally {
      _handlingNavigation = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _started &&
        _sdkReady &&
        !_disposed) {
      unawaited(_preload());
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _coordinator?.removeListener(_authorizationChanged);
    _readyAd?.dispose();
    _readyAd = null;
    _activeAd?.dispose();
    _activeAd = null;
  }
}

class GoogleInterstitialAdLoader implements InterstitialAdLoader {
  @override
  Future<InterstitialAdHandle?> load(String adUnitId) {
    final completer = Completer<InterstitialAdHandle?>();
    InterstitialAd.load(
      adUnitId: adUnitId,
      request: AdConfig.request,
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          developer.log(
            '[AdMob] interstitial platform=${Platform.operatingSystem} loaded',
          );
          if (completer.isCompleted) {
            ad.dispose();
          } else {
            completer.complete(_GoogleInterstitialAdHandle(ad));
          }
        },
        onAdFailedToLoad: (error) {
          developer.log(
            '[AdMob] interstitial platform=${Platform.operatingSystem} load_failed code=${error.code} domain=${error.domain} message=${error.message}',
          );
          if (!completer.isCompleted) completer.complete(null);
        },
      ),
    );
    return completer.future;
  }
}

class _GoogleInterstitialAdHandle implements InterstitialAdHandle {
  _GoogleInterstitialAdHandle(this._ad);

  final InterstitialAd _ad;
  bool _disposed = false;

  @override
  Future<void> show() {
    final completer = Completer<void>();
    void finish() {
      if (!completer.isCompleted) completer.complete();
    }

    _ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        developer.log(
          '[AdMob] interstitial platform=${Platform.operatingSystem} dismissed',
        );
        finish();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        developer.log(
          '[AdMob] interstitial platform=${Platform.operatingSystem} show_failed code=${error.code} domain=${error.domain} message=${error.message}',
        );
        finish();
      },
    );
    try {
      unawaited(
        _ad.show().then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) {
            developer.log(
              '[AdMob] interstitial platform=${Platform.operatingSystem} show_failed: $error',
              stackTrace: stackTrace,
            );
            finish();
          },
        ),
      );
    } catch (error, stackTrace) {
      developer.log(
        '[AdMob] interstitial platform=${Platform.operatingSystem} show_failed: $error',
        stackTrace: stackTrace,
      );
      finish();
    }
    return completer.future;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _ad.dispose();
  }
}
