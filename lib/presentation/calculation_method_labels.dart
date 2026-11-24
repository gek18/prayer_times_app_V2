import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';

String calculationMethodLabel(
  AppLocalizations l10n,
  PrayerMethod method,
) =>
    switch (method) {
      PrayerMethod.turkey => l10n.prayerMethodTurkey,
      PrayerMethod.muslimWorldLeague => l10n.prayerMethodMwl,
      PrayerMethod.ummAlQura => l10n.prayerMethodUmmAlQura,
      PrayerMethod.egyptian => l10n.prayerMethodEgyptian,
      PrayerMethod.karachi => l10n.prayerMethodKarachi,
    };
