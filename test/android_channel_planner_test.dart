import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/audio/audio_catalog.dart';
import 'package:prayer_times_app/data/services/android_channel_planner.dart';

void main() {
  test('adding a voice preserves existing channels and inherited mute', () {
    const added = AudioCatalogEntry(
      id: 'test_voice',
      arabicName: 'اختبار',
      androidResource: 'test_voice.ogg',
      iosNotificationResource: 'test_voice.caf',
      attributionId: 'test',
    );
    final original = AndroidChannelPlanner(AudioCatalog.all);
    final installed = [
      ...original.plan(installed: const [], legacyVoice: null),
      const AndroidNotificationChannel('prayer_channel_mishary', 'Legacy',
          playSound: false, enableVibration: false),
    ];
    final extended = AndroidChannelPlanner([...AudioCatalog.all, added]);
    final plan = extended.plan(installed: installed, legacyVoice: null);
    expect(plan.single.id, added.androidChannelId);
    expect(plan.single.playSound, isFalse);
    expect(plan.single.sound, isNull);
    expect(plan.single.enableVibration, isFalse);
    expect(extended.plan(installed: [...installed, ...plan], legacyVoice: null),
        isEmpty);
  });
}
