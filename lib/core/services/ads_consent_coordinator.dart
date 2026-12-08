import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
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

  bool get lastNativeConsentFormFailed;

  void setNativeConsentStateChangedCallback(void Function()? callback);
}

abstract interface class ConsentStatusAwarePlatform {
  Future<ConsentStatus> consentStatus();
}

abstract interface class RecoverableConsentPlatform {
  Future<void> refreshConsentForRecovery();
}

abstract interface class ConsentRecoveryScheduler {
  bool get isScheduled;

  void schedule(Duration delay, VoidCallback callback);

  void cancel();
}

class TimerConsentRecoveryScheduler implements ConsentRecoveryScheduler {
  Timer? _timer;

  @override
  bool get isScheduled => _timer?.isActive ?? false;

  @override
  void schedule(Duration delay, VoidCallback callback) {
    cancel();
    _timer = Timer(delay, () {
      _timer = null;
      callback();
    });
  }

  @override
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Serializes UMP and Mobile Ads work and grants only non-personalized ads.
class AdsConsentCoordinator extends ChangeNotifier with WidgetsBindingObserver {
  AdsConsentCoordinator({
    required AdsConsentPlatform platform,
    this.sdkInitializationTimeout = const Duration(seconds: 8),
    ConsentRecoveryScheduler? recoveryScheduler,
    this.consentRecoveryDelays = const <Duration>[
      Duration(seconds: 30),
      Duration(seconds: 120),
      Duration(seconds: 300),
    ],
  })  : _platform = platform,
        _recoveryScheduler =
            recoveryScheduler ?? TimerConsentRecoveryScheduler(),
        _privacyConfigurationReady =
            platform is! PreConsentAdsPrivacyConfigurator {
    WidgetsBinding.instance.addObserver(this);
    final operationAwarePlatform = _operationAwarePlatform;
    operationAwarePlatform?.setNativeConsentStateChangedCallback(
      _nativeConsentStateChanged,
    );
  }

  final AdsConsentPlatform _platform;
  final ConsentRecoveryScheduler _recoveryScheduler;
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
  final List<Duration> consentRecoveryDelays;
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
  bool _privacyChoiceUnresolved = false;
  bool _isInForeground = true;
  bool _resumeRecoveryUsed = false;
  bool _consentRefreshPending = false;
  bool _hasPendingConsentRetry = false;
  Duration? _pendingConsentRetryDelay;
  int _consentRetryIndex = 0;
  int _authorizationGeneration = 0;
  bool _privacyConfigurationReady;
  bool _privacyConfigurationAttempted = false;
  bool _privacyConfigurationFailed = false;
  Future<void>? _nativeAuthorizationRefresh;
  bool _nativeAuthorizationRefreshRequested = false;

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
  bool get canRecoverAdLoads =>
      !_disposed &&
      !_nativeConsentFormActive &&
      !_authorizationRecheckPending &&
      !_privacyConfigurationFailed &&
      _adsAuthorized;
  bool get privacyOptionsAvailable => _privacyOptionsAvailable;
  bool get hasCompletedReadiness => _hasCompletedReadiness;

  Future<bool> start() {
    if (_hasCompletedReadiness && _startOperation == null) {
      if (_adsAuthorized && !_sdkInitialized) return recover();
      return Future<bool>.value(adsAuthorized);
    }
    return _startReadiness(recovering: false);
  }

  /// Recovers SDK initialization for authorized ad loads without refreshing UMP.
  Future<bool> recover() async {
    if (_disposed) return false;
    final operation = _startOperation;
    if (operation != null) return operation;
    if (!_adsAuthorized || _authorizationUnresolved) return false;
    try {
      await _initializeAds();
      return adsAuthorized;
    } catch (error) {
      developer.log(
        '[AdMob] initialization recovery failed test_mode=${AdConfig.testMode}',
      );
      return false;
    }
  }

  Future<bool> _startReadiness({required bool recovering}) {
    if (_disposed) return Future<bool>.value(false);
    return _startOperation ??= _start(recovering: recovering).whenComplete(() {
      _hasCompletedReadiness = true;
      _startOperation = null;
      if (!_disposed &&
          _nativeAuthorizationRefreshRequested &&
          !_nativeConsentFormActive) {
        _nativeAuthorizationRefreshRequested = false;
        _nativeConsentStateChanged();
      }
    });
  }

