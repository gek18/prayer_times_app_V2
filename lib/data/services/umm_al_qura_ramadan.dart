import 'package:hijri/hijri_calendar.dart';

// Saudi Supreme Court announcements, inclusive start and exclusive end.
// For years without a confirmed announcement, the bundled Umm al-Qura
// calendar is a prediction and may differ from a later moon-sighting ruling.
const _confirmedRamadans = <(int, int)>[
  (20230323, 20230421), // 1444 AH
  (20240311, 20240410), // 1445 AH
  (20250301, 20250330), // 1446 AH
  (20260218, 20260320), // 1447 AH
];

/// Whether the local civil date uses Umm al-Qura's Ramadan Isha interval.
bool isUmmAlQuraRamadanDate(DateTime date) {
  final day = date.year * 10000 + date.month * 100 + date.day;
  for (final (start, end) in _confirmedRamadans) {
    if (day >= start && day < end) return true;
  }
  // Each listed Gregorian year has a complete confirmed Ramadan interval.
  // Do not let a conflicting calculated boundary override its announcement.
  if (date.year >= 2023 && date.year <= 2026) return false;
  return HijriCalendar.fromDate(DateTime.utc(date.year, date.month, date.day))
          .hMonth ==
      9;
}
