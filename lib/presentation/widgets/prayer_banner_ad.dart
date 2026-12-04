import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:prayer_times_app/core/config/ad_config.dart';
import 'package:prayer_times_app/core/services/ads_consent_coordinator.dart';

class BannerRetryController {
  BannerRetryController({
    required this.canRetry,
    required this.onRetry,
    List<Duration> delays = const <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
    ],
  }) : _delays = delays;

  final bool Function() canRetry;
  final void Function() onRetry;
  final List<Duration> _delays;
  Timer? _timer;
  int _attempt = 0;
  bool _disposed = false;

  void schedule() {
    if (_disposed ||
        _timer != null ||
        !canRetry() ||
        _attempt >= _delays.length) {
      return;
    }
    final delay = _delays[_attempt++];
    _timer = Timer(delay, () {
      _timer = null;
      if (!_disposed && canRetry()) onRetry();
    });
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  void reset() {
    cancel();
    _attempt = 0;
  }

  void dispose() {
    cancel();
    _disposed = true;
  }
}

class PrayerBannerAd extends ConsumerStatefulWidget {
  final String? adUnitId;
  const PrayerBannerAd({super.key, required this.adUnitId});

  @override
  ConsumerState<PrayerBannerAd> createState() => _PrayerBannerAdState();
}

class _PrayerBannerAdState extends ConsumerState<PrayerBannerAd>
    with WidgetsBindingObserver {
  BannerAd? _bannerAd;
  bool _isLoaded = false;
  bool _loading = false;
  bool _isInForeground = true;
  int _loadGeneration = 0;
  int? _activeRequestGeneration;
  late final BannerRetryController _retry;
  late final AdsConsentCoordinator _consent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _consent = ref.read(adsConsentCoordinatorProvider);
    _retry = BannerRetryController(
      canRetry: () => mounted && _isInForeground && _consent.consentAllowsAds,
      onRetry: () => unawaited(
        _loadBanner(ensureReadiness: !_consent.adsAuthorized),
      ),
    );
    _consent.addListener(_consentChanged);
    unawaited(_loadBanner());
  }

  void _consentChanged() {
    if (!_consent.adsAuthorized) {
      _loadGeneration++;
      _retry.reset();
      _bannerAd?.dispose();
      _bannerAd = null;
      if (mounted) setState(() => _isLoaded = false);
      if (_consent.consentAllowsAds) _retry.schedule();
    } else {
      unawaited(_loadBanner(ensureReadiness: false));
    }
  }

  Future<void> _loadBanner({bool ensureReadiness = true}) async {
    final unitId = widget.adUnitId;
    if (!mounted || unitId == null || _loading || _bannerAd != null) {
      if (unitId == null) {
        developer.log(
          '[AdMob] banner platform=${Platform.operatingSystem} unavailable test_mode=${AdConfig.testMode}',
        );
      }
      return;
    }
    _loading = true;
    final generation = ++_loadGeneration;
    _activeRequestGeneration = generation;
    var sdkReady = _consent.adsAuthorized;
    if (ensureReadiness || !sdkReady) {
      try {
        sdkReady = await _consent.start();
      } catch (error, stackTrace) {
        developer.log(
          '[AdMob] banner readiness failed test_mode=${AdConfig.testMode}',
          stackTrace: stackTrace,
        );
        sdkReady = false;
      }
    }
    if (!mounted || generation != _loadGeneration) {
      _finishStaleRequest(generation);
      return;
    }
    if (!sdkReady || !_consent.adsAuthorized) {
      _loading = false;
      _activeRequestGeneration = null;
      developer.log('[AdMob] banner skipped; SDK not ready or consent denied');
      if (_consent.consentAllowsAds) _scheduleRetry(generation);
      return;
    }

    late final BannerAd ad;
    ad = BannerAd(
      size: AdSize.banner,
      adUnitId: unitId,
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted ||
              !_consent.adsAuthorized ||
              generation != _loadGeneration) {
            ad.dispose();
            _finishStaleRequest(generation);
            return;
          }
          _loadGeneration++;
          _loading = false;
          _activeRequestGeneration = null;
          _retry.reset();
          developer.log(
            '[AdMob] banner platform=${Platform.operatingSystem} loaded test_mode=${AdConfig.testMode}',
          );
          setState(() {
            _bannerAd = ad as BannerAd;
            _isLoaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          if (!mounted || generation != _loadGeneration) {
            ad.dispose();
            _finishStaleRequest(generation);
            return;
          }
          _loadGeneration++;
          _loading = false;
          _activeRequestGeneration = null;
          ad.dispose();
          developer.log(
            '[AdMob] banner platform=${Platform.operatingSystem} load_failed code=${error.code} domain=${error.domain} test_mode=${AdConfig.testMode}',
          );
          _scheduleRetry(_loadGeneration);
        },
      ),
      request: AdConfig.request,
    );

    try {
      ad.load();
    } catch (error, stackTrace) {
      if (generation != _loadGeneration) {
        _finishStaleRequest(generation);
        return;
      }
      _loadGeneration++;
      _loading = false;
      _activeRequestGeneration = null;
      ad.dispose();
      developer.log(
        '[AdMob] banner load request failed test_mode=${AdConfig.testMode}',
        stackTrace: stackTrace,
      );
      _scheduleRetry(_loadGeneration);
    }
  }

  void _scheduleRetry(int generation) {
    if (generation == _loadGeneration) _retry.schedule();
  }

  void _finishStaleRequest(int generation) {
    if (_activeRequestGeneration != generation) return;
    _activeRequestGeneration = null;
    _loading = false;
    if (mounted && _bannerAd == null) {
      if (_consent.adsAuthorized) {
        unawaited(_loadBanner(ensureReadiness: false));
      } else if (_consent.consentAllowsAds) {
        _retry.schedule();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isInForeground = state == AppLifecycleState.resumed;
    if (state != AppLifecycleState.resumed) {
      _retry.cancel();
      return;
    }
    if (_bannerAd == null && !_loading && _consent.adsAuthorized) {
      unawaited(_loadBanner());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loadGeneration++;
    _retry.dispose();
    _consent.removeListener(_consentChanged);
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isLoaded || _bannerAd == null) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      width: _bannerAd!.size.width.toDouble(),
      height: _bannerAd!.size.height.toDouble(),
      child: AdWidget(ad: _bannerAd!),
    );
  }
}
