import 'package:timezone/timezone.dart' as tz;

import 'prayer_calculation.dart';
import 'prayer_event_timeline.dart';

PrayerDay prayerTimesForDate(
  PrayerCoordinates coordinates,
  DateTime date, {
  PrayerCalculationPreferences preferences =
      const PrayerCalculationPreferences(),
  String? zoneId,
  PrayerCalculationEngine engine = const AdhanPrayerCalculationEngine(),
}) =>
    engine.calculate(
      coordinates: coordinates,
      date: date,
      zoneId: zoneId ?? tz.local.name,
      profile: preferences.resolve(coordinates),
    );

PrayerDayResult prayerDayResultForDate(
  PrayerCoordinates coordinates,
  DateTime date, {
  PrayerCalculationPreferences preferences =
      const PrayerCalculationPreferences(),
  String? zoneId,
  PrayerCalculationEngine engine = const AdhanPrayerCalculationEngine(),
}) =>
    engine.calculatePartial(
      coordinates: coordinates,
      date: date,
      zoneId: zoneId ?? tz.local.name,
      profile: preferences.resolve(coordinates),
    );

class PrayerNotification {
  const PrayerNotification({
    required this.id,
    required this.when,
    required this.zoneId,
    required this.title,
    required this.body,
    required this.soundFileName,
    required this.isReminder,
    this.eventIds = const [],
  });

  final int id;
  final DateTime when;
  final String zoneId;
  final String title;
  final String body;
  final String soundFileName;
  final bool isReminder;
  final List<String> eventIds;

  static bool ownsId(int id) => id >= 0x40000000 && id <= 0x7fffffff;
}

class PrayerSchedule {
  static const int maxPendingAndroid = 48;
  // Thirty old and thirty new requests remain below iOS's 64-request cap.
  static const int maxPendingIos = 30;

  static List<PrayerNotification> upcoming({
    required PrayerCoordinates coordinates,
    required DateTime now,
    required String voice,
    required bool preFajrReminder,
    PrayerCalculationPreferences preferences =
        const PrayerCalculationPreferences(),
    String? zoneId,
    PrayerCalculationEngine engine = const AdhanPrayerCalculationEngine(),
    int maxPending = maxPendingAndroid,
  }) {
    if (maxPending < 1 || maxPending > maxPendingAndroid) {
      throw ArgumentError.value(maxPending, 'maxPending');
    }
    final zone = zoneId == null ? tz.local : tz.getLocation(zoneId);
    final timeline = PrayerEventTimeline.build(
      coordinates: coordinates,
      now: now,
      zoneId: zone.name,
      preferences: preferences,
      engine: engine,
      futureDays: 8,
    );
    final candidates = <PrayerNotification>[];
    for (final event in timeline.events) {
      if (event.event == PrayerEvent.sunrise) continue;
      if (event.event == PrayerEvent.fajr && preFajrReminder) {
        final reminderWhen = event.when.subtract(const Duration(minutes: 10));
        if (reminderWhen.isAfter(now)) {
          candidates.add(PrayerNotification(
            id: _stableId(
                '${event.id}|reminder|${reminderWhen.millisecondsSinceEpoch}|${zone.name}'),
            when: reminderWhen,
            zoneId: zone.name,
            title: 'تذكير قبل الفجر',
            body: 'تبقى 10 دقائق على أذان الفجر.',
            soundFileName: 'notification.mp3',
            isReminder: true,
            eventIds: [event.id],
          ));
        }
      }
      if (!event.when.isAfter(now)) continue;
      final name = _prayerName(event.event);
      candidates.add(PrayerNotification(
        id: _stableId(
            '${event.id}|${event.when.millisecondsSinceEpoch}|${zone.name}|$voice'),
        when: event.when,
        zoneId: zone.name,
        title: 'حان الآن موعد $name',
        body: 'الله أكبر، حي على الصلاة.',
        soundFileName: voice,
        isReminder: false,
        eventIds: [event.id],
      ));
    }
    candidates.sort((a, b) {
      final byTime = a.when.compareTo(b.when);
      if (byTime != 0) return byTime;
      if (a.isReminder != b.isReminder) return a.isReminder ? -1 : 1;
      return a.eventIds.first.compareTo(b.eventIds.first);
    });

    // Merge all audible prayers at an instant before applying the OS cap.
    // Both underlying identities remain attached to the single request.
    final grouped = <PrayerNotification>[];
    for (final notification in candidates) {
      if (grouped.isNotEmpty &&
          !notification.isReminder &&
          !grouped.last.isReminder &&
          grouped.last.when == notification.when) {
        final previous = grouped.removeLast();
        final ids = [...previous.eventIds, ...notification.eventIds]..sort();
        final first = previous.title.replaceFirst('حان الآن موعد ', '');
        final second = notification.title.replaceFirst('حان الآن موعد ', '');
        grouped.add(PrayerNotification(
          id: _stableId(
              '${ids.join('|')}|${notification.when.millisecondsSinceEpoch}|${zone.name}|$voice'),
          when: notification.when,
          zoneId: zone.name,
          title: 'حان الآن موعد $first و$second',
          body: 'تزامن موعدا الصلاتين.',
          soundFileName: voice,
          isReminder: false,
          eventIds: List.unmodifiable(ids),
        ));
      } else {
        grouped.add(notification);
      }
    }
    final nearest = grouped.take(maxPending).toList();
    if (nearest.map((n) => n.id).toSet().length != nearest.length) {
      throw StateError('Prayer notification ID collision');
    }
    return nearest;
  }

  static String _prayerName(PrayerEvent event) => switch (event) {
        PrayerEvent.fajr => 'الفجر',
        PrayerEvent.sunrise => 'الشروق',
        PrayerEvent.dhuhr => 'الظهر',
        PrayerEvent.asr => 'العصر',
        PrayerEvent.maghrib => 'المغرب',
        PrayerEvent.isha => 'العشاء',
      };

  static int _stableId(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return 0x40000000 | (hash & 0x3fffffff);
  }
}
