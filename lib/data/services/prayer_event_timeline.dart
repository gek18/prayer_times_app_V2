import 'package:timezone/timezone.dart' as tz;

import 'prayer_calculation.dart';

class PrayerTimedEvent {
  const PrayerTimedEvent({
    required this.id,
    required this.prayerDate,
    required this.event,
    required this.when,
    required this.zoneId,
    required this.source,
  });

  final String id;
  final DateTime prayerDate;
  final PrayerEvent event;
  final DateTime when;
  final String zoneId;
  final PrayerTimeResult source;
}

class PrayerEventTimeline {
  const PrayerEventTimeline(this.days, this.events);

  final Map<DateTime, PrayerDayResult> days;
  final List<PrayerTimedEvent> events;

  PrayerTimedEvent? nextAfter(DateTime now) {
    for (final event in events) {
      if (event.when.isAfter(now)) return event;
    }
    return null;
  }

  PrayerTimedEvent? currentAt(DateTime now) {
    for (final event in events.reversed) {
      if (!event.when.isAfter(now)) return event;
    }
    return null;
  }

  static PrayerEventTimeline build({
    required PrayerCoordinates coordinates,
    required DateTime now,
    required String zoneId,
    required PrayerCalculationPreferences preferences,
    PrayerCalculationEngine engine = const AdhanPrayerCalculationEngine(),
    int futureDays = 1,
  }) {
    if (futureDays < 0) throw ArgumentError.value(futureDays, 'futureDays');
    final zone = tz.getLocation(zoneId);
    final local = tz.TZDateTime.from(now, zone);
    final start = DateTime.utc(local.year, local.month, local.day);
    final profile = preferences.resolve(coordinates);
    final days = <DateTime, PrayerDayResult>{};
    final byId = <String, PrayerTimedEvent>{};
    for (var offset = -1; offset <= futureDays; offset++) {
      final date = DateTime.utc(start.year, start.month, start.day + offset);
      final day = engine.calculatePartial(
        coordinates: coordinates,
        date: date,
        zoneId: zone.name,
        profile: profile,
      );
      days[date] = day;
      for (final event in PrayerEvent.values) {
        final source = day.forEvent(event);
        final instant = source.instant;
        if (instant == null) continue;
        final id = '${date.toIso8601String().substring(0, 10)}|'
            '${event.name}|${coordinates.latitude}|${coordinates.longitude}|'
            '${zone.name}';
        byId[id] = PrayerTimedEvent(
          id: id,
          prayerDate: date,
          event: event,
          when: instant,
          zoneId: zone.name,
          source: source,
        );
      }
    }
    final events = byId.values.toList()
      ..sort((a, b) {
        final order = a.when.compareTo(b.when);
        return order != 0 ? order : a.id.compareTo(b.id);
      });
    return PrayerEventTimeline(
        Map.unmodifiable(days), List.unmodifiable(events));
  }
}