  Future<bool> _start({required bool recovering}) async {
    final generation = ++_authorizationGeneration;
    _authorizationRecheckPending = false;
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

    var privacyOptionsStatusReadSucceeded = false;
    try {
      _privacyOptionsAvailable = await _platform
          .privacyOptionsRequired()
          .timeout(const Duration(seconds: 3));
      privacyOptionsStatusReadSucceeded = true;
    } catch (error) {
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
    if (_disposed ||
        _nativeConsentFormActive ||
        generation != _authorizationGeneration) {
      return false;
    }
    ConsentStatus? consentStatus;
    var consentStatusReadSucceeded = true;
    if (_consentStatusPlatform != null) {
      try {
        consentStatus = await _consentStatusPlatform
            ?.consentStatus()
            .timeout(const Duration(seconds: 3));
      } catch (error) {
        consentStatusReadSucceeded = false;
      }
    }
    if (_disposed ||
        _nativeConsentFormActive ||
        generation != _authorizationGeneration) {
      return false;
    }
    if (consentRefreshSucceeded &&
        _hasKnownResolvedUmpState(
          optionsStatusReadSucceeded: privacyOptionsStatusReadSucceeded,
          authorizationReadSucceeded: authorizationReadSucceeded,
          consentStatusReadSucceeded: consentStatusReadSucceeded,
          consentStatus: consentStatus,
        )) {
      _privacyChoiceUnresolved = false;
    }
    _authorizationUnresolved = !privacyOptionsStatusReadSucceeded ||
        !authorizationReadSucceeded ||
        (!consentRefreshSucceeded && !mayRequestAds) ||
        consentStatus == ConsentStatus.required ||
        (!mayRequestAds && consentStatus == ConsentStatus.unknown) ||
        (!mayRequestAds && !consentStatusReadSucceeded) ||
        _privacyChoiceUnresolved;
    if (!_privacyConfigurationReady) _authorizationUnresolved = true;
    // An intermediate success (update, or cached authorization) must not
    // refill the 30/120/300 budget while required forms, privacy-options reads
    // or a user choice remain unresolved; only resolved state resets it.
    if (!consentRefreshSucceeded &&
        mayRequestAds &&
        !_privacyChoiceUnresolved) {
      _consentRefreshPending = true;
      if (!_authorizationUnresolved) {
        _cancelConsentRecoveryTimer();
        _hasPendingConsentRetry = false;
        _pendingConsentRetryDelay = null;
        _consentRetryIndex = 0;
      }
    } else if (consentRefreshSucceeded) {
      _consentRefreshPending = false;
      if (!_authorizationUnresolved) _resetConsentRecovery();
    }
    if (!mayRequestAds ||
        consentStatus == ConsentStatus.required ||
        !_privacyConfigurationReady ||
        !privacyOptionsStatusReadSucceeded ||
        _privacyChoiceUnresolved) {
      _authorizationRecheckPending = false;
      _setAdsAuthorized(false);
      if (_authorizationUnresolved) {
        _scheduleConsentRecovery();
      } else {
        _resetConsentRecovery();
      }
      return false;
    }

    try {
      _authorizationRecheckPending = false;
      _setAdsAuthorized(true);
      await _initializeAds();
      return !_disposed &&
          generation == _authorizationGeneration &&
          adsAuthorized;
    } catch (error) {
      developer.log(
        '[AdMob] initialization failed test_mode=${AdConfig.testMode}',
      );
      return false;
    }
  }

  Future<void> showPrivacyOptions() {
    final existing = _privacyOptionsOperation;
    if (existing != null) return existing;
    if (_disposed || !_privacyOptionsAvailable) return Future<void>.value();
    _authorizationGeneration++;
    _authorizationRecheckPending = true;
    _authorizationUnresolved = true;
    _privacyChoiceUnresolved = true;
    _cancelConsentRecoveryTimer();
    _setAdsAuthorized(false);
    final operation = _showPrivacyOptions();
    _privacyOptionsOperation = operation;
    return operation.whenComplete(() {
      if (identical(_privacyOptionsOperation, operation)) {
        _privacyOptionsOperation = null;
      }
    });
  }

  Future<void> _showPrivacyOptions() async {
    if (!_privacyOptionsAvailable) return;
    var formSucceeded = false;
    try {
      await _platform.showPrivacyOptions();
      formSucceeded = true;
    } catch (error) {
      developer.log(
        '[UMP] privacy options form failed test_mode=${AdConfig.testMode}',
      );
    }
    final generation = _authorizationGeneration;
    if (!formSucceeded) {
      _finishUnresolvedAuthorization(generation);
      return;
    }
    await _refreshCurrentAuthorization(
      generation,
      userChoiceFormSucceeded: true,
    );
  }

  void _nativeConsentStateChanged() {
    if (_disposed) return;
    _authorizationRecheckPending = true;
    notifyListeners();
    if (_nativeConsentFormActive) {
      _authorizationGeneration++;
      _authorizationUnresolved = true;
      _cancelConsentRecoveryTimer();
      _setAdsAuthorized(false);
      if (_nativeAuthorizationRefresh != null) {
        _nativeAuthorizationRefreshRequested = true;
      }
      return;
    }
    if (_operationAwarePlatform?.lastNativeConsentFormFailed ?? false) {
      _authorizationRecheckPending = false;
      _finishUnresolvedAuthorization(_authorizationGeneration);
      return;
    }
    if (_startOperation != null || _privacyOptionsOperation != null) {
      if (_startOperation != null) {
        _nativeAuthorizationRefreshRequested = true;
      }
      return;
    }
    if (_nativeAuthorizationRefresh != null) {
      _nativeAuthorizationRefreshRequested = true;
      return;
    }
    _nativeAuthorizationRefreshRequested = false;
    _nativeAuthorizationRefresh =
        _refreshAuthorizationAfterNativeOperation().whenComplete(() {
      _nativeAuthorizationRefresh = null;
      if (!_disposed &&
          _nativeAuthorizationRefreshRequested &&
          !_nativeConsentFormActive) {
        _nativeAuthorizationRefreshRequested = false;
        _nativeConsentStateChanged();
      }
    });
  }

  Future<void> _refreshAuthorizationAfterNativeOperation() async {
    await _refreshCurrentAuthorization(_authorizationGeneration);
  }

  Future<void> _refreshCurrentAuthorization(
    int generation, {
    bool userChoiceFormSucceeded = false,
  }) async {
    var optionsStatusResolved = false;
    try {
      _privacyOptionsAvailable = await _platform
          .privacyOptionsRequired()
          .timeout(const Duration(seconds: 3));
      optionsStatusResolved = true;
    } catch (error) {
      developer.log(
        '[UMP] privacy options status unavailable test_mode=${AdConfig.testMode}',
      );
    }

    var mayRequestAds = false;
    var authorizationReadSucceeded = false;
    try {
      mayRequestAds = await _platform.canRequestAds().timeout(
            const Duration(seconds: 3),
          );
      authorizationReadSucceeded = true;
    } catch (error) {
      developer.log(
        '[UMP] ad authorization refresh failed test_mode=${AdConfig.testMode}',
      );
    }
    ConsentStatus? consentStatus;
    var consentStatusReadSucceeded = true;
    if (_consentStatusPlatform != null) {
      try {
        consentStatus = await _consentStatusPlatform
            ?.consentStatus()
            .timeout(const Duration(seconds: 3));
      } catch (error) {
        consentStatusReadSucceeded = false;
      }
    }
    if (_disposed ||
        generation != _authorizationGeneration ||
        _nativeConsentFormActive) {
      return;
    }

    if (userChoiceFormSucceeded &&
        _hasKnownResolvedUmpState(
          optionsStatusReadSucceeded: optionsStatusResolved,
          authorizationReadSucceeded: authorizationReadSucceeded,
          consentStatusReadSucceeded: consentStatusReadSucceeded,
          consentStatus: consentStatus,
        )) {
      _privacyChoiceUnresolved = false;
    }

    _authorizationRecheckPending = false;
    _authorizationUnresolved = !optionsStatusResolved ||
        !authorizationReadSucceeded ||
        !consentStatusReadSucceeded ||
        consentStatus == ConsentStatus.required ||
        consentStatus == ConsentStatus.unknown ||
        _privacyChoiceUnresolved;
    if (_authorizationUnresolved) {
      _finishUnresolvedAuthorization(generation);
      return;
    }
    if (!mayRequestAds) {
      _resetConsentRecovery();
      _setAdsAuthorized(false);
      notifyListeners();
      return;
    }

    _resetConsentRecovery();
    _setAdsAuthorized(true);
    try {
      await _initializeAds();
    } catch (error) {
      developer.log(
        '[AdMob] initialization after consent form failed test_mode=${AdConfig.testMode}',
      );
    }
    if (!_disposed) notifyListeners();
  }

  void _finishUnresolvedAuthorization(int generation) {
    if (_disposed || generation != _authorizationGeneration) return;
    _authorizationRecheckPending = false;
    _authorizationUnresolved = true;
    _setAdsAuthorized(false);
    _scheduleConsentRecovery();
  }

  bool _hasKnownResolvedUmpState({
    required bool optionsStatusReadSucceeded,
    required bool authorizationReadSucceeded,
    required bool consentStatusReadSucceeded,
    required ConsentStatus? consentStatus,
  }) {
    final consentStatusIsKnown = _consentStatusPlatform == null
        ? consentStatusReadSucceeded && consentStatus == null
        : consentStatusReadSucceeded &&
            consentStatus != null &&
            consentStatus != ConsentStatus.required &&
            consentStatus != ConsentStatus.unknown;
    return optionsStatusReadSucceeded &&
        authorizationReadSucceeded &&
        consentStatusIsKnown;
  }

  void _scheduleConsentRecovery() {
    if (_disposed ||
        !_authorizationUnresolved ||
        _nativeConsentFormActive ||
        _privacyConfigurationFailed) {
      return;
    }
    if (!_hasPendingConsentRetry) {
      if (_consentRetryIndex >= consentRecoveryDelays.length) return;
      _pendingConsentRetryDelay = consentRecoveryDelays[_consentRetryIndex++];
      _hasPendingConsentRetry = true;
    }
    if (_isInForeground && !_recoveryScheduler.isScheduled) {
      _recoveryScheduler.schedule(
        _pendingConsentRetryDelay!,
        _runScheduledConsentRecovery,
      );
    }
  }

  void _runScheduledConsentRecovery() {
    if (_disposed || !_authorizationUnresolved || !_isInForeground) return;
    _hasPendingConsentRetry = false;
    _pendingConsentRetryDelay = null;
    _resumeRecoveryUsed = false;
    unawaited(_startReadiness(recovering: true));
  }

  void _cancelConsentRecoveryTimer() {
    _recoveryScheduler.cancel();
  }

  void _resetConsentRecovery() {
    _cancelConsentRecoveryTimer();
    _hasPendingConsentRetry = false;
    _pendingConsentRetryDelay = null;
    _consentRetryIndex = 0;
    _resumeRecoveryUsed = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_isInForeground == foreground) return;
    _isInForeground = foreground;
    if (!foreground) {
      if (_recoveryScheduler.isScheduled) _cancelConsentRecoveryTimer();
      return;
    }

    if (!_authorizationUnresolved) {
      if (_consentRefreshPending && !_resumeRecoveryUsed) {
        _resumeRecoveryUsed = true;
        unawaited(_startReadiness(recovering: true));
      }
      return;
    }
    if (_resumeRecoveryUsed) {
      _scheduleConsentRecovery();
      return;
    }
    _resumeRecoveryUsed = true;
    if (_hasPendingConsentRetry) {
      _cancelConsentRecoveryTimer();
      _hasPendingConsentRetry = false;
      _pendingConsentRetryDelay = null;
    }
    unawaited(_startReadiness(recovering: true));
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
    WidgetsBinding.instance.removeObserver(this);
    _resetConsentRecovery();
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
  bool _lastNativeConsentFormFailed = false;
  int _consentUpdateGeneration = 0;
  int? _queuedRequiredFormGeneration;
  bool _disposed = false;

  @override
  bool get nativeConsentFormActive =>
      _nativeFormActive ||
      _queuedRequiredFormGeneration != null ||
      _privacyOptionsOperation != null;

  @override
  bool get lastNativeConsentFormFailed => _lastNativeConsentFormFailed;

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
      _lastNativeConsentFormFailed = false;
      _setNativeFormActive(true);
      var callbackCompleted = false;
      try {
        present((error) {
          if (callbackCompleted) return;
          callbackCompleted = true;
          if (error == null) {
            _lastNativeConsentFormFailed = false;
            _setNativeFormActive(false);
            if (!formCompleted.isCompleted) formCompleted.complete();
          } else {
            _lastNativeConsentFormFailed = true;
            if (consentGeneration != null) {
              _requiredConsentFormAttempted = false;
            }
            _setNativeFormActive(false);
            developer.log('$errorLog test_mode=${AdConfig.testMode}');
            if (!formCompleted.isCompleted) {
              formCompleted.completeError(StateError(error.message));
            }
          }
        });
      } catch (error) {
        if (!callbackCompleted) {
          callbackCompleted = true;
          _lastNativeConsentFormFailed = true;
          if (consentGeneration != null) {
            _requiredConsentFormAttempted = false;
          }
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
