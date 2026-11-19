import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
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

  @override
  void initState() {
    super.initState();
    unawaited(_loadBanner());
  }

  Future<void> _loadBanner() async {
    final unitId = widget.adUnitId;
    if (unitId == null) {
      debugPrint(
          '[AdMob] banner platform=${Platform.operatingSystem} unavailable');
      return;
    }
    final sdkReady = await ref.read(mobileAdsReadinessProvider.future);
    if (!mounted) return;
    if (!sdkReady) {
      debugPrint(
        '[AdMob] banner platform=${Platform.operatingSystem} skipped; SDK unavailable',
      );
      return;
    }

    final ad = BannerAd(
      size: AdSize.banner,
      adUnitId: unitId,
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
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
          ad.dispose();
          debugPrint(
              '[AdMob] banner platform=${Platform.operatingSystem} load_failed code=${error.code} domain=${error.domain} message=${error.message}');
        },
      ),
      request: const AdRequest(),
    );

    ad.load();
  }

  @override
  void dispose() {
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
