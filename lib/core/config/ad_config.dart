import 'dart:io' show Platform;

/// AdMob identifiers for production and explicit test builds.
abstract final class AdConfig {
  static const bool testMode = bool.fromEnvironment(
    'ADMOB_TEST_MODE',
    defaultValue: false,
  );

  static const _androidBannerProduction =
      'ca-app-pub-7377275238992640/1630852181';
  static const _androidInterstitialProduction =
      'ca-app-pub-7377275238992640/8129422673';
  static const _iosBannerProduction = 'ca-app-pub-7377275238992640/5570303016';
  static const _iosInterstitialProduction =
      'ca-app-pub-7377275238992640/6976764355';
  static const _androidBannerTest = 'ca-app-pub-3940256099942544/6300978111';
  static const _androidInterstitialTest =
      'ca-app-pub-3940256099942544/1033173712';
  static const _iosBannerTest = 'ca-app-pub-3940256099942544/2934735716';
  static const _iosInterstitialTest = 'ca-app-pub-3940256099942544/4411468910';

  static String? bannerFor(
      {required bool isAndroid, required bool isIOS, required bool testMode}) {
    if (isAndroid) {
      return testMode ? _androidBannerTest : _androidBannerProduction;
    }
    if (isIOS) {
      return testMode ? _iosBannerTest : _iosBannerProduction;
    }
    return null;
  }

  static String? interstitialFor(
      {required bool isAndroid, required bool isIOS, required bool testMode}) {
    if (isAndroid) {
      return testMode
          ? _androidInterstitialTest
          : _androidInterstitialProduction;
    }
    if (isIOS) {
      return testMode ? _iosInterstitialTest : _iosInterstitialProduction;
    }
    return null;
  }

  static String? get bannerUnitId => bannerFor(
        isAndroid: Platform.isAndroid,
        isIOS: Platform.isIOS,
        testMode: testMode,
      );

  static String? get interstitialUnitId => interstitialFor(
        isAndroid: Platform.isAndroid,
        isIOS: Platform.isIOS,
        testMode: testMode,
      );
}
