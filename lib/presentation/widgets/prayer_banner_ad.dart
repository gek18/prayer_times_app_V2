import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:prayer_times_app/core/config/ad_config.dart';
import 'package:prayer_times_app/core/services/ads_consent_coordinator.dart';
import 'package:prayer_times_app/core/services/interstitial_ad_manager.dart';

class PrayerBannerAd extends ConsumerStatefulWidget {
  final String? adUnitId;
  const PrayerBannerAd({super.key, required this.adUnitId});

  @override
  ConsumerState<PrayerBannerAd> createState() => _PrayerBannerAdState();
}

class _PrayerBannerAdState extends ConsumerState<PrayerBannerAd> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;
  bool _loading = false;
  int _loadGeneration = 0;
  late final AdsConsentCoordinator _consent;

  @override
  void initState() {
    super.initState();
    _consent = ref.read(adsConsentCoordinatorProvider);
    _consent.addListener(_consentChanged);
    unawaited(_loadBanner());
  }

  void _consentChanged() {
    if (!_consent.adsAuthorized) {
      _loadGeneration++;
      _loading = false;
      _bannerAd?.dispose();
      _bannerAd = null;
      if (mounted) setState(() => _isLoaded = false);
    } else {
      unawaited(_loadBanner());
    }
  }

  Future<void> _loadBanner() async {
    final unitId = widget.adUnitId;
    if (unitId == null || _loading || _bannerAd != null) {
      debugPrint(
          '[AdMob] banner platform=${Platform.operatingSystem} unavailable');
      return;
    }
    _loading = true;
    final sdkReady = await ref.read(mobileAdsReadinessProvider.future);
    if (!mounted) return;
    if (!sdkReady || !_consent.adsAuthorized) {
      _loading = false;
      debugPrint(
        '[AdMob] banner platform=${Platform.operatingSystem} skipped; SDK unavailable',
      );
      return;
    }
    final generation = ++_loadGeneration;

    final ad = BannerAd(
      size: AdSize.banner,
      adUnitId: unitId,
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          _loading = false;
          if (!mounted ||
              !_consent.adsAuthorized ||
              generation != _loadGeneration) {
            ad.dispose();
            return;
          }
          debugPrint(
              '[AdMob] banner platform=${Platform.operatingSystem} loaded');
          setState(() {
            _bannerAd = ad as BannerAd;
            _isLoaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          _loading = false;
          ad.dispose();
          debugPrint(
              '[AdMob] banner platform=${Platform.operatingSystem} load_failed code=${error.code} domain=${error.domain} message=${error.message}');
        },
      ),
      request: AdConfig.request,
    );

    ad.load();
  }

  @override
  void dispose() {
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
