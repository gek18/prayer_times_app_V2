import 'dart:async';
import 'dart:developer' as developer;

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'native_dialog_coordinator.dart';

final notificationPermissionCoordinatorProvider =
    Provider<NotificationPermissionCoordinator>(
  (ref) => NotificationPermissionCoordinator(
    dialogCoordinator: ref.read(nativeDialogCoordinatorProvider),
  ),
);

class NotificationPermissionCoordinator {
  static const _legacyInstallEvidenceKeys = <String>{
    'applied_location_snapshot_v1',
    'manual_location_snapshot_v1',
    'cached_location_snapshot_v1',
    'prayer_calculation_preferences_v1',
    'prayer_voice_key',
    'pre_fajr_reminder_enabled',
  };

  NotificationPermissionCoordinator(
      {NativeDialogCoordinator? dialogCoordinator})
      : _dialogCoordinator = dialogCoordinator ?? NativeDialogCoordinator();

  static const permissionAttemptedKey = 'notification_permission_attempted_v1';

  final NativeDialogCoordinator _dialogCoordinator;
  Future<bool>? _launchOperation;
  bool _launchEvaluated = false;
  ({bool handled, bool existingInstall})? _history;

  // Settings must read the current value, not the pre-launch snapshot.
  Future<bool> wasPermissionAttempted() async =>
      _wasAttempted(await SharedPreferences.getInstance());

  bool _wasAttempted(SharedPreferences preferences) =>
      preferences.getBool(permissionAttemptedKey) ?? false;

  Future<void> recordPermissionAttempt() async {
    await _persistAttempt(await SharedPreferences.getInstance());
  }

  Future<void> _persistAttempt(SharedPreferences preferences) async {
    await preferences.setBool(permissionAttemptedKey, true);
  }

  /// Reads install history before first-launch setup saves a location, so a
  /// freshly saved location is not mistaken for an earlier install.
  Future<void> captureInstallHistory() async {
    if (_history != null) return;
    try {
      final preferences = await SharedPreferences.getInstance();
      _history = (
        handled: _wasAttempted(preferences),
        existingInstall:
            preferences.getKeys().any(_legacyInstallEvidenceKeys.contains),
      );
    } catch (error) {
      developer.log('Notification permission history unavailable: $error');
    }
  }

  Future<void> waitUntilLaunchRequestSettles() async {
    await _launchOperation;
  }

  Future<bool> requestAtFirstLaunch({
    Future<void> Function()? waitUntilReady,
    required Future<bool> Function() notificationsEnabled,
    required Future<bool> Function() requestPermissions,
    required Future<void> Function() onGranted,
    Future<void> Function()? onDenied,
    Future<bool?> Function()? requestNeeded,
  }) {
    final active = _launchOperation;
    if (active != null) return active;
    if (_launchEvaluated) return Future<bool>.value(false);

    _launchEvaluated = true;
    final operation = _requestAtFirstLaunch(
      waitUntilReady: waitUntilReady,
      notificationsEnabled: notificationsEnabled,
      requestPermissions: requestPermissions,
      onGranted: onGranted,
      onDenied: onDenied,
      requestNeeded: requestNeeded,
    );
    _launchOperation = operation;
    unawaited(operation.whenComplete(() {
      if (identical(_launchOperation, operation)) _launchOperation = null;
    }));
    return operation;
  }

  Future<bool> _requestAtFirstLaunch({
    Future<void> Function()? waitUntilReady,
    required Future<bool> Function() notificationsEnabled,
    required Future<bool> Function() requestPermissions,
    required Future<void> Function() onGranted,
    Future<void> Function()? onDenied,
    Future<bool?> Function()? requestNeeded,
  }) async {
    var requestedNativePermission = false;
    final granted = await _dialogCoordinator.run(() async {
      SharedPreferences? preferences;
      var hasExistingInstallEvidence = false;
      var requestAlreadyHandled = false;
      try {
        preferences = await SharedPreferences.getInstance();
        final history = _history;
        requestAlreadyHandled = history?.handled ?? _wasAttempted(preferences);
        hasExistingInstallEvidence = history?.existingInstall ??
            preferences.getKeys().any(_legacyInstallEvidenceKeys.contains);
      } catch (error) {
        developer.log('Notification permission history unavailable: $error');
      }

      // The system's own status beats the stored history: an updated install
      // can hold history although iOS was never asked.
      bool? needed;
      try {
        needed = await requestNeeded?.call();
      } catch (error) {
        developer.log('Notification request status unavailable: $error');
      }
      if (needed == false) {
        await _markHandled(preferences);
        try {
          return await notificationsEnabled();
        } catch (_) {
          return false;
        }
      }

      if (needed == null) {
        if (requestAlreadyHandled) return false;

        if (hasExistingInstallEvidence) {
          await _markHandled(preferences);
          return false;
        }
      }

      try {
        if (await notificationsEnabled()) {
          await _markHandled(preferences);
          return true;
        }
      } catch (error) {
        developer.log('Notification authorization check failed: $error');
      }

      try {
        await waitUntilReady?.call();
        // Recheck just before showing native UI. The shared dialog gate keeps
        // delayed UMP forms and other permission prompts mutually exclusive.
        if (await notificationsEnabled()) {
          await _markHandled(preferences);
          return true;
        }

        // Persist before opening native UI so a process interruption cannot
        // cause the app to ask again on every subsequent launch.
        await _markHandled(preferences);
        requestedNativePermission = true;
        final requested = await requestPermissions();
        if (requested || await notificationsEnabled()) return true;
        await onDenied?.call();
        return false;
      } catch (error, stackTrace) {
        developer.log(
          'First-launch notification authorization failed: $error',
          stackTrace: stackTrace,
        );
        return false;
      }
    });
    if (granted && requestedNativePermission) await onGranted();
    return granted;
  }

  Future<void> _markHandled(SharedPreferences? preferences) async {
    try {
      if (preferences != null) await _persistAttempt(preferences);
    } catch (error) {
      developer
          .log('Could not persist notification permission history: $error');
    }
  }
}
