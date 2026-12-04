import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/core/config/ad_config.dart';

void main() {
  group('AdConfig platform identifiers', () {
    test('test mode follows the explicit build define', () {
      expect(
        AdConfig.testMode,
        const bool.fromEnvironment(
          'ADMOB_TEST_MODE',
          defaultValue: false,
        ),
      );
    });

    test('every configured ad request is explicitly non-personalized', () {
      expect(AdConfig.request.nonPersonalizedAds, isTrue);
    });

    test('global ad content rating stays at G without child targeting', () {
      expect(
        AdConfig.requestConfiguration.maxAdContentRating,
        MaxAdContentRating.g,
      );
      expect(
        AdConfig.requestConfiguration.tagForChildDirectedTreatment,
        isNull,
      );
      expect(
        AdConfig.requestConfiguration.tagForUnderAgeOfConsent,
        isNull,
      );
    });

    test('advertising formats are limited to the approved placements', () {
      expect(AdConfig.bannerPlacements, {AdPlacement.home});
      expect(AdConfig.interstitialPlacements, {AdPlacement.hisnAlMuslim});
      expect(AdConfig.bannerUnitIdFor(AdPlacement.qiblah), isNull);
      expect(AdConfig.interstitialUnitIdFor(AdPlacement.qiblah), isNull);
      expect(AdConfig.bannerUnitIdFor(AdPlacement.hisnAlMuslim), isNull);
      expect(AdConfig.interstitialUnitIdFor(AdPlacement.home), isNull);
    });

    test('selects production unit IDs for each platform', () {
      expect(
        AdConfig.bannerFor(isAndroid: true, isIOS: false, testMode: false),
        'ca-app-pub-7377275238992640/1630852181',
      );
      expect(
        AdConfig.interstitialFor(
            isAndroid: true, isIOS: false, testMode: false),
        'ca-app-pub-7377275238992640/8129422673',
      );
      expect(
        AdConfig.bannerFor(isAndroid: false, isIOS: true, testMode: false),
        'ca-app-pub-7377275238992640/5570303016',
      );
      expect(
        AdConfig.interstitialFor(
            isAndroid: false, isIOS: true, testMode: false),
        'ca-app-pub-7377275238992640/6976764355',
      );
    });

    test('selects Google test unit IDs for each platform', () {
      expect(
        AdConfig.bannerFor(isAndroid: true, isIOS: false, testMode: true),
        'ca-app-pub-3940256099942544/6300978111',
      );
      expect(
        AdConfig.interstitialFor(isAndroid: true, isIOS: false, testMode: true),
        'ca-app-pub-3940256099942544/1033173712',
      );
      expect(
        AdConfig.bannerFor(isAndroid: false, isIOS: true, testMode: true),
        'ca-app-pub-3940256099942544/2934735716',
      );
      expect(
        AdConfig.interstitialFor(isAndroid: false, isIOS: true, testMode: true),
        'ca-app-pub-3940256099942544/4411468910',
      );
    });

    test('returns no unit IDs for unsupported platforms', () {
      expect(
          AdConfig.bannerFor(isAndroid: false, isIOS: false, testMode: false),
          isNull);
      expect(
          AdConfig.interstitialFor(
              isAndroid: false, isIOS: false, testMode: false),
          isNull);
    });
  });
}
