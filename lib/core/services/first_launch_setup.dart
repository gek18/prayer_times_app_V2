import 'dart:async';
import 'dart:developer' as developer;

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final firstLaunchSetupProvider = Provider<FirstLaunchSetup>(
  (ref) => FirstLaunchSetup(),
);

/// Runs the launch permission chain once per process, one step at a time:
/// first location, notifications, then (Android) exact-alarm access.
///
/// Setup is detected from storage, not the app version: it starts only when
/// no location is saved, and stays pending across restarts until the
/// exact-alarm step has been offered once.
class FirstLaunchSetup {
  FirstLaunchSetup({Future<SharedPreferences> Function()? preferences})
      : _preferences = preferences ?? SharedPreferences.getInstance;

  static const pendingKey = 'first_launch_setup_pending_v1';
  static const locationPromptKey = 'first_launch_location_prompted_v1';

  final Future<SharedPreferences> Function() _preferences;
  Future<void>? _run;

  Future<void> run({
    required Future<void> Function() beforeLocation,
    required Future<bool> Function() savedLocationMissing,
    required Future<void> Function({required bool requestPermission})
        detectLocation,
    required Future<void> Function() afterLocation,
    required Future<bool> Function() exactAlarmNeeded,
    required Future<bool> Function() offerExactAlarm,
    required Future<void> Function() onExactAlarmGranted,
  }) =>
      _run ??= _runOnce(
        beforeLocation: beforeLocation,
        savedLocationMissing: savedLocationMissing,
        detectLocation: detectLocation,
        afterLocation: afterLocation,
        exactAlarmNeeded: exactAlarmNeeded,
        offerExactAlarm: offerExactAlarm,
        onExactAlarmGranted: onExactAlarmGranted,
      );

  Future<void> _runOnce({
    required Future<void> Function() beforeLocation,
    required Future<bool> Function() savedLocationMissing,
    required Future<void> Function({required bool requestPermission})
        detectLocation,
    required Future<void> Function() afterLocation,
    required Future<bool> Function() exactAlarmNeeded,
    required Future<bool> Function() offerExactAlarm,
    required Future<void> Function() onExactAlarmGranted,
  }) async {
    await _step('history', beforeLocation);
    SharedPreferences? preferences;
    try {
      preferences = await _preferences();
    } catch (error) {
      developer.log('First-launch setup state unavailable: $error');
    }
    await _step('location', () async {
      if (!await savedLocationMissing()) return;
      await preferences?.setBool(pendingKey, true);
      // Ask once per install. Android reports never-asked and refused alike,
      // so later launches detect silently and leave retries to the user.
      final mayPrompt = !(preferences?.getBool(locationPromptKey) ?? false);
      if (mayPrompt) await preferences?.setBool(locationPromptKey, true);
      await detectLocation(requestPermission: mayPrompt);
    });
    await _step('notifications', afterLocation);
    await _step('exactAlarm', () async {
      if (!(preferences?.getBool(pendingKey) ?? false)) return;
      if (await exactAlarmNeeded() && await offerExactAlarm()) {
        await onExactAlarmGranted();
      }
      await preferences?.remove(pendingKey);
    });
  }

  Future<void> _step(String name, Future<void> Function() action) async {
    try {
      await action();
    } catch (error, stackTrace) {
      developer.log('First-launch $name step failed: $error',
          stackTrace: stackTrace);
    }
  }
}
