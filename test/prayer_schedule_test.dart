import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/data/services/prayer_schedule.dart';
import 'package:prayer_times_app/data/audio/audio_catalog.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
  final coordinates = PrayerCoordinates(41.0082, 28.9784, countryCode: 'TR');

  test('sunrise uses only the short sound and leaves nearby alerts intact', () {
    final date = DateTime.utc(2026, 6, 1);
    final sunrise = prayerTimesForDate(coordinates, date).sunrise;
    List<PrayerNotification> plan(bool enabled, DateTime now) =>
        PrayerSchedule.upcoming(
          coordinates: coordinates,
          now: now,
          voice: AudioCatalog.basrawiId,
          preFajrReminder: true,
          additionalReminders: [if (enabled) PrayerReminderRule.sunrise],
        );
    final now = tz.TZDateTime(tz.local, 2026, 6, 1);
    final before = plan(false, now);
    final after = plan(true, now);
    bool atSunrise(PrayerNotification n) =>
        n.eventIds.single.startsWith('2026-06-01|sunrise|');
    final alert = after.singleWhere(atSunrise);
    expect(alert.when.isAtSameMomentAs(sunrise), isTrue);
    expect(alert.isReminder, isTrue);
    expect(alert.soundId, AudioCatalog.shortNotificationId);
    expect(alert.title, 'حان وقت الشروق');
    expect(before.any(atSunrise), isFalse);
    expect(plan(true, sunrise).any(atSunrise), isFalse);
    final unchanged =
        after.where((n) => !n.eventIds.first.contains('|sunrise|'));
    expect(unchanged.map((n) => (n.id, n.when, n.soundId)),
        before.take(unchanged.length).map((n) => (n.id, n.when, n.soundId)));
    expect(after, hasLength(PrayerSchedule.maxPendingAndroid));
  });

  test('an additional reminder preserves existing prayer IDs and Fajr opt-out',
      () {
    final now = DateTime.utc(2026, 6, 1);
    const extra = PrayerReminderRule(
      key: 'test-noon',
      event: PrayerEvent.dhuhr,
      leadTime: Duration(minutes: 15),
      title: 'Noon',
      body: 'Test',
      soundId: AudioCatalog.shortNotificationId,
    );
    List<PrayerNotification> build(List<PrayerReminderRule> rules) =>
        PrayerSchedule.upcoming(
          coordinates: coordinates,
          now: now,
          voice: AudioCatalog.defaultAdhanId,
          preFajrReminder: false,
          additionalReminders: rules,
        );
    final original = build(const []);
    final extended = build(const [extra]);
    final reminders = extended.where((n) => n.isReminder);
    expect(reminders, isNotEmpty);
    expect(reminders.every((n) => n.title == 'Noon'), isTrue);
    expect(reminders.first.when,
        prayerTimesForDate(coordinates, now).dhuhr.subtract(extra.leadTime));
    final prayers = extended.where((n) => !n.isReminder);
    expect(prayers.map((n) => n.id),
        original.take(prayers.length).map((n) => n.id));
    expect(
        extended.length, lessThanOrEqualTo(PrayerSchedule.maxPendingAndroid));
  });

  test('uses each actual prayer date after daily prayers have passed', () {
    final now = DateTime(2026, 6, 1, 23);
    final tomorrow = DateTime(2026, 6, 2);
    final schedule = PrayerSchedule.upcoming(
      coordinates: coordinates,
      now: now,
      voice: AudioCatalog.defaultAdhanId,
      preFajrReminder: true,
    );
    final tomorrowFajr = prayerTimesForDate(coordinates, tomorrow).fajr;
    final yesterdayFajr = prayerTimesForDate(coordinates, now).fajr;

    expect(schedule.first.title, 'تذكير قبل الفجر');
    expect(schedule.first.soundId, AudioCatalog.shortNotificationId);
    expect(schedule.first.isReminder, isTrue);
    expect(schedule.first.when,
        tomorrowFajr.subtract(const Duration(minutes: 10)));
    expect(schedule[1].when, tomorrowFajr);
    expect(schedule[1].soundId, AudioCatalog.defaultAdhanId);
    expect(schedule[1].when, isNot(yesterdayFajr.add(const Duration(days: 1))));
  });

  test('caps pending requests and keeps IDs unique and repeatable', () {
    final now = DateTime(2026, 1, 1);
    List<PrayerNotification> build(String voice) => PrayerSchedule.upcoming(
          coordinates: coordinates,
          now: now,
          voice: voice,
          preFajrReminder: true,
        );

    final first = build(AudioCatalog.defaultAdhanId);
    final second = build(AudioCatalog.defaultAdhanId);
    final changedVoice = build(AudioCatalog.basrawiId);

    expect(first, hasLength(PrayerSchedule.maxPendingAndroid));
    expect(first.map((n) => n.id).toSet(), hasLength(first.length));
    expect(first.map((n) => n.id), second.map((n) => n.id));
    expect(first.map((n) => n.when), second.map((n) => n.when));
    expect(first.firstWhere((n) => !n.isReminder).id,
        isNot(changedVoice.firstWhere((n) => !n.isReminder).id));
    expect(first.every((n) => PrayerNotification.ownsId(n.id)), isTrue);
  });

  test('iOS budget permits full replacement under the 64-request cap', () {
    final schedule = PrayerSchedule.upcoming(
      coordinates: coordinates,
      now: DateTime(2026, 1, 1),
      voice: AudioCatalog.defaultAdhanId,
      preFajrReminder: true,
      maxPending: PrayerSchedule.maxPendingIos,
    );

    expect(schedule, hasLength(30));
    expect(schedule.length * 2, lessThan(64));
  });

  test('changing coordinates changes the affected pending requests', () {
    final now = DateTime(2026, 8, 1);
    final first = PrayerSchedule.upcoming(
      coordinates: coordinates,
      now: now,
      voice: AudioCatalog.defaultAdhanId,
      preFajrReminder: false,
    );
    final moved = PrayerSchedule.upcoming(
      coordinates: PrayerCoordinates(40.0, 29.9, countryCode: 'TR'),
      now: now,
      voice: AudioCatalog.defaultAdhanId,
      preFajrReminder: false,
    );

    expect(first.first.when, isNot(moved.first.when));
    expect(first.first.id, isNot(moved.first.id));
    expect(first.every((n) => n.when.isAfter(now)), isTrue);
  });

  test('crossing the Detroit-Windsor border changes scheduled zone and IDs',
      () {
    final now = DateTime.utc(2025, 6, 21, 4);
    final detroit = PrayerSchedule.upcoming(
      coordinates:
          const PrayerCoordinates(42.3314, -83.0458, countryCode: 'US'),
      now: now,
      voice: AudioCatalog.defaultAdhanId,
      preFajrReminder: false,
      zoneId: 'America/Detroit',
    );
    final windsor = PrayerSchedule.upcoming(
      coordinates:
          const PrayerCoordinates(42.3174, -83.0364, countryCode: 'CA'),
      now: now,
      voice: AudioCatalog.defaultAdhanId,
      preFajrReminder: false,
      zoneId: 'America/Toronto',
    );
    expect(detroit.first.zoneId, 'America/Detroit');
    expect(windsor.first.zoneId, 'America/Toronto');
    expect(detroit.first.id, isNot(windsor.first.id));
    expect(detroit.map((n) => n.id).toSet(), hasLength(detroit.length));
    expect(windsor.map((n) => n.id).toSet(), hasLength(windsor.length));
  });
}
