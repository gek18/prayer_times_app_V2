import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:prayer_times_app/core/services/ads_consent_coordinator.dart';
import 'package:prayer_times_app/core/services/native_dialog_coordinator.dart';
import 'package:prayer_times_app/core/services/notification_permission_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AdsConsentCoordinator', () {
    test('applies platform privacy settings before UMP and ad initialization',
        () async {
      final events = <String>[];
      final platform = GoogleConsentPlatform(
        configurePrivacyBeforeConsent: () async {
          events.add('privacy');
        },
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) {
          events.add('ump');
          onSuccess();
        },
        readConsentStatus: () async => ConsentStatus.notRequired,
        readCanRequestAds: () async => true,
        readPrivacyOptionsRequired: () async => false,
        initializeAds: () async {
          events.add('initialize');
        },
      );
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);

      expect(await coordinator.start(), isTrue);
      expect(events, ['privacy', 'ump', 'initialize']);
    });

    test('fails closed when early privacy configuration cannot be applied',
        () async {
      var initializationCount = 0;
      var privacyConfigurationCount = 0;
      final platform = GoogleConsentPlatform(
        configurePrivacyBeforeConsent: () async {
          privacyConfigurationCount++;
          throw StateError('privacy configuration failed');
        },
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) =>
            onSuccess(),
        readConsentStatus: () async => ConsentStatus.notRequired,
        readCanRequestAds: () async => true,
        readPrivacyOptionsRequired: () async => false,
        initializeAds: () async {
          initializationCount++;
        },
      );
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);

      expect(await coordinator.start(), isFalse);
      expect(coordinator.adsAuthorized, isFalse);
      expect(coordinator.canRecoverAds, isFalse);
      expect(await coordinator.recover(), isFalse);
      expect(privacyConfigurationCount, 1);
      expect(initializationCount, 0);
    });

    test('does not retry a failed native privacy configuration', () async {
      var initializationCount = 0;
      final platform = GoogleConsentPlatform(
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) =>
            onSuccess(),
        readConsentStatus: () async => ConsentStatus.notRequired,
        readCanRequestAds: () async => true,
        readPrivacyOptionsRequired: () async => false,
        initializeAds: () async {
          initializationCount++;
          throw const AdsPrivacyConfigurationFailure();
        },
      );
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);

      expect(await coordinator.start(), isFalse);
      expect(coordinator.adsAuthorized, isFalse);
      expect(coordinator.canRecoverAds, isFalse);
      expect(initializationCount, 1);

      expect(await coordinator.recover(), isFalse);
      expect(initializationCount, 1);
    });

    test('coalesces launch refresh and initializes only after consent',
        () async {
      final platform = _ConsentPlatform();
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);
      platform.refreshGate = Completer<void>();

      final first = coordinator.start();
      final second = coordinator.start();
      await Future<void>.delayed(Duration.zero);
      expect(platform.refreshCount, 1);
      expect(platform.initializeCount, 0);

      platform.refreshGate!.complete();
      expect(await first, isTrue);
      expect(await second, isTrue);
      expect(platform.initializeCount, 1);
      expect(coordinator.adsAuthorized, isTrue);
    });

    test('notification authorization proceeds during stalled SDK init',
        () async {
      SharedPreferences.setMockInitialValues({});
      final platform = _ConsentPlatform()..initializeGate = Completer<void>();
      final ads = AdsConsentCoordinator(
        platform: platform,
        sdkInitializationTimeout: const Duration(seconds: 2),
      );
      addTearDown(ads.dispose);
      final adsStartup = ads.start();
      await Future<void>.delayed(Duration.zero);
      expect(platform.initializeCount, 1);

      final permission = NotificationPermissionCoordinator(
        dialogCoordinator: NativeDialogCoordinator(),
      );
      var requestCount = 0;
      final granted = await permission
          .requestAtFirstLaunch(
            notificationsEnabled: () async => false,
            requestPermissions: () async {
              requestCount++;
              return true;
            },
            onGranted: () async {},
          )
          .timeout(const Duration(milliseconds: 100));

      expect(granted, isTrue);
      expect(requestCount, 1);
      platform.initializeGate!.complete();
      expect(await adsStartup, isTrue);
    });

    test('offline UMP failure cannot block fresh notification authorization',
        () async {
      SharedPreferences.setMockInitialValues({});
      final platform = _ConsentPlatform()
        ..throwOnRefresh = true
        ..mayRequestAds = false;
      final ads = AdsConsentCoordinator(platform: platform);
      addTearDown(ads.dispose);
      final adsStartup = ads.start();

      final permission = NotificationPermissionCoordinator(
        dialogCoordinator: NativeDialogCoordinator(),
      );
      var requestCount = 0;
      expect(
        await permission
            .requestAtFirstLaunch(
              notificationsEnabled: () async => false,
              requestPermissions: () async {
                requestCount++;
                return true;
              },
              onGranted: () async {},
            )
            .timeout(const Duration(milliseconds: 100)),
        isTrue,
      );
      expect(requestCount, 1);
      expect(await adsStartup, isFalse);
    });

    test('denial and refresh errors suppress ads when no cached consent exists',
        () async {
      for (final refreshError in [false, true]) {
        final platform = _ConsentPlatform()
          ..mayRequestAds = false
          ..throwOnRefresh = refreshError;
        final coordinator = AdsConsentCoordinator(platform: platform);
        expect(await coordinator.start(), isFalse);
        expect(platform.initializeCount, 0);
        expect(coordinator.adsAuthorized, isFalse);
        coordinator.dispose();
      }
    });

    test('refresh failure may use UMP cached authorization with NPA requests',
        () async {
      final platform = _ConsentPlatform()
        ..throwOnRefresh = true
        ..mayRequestAds = true;
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);

      expect(await coordinator.start(), isTrue);
      expect(platform.initializeCount, 1);
    });

    test('recovers unresolved authorization after consent refresh recovers',
        () async {
      final platform = _ConsentPlatform()
        ..throwOnRefresh = true
        ..mayRequestAds = false;
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);

      expect(await coordinator.start(), isFalse);
      expect(coordinator.canRecoverAds, isTrue);
      expect(platform.initializeCount, 0);

      platform
        ..throwOnRefresh = false
        ..mayRequestAds = true;
      expect(await coordinator.start(), isTrue);
      expect(coordinator.canRecoverAds, isTrue);
      expect(coordinator.adsAuthorized, isTrue);
      expect(platform.initializeCount, 1);
    });

    test('does not recover after a resolved authorization restriction',
        () async {
      final platform = _ConsentPlatform()..mayRequestAds = false;
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);

      expect(await coordinator.start(), isFalse);
      expect(coordinator.canRecoverAds, isFalse);
      expect(platform.initializeCount, 0);
    });

    test('keeps unknown UMP status recoverable without authorizing ads',
        () async {
      final platform = _ConsentPlatform()
        ..mayRequestAds = false
        ..status = ConsentStatus.unknown;
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);

      expect(await coordinator.start(), isFalse);
      expect(coordinator.canRecoverAds, isTrue);
      expect(coordinator.adsAuthorized, isFalse);
      expect(platform.initializeCount, 0);

      platform
        ..status = ConsentStatus.obtained
        ..mayRequestAds = true;
      expect(await coordinator.start(), isTrue);
      expect(platform.initializeCount, 1);
    });

    test('privacy options are available and coalesced; revocation closes gate',
        () async {
      final platform = _ConsentPlatform()..privacyRequired = true;
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);
      await coordinator.start();
      expect(coordinator.privacyOptionsAvailable, isTrue);

      platform.optionsGate = Completer<void>();
      final first = coordinator.showPrivacyOptions();
      final second = coordinator.showPrivacyOptions();
      await Future<void>.delayed(Duration.zero);
      expect(platform.optionsCount, 1);
      platform.optionsGate!.complete();
      platform.mayRequestAds = false;
      await Future.wait([first, second]);

      expect(coordinator.adsAuthorized, isFalse);
      expect(platform.initializeCount, 1);
    });

    test('initialization failure keeps ad requests disabled', () async {
      final platform = _ConsentPlatform()..throwOnInitialize = true;
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);

      expect(await coordinator.start(), isFalse);
      expect(coordinator.adsAuthorized, isFalse);
      expect(platform.initializeCount, 1);
    });

    test('retries a transient SDK initialization failure', () async {
      final platform = _ConsentPlatform()..throwOnInitialize = true;
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);

      expect(await coordinator.start(), isFalse);
      expect(coordinator.consentAllowsAds, isTrue);
      expect(coordinator.adsAuthorized, isFalse);

      platform.throwOnInitialize = false;
      expect(await coordinator.start(), isTrue);
      expect(platform.refreshCount, 2);
      expect(platform.initializeCount, 2);
    });

    test('coalesces overlapping initialization attempts', () async {
      final platform = _ConsentPlatform();
      final coordinator = AdsConsentCoordinator(platform: platform);
      addTearDown(coordinator.dispose);
      platform.initializeGate = Completer<void>();

      final first = coordinator.start();
      final second = coordinator.start();
      await Future<void>.delayed(Duration.zero);
      expect(platform.refreshCount, 1);
      expect(platform.initializeCount, 1);

      platform.initializeGate!.complete();
      expect(await first, isTrue);
      expect(await second, isTrue);
      expect(platform.initializeCount, 1);
    });

    test('does not duplicate initialization while a timed out call is pending',
        () async {
      final platform = _ConsentPlatform()..initializeGate = Completer<void>();
      final coordinator = AdsConsentCoordinator(
        platform: platform,
        sdkInitializationTimeout: const Duration(milliseconds: 10),
      );
      addTearDown(coordinator.dispose);

      expect(await coordinator.start(), isFalse);
      final retry = coordinator.start();
      await Future<void>.delayed(Duration.zero);
      expect(platform.initializeCount, 1);

      platform.initializeGate!.complete();
      expect(await retry, isTrue);
      expect(platform.initializeCount, 1);
    });

    test('does not authorize after disposal during an async start', () async {
      final platform = _ConsentPlatform()..refreshGate = Completer<void>();
      final coordinator = AdsConsentCoordinator(platform: platform);
      final pendingStart = coordinator.start();
      await Future<void>.delayed(Duration.zero);
      coordinator.dispose();
      platform.refreshGate!.complete();

      expect(await pendingStart, isFalse);
      expect(coordinator.adsAuthorized, isFalse);
      expect(platform.initializeCount, 0);
    });

    test(
        'safely serializes a consent update callback that arrives after timeout',
        () async {
      void Function()? lateSuccess;
      var formCount = 0;
      final platform = GoogleConsentPlatform(
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) {
          lateSuccess = onSuccess;
        },
        showRequiredConsentForm: (onComplete) {
          formCount++;
          onComplete(null);
        },
        readConsentStatus: () async => ConsentStatus.required,
        consentUpdateTimeout: const Duration(milliseconds: 10),
      );

      await expectLater(
        platform.refreshConsentAndShowRequiredForm(),
        throwsA(isA<TimeoutException>()),
      );
      lateSuccess!();
      await Future<void>.delayed(Duration.zero);

      expect(formCount, 0);
      expect(platform.nativeConsentFormActive, isFalse);
    });

    test('stalled consent retrieval does not reserve the dialog gate',
        () async {
      final dialogs = NativeDialogCoordinator();
      void Function()? lateSuccess;
      final platform = GoogleConsentPlatform(
        dialogCoordinator: dialogs,
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) {
          lateSuccess = onSuccess;
        },
        consentUpdateTimeout: const Duration(milliseconds: 10),
      );

      await expectLater(
        platform.refreshConsentAndShowRequiredForm(),
        throwsA(isA<TimeoutException>()),
      );

      var permissionPromptStarted = false;
      await dialogs.run(() async {
        permissionPromptStarted = true;
      });
      expect(permissionPromptStarted, isTrue);
      expect(platform.nativeConsentFormActive, isFalse);

      lateSuccess!();
      await Future<void>.delayed(Duration.zero);
      expect(platform.nativeConsentFormActive, isFalse,
          reason: 'stale UMP callbacks cannot reclaim presentation ownership');
    });

    test('delayed required form waits for active notification permission',
        () async {
      final dialogs = NativeDialogCoordinator();
      void Function()? consentUpdateSucceeded;
      void Function()? dismissConsentForm;
      final notificationStarted = Completer<void>();
      final releaseNotification = Completer<void>();
      final consentFormStarted = Completer<void>();
      var overlappingForms = false;
      var notificationActive = false;
      final platform = GoogleConsentPlatform(
        dialogCoordinator: dialogs,
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) {
          consentUpdateSucceeded = onSuccess;
        },
        readConsentStatus: () async => ConsentStatus.required,
        showRequiredConsentForm: (onComplete) {
          overlappingForms = notificationActive;
          consentFormStarted.complete();
          dismissConsentForm = () => onComplete(null);
        },
        consentUpdateTimeout: const Duration(seconds: 1),
      );

      final consentRefresh = platform.refreshConsentAndShowRequiredForm();
      final notification = dialogs.run(() async {
        notificationActive = true;
        notificationStarted.complete();
        await releaseNotification.future;
        notificationActive = false;
      });
      await notificationStarted.future;
      consentUpdateSucceeded!();
      await Future<void>.delayed(Duration.zero);

      expect(platform.nativeConsentFormActive, isTrue);
      expect(consentFormStarted.isCompleted, isFalse);
      expect(overlappingForms, isFalse);

      releaseNotification.complete();
      await notification;
      await consentFormStarted.future;
      expect(overlappingForms, isFalse);
      dismissConsentForm!();
      await consentRefresh;
      expect(platform.nativeConsentFormActive, isFalse);
    });

    test('permission waits until an active UMP form is actually dismissed',
        () async {
      final dialogs = NativeDialogCoordinator();
      void Function()? consentUpdateSucceeded;
      void Function()? dismissConsentForm;
      var permissionPromptStarted = false;
      final consentFormStarted = Completer<void>();
      final platform = GoogleConsentPlatform(
        dialogCoordinator: dialogs,
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) {
          consentUpdateSucceeded = onSuccess;
        },
        readConsentStatus: () async => ConsentStatus.required,
        showRequiredConsentForm: (onComplete) {
          consentFormStarted.complete();
          dismissConsentForm = () => onComplete(null);
        },
      );

      final consentRefresh = platform.refreshConsentAndShowRequiredForm();
      consentUpdateSucceeded!();
      await consentFormStarted.future;
      final notification = dialogs.run(() async {
        permissionPromptStarted = true;
      });
      await Future<void>.delayed(Duration.zero);
      expect(permissionPromptStarted, isFalse);

      dismissConsentForm!();
      await Future.wait([consentRefresh, notification]);
      expect(permissionPromptStarted, isTrue);
    });

    test('ignores a consent form callback that arrives after timeout',
        () async {
      var formCount = 0;
      final platform = GoogleConsentPlatform(
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) =>
            onSuccess(),
        showRequiredConsentForm: (onComplete) {
          Timer(const Duration(milliseconds: 20), () {
            formCount++;
            onComplete(null);
          });
        },
        consentUpdateTimeout: const Duration(milliseconds: 10),
      );

      await expectLater(
        platform.refreshConsentAndShowRequiredForm(),
        throwsA(isA<TimeoutException>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 15));

      expect(formCount, 1);
    });

    test('timeout retains native form ownership and retry joins the operation',
        () async {
      void Function()? onUpdateSuccess;
      void Function()? finishForm;
      var updateCount = 0;
      var formCount = 0;
      final platform = GoogleConsentPlatform(
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) {
          updateCount++;
          onUpdateSuccess = onSuccess;
        },
        showRequiredConsentForm: (onComplete) {
          formCount++;
          finishForm = () => onComplete(null);
        },
        readCanRequestAds: () async => true,
        readPrivacyOptionsRequired: () async => false,
        initializeAds: () async {},
        consentUpdateTimeout: const Duration(milliseconds: 10),
      );

      final initial = platform.refreshConsentAndShowRequiredForm();
      onUpdateSuccess!();
      await expectLater(initial, throwsA(isA<TimeoutException>()));
      expect(platform.nativeConsentFormActive, isTrue);
      expect(await platform.canRequestAds(), isFalse);

      await expectLater(
        platform.refreshConsentAndShowRequiredForm(),
        throwsA(isA<TimeoutException>()),
      );
      expect(updateCount, 1);
      expect(formCount, 1);

      finishForm!();
      await Future<void>.delayed(Duration.zero);
      expect(platform.nativeConsentFormActive, isFalse);
    });

    test('recovery refresh does not present the required form repeatedly',
        () async {
      var updates = 0;
      var forms = 0;
      final platform = GoogleConsentPlatform(
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) {
          updates++;
          onSuccess();
        },
        showRequiredConsentForm: (onComplete) {
          forms++;
          onComplete(null);
        },
        readCanRequestAds: () async => false,
        readConsentStatus: () async => ConsentStatus.required,
        readPrivacyOptionsRequired: () async => false,
        initializeAds: () async {},
      );

      await platform.refreshConsentAndShowRequiredForm();
      await platform.refreshConsentForRecovery();

      expect(updates, 2);
      expect(forms, 1);
    });

    test('privacy options wait for active consent form ownership', () async {
      void Function()? onUpdateSuccess;
      void Function()? finishConsentForm;
      void Function()? finishPrivacyForm;
      final privacyFormStarted = Completer<void>();
      var activeForms = 0;
      var maximumConcurrentForms = 0;
      var privacyFormCount = 0;
      final platform = GoogleConsentPlatform(
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) {
          onUpdateSuccess = onSuccess;
        },
        showRequiredConsentForm: (onComplete) {
          activeForms++;
          if (activeForms > maximumConcurrentForms) {
            maximumConcurrentForms = activeForms;
          }
          finishConsentForm = () {
            activeForms--;
            onComplete(null);
          };
        },
        showPrivacyOptionsForm: (onComplete) {
          privacyFormCount++;
          activeForms++;
          if (activeForms > maximumConcurrentForms) {
            maximumConcurrentForms = activeForms;
          }
          privacyFormStarted.complete();
          finishPrivacyForm = () {
            activeForms--;
            onComplete(null);
          };
        },
        readCanRequestAds: () async => true,
        readPrivacyOptionsRequired: () async => true,
        initializeAds: () async {},
        consentUpdateTimeout: const Duration(milliseconds: 10),
      );

      final consentRefresh = platform.refreshConsentAndShowRequiredForm();
      onUpdateSuccess!();
      await expectLater(consentRefresh, throwsA(isA<TimeoutException>()));
      expect(await platform.canRequestAds(), isFalse);
      expect(privacyFormCount, 0);

      final privacyRequest = platform.showPrivacyOptions();
      await expectLater(privacyRequest, throwsA(isA<TimeoutException>()));
      expect(privacyFormCount, 0);
      expect(platform.nativeConsentFormActive, isTrue);

      finishConsentForm!();
      await privacyFormStarted.future;
      expect(privacyFormCount, 1);
      expect(maximumConcurrentForms, 1);
      expect(await platform.canRequestAds(), isFalse);

      finishPrivacyForm!();
      await Future<void>.delayed(Duration.zero);
      expect(platform.nativeConsentFormActive, isFalse);
      expect(maximumConcurrentForms, 1);
    });

    test('disposal keeps native ownership and drops queued privacy form',
        () async {
      void Function()? onUpdateSuccess;
      void Function()? finishConsentForm;
      var privacyFormCount = 0;
      final platform = GoogleConsentPlatform(
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) {
          onUpdateSuccess = onSuccess;
        },
        showRequiredConsentForm: (onComplete) {
          finishConsentForm = () => onComplete(null);
        },
        showPrivacyOptionsForm: (onComplete) => privacyFormCount++,
        readCanRequestAds: () async => true,
        readPrivacyOptionsRequired: () async => true,
        initializeAds: () async {},
        consentUpdateTimeout: const Duration(milliseconds: 10),
      );

      final refresh = platform.refreshConsentAndShowRequiredForm();
      onUpdateSuccess!();
      await expectLater(refresh, throwsA(isA<TimeoutException>()));
      final queuedPrivacy = platform.showPrivacyOptions();
      platform.dispose();
      finishConsentForm!();
      await queuedPrivacy;
      await Future<void>.delayed(Duration.zero);

      expect(privacyFormCount, 0);
      expect(platform.nativeConsentFormActive, isFalse);
    });

    test(
        'refreshes authorization after late form completion without duplicates',
        () async {
      void Function()? onUpdateSuccess;
      void Function()? finishForm;
      var updateCount = 0;
      var formCount = 0;
      var initializationCount = 0;
      var allowed = true;
      var deferAuthorization = false;
      final authorizationGate = Completer<bool>();
      final consentUpdateRequested = Completer<void>();
      final platform = GoogleConsentPlatform(
        requestConsentInfoUpdate: (parameters, onSuccess, onFailure) {
          updateCount++;
          onUpdateSuccess = onSuccess;
          consentUpdateRequested.complete();
        },
        showRequiredConsentForm: (onComplete) {
          formCount++;
          finishForm = () => onComplete(null);
        },
        readCanRequestAds: () async {
          if (deferAuthorization) return authorizationGate.future;
          return allowed;
        },
        readPrivacyOptionsRequired: () async => false,
        initializeAds: () async => initializationCount++,
        consentUpdateTimeout: const Duration(milliseconds: 10),
      );
      final coordinator = AdsConsentCoordinator(
        platform: platform,
        sdkInitializationTimeout: const Duration(milliseconds: 100),
      );
      addTearDown(coordinator.dispose);
      final authorized = Completer<void>();
      coordinator.addListener(() {
        if (coordinator.adsAuthorized && !authorized.isCompleted) {
          authorized.complete();
        }
      });

      final initialStart = coordinator.start();
      await consentUpdateRequested.future;
      onUpdateSuccess!();
      expect(await initialStart, isFalse);
      expect(platform.nativeConsentFormActive, isTrue);
      expect(await platform.canRequestAds(), isFalse);
      expect(coordinator.adsAuthorized, isFalse);
      expect(initializationCount, 0);

      expect(await coordinator.start(), isFalse);
      expect(updateCount, 1);
      expect(formCount, 1);

      allowed = true;
      deferAuthorization = true;
      finishForm!();
      await Future<void>.delayed(Duration.zero);
      expect(coordinator.adsAuthorized, isFalse);
      authorizationGate.complete(true);
      await authorized.future.timeout(const Duration(seconds: 1));
      expect(coordinator.adsAuthorized, isTrue);
      expect(initializationCount, 1);
      expect(updateCount, 1);
      expect(formCount, 1);
    });
  });
}

class _ConsentPlatform
    implements AdsConsentPlatform, ConsentStatusAwarePlatform {
  bool mayRequestAds = true;
  ConsentStatus status = ConsentStatus.notRequired;
  bool privacyRequired = false;
  bool throwOnRefresh = false;
  bool throwOnInitialize = false;
  int refreshCount = 0;
  int initializeCount = 0;
  int optionsCount = 0;
  Completer<void>? refreshGate;
  Completer<void>? optionsGate;
  Completer<void>? initializeGate;

  @override
  Future<bool> canRequestAds() async => mayRequestAds;

  @override
  Future<ConsentStatus> consentStatus() async => status;

  @override
  Future<void> initializeAds() async {
    initializeCount++;
    await initializeGate?.future;
    if (throwOnInitialize) throw StateError('SDK initialization failed');
  }

  @override
  Future<bool> privacyOptionsRequired() async => privacyRequired;

  @override
  Future<void> refreshConsentAndShowRequiredForm() async {
    refreshCount++;
    if (throwOnRefresh) throw StateError('offline');
    await refreshGate?.future;
  }

  @override
  Future<void> showPrivacyOptions() async {
    optionsCount++;
    await optionsGate?.future;
  }
}
