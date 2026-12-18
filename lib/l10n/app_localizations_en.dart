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
  String get locationCurrentCancel => 'Cancel';

  @override
  String get locationPermissionDenied =>
      'Location access was denied. You can choose a city manually or try again.';

  @override
  String get locationPermissionPermanentlyDenied =>
      'Location access is blocked in system settings. You can choose a city manually or change the app permission.';

  @override
  String get locationServicesDisabled =>
      'Location services are turned off. You can choose a city manually or turn them on in settings.';

  @override
  String get locationOpenAppSettings => 'Open app settings';

  @override
  String get locationOpenServicesSettings => 'Open location settings';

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
  String get locationFirstReviewTitle => 'Review first location';

  @override
  String get locationFirstTimetableHeading => 'Prayer times for this location';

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

  @override
  String get settingsTitle => 'Prayer settings';

  @override
  String get settingsLocationCalculation => 'Location and prayer calculation';

  @override
  String get settingsLocation => 'Location';

  @override
  String get settingsVoiceYasir => 'Yasir Al-Dosari';

  @override
  String get settingsVoiceNasser => 'Nasser Al-Qatami';

  @override
  String get settingsVoiceMishary => 'Mishary Al-Afasy';

  @override
  String get settingsVoiceAbdulBasit => 'Abdul Basit Abdus Samad';

  @override
  String get settingsVoiceHaram => 'Adhan from Al-Haram';

  @override
  String get settingsPermissionsTitle => 'Permissions required';

  @override
  String get settingsPermissionsBothBody =>
      'Notifications and exact alarms are disabled.\nPlease enable them in device settings.';

  @override
  String get settingsPermissionsNotificationsBody =>
      'You won’t receive prayer time alerts while notifications are off. You can turn them on in your device settings.';

  @override
  String get settingsPermissionsExactBody =>
      'Exact alarms are disabled.\nNotifications may be delayed.';

  @override
  String get settingsOkay => 'OK';

  @override
  String get settingsOffsetValidation =>
      'Minute adjustments must be between −180 and 180.';

  @override
  String get settingsSavedNotificationWarning =>
      'Settings were saved, but notifications could not be refreshed.';

  @override
  String get settingsSaved => 'Changes saved successfully.';

  @override
  String get settingsDebugNotificationScheduled =>
      'The test notification will arrive in 15 seconds.';

  @override
  String get settingsDebugNotificationFailed =>
      'Could not schedule the test notification.';

  @override
  String get settingsDebugRefreshCompleted =>
      'Background refresh diagnostic completed.';

  @override
  String get settingsDebugRefreshFailed =>
      'Background refresh diagnostic failed.';

  @override
  String get settingsDebugWorkerScheduled =>
      'A one-time WorkManager diagnostic task was queued.';

  @override
  String get settingsDebugWorkerFailed =>
      'Could not queue the WorkManager diagnostic task.';

  @override
  String get settingsNotificationsAndAlarmsDisabled =>
      'Notifications and exact alarms are disabled';

  @override
  String get settingsNotificationsDisabled => 'Notifications are disabled';

  @override
  String get settingsExactAlarmsDisabled => 'Exact alarms are disabled';

  @override
  String get settingsExactAlarmAccessAction => 'Allow exact alarms';

  @override
  String get settingsPermissionActivate => 'Enable permission';

  @override
  String get settingsPermissionLater => 'Later';

  @override
  String get settingsNotificationAccessAction => 'Enable notifications';

  @override
  String get settingsNotificationSettingsAction => 'Open settings';

  @override
  String get settingsNotificationAccessSummary =>
      'Allow prayer-time alerts and reminders.';

  @override
  String get settingsAdvancedCalculation => 'Advanced calculation settings';

  @override
  String get settingsCalculationHelp =>
      'The method is selected automatically by country and can be changed.';

  @override
  String get settingsAsr => 'Asr calculation';

  @override
  String get settingsAsrStandard => 'Standard (majority of schools)';

  @override
  String get settingsAsrHanafi => 'Hanafi';

  @override
  String get settingsAutomatic => 'Automatic';

  @override
  String get settingsHighLatitude => 'High-latitude rule';

  @override
  String get settingsMiddleOfNight => 'Middle of the night';

  @override
  String get settingsSeventhOfNight => 'One seventh of the night';

  @override
  String get settingsTwilightAngle => 'Twilight angle';

  @override
  String get settingsOffsets => 'Prayer-time adjustments in minutes (optional)';

  @override
  String get settingsAdhanVoice => 'Adhan voice';

  @override
  String get settingsDebugNotification =>
      'Test adhan notification (Debug only)';

  @override
  String get settingsDebugRefresh => 'Diagnose background refresh (Debug only)';

  @override
  String get settingsDebugWorker => 'Test WorkManager worker (one time)';

  @override
  String get settingsReminders => 'Reminders';

  @override
  String get settingsPreFajr => 'Pre-Fajr reminder';

  @override
  String get settingsPreFajrDescription =>
      'Send a reminder 10 minutes before the Fajr adhan';

  @override
  String get settingsSunrise => 'Sunrise alert';

  @override
  String get settingsSunriseDescription =>
      'Play a short notification sound at sunrise';

  @override
  String get settingsSave => 'Save changes';

  @override
  String get settingsApplicationName => 'Prayer Times';

  @override
  String get settingsLicenses => 'Licenses and timezone data source';

  @override
  String settingsMethodSummary(String mode, String method) {
    return '$mode: $method';
  }

  @override
  String get settingsAdjustmentsTitle => 'Prayer-time adjustments';

  @override
  String settingsAdjustmentsCount(int count) {
    return 'Adjusted times: $count';
  }

  @override
  String get settingsAdhanNotifications => 'Adhan and notifications';

  @override
  String get audioMadinah => 'Madinah Adhan';

  @override
  String get audioBasrawi => 'Ahmad Abdullah Basrawi';

  @override
  String get audioKhawaj => 'Tawfiq Abdul Hafiz Khawaj';

  @override
  String get audioAbdulazizRais => 'Abdulaziz Asad Rais';

  @override
  String get audioAbdullahRais => 'Abdullah Asad Rais';

  @override
  String get audioShortNotification => 'Short notification sound';

  @override
  String get settingsAbout => 'About';

  @override
  String get aboutDeveloper => 'Developer';

  @override
  String get privacySupportGroup => 'Privacy and support';

  @override
  String get privacyTitle => 'Privacy';

  @override
  String get privacyLocation =>
      'Prayer times and Qibla direction are calculated on this device using your selected location. The app saves your selected location and preferences on this device and schedules prayer reminders locally. Platform location and place-name services are used when you choose current location or search for a place.';

  @override
  String get privacyAds =>
      'If you allow ads through Google’s consent choices, the app requests non-personalized ads only. Google Mobile Ads may process device and request signals for ad delivery, frequency capping, and aggregated reporting. Ads are suppressed when consent or eligibility is unavailable.';

  @override
  String get privacyDiagnostics =>
      'The app does not automatically collect or attach diagnostic data to support requests.';

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get privacyPolicyPending =>
      'The full policy page is being prepared. Contact support for privacy questions.';

  @override
  String get privacyOptions => 'Privacy options';

  @override
  String get supportTitle => 'Support';

  @override
  String get supportEmailFallback =>
      'No email app could be opened. Copy this address and contact support:';

  @override
  String get supportCopyEmail => 'Copy email';

  @override
  String get supportEmailCopied => 'Support email copied';

  @override
  String get settingsDiagnostics => 'Diagnostics';

  @override
  String get adhanPreviewFailed => 'Could not play the adhan preview.';

  @override
  String get settingsOffsetsDraftHelp =>
      'Adjust by −180 to 180 minutes. Leave a field empty to remove its adjustment, then tap Save.';

  @override
  String get qiblaTitle => 'Qibla direction';

  @override
  String get qiblaPermissionRequired =>
      'Allow location access to find the Qibla direction.';

  @override
  String get qiblaPermissionFailure =>
      'Could not check location access. Try again.';

  @override
  String get qiblaPermissionPermanentlyDenied =>
      'Location access is blocked in system settings. Open app settings to allow Qibla direction.';

  @override
  String get qiblaLocationServicesDisabled =>
      'Turn on location services to calculate Qibla direction.';

  @override
  String get qiblaOpenAppSettings => 'Open app settings';

  @override
  String get qiblaOpenLocationSettings => 'Open location settings';

  @override
  String get qiblaSensorUnsupported =>
      'This device does not support the required compass sensors.';

  @override
  String get qiblaSensorFailure =>
      'Compass data could not be received. Try again.';

  @override
  String get qiblaLoading => 'Preparing the compass';

  @override
  String get qiblaRetry => 'Try again';

  @override
  String get qiblaNorth => 'N';

  @override
  String get qiblaEast => 'E';

  @override
  String get qiblaSouth => 'S';

  @override
  String get qiblaWest => 'W';

  @override
  String qiblaTurnRight(int degrees) {
    return '$degrees° right';
  }

  @override
  String qiblaTurnLeft(int degrees) {
    return '$degrees° left';
  }

  @override
  String get qiblaAligned => 'Aligned — this is the Qibla direction';

  @override
  String get qiblaPointTowardArrow => 'Turn toward the arrow to face the Qibla';

  @override
  String get qiblaHoldSteady =>
      'Hold the phone steady for a few seconds. Accuracy is excellent.';

  @override
  String get qiblaCalibrate =>
      'Move the phone in a figure eight to improve compass accuracy.';

  @override
  String get hisnSourceCredit =>
      'Sources: Hisn al-Muslim min Adhkar al-Kitab wa-l-Sunnah (General Presidency for the Affairs of the Grand Mosque and the Prophet\'s Mosque), and the Quran (Tanzil.net text, © 2007-2026 Tanzil Project, CC BY 3.0)';

  @override
  String get hisnTitle => 'Adhkar';

  @override
  String get hisnLoading => 'Loading supplications';

  @override
  String get hisnLoadFailure =>
      'Could not load the supplications. Check that the data is available and try again.';

  @override
  String get hisnEmpty => 'There are no supplications to show right now.';

  @override
  String hisnRepeatCount(int count) {
    return 'Repeat count: $count';
  }

  @override
  String get appearanceGroup => 'App preferences';

  @override
  String get appearanceTitle => 'Appearance';

  @override
  String get appearanceDark => 'Dark';

  @override
  String get appearanceLight => 'Light';

  @override
  String get appearanceSystem => 'Follow system';

  @override
  String get appearanceIndependent =>
      'Appearance saves immediately, independently of other Settings edits.';

  @override
  String get appearanceSaving => 'Saving appearance…';

  @override
  String get appearanceWriteFailure =>
      'Could not save appearance. Your displayed preference is unchanged. Select an option to try again.';

  @override
  String get appearanceReadFailure =>
      'Could not restore appearance. You can select a preference to save it.';

  @override
  String get storageRetry => 'Try again';

  @override
  String get homeStorageReadFailed =>
      'Saved data could not be verified. Prayer times are hidden until you retry. Your saved location has not been replaced.';

  @override
  String get settingsLoadFailed =>
      'Could not read your saved settings. Retry to load them before saving.';

  @override
  String get settingsSaveNotStarted =>
      'Could not read the saved settings. No changes were written. Please retry.';

  @override
  String get settingsSaveFailed =>
      'Saving failed. The previous value is unchanged. Please retry.';

  @override
  String get settingsSavePartial =>
      'The save was not fully confirmed. Some or all values changed in storage. Your draft is kept; retry to finish saving.';

  @override
  String get settingsSaveIndeterminate =>
      'Could not verify the saved value. Reload settings before trying again.';

  @override
  String get settingsPartialSyncWarning =>
      'Stored settings could not be synchronized with prayer times or reminders. Retry after checking storage.';

  @override
  String get settingsSavedSyncWarning =>
      'Settings were saved, but prayer times or reminders could not be refreshed. Retry synchronization.';

  @override
  String get audioCreditsTitle => 'Audio credits';

  @override
  String get audioCreditsIntro =>
      'Sources, usage terms and the changes made to the recordings included in this app.';

  @override
  String get audioCreditMadinahTitle => 'Madinah Adhan — ejaz215';

  @override
  String get audioCreditMadinahDetails =>
      'Call to prayer recording from the Prophet’s Mosque, Wikimedia Commons item 33937. Android uses the original Ogg file. The iOS notification excerpt is 0–20.60 seconds, converted to mono IMA4 CAF by Salat Time. Attribution: “Call to prayer from the Prophet’s Mosque (33937), by ejaz215.” No endorsement is implied.';

  @override
  String get audioCreditBasrawiTitle =>
      'Ahmed Abdullah Basrawi — IslamHouse attachment 1';

  @override
  String get audioCreditKhawajTitle =>
      'Tawfiq Abdul Hafiz Khawaj — IslamHouse attachment 2';

  @override
  String get audioCreditAbdulazizTitle =>
      'Abdulaziz Asaad Rais — IslamHouse attachment 5';

  @override
  String get audioCreditAbdullahTitle =>
      'Abdullah Asaad Rais — IslamHouse attachment 6';

  @override
  String get audioCreditBasrawiDetails =>
      'IslamHouse multi-voice Adhan collection, attachment 1. Android: 132.885-second, 160 kbps MP3 encode with −2.758 dB static gain. iOS: 0–28.05-second mono IMA4 CAF excerpt with −1.828 dB gain. Excerpt independently prepared by Salat Time; not an IslamHouse-issued or endorsed edition.';

  @override
  String get audioCreditKhawajDetails =>
      'IslamHouse multi-voice Adhan collection, attachment 2. Android: 190.224-second, 160 kbps MP3 encode with −1.833 dB static gain. iOS: 0–22.50-second mono IMA4 CAF excerpt with −1.167 dB gain. Excerpt independently prepared by Salat Time; not an IslamHouse-issued or endorsed edition.';

  @override
  String get audioCreditAbdulazizDetails =>
      'IslamHouse multi-voice Adhan collection, attachment 5. Android: 127.112-second, 160 kbps MP3 encode with −1.709 dB static gain. iOS: 0–16.80-second mono IMA4 CAF excerpt with −0.348 dB gain. Excerpt independently prepared by Salat Time; not an IslamHouse-issued or endorsed edition.';

  @override
  String get audioCreditAbdullahDetails =>
      'IslamHouse multi-voice Adhan collection, attachment 6. Android: 131.135-second, 160 kbps MP3 encode with −1.759 dB static gain. iOS: 0–18.55-second mono IMA4 CAF excerpt with −1.108 dB gain. Excerpt independently prepared by Salat Time; not an IslamHouse-issued or endorsed edition.';

  @override
  String get audioCreditNotificationTitle =>
      'Short notification — RibhavAgrawal via Pixabay, item 410276';

  @override
  String get audioCreditNotificationDetails =>
      'By RibhavAgrawal, Pixabay item 410276. Android: 4.032-second, 160 kbps MP3 with −1.635 dB static gain. iOS: 4.032-second mono IMA4 CAF with −1.135 dB gain. Used only for functional notification playback; the app does not provide standalone download, export or redistribution of this sound. No endorsement is implied.';

  @override
  String get audioCreditRightsNote =>
      'Use is subject to the linked terms and applicable rights. A source listing does not itself establish every performer or master-rights authorization.';

  @override
  String get audioCreditSource => 'Recording source';

  @override
  String get audioCreditCcBy => 'Creative Commons Attribution 3.0 (CC BY 3.0)';

  @override
  String get audioCreditIslamHousePolicy => 'IslamHouse content usage policy';

  @override
  String get audioCreditPixabayTerms => 'Pixabay Content License and terms';
}
