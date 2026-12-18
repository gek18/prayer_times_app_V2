import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
// Use the plugin's codec to exercise the actual BannerAd.load channel.
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ad_instance_manager.dart'
    show instanceManager;
import 'package:prayer_times_app/core/services/ads_consent_coordinator.dart';
import 'package:prayer_times_app/presentation/widgets/prayer_banner_ad.dart';

class _NoFill extends LoadAdError {
  _NoFill() : super(3, 'com.google.android.gms.ads', 'No fill', null);
}

void main() {
  late BannerAd requested;
  late AdsConsentCoordinator consent;
  late List<AdSize> loads;
  late List<int> disposed;
  var failFirst = false;

  setUp(() {
    loads = [];
    disposed = [];
    failFirst = false;
    consent = AdsConsentCoordinator(
        platform: GoogleConsentPlatform(
      configurePrivacyBeforeConsent: () async {},
      requestConsentInfoUpdate: (_, success, failure) => success(),
      readConsentStatus: () async => ConsentStatus.notRequired,
      readCanRequestAds: () async => true,
      readPrivacyOptionsRequired: () async => false,
      initializeAds: () async {},
    ));
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(instanceManager.channel, (call) async {
      switch (call.method) {
        case 'AdSize#getAnchoredAdaptiveBannerAdSize':
          return 52;
        case 'loadBannerAd':
          requested =
              instanceManager.adFor(call.arguments['adId'] as int) as BannerAd;
          loads.add(call.arguments['size'] as AdSize);
          if (failFirst && loads.length == 1) {
            throw PlatformException(code: 'temporary');
          }
          break;
        case 'disposeAd':
          disposed.add(call.arguments['adId'] as int);
          break;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(instanceManager.channel, null);
      consent.dispose();
    });
  });

  Widget banner(double width) => ProviderScope(
        overrides: [adsConsentCoordinatorProvider.overrideWithValue(consent)],
        child: Center(
            child: SizedBox(
                width: width,
                child: const AdaptivePrayerBanner(adUnitId: 'test'))),
      );

  testWidgets('no fill releases the banner and retries in foreground',
      (tester) async {
    await tester.pumpWidget(banner(320));
    await tester.pump();
    requested.listener.onAdFailedToLoad!(requested, _NoFill());
    await tester.pump();
    expect(disposed, hasLength(1));
    expect(loads, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    expect(loads, hasLength(2));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('recovers from async platform failure without parallel loads',
      (tester) async {
    failFirst = true;
    await tester.pumpWidget(banner(360));
    await tester.pump();
    expect(loads, hasLength(1));
    expect(disposed, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    expect(loads, hasLength(2));
    await tester.pump(const Duration(seconds: 10));
    expect(loads, hasLength(2));
    await tester.pumpWidget(const SizedBox());
    expect(disposed, hasLength(2));
  });

  testWidgets('iOS uses available banner width after home margins',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await tester.pumpWidget(banner(388));
      await tester.pump();
      expect(loads.single.width, 388);
      // The plugin codec omits adaptive height on the native-bound channel.
      expect(requested.size.height, 52);
      await tester.pumpWidget(const SizedBox());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('uses actual available width and replaces pending ad on resize',
      (tester) async {
    await tester.pumpWidget(banner(288));
    await tester.pump();
    expect(loads.single.width, 288);
    await tester.pumpWidget(banner(370));
    await tester.pump();
    expect(loads.last.width, 370);
    expect(disposed, hasLength(1));
    await tester.pumpWidget(banner(370));
    expect(loads, hasLength(2));
    await tester.pumpWidget(const SizedBox());
  });
}
