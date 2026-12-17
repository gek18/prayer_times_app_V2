import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:prayer_times_app/core/config/ad_config.dart';
import 'package:prayer_times_app/core/services/ads_consent_coordinator.dart';
import 'package:prayer_times_app/core/services/foreground_ad_recovery.dart';

class BannerRetryController {
  BannerRetryController({
    required this.canRetry,
    required this.onRetry,
    List<Duration> delays = const <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
    ],
    Duration recoveryInterval = const Duration(seconds: 60),
  }) : _recovery = ForegroundAdRecovery(
          canRetry: canRetry,
          onRetry: onRetry,
          fastDelays: delays,
          recoveryInterval: recoveryInterval,
        );

  final bool Function() canRetry;
  final void Function() onRetry;
  final ForegroundAdRecovery _recovery;

  bool get isPending => _recovery.isPending;

  void schedule() => _recovery.schedule();

  void cancel() => _recovery.cancel();

  void retryNow() => _recovery.retryNow();

  void reset() => _recovery.reset();

  void setForeground(bool value) => _recovery.setForeground(value);

  void dispose() => _recovery.dispose();
}

class AdaptivePrayerBanner extends StatelessWidget {
  final String? adUnitId;
  const AdaptivePrayerBanner({super.key, required this.adUnitId});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.hasBoundedWidth
              ? constraints.maxWidth.floor()
              : AdSize.banner.width;
          if (width <= 0) return const SizedBox.shrink();
          final android = Theme.of(context).platform == TargetPlatform.android;
          final adaptiveWidth = android ? width : null;
          return PrayerBannerAd(
            key: ValueKey((
              adUnitId,
              adaptiveWidth,
              MediaQuery.maybeOrientationOf(context)
            )),
            adUnitId: adUnitId,
            width: adaptiveWidth,
          );
        },
      );
}

class PrayerBannerAd extends ConsumerStatefulWidget {
  const PrayerBannerAd({super.key, required this.adUnitId, this.width});
  final String? adUnitId;
  final int? width;

  @override
  ConsumerState<PrayerBannerAd> createState() => _PrayerBannerAdState();
}

class _PrayerBannerAdState extends ConsumerState<PrayerBannerAd>
    with WidgetsBindingObserver {
  BannerAd? _bannerAd;
  BannerAd? _pending;
  bool _isLoaded = false;
  bool _loading = false;
  bool _isInForeground = true;
  bool _permanentLoadFailure = false;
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
      canRetry: () => mounted && _isInForeground && _consent.canRecoverAdLoads,
      onRetry: () => unawaited(_loadBanner(
        ensureReadiness: !_consent.adsAuthorized,
        recoverAuthorization: true,
      )),
    );
    _consent.addListener(_consentChanged);
    unawaited(_loadBanner());
  }

  void _consentChanged() {
    if (!_consent.adsAuthorized) {
      _loadGeneration++;
      _retry.reset();
      _pending?.dispose();
      _pending = null;
      _activeRequestGeneration = null;
      _loading = false;
      _bannerAd?.dispose();
      _bannerAd = null;
      if (mounted) setState(() => _isLoaded = false);
      if (_consent.canRecoverAdLoads) _retry.schedule();
    } else if (_isInForeground) {
      unawaited(_loadBanner(ensureReadiness: false));
    }
  }

  Future<void> _loadBanner({
    bool ensureReadiness = true,
    bool recoverAuthorization = false,
  }) async {
    final unitId = widget.adUnitId;
    if (!mounted ||
        unitId == null ||
        _loading ||
        _bannerAd != null ||
        _permanentLoadFailure) {
      return;
    }
    _loading = true;
    final generation = ++_loadGeneration;
    _activeRequestGeneration = generation;
    var sdkReady = _consent.adsAuthorized;
    if (ensureReadiness || !sdkReady) {
      try {
        sdkReady = await (recoverAuthorization
            ? _consent.recover()
            : _consent.start());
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
    if (!_isInForeground) {
      _loading = false;
      _activeRequestGeneration = null;
      if (_consent.canRecoverAdLoads) _retry.schedule();
      return;
    }
    if (!sdkReady || !_consent.adsAuthorized) {
      _loading = false;
      _activeRequestGeneration = null;
      developer.log('[AdMob] banner skipped; SDK not ready or consent denied');
      if (_consent.canRecoverAdLoads) _scheduleRetry(generation);
      return;
    }

    try {
      final width = widget.width;
      AdSize? size;
      if (width != null) {
        try {
          size = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(
              width);
        } on Exception {
          developer.log('[AdMob] banner adaptive size unavailable');
        }
        if (!mounted || generation != _loadGeneration) return;
        if (!_isInForeground ||
            !_consent.adsAuthorized ||
            (size == null && width < AdSize.banner.width)) {
          _loading = false;
          _activeRequestGeneration = null;
          if (_consent.canRecoverAdLoads) _scheduleRetry(generation);
          return;
        }
      }
      final ad = BannerAd(
        size: size ?? AdSize.banner,
        adUnitId: unitId,
        listener: BannerAdListener(
          onAdImpression: (_) => debugPrint('[AdMob] banner impression'),
          onAdLoaded: (ad) {
            if (!identical(_pending, ad)) return;
            _pending = null;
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
            debugPrint('[AdMob] banner loaded');
            setState(() {
              _bannerAd = ad as BannerAd;
              _isLoaded = true;
            });
          },
          onAdFailedToLoad: (ad, error) {
            if (!identical(_pending, ad)) return;
            _pending = null;
            if (!mounted || generation != _loadGeneration) {
              ad.dispose();
              _finishStaleRequest(generation);
              return;
            }
            _loadGeneration++;
            _loading = false;
            _activeRequestGeneration = null;
            ad.dispose();
            debugPrint(
                '[AdMob] banner load_failed code=${error.code} domain=${error.domain}');
            if (isTransientAdLoadError(error.code)) {
              _scheduleRetry(_loadGeneration);
            } else {
              _permanentLoadFailure = true;
              _retry.reset();
            }
          },
        ),
        request: AdConfig.request,
      );

      _pending = ad;
      debugPrint('[AdMob] banner request ${ad.size.width}x${ad.size.height}');
      await ad.load();
    } catch (error, stackTrace) {
      if (generation != _loadGeneration) {
        _finishStaleRequest(generation);
        return;
      }
      _loadGeneration++;
      _loading = false;
      _activeRequestGeneration = null;
      _pending?.dispose();
      _pending = null;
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
      } else if (_consent.canRecoverAdLoads) {
        _retry.schedule();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isInForeground = state == AppLifecycleState.resumed;
    _isInForeground = isInForeground;
    _retry.setForeground(isInForeground);
    if (state != AppLifecycleState.resumed) {
      return;
    }
    if (_retry.isPending) {
      _retry.retryNow();
    } else if (_bannerAd == null &&
        !_loading &&
        !_permanentLoadFailure &&
        _consent.canRecoverAdLoads) {
      unawaited(_loadBanner());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loadGeneration++;
    _retry.dispose();
    _consent.removeListener(_consentChanged);
    _pending?.dispose();
    _pending = null;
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
