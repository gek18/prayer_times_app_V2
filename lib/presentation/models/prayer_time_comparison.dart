import 'package:intl/intl.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:timezone/timezone.dart' as tz;

class PrayerTimeComparisonRowData {
  const PrayerTimeComparisonRowData({
    required this.event,
    required this.currentTime,
    required this.proposedTime,
    required this.differenceMinutes,
    required this.currentDayOffset,
    required this.proposedDayOffset,
  });

  final PrayerEvent event;
  final String? currentTime;
  final String? proposedTime;
  final int? differenceMinutes;
  final int? currentDayOffset;
  final int? proposedDayOffset;
}

class PrayerTimeComparisonData {
  const PrayerTimeComparisonData({
    required this.dateLabel,
    required this.localeName,
    required this.timezoneNoteRequired,
    required this.rows,
  });

  final String dateLabel;
  final String localeName;
  final bool timezoneNoteRequired;
  final List<PrayerTimeComparisonRowData> rows;

  PrayerTimeComparisonDisplayData localized(AppLocalizations l10n) {
    final numberFormat = NumberFormat.decimalPattern(localeName);
    String timeText(String? time, int? dayOffset) {
      if (time == null || dayOffset == null) return l10n.prayerTimeUnavailable;
      return dayOffset == 0
          ? time
          : '$time ${l10n.locationComparisonDayOffset(numberFormat.format(dayOffset))}';
    }

    String differenceText(int? difference) {
      if (difference == null) return l10n.prayerTimeUnavailable;
      if (difference == 0) return l10n.locationDifferenceUnchanged;
      return difference < 0
          ? l10n
              .locationDifferenceEarlier(numberFormat.format(difference.abs()))
          : l10n.locationDifferenceLater(numberFormat.format(difference));
    }

    final labels = <PrayerEvent, String>{
      PrayerEvent.fajr: l10n.prayerNameFajr,
      PrayerEvent.sunrise: l10n.prayerNameSunrise,
      PrayerEvent.dhuhr: l10n.prayerNameDhuhr,
      PrayerEvent.asr: l10n.prayerNameAsr,
      PrayerEvent.maghrib: l10n.prayerNameMaghrib,
      PrayerEvent.isha: l10n.prayerNameIsha,
    };
    return PrayerTimeComparisonDisplayData(
      dateLabel: dateLabel,
      timezoneNote:
          timezoneNoteRequired ? l10n.locationComparisonTimezoneNote : null,
      rows: [
        for (final row in rows)
          PrayerTimeComparisonDisplayRow(
            eventLabel: labels[row.event]!,
            currentTime: timeText(row.currentTime, row.currentDayOffset),
            proposedTime: timeText(row.proposedTime, row.proposedDayOffset),
            difference: differenceText(row.differenceMinutes),
            isSunrise: row.event == PrayerEvent.sunrise,
            semanticsLabel: [
              l10n.locationComparisonRowSemantics(
                labels[row.event]!,
                timeText(row.currentTime, row.currentDayOffset),
                timeText(row.proposedTime, row.proposedDayOffset),
                differenceText(row.differenceMinutes),
              ),
              if (row.event == PrayerEvent.sunrise) l10n.sunriseNotPrayer,
            ].join(', '),
          ),
      ],
    );
  }

  factory PrayerTimeComparisonData.fromDays({
    required PrayerDayResult current,
    required PrayerDayResult proposed,
    required DateTime comparisonDate,
    required String localeName,
  }) {
    final currentZone = tz.getLocation(current.zoneId);
    final proposedZone = tz.getLocation(proposed.zoneId);
    final formatter = DateFormat.jm(localeName);
    int wallMinute(DateTime instant, tz.Location zone) {
      final local = tz.TZDateTime.from(instant, zone);
      final reference = DateTime.utc(
        comparisonDate.year,
        comparisonDate.month,
        comparisonDate.day,
      );
      final localDate = DateTime.utc(local.year, local.month, local.day);
      return localDate.difference(reference).inDays * 1440 +
          local.hour * 60 +
          local.minute;
    }

    int? dayOffset(DateTime? instant, tz.Location zone) {
      if (instant == null) return null;
      final local = tz.TZDateTime.from(instant, zone);
      return DateTime.utc(local.year, local.month, local.day)
          .difference(DateTime.utc(
            comparisonDate.year,
            comparisonDate.month,
            comparisonDate.day,
          ))
          .inDays;
    }

    String? format(DateTime? instant, tz.Location zone) => instant == null
        ? null
        : formatter.format(tz.TZDateTime.from(instant, zone));

    final rows = <PrayerTimeComparisonRowData>[];
    for (final event in PrayerEvent.values) {
      final currentInstant = current.timeFor(event);
      final proposedInstant = proposed.timeFor(event);
      rows.add(PrayerTimeComparisonRowData(
        event: event,
        currentTime: format(currentInstant, currentZone),
        proposedTime: format(proposedInstant, proposedZone),
        differenceMinutes: currentInstant == null || proposedInstant == null
            ? null
            : wallMinute(proposedInstant, proposedZone) -
                wallMinute(currentInstant, currentZone),
        currentDayOffset: dayOffset(currentInstant, currentZone),
        proposedDayOffset: dayOffset(proposedInstant, proposedZone),
      ));
    }
    return PrayerTimeComparisonData(
      dateLabel: DateFormat.yMMMMd(localeName).format(comparisonDate),
      localeName: localeName,
      timezoneNoteRequired: current.zoneId != proposed.zoneId,
      rows: List.unmodifiable(rows),
    );
  }
}

class PrayerTimeComparisonDisplayData {
  const PrayerTimeComparisonDisplayData({
    required this.dateLabel,
    required this.timezoneNote,
    required this.rows,
  });

  final String dateLabel;
  final String? timezoneNote;
  final List<PrayerTimeComparisonDisplayRow> rows;
}

class PrayerTimeComparisonDisplayRow {
  const PrayerTimeComparisonDisplayRow({
    required this.eventLabel,
    required this.currentTime,
    required this.proposedTime,
    required this.difference,
    required this.isSunrise,
    required this.semanticsLabel,
  });

  final String eventLabel;
  final String currentTime;
  final String proposedTime;
  final String difference;
  final bool isSunrise;
  final String semanticsLabel;
}
