import 'package:flutter/material.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:intl/intl.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:timezone/timezone.dart' as tz;

/// Presentation only. All dates are supplied by the active prayer context.
abstract final class PrayerDisplay {
  static String hijriDate(DateTime localDate) =>
      HijriCalendar.fromDate(localDate).toFormat('dd MMMM yyyy');

  static String nextName(PrayerEvent? event, {required bool previousDate}) {
    if (event == null) return 'لا وقت متاح';
    final name = _getPrayerName(event);
    return previousDate ? '$name (من أمس)' : name;
  }

  static String _getPrayerName(PrayerEvent prayer) {
    switch (prayer) {
      case PrayerEvent.fajr:
        return 'الفجر';
      case PrayerEvent.sunrise:
        return 'الشروق';
      case PrayerEvent.dhuhr:
        return 'الظهر';
      case PrayerEvent.asr:
        return 'العصر';
      case PrayerEvent.maghrib:
        return 'المغرب';
      case PrayerEvent.isha:
        return 'العشاء';
    }
  }

  static String formatDuration(Duration duration) {
    if (duration.isNegative) return '00:00:00';
    String two(int n) => n.toString().padLeft(2, '0');
    return "${two(duration.inHours)}:${two(duration.inMinutes % 60)}:${two(duration.inSeconds % 60)}";
  }

  static String formatTime(DateTime? time, String? zoneId) {
    if (time == null || zoneId == null) return '--:--';
    final zone = tz.getLocation(zoneId);
    return DateFormat.Hm().format(tz.TZDateTime.from(time, zone));
  }

  static Gradient gradient(PrayerEvent? current) {
    Color start;
    final end = const Color(0xFF121212);

    switch (current) {
      case PrayerEvent.fajr:
        start = const Color(0xFF1a237e);
        break;
      case PrayerEvent.sunrise:
        start = const Color(0xFF4a148c);
        break;
      case PrayerEvent.dhuhr:
        start = const Color(0xFF01579b);
        break;
      case PrayerEvent.asr:
        start = const Color(0xFFe65100);
        break;
      case PrayerEvent.maghrib:
        start = const Color(0xFFb71c1c);
        break;
      case PrayerEvent.isha:
      case null:
        start = const Color(0xFF000000);
        break;
    }

    return LinearGradient(
      colors: [start.withValues(alpha: 0.5), end],
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      stops: const [0.0, 0.7],
    );
  }
}
