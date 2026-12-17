import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../audio/audio_catalog.dart';

/// Plans missing channels only. Installed channels belong to the user.
class AndroidChannelPlanner {
  AndroidChannelPlanner(Iterable<AudioCatalogEntry> entries)
      : _catalog = List.unmodifiable(entries);

  final List<AudioCatalogEntry> _catalog;
  late final Set<String> _currentAndroidSoundNames = {
    for (final entry in _catalog) entry.androidRawResourceName,
  };

  static const List<String> _legacyAndroidSoundNames = [
    'yasir',
    'naseer',
    'mishary',
    'abdulbasit',
    'mekkah',
    'notification',
  ];

  List<AndroidNotificationChannel> plan({
    required Iterable<AndroidNotificationChannel> installed,
    required Object? legacyVoice,
  }) {
    final channelsById = {for (final channel in installed) channel.id: channel};
    final missing = _catalog
        .where((entry) => !channelsById.containsKey(entry.androidChannelId))
        .toList();

    // A legacy channel that was never created has no user restrictions to
    // inherit; only unreadable channel state (above) aborts.
    final legacyAdhanId = _legacyChannelId(legacyVoice);
    final inheritedAdhan =
        legacyAdhanId == null ? null : channelsById[legacyAdhanId];
    final inheritedNotification = channelsById['prayer_channel_notification'];

    final planned = <AndroidNotificationChannel>[];
    for (final entry in missing) {
      final inherited = entry.id == AudioCatalog.shortNotificationId
          ? inheritedNotification
          : inheritedAdhan;
      planned.add(migrate(entry, inherited));
    }

    if (!channelsById.containsKey('prayer_reminder_channel')) {
      planned.add(
        const AndroidNotificationChannel(
          'prayer_reminder_channel',
          'تذكيرات الصلاة',
          description: 'تنبيهات بدون صوت مخصص',
          importance: Importance.high,
          playSound: false,
        ),
      );
    }
    return planned;
  }

  /// The pre-AUDIO-05 channel for a stored legacy voice. A missing value was
  /// the legacy `mishary.mp3` default; anything unrecognized has no channel.
  String? _legacyChannelId(Object? legacyVoice) {
    if (legacyVoice == null) return 'prayer_channel_mishary';
    if (legacyVoice is! String) return null;
    final raw = legacyVoice.trim().toLowerCase().split('.').first;
    return _legacyAndroidSoundNames.contains(raw)
        ? 'prayer_channel_$raw'
        : null;
  }

  AndroidNotificationChannel migrate(
    AudioCatalogEntry entry,
    AndroidNotificationChannel? previous,
  ) {
    final rawName = entry.androidRawResourceName;
    final previousSound = previous?.sound;
    final sound = switch (previousSound) {
      RawResourceAndroidNotificationSound(:final sound)
          when !_currentAndroidSoundNames.contains(sound) =>
        RawResourceAndroidNotificationSound(rawName),
      final customSound when customSound != null => customSound,
      _ => RawResourceAndroidNotificationSound(rawName),
    };
    final playSound = previous?.playSound ?? true;
    return AndroidNotificationChannel(
      entry.androidChannelId,
      entry.arabicName,
      description: 'تنبيهات الصلاة',
      groupId: previous?.groupId,
      importance: previous?.importance ?? Importance.max,
      bypassDnd: previous?.bypassDnd ?? false,
      playSound: playSound,
      sound: playSound ? sound : null,
      enableVibration: previous?.enableVibration ?? true,
      vibrationPattern: previous?.vibrationPattern,
      showBadge: previous?.showBadge ?? true,
      enableLights: previous?.enableLights ?? false,
      ledColor: previous?.ledColor,
      audioAttributesUsage:
          previous?.audioAttributesUsage ?? AudioAttributesUsage.notification,
    );
  }
}
