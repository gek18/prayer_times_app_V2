// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get dailyPrayerTimes => 'Today\'s prayer times';

  @override
  String get openDailyDetails => 'Details';

  @override
  String get openDailyDetailsSemantics => 'Open daily prayer details';

  @override
  String get dailyDetailsTitle => 'Prayer times';

  @override
  String get back => 'Back';

  @override
  String get previousDay => 'Previous day';

  @override
  String get nextDay => 'Next day';

  @override
  String get today => 'Today';

  @override
  String selectedDateLabel(String gregorian, String hijri) {
    return '$gregorian • $hijri';
  }

  @override
  String selectedDateSemantics(String gregorian, String hijri) {
    return '$gregorian, $hijri, selected date';
  }

  @override
  String get noLiveCountdownForSelectedDay =>
      'A live countdown is shown only for the current day.';

  @override
  String get noRemainingEventsToday => 'No prayer time remains for today.';

  @override
  String get prayerScheduleHeading => 'Prayer schedule';

  @override
  String get calculationMethod => 'Calculation method';

  @override
  String get notificationSettingsNote =>
      'Prayer alerts are managed in Settings; separate per-prayer controls are unavailable.';

  @override
  String get prayerNameFajr => 'Fajr';

  @override
  String get prayerNameSunrise => 'Sunrise';

  @override
  String get prayerNameDhuhr => 'Dhuhr';

  @override
  String get prayerNameAsr => 'Asr';

  @override
  String get prayerNameMaghrib => 'Maghrib';

  @override
  String get prayerNameIsha => 'Isha';

  @override
  String get prayerStatePast => 'Passed';

  @override
  String get prayerStateUpcoming => 'Next';

  @override
  String get prayerStateFuture => 'Later';

  @override
  String get prayerStateUnavailable => 'Unavailable';

  @override
  String get sunriseMarker => 'Solar marker';

  @override
  String get sunriseNotPrayer => 'Sunrise is a solar marker, not a prayer';

  @override
  String get estimatedTime => 'Estimated';

  @override
  String get prayerTimeUnavailable => '—';

  @override
  String prayerEntrySemantics(String prayer, String time, String state) {
    return '$prayer, $time, $state';
  }

  @override
  String sunriseEntrySemantics(String prayer, String time, String state) {
    return '$prayer, $time, $state, solar marker and not a prayer';
  }

  @override
  String estimatedEntrySemantics(String prayer, String time, String state) {
    return '$prayer, $time, $state, estimated time';
  }

  @override
  String get selectedDayUnavailable =>
      'Prayer times are unavailable for this date.';

  @override
  String get selectedDayLoading => 'Loading prayer times…';

  @override
  String get nextPrayer => 'Next prayer';

  @override
  String get nextSolarEvent => 'Next solar event';

  @override
  String get remaining => 'Remaining';

  @override
  String get locationScreenTitle => 'Choose location';

  @override
  String get locationAppliedLabel => 'Applied location';

  @override
  String get locationAppliedHelp => 'Prayer times currently use this location.';

  @override
  String get locationNotAvailable => 'No applied location is available yet.';

  @override
  String get locationCurrentAction => 'Use current location';

  @override
  String get locationCurrentActionSemantics =>
      'Find and preview the current device location';

  @override
  String get locationCurrentActionHelp =>
      'Find your current location, review the candidate, then apply it.';

  @override
  String get locationCurrentConfirmTitle => 'Find current location?';

  @override
  String get locationCurrentConfirmBody =>
      'The app may request location permission, then show a candidate for review. Cancel to leave the current selection unchanged.';

  @override
  String get locationCurrentConfirmAction => 'Find and preview';

  @override
  String get locationCancel => 'Cancel';

  @override
  String get locationCancelSemantics =>
      'Cancel location selection without applying';

  @override
  String get locationSearchLabel => 'Search by city or address';

  @override
  String get locationSearchHint => 'City, country';

  @override
  String get locationSearchHelper =>
      'Enter a city and country, then find locations. Choose a result before applying it.';

  @override
  String get locationProviderCoverageNotice =>
      'Choose from locations returned by your device\'s geocoder. Coverage may vary.';

  @override
  String get locationDraftLabel => 'Search draft';

  @override
  String get locationDraftEmpty =>
      'Your query will appear here. It is not applied yet.';

  @override
  String locationDraftQuery(String query) {
    return 'Draft query: $query';
  }

  @override
  String locationDraftQuerySemantics(String query) {
    return 'Unapplied location search query: $query';
  }

  @override
  String get locationConfirmApply => 'Apply selected location';

  @override
  String get locationConfirmApplySemantics => 'Apply the selected location';

  @override
  String get locationSearchApplying => 'Finding locations…';

  @override
  String get locationCurrentApplying => 'Finding current location…';

  @override
  String get locationApplying => 'Applying selected location…';

  @override
  String get locationQueryRequired => 'Enter a city or address.';

  @override
  String get locationQueryTooShort => 'Enter at least two characters.';

  @override
  String get locationSearchFailure =>
      'Could not search locations. Try adding a country or region.';

  @override
  String get locationCurrentFailure =>
      'Could not complete current-location lookup. Check location permission and service availability.';

  @override
  String get locationClearSearch => 'Clear location search';

  @override
  String locationErrorSemantics(String message) {
    return 'Location operation failed: $message';
  }

  @override
  String get locationFindCandidates => 'Find locations';

  @override
  String get locationResultsLabel => 'Search results';

  @override
  String get locationSelectedCandidate => 'Selected location';

  @override
  String get locationNoCandidates =>
      'No matching locations were found. Try adding a country or region.';

  @override
  String get locationAppliedNotificationWarning =>
      'Location applied, but prayer reminders could not be refreshed.';

  @override
  String get locationApplyFailure =>
      'Could not apply this candidate. Your current in-app location and prayer data remain active.';
}
