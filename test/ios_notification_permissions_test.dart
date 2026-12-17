import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:prayer_times_app/data/audio/audio_catalog.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';

NotificationsEnabledOptions _status({
  bool enabled = false,
  bool provisional = false,
  bool sound = false,
  bool alert = false,
  bool badge = false,
}) {
  return NotificationsEnabledOptions(
    isEnabled: enabled,
    isProvisionalEnabled: provisional,
    isSoundEnabled: sound,
    isAlertEnabled: alert,
    isBadgeEnabled: badge,
    isCriticalEnabled: false,
    isProvidesAppNotificationSettingsEnabled: false,
  );
}

void main() {
  for (final supported in [true, false]) {
    testWidgets('direct notification settings supported: $supported',
        (tester) async {
      const direct = MethodChannel('com.wisam.salatTime/notification_settings');
      const general = MethodChannel('flutter.baseflow.com/permissions/methods');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(direct, (call) async {
        calls.add(call.method);
        return supported;
      });
      messenger.setMockMethodCallHandler(general, (call) async {
        calls.add(call.method);
        return true;
      });
      expect(await NotificationService().openNotificationSettings(), isTrue);
      expect(calls, ['open', if (!supported) 'openAppSettings']);
    });
  }

  group('native notification authorization request platform routing', () {
    test('Android uses the Android runtime permission request', () async {
      var androidRequests = 0;
      var appleRequests = 0;
      final result = await dispatchNotificationPermissionRequest(
        isAndroid: true,
        isIOS: false,
        isMacOS: false,
        requestAndroid: () async {
          androidRequests++;
          return true;
        },
        requestIOS: () async {
          appleRequests++;
          return false;
        },
        requestMacOS: () async => false,
      );

      expect(result, isTrue);
      expect(androidRequests, 1);
      expect(appleRequests, 0);
    });

    test('iOS requests alert, badge and sound authorization path', () async {
      var androidRequests = 0;
      var iosRequests = 0;
      final result = await dispatchNotificationPermissionRequest(
        isAndroid: false,
        isIOS: true,
        isMacOS: false,
        requestAndroid: () async {
          androidRequests++;
          return true;
        },
        requestIOS: () async {
          iosRequests++;
          return false;
        },
        requestMacOS: () async => true,
      );

      expect(result, isFalse);
      expect(androidRequests, 0);
      expect(iosRequests, 1);
    });

    test('a missing Android plugin response retains Android allowed default',
        () async {
      final result = await dispatchNotificationPermissionRequest(
        isAndroid: true,
        isIOS: false,
        isMacOS: false,
        requestAndroid: () async => null,
        requestIOS: () async => false,
        requestMacOS: () async => false,
      );
      expect(result, isTrue);
    });
  });

  group('exact alarm scheduling fallback', () {
    test('uses inexact scheduling when exact alarms are unavailable', () async {
      final modes = <AndroidScheduleMode>[];
      await submitWithExactAlarmFallback(
        exactAllowed: false,
        submit: (mode) async => modes.add(mode),
      );
      expect(modes, [AndroidScheduleMode.inexactAllowWhileIdle]);
    });

    test('uses exact scheduling when allowed', () async {
      final modes = <AndroidScheduleMode>[];
      await submitWithExactAlarmFallback(
        exactAllowed: true,
        submit: (mode) async => modes.add(mode),
      );
      expect(modes, [AndroidScheduleMode.exactAllowWhileIdle]);
    });

    test('falls back only for the exact alarm permission race', () async {
      final modes = <AndroidScheduleMode>[];
      await submitWithExactAlarmFallback(
        exactAllowed: true,
        submit: (mode) async {
          modes.add(mode);
          if (mode == AndroidScheduleMode.exactAllowWhileIdle) {
            throw PlatformException(code: 'exact_alarms_not_permitted');
          }
        },
      );
      expect(modes, [
        AndroidScheduleMode.exactAllowWhileIdle,
        AndroidScheduleMode.inexactAllowWhileIdle,
      ]);
    });

    test('propagates unrelated exact scheduling failures', () async {
      await expectLater(
        submitWithExactAlarmFallback(
          exactAllowed: true,
          submit: (_) async => throw PlatformException(code: 'other_error'),
        ),
        throwsA(isA<PlatformException>()),
      );
    });
  });

  group('Android versioned audio channels', () {
    final service = NotificationService();

    test('copies a legacy sound channel setting to a new resource channel', () {
      const legacy = AndroidNotificationChannel(
        'prayer_channel_mishary',
        'Legacy adhan',
        importance: Importance.low,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('mishary'),
        enableVibration: true,
        showBadge: false,
        bypassDnd: true,
        enableLights: true,
        ledColor: Color(0xff12ab34),
      );

      final replacement = service.migrateAndroidNotificationChannel(
        AudioCatalog.entries.first,
        legacy,
      );

      expect(replacement.id, 'prayer_audio_v2_adhan_madinah');
      expect(replacement.importance, Importance.low);
      expect(replacement.bypassDnd, isTrue);
      expect(replacement.playSound, isTrue);
      expect(replacement.sound, isA<RawResourceAndroidNotificationSound>());
      expect(
        (replacement.sound! as RawResourceAndroidNotificationSound).sound,
        'madinah',
      );
      expect(replacement.enableVibration, isTrue);
      expect(replacement.showBadge, isFalse);
      expect(replacement.enableLights, isTrue);
      expect(replacement.ledColor, const Color(0xff12ab34));
    });

    test('keeps a user-muted legacy channel muted after migration', () {
      const legacy = AndroidNotificationChannel(
        'prayer_channel_mishary',
        'Legacy adhan',
        importance: Importance.min,
        playSound: false,
        enableVibration: false,
        showBadge: false,
      );

      final replacement = service.migrateAndroidNotificationChannel(
        AudioCatalog.shortNotification,
        legacy,
      );

      expect(replacement.id, 'prayer_audio_v2_notification_pixabay_410276');
      expect(replacement.importance, Importance.min);
      expect(replacement.playSound, isFalse);
      expect(replacement.sound, isNull);
      expect(replacement.enableVibration, isFalse);
      expect(replacement.showBadge, isFalse);
    });
  });

  group('iOS notification permission status', () {
    test('accepts authorized notifications', () {
      expect(
        iosNotificationPermissionIsEnabled(
          _status(enabled: true, sound: true, alert: true, badge: true),
        ),
        isTrue,
      );
    });

    test('accepts provisional authorization', () {
      expect(
        iosNotificationPermissionIsEnabled(_status(provisional: true)),
        isTrue,
      );
    });

    test('rejects denied authorization', () {
      expect(iosNotificationPermissionIsEnabled(_status()), isFalse);
    });

    test('treats a missing permission response as unavailable', () {
      expect(iosNotificationPermissionIsEnabled(null), isFalse);
    });
  });

  group('iOS notification sound catalog mapping', () {
    test('maps each approved adhan ID to its notification CAF', () {
      const voices = {
        'adhan_madinah': 'madinah_ima4.caf',
        'adhan_basrawi': 'basrawi_ima4.caf',
        'adhan_khawaj': 'khawaj_ima4.caf',
        'adhan_abdulaziz_rais': 'aziz_rais_ima4.caf',
        'adhan_abdullah_rais': 'abdullah_rais_ima4.caf',
      };

      for (final entry in voices.entries) {
        expect(iosNotificationSoundFileName(entry.key), entry.value);
        expect(iosNotificationSoundFileName(entry.key),
            isNot('notification_pixabay_410276_ima4.caf'));
      }
    });

    test('uses the short sound only for its functional notification ID', () {
      expect(iosNotificationSoundFileName(null), isNull);
      expect(
        iosNotificationSoundFileName('notification_pixabay_410276'),
        'notification_pixabay_410276_ima4.caf',
      );
      expect(iosNotificationSoundFileName('silent'), isNull);
      expect(iosNotificationSoundFileName('unknown'), isNull);
    });
  });

  test('maps permission_handler iOS status to whether a prompt can appear', () {
    expect(iosNotificationRequestNeeded(PermissionStatus.denied), isTrue);
    for (final answered in [
      PermissionStatus.permanentlyDenied,
      PermissionStatus.restricted,
      PermissionStatus.granted,
      PermissionStatus.limited,
      PermissionStatus.provisional,
    ]) {
      expect(iosNotificationRequestNeeded(answered), isFalse);
    }
  });
}
