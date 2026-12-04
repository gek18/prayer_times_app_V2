import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/core/services/native_dialog_coordinator.dart';
import 'package:prayer_times_app/core/services/notification_permission_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('fresh install requests independently of UMP and ad readiness',
      () async {
    final firstFrame = Completer<void>();
    final stalledConsentRetrieval = Completer<void>();
    final stalledSdkInitialization = Completer<void>();
    final stalledAdLoad = Completer<void>();
    final coordinator = NotificationPermissionCoordinator();
    var enabled = false;
    var requestCount = 0;
    var reconciliationCount = 0;

    final pending = coordinator.requestAtFirstLaunch(
      waitUntilReady: () => firstFrame.future,
      notificationsEnabled: () async => enabled,
      requestPermissions: () async {
        requestCount++;
        enabled = true;
        return true;
      },
      onGranted: () async {
        reconciliationCount++;
      },
    );

    await Future<void>.delayed(Duration.zero);
    expect(requestCount, 0, reason: 'wait for the first app frame');
    firstFrame.complete();

    expect(await pending, isTrue);
    expect(stalledConsentRetrieval.isCompleted, isFalse);
    expect(stalledSdkInitialization.isCompleted, isFalse);
    expect(stalledAdLoad.isCompleted, isFalse);
    expect(requestCount, 1);
    expect(reconciliationCount, 1);
    expect(
      (await SharedPreferences.getInstance()).getBool(
        NotificationPermissionCoordinator.permissionAttemptedKey,
      ),
      isTrue,
    );
  });

  test('fresh install denial is not requested again on a later launch',
      () async {
    var requestCount = 0;
    final firstLaunch = NotificationPermissionCoordinator();
    final granted = await firstLaunch.requestAtFirstLaunch(
      notificationsEnabled: () async => false,
      requestPermissions: () async {
        requestCount++;
        return false;
      },
      onGranted: () async {},
    );
    expect(granted, isFalse);

    final subsequentLaunch = NotificationPermissionCoordinator();
    await subsequentLaunch.requestAtFirstLaunch(
      notificationsEnabled: () async => false,
      requestPermissions: () async {
        requestCount++;
        return false;
      },
      onGranted: () async {},
    );
    expect(requestCount, 1);
  });

  test('an unset permission-history value does not suppress fresh-install ask',
      () async {
    SharedPreferences.setMockInitialValues({
      NotificationPermissionCoordinator.permissionAttemptedKey: false,
    });
    var requestCount = 0;

    await NotificationPermissionCoordinator().requestAtFirstLaunch(
      notificationsEnabled: () async => false,
      requestPermissions: () async {
        requestCount++;
        return false;
      },
      onGranted: () async {},
    );

    expect(requestCount, 1);
  });

  test('startup defaults do not look like an existing installation', () async {
    SharedPreferences.setMockInitialValues({
      'appearance_preference_v1': 'system',
      'startup_default_preferences_v1': true,
    });
    var requestCount = 0;

    await NotificationPermissionCoordinator().requestAtFirstLaunch(
      notificationsEnabled: () async => false,
      requestPermissions: () async {
        requestCount++;
        return false;
      },
      onGranted: () async {},
    );

    expect(requestCount, 1);
  });

  test('already granted permission is preserved without another request',
      () async {
    final coordinator = NotificationPermissionCoordinator();
    var requestCount = 0;
    var reconciliations = 0;

    expect(
      await coordinator.requestAtFirstLaunch(
        notificationsEnabled: () async => true,
        requestPermissions: () async {
          requestCount++;
          return false;
        },
        onGranted: () async {
          reconciliations++;
        },
      ),
      isTrue,
    );
    expect(requestCount, 0);
    expect(reconciliations, 0);
  });

  test('existing app data prevents an automatic prompt for disabled users',
      () async {
    SharedPreferences.setMockInitialValues({
      'applied_location_snapshot_v1': '{"city":"Istanbul"}',
    });
    final coordinator = NotificationPermissionCoordinator();
    var requestCount = 0;

    await coordinator.requestAtFirstLaunch(
      notificationsEnabled: () async => false,
      requestPermissions: () async {
        requestCount++;
        return true;
      },
      onGranted: () async {},
    );

    expect(requestCount, 0);
    expect(
      (await SharedPreferences.getInstance()).getBool(
        NotificationPermissionCoordinator.permissionAttemptedKey,
      ),
      isTrue,
      reason: 'Settings recovery should open app settings instead of reasking',
    );
  });

  test('repeated launch check joins the active native permission sequence',
      () async {
    final permissionPrompt = Completer<bool>();
    final permissionStarted = Completer<void>();
    final coordinator = NotificationPermissionCoordinator();
    var requests = 0;
    final arguments = (
      notificationsEnabled: () async => false,
      requestPermissions: () {
        requests++;
        permissionStarted.complete();
        return permissionPrompt.future;
      },
      onGranted: () async {},
    );

    final first = coordinator.requestAtFirstLaunch(
      notificationsEnabled: arguments.notificationsEnabled,
      requestPermissions: arguments.requestPermissions,
      onGranted: arguments.onGranted,
    );
    final second = coordinator.requestAtFirstLaunch(
      notificationsEnabled: arguments.notificationsEnabled,
      requestPermissions: arguments.requestPermissions,
      onGranted: arguments.onGranted,
    );
    expect(identical(first, second), isTrue);

    await permissionStarted.future;
    permissionPrompt.complete(false);
    await Future.wait([first, second]);
    expect(requests, 1);
  });

  test('permission dialogs are serialized until their real completion',
      () async {
    final dialogs = NativeDialogCoordinator();
    final notificationStarted = Completer<void>();
    final releaseNotification = Completer<void>();
    var exactAlarmStarted = false;

    final notification = dialogs.run(() async {
      notificationStarted.complete();
      await releaseNotification.future;
    });
    final exactAlarm = dialogs.run(() async {
      exactAlarmStarted = true;
    });

    await notificationStarted.future;
    await Future<void>.delayed(Duration.zero);
    expect(exactAlarmStarted, isFalse);

    releaseNotification.complete();
    await Future.wait([notification, exactAlarm]);
    expect(exactAlarmStarted, isTrue);
  });
}
