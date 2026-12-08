import 'package:prayer_times_app/l10n/app_localizations.dart';

/// Stable identifiers and candidate platform filenames for AUDIO-04.
///
/// This catalog is intentionally not connected to production settings or
/// notification scheduling until AUDIO-05.
class AudioCatalogEntry {
  const AudioCatalogEntry({
    required this.id,
    required this.arabicName,
    required this.androidResource,
    required this.iosNotificationResource,
    required this.attributionId,
  });

  final String id;
  final String arabicName;
  final String androidResource;
  final String iosNotificationResource;
  final String attributionId;

  String get androidRawResourceName => androidResource.split('.').first;

  String get androidChannelId => 'prayer_audio_v2_$id';

  String displayName(AppLocalizations l10n) => switch (id) {
        AudioCatalog.madinahId => l10n.audioMadinah,
        AudioCatalog.basrawiId => l10n.audioBasrawi,
        AudioCatalog.khawajId => l10n.audioKhawaj,
        AudioCatalog.abdulazizRaisId => l10n.audioAbdulazizRais,
        AudioCatalog.abdullahRaisId => l10n.audioAbdullahRais,
        AudioCatalog.shortNotificationId => l10n.audioShortNotification,
        _ => throw StateError('Unknown audio catalog entry: $id'),
      };
}

class AudioCatalog {
  AudioCatalog._();

  static const madinahId = 'adhan_madinah';
  static const basrawiId = 'adhan_basrawi';
  static const khawajId = 'adhan_khawaj';
  static const abdulazizRaisId = 'adhan_abdulaziz_rais';
  static const abdullahRaisId = 'adhan_abdullah_rais';
  static const shortNotificationId = 'notification_pixabay_410276';
  static const defaultAdhanId = madinahId;

  static const entries = <AudioCatalogEntry>[
    AudioCatalogEntry(
      id: madinahId,
      arabicName: 'أذان المدينة المنورة',
      androidResource: 'madinah.ogg',
      iosNotificationResource: 'madinah_ima4.caf',
      attributionId: 'madinah_33937_ejaz215',
    ),
    AudioCatalogEntry(
      id: basrawiId,
      arabicName: 'أحمد عبد الله بصراوي',
      androidResource: 'basrawi.mp3',
      iosNotificationResource: 'basrawi_ima4.caf',
      attributionId: 'islamhouse_attachment_1',
    ),
    AudioCatalogEntry(
      id: khawajId,
      arabicName: 'توفيق عبد الحفيظ خوج',
      androidResource: 'khawaj.mp3',
      iosNotificationResource: 'khawaj_ima4.caf',
      attributionId: 'islamhouse_attachment_2',
    ),
    AudioCatalogEntry(
      id: abdulazizRaisId,
      arabicName: 'عبد العزيز أسعد ريس',
      androidResource: 'aziz_rais.mp3',
      iosNotificationResource: 'aziz_rais_ima4.caf',
      attributionId: 'islamhouse_attachment_5',
    ),
    AudioCatalogEntry(
      id: abdullahRaisId,
      arabicName: 'عبد الله أسعد ريس',
      androidResource: 'abdullah_rais.mp3',
      iosNotificationResource: 'abdullah_rais_ima4.caf',
      attributionId: 'islamhouse_attachment_6',
    ),
  ];

  static const shortNotification = AudioCatalogEntry(
    id: shortNotificationId,
    arabicName: 'إشعار قصير',
    androidResource: 'notification_pixabay_410276.mp3',
    iosNotificationResource: 'notification_pixabay_410276_ima4.caf',
    attributionId: 'pixabay_410276',
  );

  /// All catalog assets. Only [entries] are selectable adhan recordings.
  static List<AudioCatalogEntry> get all => [
        ...entries,
        shortNotification,
      ];

  static Set<String> get identifiers => {
        ...entries.map((entry) => entry.id),
        shortNotification.id,
      };

  static AudioCatalogEntry? byId(String id) {
    for (final entry in all) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  /// Looks up only the five selectable adhan recordings.
  static AudioCatalogEntry? adhanById(String id) {
    for (final entry in entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  /// Looks up the functional notification asset, separate from adhan choices.
  static AudioCatalogEntry? functionalNotificationById(String id) =>
      id == shortNotificationId ? shortNotification : null;
}
