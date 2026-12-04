import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:prayer_times_app/core/config/ad_config.dart';
import 'package:prayer_times_app/core/services/native_dialog_coordinator.dart';

final adsConsentCoordinatorProvider = Provider<AdsConsentCoordinator>((ref) {
  final coordinator = AdsConsentCoordinator(
    platform: GoogleConsentPlatform(
      dialogCoordinator: ref.read(nativeDialogCoordinatorProvider),
    ),
  );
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

abstract interface class PreConsentAdsPrivacyConfigurator {
  Future<void> configurePrivacyBeforeConsent();
}

class AdsPrivacyConfigurationFailure implements Exception {
  const AdsPrivacyConfigurationFailure();
}

abstract interface class NativeConsentOperationAwarePlatform {
  void dispose();

  bool get nativeConsentFormActive;

  void setNativeConsentStateChangedCallback(void Function()? callback);
}

abstract interface class ConsentStatusAwarePlatform {
  Future<ConsentStatus> consentStatus();
}

abstract interface class RecoverableConsentPlatform {
  Future<void> refreshConsentForRecovery();
}

/// Serializes UMP and Mobile Ads work and grants only non-personalized ads.
class AdsConsentCoordinator extends ChangeNotifier {
  AdsConsentCoordinator({
    required AdsConsentPlatform platform,
    this.sdkInitializationTimeout = const Duration(seconds: 8),
  })  : _platform = platform,
        _privacyConfigurationReady =
            platform is! PreConsentAdsPrivacyConfigurator {
    final operationAwarePlatform = _operationAwarePlatform;
    operationAwarePlatform?.setNativeConsentStateChangedCallback(
      _nativeConsentStateChanged,
    );
  }

  final AdsConsentPlatform _platform;
  NativeConsentOperationAwarePlatform? get _operationAwarePlatform =>
      _platform is NativeConsentOperationAwarePlatform
          ? _platform as NativeConsentOperationAwarePlatform
          : null;
  bool get _nativeConsentFormActive =>
      _operationAwarePlatform?.nativeConsentFormActive ?? false;
  ConsentStatusAwarePlatform? get _consentStatusPlatform =>
      _platform is ConsentStatusAwarePlatform
          ? _platform as ConsentStatusAwarePlatform
          : null;
  final Duration sdkInitializationTimeout;
  Future<bool>? _startOperation;
  Future<void>? _sdkInitialization;
  Future<void>? _privacyOptionsOperation;
  bool _adsAuthorized = false;
  bool _sdkInitialized = false;
  bool _privacyOptionsAvailable = false;
  bool _disposed = false;
  bool _hasCompletedReadiness = false;
  bool _authorizationRecheckPending = false;
  bool _authorizationUnresolved = true;
  bool _privacyConfigurationReady;
  bool _privacyConfigurationAttempted = false;
  bool _privacyConfigurationFailed = false;
  Future<void>? _nativeAuthorizationRefresh;

  bool get adsAuthorized =>
      _adsAuthorized &&
      _sdkInitialized &&
      !_nativeConsentFormActive &&
      !_authorizationRecheckPending;
  bool get consentAllowsAds =>
      _adsAuthorized &&
      !_nativeConsentFormActive &&
      !_authorizationRecheckPending;
  bool get canRecoverAds =>
      !_disposed &&
      !_nativeConsentFormActive &&
      !_authorizationRecheckPending &&
      !_privacyConfigurationFailed &&
      (_adsAuthorized || _authorizationUnresolved);
  bool get privacyOptionsAvailable => _privacyOptionsAvailable;
  bool get hasCompletedReadiness => _hasCompletedReadiness;

  Future<bool> start() => _startReadiness(recovering: false);

  Future<bool> recover() => _startReadiness(recovering: true);

  Future<bool> _startReadiness({required bool recovering}) {
    if (_disposed) return Future<bool>.value(false);
    return _startOperation ??= _start(recovering: recovering).whenComplete(() {
      _hasCompletedReadiness = true;
      _startOperation = null;
    });
  }

  Future<bool> _start({required bool recovering}) async {
    final privacyConfigurator = _platform is PreConsentAdsPrivacyConfigurator
        ? _platform as PreConsentAdsPrivacyConfigurator
        : null;
    if (privacyConfigurator != null && !_privacyConfigurationAttempted) {
      _privacyConfigurationAttempted = true;
      try {
        await privacyConfigurator.configurePrivacyBeforeConsent();
        _privacyConfigurationReady = true;
      } catch (error) {
        _privacyConfigurationReady = false;
        _privacyConfigurationFailed = true;
        developer.log(
          '[AdMob] privacy configuration unavailable test_mode=${AdConfig.testMode}',
        );
      }
    }

    var consentRefreshSucceeded = false;
    try {
      final recoverablePlatform = _platform is RecoverableConsentPlatform
          ? _platform as RecoverableConsentPlatform
          : null;
      if (recovering && recoverablePlatform != null) {
        await recoverablePlatform.refreshConsentForRecovery();
      } else {
        await _platform.refreshConsentAndShowRequiredForm();
      }
      consentRefreshSucceeded = true;
    } catch (error) {
      developer.log(
        '[UMP] consent refresh failed test_mode=${AdConfig.testMode}',
      );
    }

    try {
      _privacyOptionsAvailable = await _platform
          .privacyOptionsRequired()
          .timeout(const Duration(seconds: 3));
    } catch (error) {
      _privacyOptionsAvailable = false;
      developer.log(
        '[UMP] privacy options status unavailable test_mode=${AdConfig.testMode}',
      );
    }

    var mayRequestAds = false;
    var authorizationReadSucceeded = false;
    try {
      mayRequestAds =
          await _platform.canRequestAds().timeout(const Duration(seconds: 3));
      authorizationReadSucceeded = true;
    } catch (error) {
      developer.log(
        '[UMP] ad authorization unavailable test_mode=${AdConfig.testMode}',
      );
    }
    if (_disposed || _nativeConsentFormActive) return false;
    ConsentStatus? consentStatus;
    var consentStatusReadSucceeded = _consentStatusPlatform == null;
    try {
      consentStatus = await _consentStatusPlatform
          ?.consentStatus()
          .timeout(const Duration(seconds: 3));
      consentStatusReadSucceeded = _consentStatusPlatform != null;
    } catch (error) {
      consentStatus = null;
    }
    _authorizationUnresolved = !authorizationReadSucceeded ||
        (!consentRefreshSucceeded && !mayRequestAds) ||
        (!mayRequestAds && consentStatus == ConsentStatus.unknown) ||
        (!mayRequestAds && !consentStatusReadSucceeded);
    if (!_privacyConfigurationReady) _authorizationUnresolved = true;
    if (!mayRequestAds || !_privacyConfigurationReady) {
      _setAdsAuthorized(false);
      return false;
    }

    try {
      _setAdsAuthorized(true);
      await _initializeAds();
      return !_disposed;
    } catch (error) {
      developer.log(
        '[AdMob] initialization failed test_mode=${AdConfig.testMode}',
      );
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
      developer.log(
        '[UMP] privacy options form failed test_mode=${AdConfig.testMode}',
      );
    }

    var mayRequestAds = false;
    var authorizationReadSucceeded = false;
    try {
      mayRequestAds = await _platform.canRequestAds();
      authorizationReadSucceeded = true;
    } catch (error) {
      developer.log(
        '[UMP] ad authorization refresh failed test_mode=${AdConfig.testMode}',
      );
    }
    // Do not reinitialize the SDK after privacy choices change. Revocation
    // immediately disposes preloaded ads and prevents future requests.
    if (_disposed || _nativeConsentFormActive) return;
    _authorizationUnresolved = !authorizationReadSucceeded;
    if (mayRequestAds) {
      try {
        _setAdsAuthorized(true);
        await _initializeAds();
      } catch (error) {
        developer.log(
          '[AdMob] initialization failed test_mode=${AdConfig.testMode}',
        );
      }
    } else {
      _setAdsAuthorized(false);
    }
  }

  void _nativeConsentStateChanged() {
    if (_disposed) return;
    _authorizationRecheckPending = true;
    notifyListeners();
    if (!_nativeConsentFormActive && _nativeAuthorizationRefresh == null) {
      _nativeAuthorizationRefresh =
          _refreshAuthorizationAfterNativeOperation().whenComplete(() {
        _nativeAuthorizationRefresh = null;
      });
    }
  }

  Future<void> _refreshAuthorizationAfterNativeOperation() async {
    var mayRequestAds = false;
    var authorizationReadSucceeded = false;
    try {
      mayRequestAds = await _platform.canRequestAds().timeout(
            const Duration(seconds: 3),
          );
      authorizationReadSucceeded = true;
    } catch (error) {
      developer.log(
        '[UMP] authorization refresh after native form failed test_mode=${AdConfig.testMode}',
      );
    }
    if (!_disposed && !_nativeConsentFormActive) {
      _authorizationUnresolved = !authorizationReadSucceeded;
      if (!mayRequestAds) {
        _setAdsAuthorized(false);
      } else {
        _setAdsAuthorized(true);
        try {
          await _initializeAds();
        } catch (error) {
          developer.log(
            '[AdMob] initialization after native consent form failed test_mode=${AdConfig.testMode}',
          );
        }
      }
    }
    _authorizationRecheckPending = !_disposed && _nativeConsentFormActive;
    if (!_disposed) notifyListeners();
  }

  Future<void> _initializeAds() async {
    if (_privacyConfigurationFailed) {
      _setAdsAuthorized(false);
      throw const AdsPrivacyConfigurationFailure();
    }
    if (!_privacyConfigurationReady) {
      throw StateError('Ad privacy configuration is unavailable');
    }
    if (_sdkInitialized) return;
    var operation = _sdkInitialization;
    if (operation == null) {
      final newOperation = _platform.initializeAds();
      _sdkInitialization = newOperation;
      operation = newOperation;
      newOperation.then<void>(
        (_) {
          if (!identical(_sdkInitialization, newOperation)) return;
          _sdkInitialization = null;
          _sdkInitialized = true;
          if (!_disposed) notifyListeners();
          developer.log(
            '[AdMob] sdk_ready=true test_mode=${AdConfig.testMode}',
          );
        },
        onError: (Object error, StackTrace stackTrace) {
          if (identical(_sdkInitialization, newOperation)) {
            _sdkInitialization = null;
          }
          if (error is AdsPrivacyConfigurationFailure) {
            _markPrivacyConfigurationFailed();
          }
        },
      );
    }
    try {
      await operation.timeout(sdkInitializationTimeout);
    } catch (error) {
      if (error is AdsPrivacyConfigurationFailure) {
        _markPrivacyConfigurationFailed();
      }
      rethrow;
    }
  }

  void _markPrivacyConfigurationFailed() {
    _privacyConfigurationFailed = true;
    _setAdsAuthorized(false);
  }

  void _setAdsAuthorized(bool value) {
    if (_disposed) return;
    developer.log(
      '[UMP] consent_status_allows_ads=$value test_mode=${AdConfig.testMode}',
    );
    if (_adsAuthorized == value) return;
    _adsAuthorized = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _operationAwarePlatform?.dispose();
    super.dispose();
  }
}

typedef ConsentInfoUpdateRequest = void Function(
  ConsentRequestParameters parameters,
  void Function() onSuccess,
  void Function(FormError error) onFailure,
);

typedef RequiredConsentFormPresenter = void Function(
  void Function(FormError? error) onComplete,
);

typedef PrivacyConsentFormPresenter = void Function(
  void Function(FormError? error) onComplete,
);

typedef ConsentAuthorizationReader = Future<bool> Function();
typedef ConsentStatusReader = Future<ConsentStatus> Function();
typedef PrivacyOptionsRequirementReader = Future<bool> Function();
typedef AdsSdkInitializer = Future<void> Function();
typedef AdsPrivacyConfigurator = Future<void> Function();

const MethodChannel _androidAdsPrivacyChannel =
    MethodChannel('com.wisam.salatTime/ads_privacy');

Future<void> _configureGoogleAdsPrivacyBeforeConsent() async {
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    await MobileAds.instance.setSameAppKeyEnabled(false);
  }
}

Future<void> _initializeGoogleAdsSdk() async {
  try {
    await MobileAds.instance.updateRequestConfiguration(
      AdConfig.requestConfiguration,
    );
  } catch (_) {
    throw const AdsPrivacyConfigurationFailure();
  }
  await MobileAds.instance.initialize();
  if (defaultTargetPlatform == TargetPlatform.android) {
    try {
      await _androidAdsPrivacyChannel
          .invokeMethod<void>('disablePublisherFirstPartyId');
    } catch (_) {
      throw const AdsPrivacyConfigurationFailure();
    }
  }
}

class GoogleConsentPlatform
    implements
        AdsConsentPlatform,
        PreConsentAdsPrivacyConfigurator,
        NativeConsentOperationAwarePlatform,
        ConsentStatusAwarePlatform,
        RecoverableConsentPlatform {
  GoogleConsentPlatform({
    NativeDialogCoordinator? dialogCoordinator,
    ConsentInfoUpdateRequest? requestConsentInfoUpdate,
    RequiredConsentFormPresenter? showRequiredConsentForm,
    PrivacyConsentFormPresenter? showPrivacyOptionsForm,
    ConsentAuthorizationReader? readCanRequestAds,
    ConsentStatusReader? readConsentStatus,
    PrivacyOptionsRequirementReader? readPrivacyOptionsRequired,
    AdsPrivacyConfigurator? configurePrivacyBeforeConsent,
    AdsSdkInitializer? initializeAds,
    this.consentUpdateTimeout = const Duration(seconds: 8),
  })  : _dialogCoordinator = dialogCoordinator ?? NativeDialogCoordinator(),
        _requestConsentInfoUpdate = requestConsentInfoUpdate ??
            ((parameters, onSuccess, onFailure) =>
                ConsentInformation.instance.requestConsentInfoUpdate(
                  parameters,
                  onSuccess,
                  onFailure,
                )),
        _showRequiredConsentForm = showRequiredConsentForm ??
            ConsentForm.loadAndShowConsentFormIfRequired,
        _showPrivacyOptionsForm =
            showPrivacyOptionsForm ?? ConsentForm.showPrivacyOptionsForm,
        _readCanRequestAds = readCanRequestAds ??
            (() => ConsentInformation.instance.canRequestAds()),
        _readPrivacyOptionsRequired = readPrivacyOptionsRequired ??
            (() async =>
                await ConsentInformation.instance
                    .getPrivacyOptionsRequirementStatus() ==
                PrivacyOptionsRequirementStatus.required),
        _configurePrivacyBeforeConsent = configurePrivacyBeforeConsent ??
            _configureGoogleAdsPrivacyBeforeConsent,
        _readConsentStatus = readConsentStatus ??
            (() => ConsentInformation.instance.getConsentStatus()),
        _initializeAds = initializeAds ?? _initializeGoogleAdsSdk;

  final ConsentInfoUpdateRequest _requestConsentInfoUpdate;
  final RequiredConsentFormPresenter _showRequiredConsentForm;
  final PrivacyConsentFormPresenter _showPrivacyOptionsForm;
  final ConsentAuthorizationReader _readCanRequestAds;
  final ConsentStatusReader _readConsentStatus;
  final PrivacyOptionsRequirementReader _readPrivacyOptionsRequired;
  final AdsPrivacyConfigurator _configurePrivacyBeforeConsent;
  final AdsSdkInitializer _initializeAds;
  final Duration consentUpdateTimeout;
  final NativeDialogCoordinator _dialogCoordinator;
  Future<void>? _consentRefreshOperation;
  Future<void>? _privacyOptionsOperation;
  VoidCallback? _nativeConsentStateChangedCallback;
  bool _nativeFormActive = false;
  bool _requiredConsentFormAttempted = false;
  int _consentUpdateGeneration = 0;
  int? _queuedRequiredFormGeneration;
  bool _disposed = false;

  @override
  bool get nativeConsentFormActive =>
      _nativeFormActive ||
      _queuedRequiredFormGeneration != null ||
      _privacyOptionsOperation != null;

  @override
  void setNativeConsentStateChangedCallback(void Function()? callback) {
    _nativeConsentStateChangedCallback = callback;
  }

  @override
  void dispose() {
    _disposed = true;
    _nativeConsentStateChangedCallback = null;
  }

  @override
  Future<void> configurePrivacyBeforeConsent() =>
      _configurePrivacyBeforeConsent();

  @override
  Future<void> refreshConsentAndShowRequiredForm() async {
    if (_disposed) return;
    final privacyOperation = _privacyOptionsOperation;
    if (privacyOperation != null) {
      await privacyOperation.timeout(consentUpdateTimeout);
      return;
    }

    final existing = _consentRefreshOperation;
    if (existing != null) {
      await existing.timeout(consentUpdateTimeout);
      return;
    }

    final generation = ++_consentUpdateGeneration;
    final operation = _runConsentRefreshAndForm(generation);
    _consentRefreshOperation = operation;
    operation.then<void>(
      (_) => _clearConsentRefresh(operation),
      onError: (Object error, StackTrace stackTrace) =>
          _clearConsentRefresh(operation),
    );
    try {
      await operation.timeout(consentUpdateTimeout);
    } on TimeoutException {
      final formIsActuallyPresented =
          _nativeFormActive && _requiredConsentFormAttempted;
      if (!formIsActuallyPresented &&
          identical(_consentRefreshOperation, operation)) {
        _consentRefreshOperation = null;
        if (_consentUpdateGeneration == generation) {
          _consentUpdateGeneration++;
        }
        if (_queuedRequiredFormGeneration == generation) {
          _queuedRequiredFormGeneration = null;
          _notifyNativeConsentStateChanged();
        }
      }
      rethrow;
    }
  }

  void _clearConsentRefresh(Future<void> operation) {
    if (identical(_consentRefreshOperation, operation)) {
      _consentRefreshOperation = null;
    }
  }

  @override
  Future<void> refreshConsentForRecovery() =>
      refreshConsentAndShowRequiredForm();

  Future<void> _runConsentRefreshAndForm(int generation) {
    final update = Completer<void>();
    var updateCallbackReceived = false;
    try {
      _requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          if (updateCallbackReceived || update.isCompleted) return;
          updateCallbackReceived = true;
          if (generation != _consentUpdateGeneration) {
            update.complete();
            return;
          }
          if (_disposed) {
            update.completeError(StateError('Consent platform disposed'));
            return;
          }
          unawaited(_handleConsentInfoUpdate(update, generation));
        },
        (error) {
          if (updateCallbackReceived || update.isCompleted) return;
          updateCallbackReceived = true;
          if (generation != _consentUpdateGeneration) {
            update.complete();
            return;
          }
          developer.log('[UMP] consent information update failed');
          if (!update.isCompleted) {
            update.completeError(StateError(error.message));
          }
        },
      );
    } catch (error) {
      if (!updateCallbackReceived && !update.isCompleted) {
        update.completeError(error);
      }
    }
    return update.future;
  }

  Future<void> _handleConsentInfoUpdate(
    Completer<void> update,
    int generation,
  ) async {
    if (update.isCompleted) return;
    ConsentStatus status;
    try {
      status = await _readConsentStatus();
    } catch (error) {
      status = ConsentStatus.unknown;
    }
    if (_disposed || generation != _consentUpdateGeneration) {
      if (!update.isCompleted) {
        if (_disposed) {
          update.completeError(StateError('Consent platform disposed'));
        } else {
          update.complete();
        }
      }
      return;
    }
    final shouldPresentForm =
        status == ConsentStatus.required || status == ConsentStatus.unknown;
    if (!shouldPresentForm ||
        _requiredConsentFormAttempted ||
        _queuedRequiredFormGeneration != null) {
      if (!update.isCompleted) update.complete();
      return;
    }
    _queuedRequiredFormGeneration = generation;
    _notifyNativeConsentStateChanged();
    _presentNativeForm(
      _showRequiredConsentForm,
      update,
      '[UMP] consent form failed',
      consentGeneration: generation,
    );
  }

  @override
  Future<bool> canRequestAds() async {
    if (_disposed || nativeConsentFormActive) return false;
    final allowed = await _readCanRequestAds();
    return !_disposed && !nativeConsentFormActive && allowed;
  }

  @override
  Future<ConsentStatus> consentStatus() => _readConsentStatus();

  @override
  Future<bool> privacyOptionsRequired() => _readPrivacyOptionsRequired();

  @override
  Future<void> showPrivacyOptions() {
    if (_disposed) return Future<void>.value();
    final existing = _privacyOptionsOperation;
    if (existing != null) return existing.timeout(consentUpdateTimeout);

    final operation = _runPrivacyOptionsForm();
    _privacyOptionsOperation = operation;
    _notifyNativeConsentStateChanged();
    operation.then<void>(
      (_) => _finishPrivacyOptionsOperation(operation),
      onError: (Object error, StackTrace stackTrace) {
        _finishPrivacyOptionsOperation(operation);
      },
    );
    return operation.timeout(consentUpdateTimeout);
  }

  @override
  Future<void> initializeAds() => _initializeAds();

  Future<void> _runPrivacyOptionsForm() {
    final completed = Completer<void>();
    _presentNativeForm(
      _showPrivacyOptionsForm,
      completed,
      '[UMP] privacy options form failed',
    );
    return completed.future;
  }

  void _presentNativeForm(PrivacyConsentFormPresenter present,
      Completer<void> completed, String errorLog,
      {int? consentGeneration}) {
    if (completed.isCompleted) return;
    unawaited(_dialogCoordinator.run(() async {
      if (_disposed || completed.isCompleted) return;
      if (consentGeneration != null) {
        if (consentGeneration != _consentUpdateGeneration ||
            _requiredConsentFormAttempted) {
          if (_queuedRequiredFormGeneration == consentGeneration) {
            _queuedRequiredFormGeneration = null;
            _notifyNativeConsentStateChanged();
          }
          return;
        }
        if (_queuedRequiredFormGeneration == consentGeneration) {
          _queuedRequiredFormGeneration = null;
          _notifyNativeConsentStateChanged();
        }
        _requiredConsentFormAttempted = true;
      }

      final formCompleted = Completer<void>();
      _setNativeFormActive(true);
      var callbackCompleted = false;
      try {
        present((error) {
          if (callbackCompleted) return;
          callbackCompleted = true;
          _setNativeFormActive(false);
          if (error == null) {
            if (!formCompleted.isCompleted) formCompleted.complete();
          } else {
            developer.log('$errorLog test_mode=${AdConfig.testMode}');
            if (!formCompleted.isCompleted) {
              formCompleted.completeError(StateError(error.message));
            }
          }
        });
      } catch (error) {
        if (!callbackCompleted) {
          callbackCompleted = true;
          _setNativeFormActive(false);
          if (!formCompleted.isCompleted) formCompleted.completeError(error);
        }
      }
      await formCompleted.future;
    }).then<void>(
      (_) {
        if (!completed.isCompleted) completed.complete();
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!completed.isCompleted) completed.completeError(error, stackTrace);
      },
    ));
  }

  void _finishPrivacyOptionsOperation(Future<void> operation) {
    if (!identical(_privacyOptionsOperation, operation)) return;
    _privacyOptionsOperation = null;
    _notifyNativeConsentStateChanged();
  }

  void _setNativeFormActive(bool value) {
    if (_nativeFormActive == value) return;
    _nativeFormActive = value;
    _notifyNativeConsentStateChanged();
  }

  void _notifyNativeConsentStateChanged() {
    _nativeConsentStateChangedCallback?.call();
  }
}
