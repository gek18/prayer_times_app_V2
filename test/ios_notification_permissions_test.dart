import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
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

  group('iOS notification sound filenames', () {
    test('uses the selected muezzin CAF for each voice', () {
      const voices = {
        'yasir.mp3': 'yasir.caf',
        'naseer.mp3': 'naseer.caf',
        'mishary.mp3': 'mishary.caf',
        'abdulbasit.mp3': 'abdulbasit.caf',
        'mekkah.mp3': 'mekkah.caf',
      };

      for (final entry in voices.entries) {
        expect(iosNotificationSoundFileName(entry.key), entry.value);
        expect(
            iosNotificationSoundFileName(entry.key), isNot('notification.caf'));
      }
    });

    test('keeps the independent short notification sound as the default', () {
      expect(iosNotificationSoundFileName(null), 'notification.caf');
      expect(
          iosNotificationSoundFileName('notification.mp3'), 'notification.caf');
    });
  });
}
