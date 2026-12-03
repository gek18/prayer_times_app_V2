import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

final adsConsentCoordinatorProvider = Provider<AdsConsentCoordinator>((ref) {
  final coordinator = AdsConsentCoordinator(platform: GoogleConsentPlatform());
  ref.onDispose(coordinator.dispose);
  return coordinator;
});

abstract interface class AdsConsentPlatform {
  Future<void> refreshConsentAndShowRequiredForm();

  Future<bool> canRequestAds();

  Future<bool> privacyOptionsRequired();

  Future<void> showPrivacyOptions();

  Future<void> initializeAds();
}

/// Serializes UMP and Mobile Ads work and grants only non-personalized ads.
class AdsConsentCoordinator extends ChangeNotifier {
  AdsConsentCoordinator({required AdsConsentPlatform platform})
      : _platform = platform;

  final AdsConsentPlatform _platform;
  Future<bool>? _startOperation;
  Future<void>? _sdkInitialization;
  Future<void>? _privacyOptionsOperation;
  bool _adsAuthorized = false;
  bool _privacyOptionsAvailable = false;
  bool _disposed = false;

  bool get adsAuthorized => _adsAuthorized;
  bool get privacyOptionsAvailable => _privacyOptionsAvailable;

  Future<bool> start() => _startOperation ??= _start();

  Future<bool> _start() async {
    try {
      await _platform.refreshConsentAndShowRequiredForm();
    } catch (error) {
      developer.log('[UMP] consent refresh failed: $error');
    }

    try {
      _privacyOptionsAvailable = await _platform
          .privacyOptionsRequired()
          .timeout(const Duration(seconds: 3));
    } catch (error) {
      _privacyOptionsAvailable = false;
      developer.log('[UMP] privacy options status unavailable: $error');
    }

    var mayRequestAds = false;
    try {
      mayRequestAds =
          await _platform.canRequestAds().timeout(const Duration(seconds: 3));
    } catch (error) {
      developer.log('[UMP] ad authorization unavailable: $error');
    }
    if (!mayRequestAds || _disposed) {
      _setAdsAuthorized(false);
      return false;
    }

    try {
      await _initializeAds();
      _setAdsAuthorized(true);
      return true;
    } catch (error) {
      developer.log('[AdMob] initialization failed: $error');
      _setAdsAuthorized(false);
      return false;
    }
  }

  Future<void> showPrivacyOptions() {
    return _privacyOptionsOperation ??= _showPrivacyOptions().whenComplete(
      () => _privacyOptionsOperation = null,
    );
  }

  Future<void> _showPrivacyOptions() async {
    if (!_privacyOptionsAvailable) return;
    try {
      await _platform.showPrivacyOptions();
    } catch (error) {
      developer.log('[UMP] privacy options form failed: $error');
    }

    var mayRequestAds = false;
    try {
      mayRequestAds = await _platform.canRequestAds();
    } catch (error) {
      developer.log('[UMP] ad authorization refresh failed: $error');
    }
    // Do not reinitialize the SDK after privacy choices change. Revocation
    // immediately disposes preloaded ads and prevents future requests.
    if (mayRequestAds && !_disposed) {
      try {
        await _initializeAds();
        _setAdsAuthorized(true);
      } catch (error) {
        developer.log('[AdMob] initialization failed: $error');
        _setAdsAuthorized(false);
      }
    } else {
      _setAdsAuthorized(false);
    }
  }

  Future<void> _initializeAds() => _sdkInitialization ??=
      _platform.initializeAds().timeout(const Duration(seconds: 8));

  void _setAdsAuthorized(bool value) {
    if (_adsAuthorized == value || _disposed) return;
    _adsAuthorized = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class GoogleConsentPlatform implements AdsConsentPlatform {
  @override
  Future<void> refreshConsentAndShowRequiredForm() async {
    final update = Completer<void>();
    var updateTimedOut = false;
    final updateTimeout = Timer(const Duration(seconds: 8), () {
      updateTimedOut = true;
      if (!update.isCompleted) {
        update.completeError(TimeoutException('UMP consent update timed out'));
      }
    });
    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          updateTimeout.cancel();
          if (updateTimedOut) return;
          ConsentForm.loadAndShowConsentFormIfRequired((error) {
            if (error != null) {
              developer.log('[UMP] consent form failed: ${error.message}');
            }
            if (!update.isCompleted) update.complete();
          });
        },
        (error) {
          updateTimeout.cancel();
          developer.log(
            '[UMP] consent information update failed: ${error.message}',
          );
          if (!update.isCompleted) {
            update.completeError(StateError(error.message));
          }
        },
      );
    } catch (error) {
      updateTimeout.cancel();
      if (!update.isCompleted) update.completeError(error);
    }
    return update.future;
  }

  @override
  Future<bool> canRequestAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<bool> privacyOptionsRequired() async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  @override
  Future<void> showPrivacyOptions() {
    final completed = Completer<void>();
    ConsentForm.showPrivacyOptionsForm((error) {
      if (error == null) {
        completed.complete();
      } else {
        completed.completeError(StateError(error.message));
      }
    });
    return completed.future;
  }

  @override
  Future<void> initializeAds() async {
    await MobileAds.instance.updateRequestConfiguration(
      RequestConfiguration(
        tagForChildDirectedTreatment: TagForChildDirectedTreatment.no,
      ),
    );
    await MobileAds.instance.initialize();
  }
}
