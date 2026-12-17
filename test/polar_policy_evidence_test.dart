import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_event_timeline.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));

  test('published London transition is different from the pinned 17° sign', () {
    // MWL/ICOP UK 2010 table marks Isha on May 22 as estimated (#).
    // https://astronomycenter.net/UK.pdf, London page for May 2010.
    final day = prayerDayResultForDate(
      const PrayerCoordinates(51.5074, -0.1278, countryCode: 'GB'),
      DateTime.utc(2010, 5, 22),
      zoneId: 'Europe/London',
    );
    expect(day.forEvent(PrayerEvent.isha).astronomicalInstant, isNotNull);
    // Therefore the institutional five-minute transition cannot be inferred
    // from this preset's disappearance date without changing its 17° input.
  });

  test('remote high-latitude examples keep partial solar events and UTC order',
      () {
    const sites = [
      (62.454, -114.3718, 'America/Yellowknife'),
      (64.8378, -147.7164, 'America/Anchorage'),
      (71.2906, -156.7886, 'America/Anchorage'),
      (-54.8019, -68.303, 'America/Argentina/Ushuaia'),
      (-77.8419, 166.6863, 'Antarctica/McMurdo'),
    ];
    for (final (lat, lon, zone) in sites) {
      final coordinates = PrayerCoordinates(lat, lon);
      for (final date in [
        DateTime.utc(2025, 3, 20),
        DateTime.utc(2025, 6, 21),
        DateTime.utc(2025, 9, 22),
        DateTime.utc(2025, 12, 21),
      ]) {
        final day = prayerDayResultForDate(coordinates, date, zoneId: zone);
        expect(day.forEvent(PrayerEvent.dhuhr).isAvailable, isTrue,
            reason: '$lat $date');
        for (final event in PrayerEvent.values) {
          final time = day.forEvent(event);
          if (time.origin == PrayerTimeOrigin.unavailable) {
            expect(time.instant, isNull, reason: '$lat $date $event');
          }
        }
        final timeline = PrayerEventTimeline.build(
          coordinates: coordinates,
          now: tz.TZDateTime(
              tz.getLocation(zone), date.year, date.month, date.day, 12),
          zoneId: zone,
          preferences: const PrayerCalculationPreferences(),
        );
        expect(timeline.events.map((event) => event.id).toSet().length,
            timeline.events.length);
        for (var i = 1; i < timeline.events.length; i++) {
          expect(timeline.events[i].when.isBefore(timeline.events[i - 1].when),
              isFalse);
        }
      }
    }
  });

  test('polar unavailable events do not create notifications', () {
    const coordinates = PrayerCoordinates(71.2906, -156.7886);
    final zone = tz.getLocation('America/Anchorage');
    final date = DateTime.utc(2025, 6, 21);
    final day = prayerDayResultForDate(coordinates, date, zoneId: zone.name);
    expect(day.forEvent(PrayerEvent.sunrise).isAvailable, isFalse);
    expect(day.forEvent(PrayerEvent.maghrib).isAvailable, isFalse);
    final scheduled = PrayerSchedule.upcoming(
      coordinates: coordinates,
      now: tz.TZDateTime(zone, 2025, 6, 21),
      voice: 'mishary.mp3',
      preFajrReminder: false,
      additionalReminders: const [PrayerReminderRule.sunrise],
      zoneId: zone.name,
    );
    expect(
        scheduled.any((n) =>
            n.eventIds.any((id) => id.startsWith('2025-06-21|sunrise|'))),
        isFalse);
    expect(
        scheduled.any((notification) => notification.eventIds
            .any((id) => id.startsWith('2025-06-21|maghrib|'))),
        isFalse);
    expect(
        scheduled.any((notification) => notification.eventIds
            .any((id) => id.startsWith('2025-06-21|dhuhr|'))),
        isTrue);
  });
}
