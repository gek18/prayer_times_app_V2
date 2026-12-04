import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io' show Platform;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:prayer_times_app/core/config/ad_config.dart';
import 'package:prayer_times_app/core/services/ads_consent_coordinator.dart';

final mobileAdsReadinessProvider = FutureProvider<bool>((ref) {
  final coordinator = ref.read(adsConsentCoordinatorProvider);
  var previousReadiness = coordinator.adsAuthorized;
  void readinessChanged() {
    final currentReadiness = coordinator.adsAuthorized;
    if (currentReadiness == previousReadiness) return;
    previousReadiness = currentReadiness;
    ref.invalidateSelf();
  }

  coordinator.addListener(readinessChanged);
  ref.onDispose(() => coordinator.removeListener(readinessChanged));
  if (coordinator.hasCompletedReadiness) {
    return Future<bool>.value(coordinator.adsAuthorized);
  }
  return coordinator.start();
});

final interstitialAdManagerProvider = Provider<InterstitialAdManager>((ref) {
  final coordinator = ref.read(adsConsentCoordinatorProvider);
  final manager = InterstitialAdManager(
    readinessCheck: coordinator.start,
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
  static const _readinessRetryDelays = <Duration>[
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
  ];
  InterstitialAdManager({
    Future<bool>? readiness,
    Future<bool> Function()? readinessCheck,
    AdsConsentCoordinator? coordinator,
    required InterstitialAdLoader loader,
    required String? adUnitId,
  })  : _readiness = readiness,
        _readinessCheck = readinessCheck,
        _loader = loader,
        _adUnitId = adUnitId,
        _coordinator = coordinator {
    WidgetsBinding.instance.addObserver(this);
    _coordinator?.addListener(_authorizationChanged);
  }

  final Future<bool>? _readiness;
  final Future<bool> Function()? _readinessCheck;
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
  int _loadGeneration = 0;
  int _readinessRetryCount = 0;
  Timer? _readinessRetryTimer;
  bool get _adsAuthorized => _coordinator?.adsAuthorized ?? true;
  bool get _consentAllowsAds => _coordinator?.consentAllowsAds ?? true;

  void _authorizationChanged() {
    _loadGeneration++;
    if (!_adsAuthorized) {
      _cancelReadinessRetry();
      _readinessRetryCount = 0;
      _readyAd?.dispose();
      _readyAd = null;
      _activeAd?.dispose();
      _activeAd = null;
      if (_started && _consentAllowsAds) _scheduleReadinessRetry();
      return;
    }
    _cancelReadinessRetry();
    _readinessRetryCount = 0;
    _sdkReady = true;
    if (_started) unawaited(_preload());
  }

  Future<void> _recoverAuthorization() async {
    if (_disposed) return;

    bool sdkReady;
    try {
      sdkReady = await (_readinessCheck?.call() ??
          _readiness ??
          Future<bool>.value(false));
    } catch (error, stackTrace) {
      if (_disposed) return;
      _sdkReady = false;
      developer.log(
        '[AdMob] sdk readiness refresh failed test_mode=${AdConfig.testMode}',
        stackTrace: stackTrace,
      );
      if (_consentAllowsAds) _scheduleReadinessRetry();
      return;
    }
    if (_disposed) return;
    _sdkReady = sdkReady;
    if (_sdkReady && _adsAuthorized && !_disposed) {
      _readinessRetryCount = 0;
      await _preload();
    } else if (_consentAllowsAds) {
      _scheduleReadinessRetry();
    }
  }

  Future<void> start() => _startOperation ??= _start().whenComplete(() {
        _startOperation = null;
      });

  Future<void> _start() async {
    _started = true;
    try {
      _sdkReady = await (_readinessCheck?.call() ??
          _readiness ??
          Future<bool>.value(false));
    } catch (error, stackTrace) {
      developer.log(
        '[AdMob] sdk readiness failed test_mode=${AdConfig.testMode}',
        stackTrace: stackTrace,
      );
      _sdkReady = false;
    }
    if (_disposed || !_adsAuthorized) return;
    if (!_sdkReady) {
      if (_consentAllowsAds) _scheduleReadinessRetry();
      return;
    }
    _readinessRetryCount = 0;
    await _preload();
  }

  void _scheduleReadinessRetry() {
    if (_disposed ||
        !_consentAllowsAds ||
        _readinessRetryCount >= _readinessRetryDelays.length ||
        _readinessRetryTimer != null) {
      return;
    }
    final delay = _readinessRetryDelays[_readinessRetryCount++];
    _readinessRetryTimer = Timer(delay, () {
      _readinessRetryTimer = null;
      if (!_disposed && _consentAllowsAds) unawaited(_recoverAuthorization());
    });
  }

  void _cancelReadinessRetry() {
    _readinessRetryTimer?.cancel();
    _readinessRetryTimer = null;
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
    final generation = ++_loadGeneration;
    try {
      final ad = await _loader.load(adUnitId);
      if (_disposed || !_adsAuthorized || generation != _loadGeneration) {
        ad?.dispose();
      } else {
        _readyAd = ad;
      }
    } catch (error, stackTrace) {
      developer.log(
        '[AdMob] interstitial platform=${Platform.operatingSystem} load_failed test_mode=${AdConfig.testMode}',
        stackTrace: stackTrace,
      );
    } finally {
      _loading = false;
      if (generation != _loadGeneration &&
          _started &&
          !_disposed &&
          _adsAuthorized &&
          _readyAd == null) {
        unawaited(_preload());
      }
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
            '[AdMob] interstitial platform=${Platform.operatingSystem} show_failed test_mode=${AdConfig.testMode}',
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
    if (state == AppLifecycleState.resumed && _started && !_disposed) {
      if (_sdkReady) {
        unawaited(_preload());
      } else if (_consentAllowsAds) {
        _readinessRetryCount = 0;
        unawaited(_recoverAuthorization());
      }
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _loadGeneration++;
    _cancelReadinessRetry();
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
            '[AdMob] interstitial platform=${Platform.operatingSystem} loaded test_mode=${AdConfig.testMode}',
          );
          if (completer.isCompleted) {
            ad.dispose();
          } else {
            completer.complete(_GoogleInterstitialAdHandle(ad));
          }
        },
        onAdFailedToLoad: (error) {
          developer.log(
            '[AdMob] interstitial platform=${Platform.operatingSystem} load_failed code=${error.code} domain=${error.domain} test_mode=${AdConfig.testMode}',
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
          '[AdMob] interstitial platform=${Platform.operatingSystem} show_failed code=${error.code} domain=${error.domain} test_mode=${AdConfig.testMode}',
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
              '[AdMob] interstitial platform=${Platform.operatingSystem} show_failed test_mode=${AdConfig.testMode}',
              stackTrace: stackTrace,
            );
            finish();
          },
        ),
      );
    } catch (error, stackTrace) {
      developer.log(
        '[AdMob] interstitial platform=${Platform.operatingSystem} show_failed test_mode=${AdConfig.testMode}',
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
