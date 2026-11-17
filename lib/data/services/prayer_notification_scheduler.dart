import 'prayer_calculation.dart';

abstract class PrayerNotificationScheduler {
  Future<bool> requestPermissions();
  Future<void> scheduleAllNotifications(PrayerCoordinates coordinates);
}
