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

  @override
  String get locationChooseCityTitle => 'Choose a city';

  @override
  String get locationChooseDifferentCity => 'Choose a different city';

  @override
  String get locationModeLabel => 'Location source';

  @override
  String get locationModeManual => 'Manual selection';

  @override
  String get locationModeAutomatic => 'Automatic detection';

  @override
  String get locationSearchFieldSemantics => 'Search for a city or address';

  @override
  String get locationContinue => 'Continue to review';

  @override
  String get locationPreparingReview => 'Preparing the prayer-time comparison…';

  @override
  String get locationPreparationFailure =>
      'A reliable comparison could not be prepared. Your current location is unchanged.';

  @override
  String get locationReviewTitle => 'Review location change';

  @override
  String get locationReviewCurrent => 'Current location';

  @override
  String get locationReviewProposed => 'New location';

  @override
  String get locationMethodWillChange =>
      'The automatic calculation method will change';

  @override
  String get locationMethodManualRemains =>
      'Your manual method will remain active';

  @override
  String get locationMethodUnchanged =>
      'The calculation method will remain the same';

  @override
  String get locationComparisonHeading => 'Prayer-time comparison';

  @override
  String get locationCompareCurrent => 'Current';

  @override
  String get locationCompareProposed => 'New';

  @override
  String get locationCompareDifference => 'Difference';

  @override
  String locationComparisonDate(String date) {
    return 'Civil date: $date';
  }

  @override
  String get locationComparisonTimezoneNote =>
      'Times use each city\'s local clock on the same civil date; this is not a comparison of absolute instants.';

  @override
  String get locationComparisonDifferentDates =>
      'The locations currently have different local dates. The table compares the same civil date in both.';

  @override
  String get locationReviewNoChangeUntilConfirm =>
      'Your location and prayer times will not change before you confirm.';

  @override
  String get locationPreviewUpdatedReviewAgain =>
      'The preview changed. Review the updated comparison, then confirm again.';

  @override
  String get locationConfirmNew => 'Confirm new location';

  @override
  String get locationDifferenceUnchanged => 'Unchanged';

  @override
  String locationDifferenceEarlier(String minutes) {
    return '$minutes min earlier';
  }

  @override
  String locationDifferenceLater(String minutes) {
    return '$minutes min later';
  }

  @override
  String locationComparisonDayOffset(String offset) {
    return '($offset day)';
  }

  @override
  String locationComparisonRowSemantics(
      String event, String current, String proposed, String difference) {
    return '$event, current $current, new $proposed, $difference';
  }

  @override
  String get prayerMethodTurkey => 'Presidency of Religious Affairs, Türkiye';

  @override
  String get prayerMethodMwl => 'Muslim World League';

  @override
  String get prayerMethodUmmAlQura => 'Umm al-Qura University';

  @override
  String get prayerMethodEgyptian => 'Egyptian General Authority of Survey';

  @override
  String get prayerMethodKarachi => 'University of Islamic Sciences, Karachi';

  @override
  String get methodSelectionTitle => 'Calculation method';

  @override
  String get methodSelectionChoicesHeading => 'Choose a calculation method';

  @override
  String get methodSelectionAppliedLocation => 'Applied location';

  @override
  String get methodSelectionCurrent => 'Currently applied method';

  @override
  String get methodSelectionMode => 'Selection mode';

  @override
  String get methodSelectionAutomatic => 'Automatic by region';

  @override
  String get methodSelectionAutomaticDescription =>
      'The existing regional policy chooses a method for the applied location.';

  @override
  String methodSelectionAutomaticEffective(String method) {
    return 'Currently resolves to $method';
  }

  @override
  String get methodSelectionManualDescription =>
      'Choose one of the calculation methods supported by this app.';

  @override
  String get methodSelectionDraftNote =>
      'Your selection is only a draft until you review and confirm its impact.';

  @override
  String get methodSelectionContinue => 'Review change';

  @override
  String get methodSelectionCancel => 'Cancel';

  @override
  String get methodSelectionLoading => 'Loading current calculation settings…';

  @override
  String get methodSelectionPreparing =>
      'Preparing the prayer-time comparison…';

  @override
  String get methodSelectionLoadFailure =>
      'Could not load the current calculation settings.';

  @override
  String get methodSelectionPrepareFailure =>
      'A reliable comparison could not be prepared. Nothing was changed.';

  @override
  String get methodReviewTitle => 'Review calculation method';

  @override
  String get methodReviewCurrent => 'Current method';

  @override
  String get methodReviewProposed => 'Proposed method';

  @override
  String get methodReviewCurrentMode => 'Current mode';

  @override
  String get methodReviewProposedMode => 'Proposed mode';

  @override
  String methodReviewComparisonHeading(String date) {
    return 'Prayer-time impact for $date';
  }

  @override
  String get methodReviewTimesUnchanged =>
      'Prayer times for this date are unchanged. The selection mode will still change.';

  @override
  String get methodReviewAutomaticToManual =>
      'After confirmation, this method stays selected when your location changes.';

  @override
  String get methodReviewManualToAutomatic =>
      'After confirmation, the existing regional policy will choose the method when your location changes.';

  @override
  String get methodReviewNoChangeUntilConfirm =>
      'Your method, prayer times, and reminders stay unchanged until you confirm.';

  @override
  String get methodReviewUpdated =>
      'The calculation context changed. Review this updated comparison before confirming.';

  @override
  String get methodReviewConfirm => 'Confirm method';

  @override
  String get methodReviewCancel => 'Cancel';

  @override
  String get methodReviewApplying =>
      'Applying the confirmed calculation method…';

  @override
  String get methodReviewApplyRejected =>
      'The method could not be applied. Your current selection remains active.';

  @override
  String get methodReviewPersistenceIndeterminate =>
      'The storage result could not be verified. Check the selected method before trying again.';

  @override
  String get methodReviewNotificationWarning =>
      'The method was applied, but prayer reminders could not be refreshed.';

  @override
  String get methodSelectionApplied => 'Calculation method updated.';

  @override
  String get settingsMethodEntryAutomatic => 'Automatic selection';

  @override
  String get settingsMethodEntryManual => 'Manual selection';
}
