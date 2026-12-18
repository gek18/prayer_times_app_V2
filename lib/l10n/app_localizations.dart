import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en')
  ];

  /// Home section heading for the prayer schedule.
  ///
  /// In en, this message translates to:
  /// **'Today\'s prayer times'**
  String get dailyPrayerTimes;

  /// Short Home action that opens the complete daily prayer schedule.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get openDailyDetails;

  /// Accessible label for the Home details action.
  ///
  /// In en, this message translates to:
  /// **'Open daily prayer details'**
  String get openDailyDetailsSemantics;

  /// Title of the Daily Prayer Details screen.
  ///
  /// In en, this message translates to:
  /// **'Prayer times'**
  String get dailyDetailsTitle;

  /// Accessible label for returning to the previous screen.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// Accessible label for moving to the previous local calendar day.
  ///
  /// In en, this message translates to:
  /// **'Previous day'**
  String get previousDay;

  /// Accessible label for moving to the next local calendar day.
  ///
  /// In en, this message translates to:
  /// **'Next day'**
  String get nextDay;

  /// Action that returns the details screen to the current local day.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// Gregorian and Hijri labels for the selected local prayer date.
  ///
  /// In en, this message translates to:
  /// **'{gregorian} • {hijri}'**
  String selectedDateLabel(String gregorian, String hijri);

  /// Accessible description of the date currently displayed.
  ///
  /// In en, this message translates to:
  /// **'{gregorian}, {hijri}, selected date'**
  String selectedDateSemantics(String gregorian, String hijri);

  /// Explains why a historical or future date has no live countdown.
  ///
  /// In en, this message translates to:
  /// **'A live countdown is shown only for the current day.'**
  String get noLiveCountdownForSelectedDay;

  /// Message shown when all events on the current selected day have passed.
  ///
  /// In en, this message translates to:
  /// **'No prayer time remains for today.'**
  String get noRemainingEventsToday;

  /// Heading above the six daily prayer and sunrise entries.
  ///
  /// In en, this message translates to:
  /// **'Prayer schedule'**
  String get prayerScheduleHeading;

  /// Label for the active calculation profile shown with the selected day.
  ///
  /// In en, this message translates to:
  /// **'Calculation method'**
  String get calculationMethod;

  /// Read-only explanation because the app has no individual prayer notification preferences.
  ///
  /// In en, this message translates to:
  /// **'Prayer alerts are managed in Settings; separate per-prayer controls are unavailable.'**
  String get notificationSettingsNote;

  /// Name of the Fajr prayer.
  ///
  /// In en, this message translates to:
  /// **'Fajr'**
  String get prayerNameFajr;

  /// Name of the sunrise solar event.
  ///
  /// In en, this message translates to:
  /// **'Sunrise'**
  String get prayerNameSunrise;

  /// Name of the Dhuhr prayer.
  ///
  /// In en, this message translates to:
  /// **'Dhuhr'**
  String get prayerNameDhuhr;

  /// Name of the Asr prayer.
  ///
  /// In en, this message translates to:
  /// **'Asr'**
  String get prayerNameAsr;

  /// Name of the Maghrib prayer.
  ///
  /// In en, this message translates to:
  /// **'Maghrib'**
  String get prayerNameMaghrib;

  /// Name of the Isha prayer.
  ///
  /// In en, this message translates to:
  /// **'Isha'**
  String get prayerNameIsha;

  /// State label for a prayer time that has passed.
  ///
  /// In en, this message translates to:
  /// **'Passed'**
  String get prayerStatePast;

  /// State label for the current day's next prayer time.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get prayerStateUpcoming;

  /// State label for a later prayer time.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get prayerStateFuture;

  /// State label when a prayer time cannot be calculated.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get prayerStateUnavailable;

  /// Short label beside the sunrise event in the prayer timeline.
  ///
  /// In en, this message translates to:
  /// **'Solar marker'**
  String get sunriseMarker;

  /// Hero note explaining that sunrise is not an obligatory prayer.
  ///
  /// In en, this message translates to:
  /// **'Sunrise is a solar marker, not a prayer'**
  String get sunriseNotPrayer;

  /// Short label for a high-latitude estimated prayer time.
  ///
  /// In en, this message translates to:
  /// **'Estimated'**
  String get estimatedTime;

  /// Displayed value when a prayer time is unavailable.
  ///
  /// In en, this message translates to:
  /// **'—'**
  String get prayerTimeUnavailable;

  /// Accessible summary for one prayer entry.
  ///
  /// In en, this message translates to:
  /// **'{prayer}, {time}, {state}'**
  String prayerEntrySemantics(String prayer, String time, String state);

  /// Accessible summary for sunrise, clearly distinguished from an obligatory prayer.
  ///
  /// In en, this message translates to:
  /// **'{prayer}, {time}, {state}, solar marker and not a prayer'**
  String sunriseEntrySemantics(String prayer, String time, String state);

  /// Accessible summary for a calculated time estimated by the existing high-latitude policy.
  ///
  /// In en, this message translates to:
  /// **'{prayer}, {time}, {state}, estimated time'**
  String estimatedEntrySemantics(String prayer, String time, String state);

  /// Message shown when the existing calculation engine cannot provide a selected day.
  ///
  /// In en, this message translates to:
  /// **'Prayer times are unavailable for this date.'**
  String get selectedDayUnavailable;

  /// Message shown while the existing prayer model is loading.
  ///
  /// In en, this message translates to:
  /// **'Loading prayer times…'**
  String get selectedDayLoading;

  /// Hero label for the next obligatory prayer.
  ///
  /// In en, this message translates to:
  /// **'Next prayer'**
  String get nextPrayer;

  /// Hero label when sunrise is the next event.
  ///
  /// In en, this message translates to:
  /// **'Next solar event'**
  String get nextSolarEvent;

  /// Label before the current-day countdown.
  ///
  /// In en, this message translates to:
  /// **'Remaining'**
  String get remaining;

  /// Title of the production location selection screen.
  ///
  /// In en, this message translates to:
  /// **'Choose location'**
  String get locationScreenTitle;

  /// Label for the location currently used by prayer calculations.
  ///
  /// In en, this message translates to:
  /// **'Applied location'**
  String get locationAppliedLabel;

  /// Clarifies which location is currently active.
  ///
  /// In en, this message translates to:
  /// **'Prayer times currently use this location.'**
  String get locationAppliedHelp;

  /// Empty applied-location label before location is resolved.
  ///
  /// In en, this message translates to:
  /// **'No applied location is available yet.'**
  String get locationNotAvailable;

  /// Action to resolve the device's current location for preview.
  ///
  /// In en, this message translates to:
  /// **'Use current location'**
  String get locationCurrentAction;

  /// Accessible label for the current-location resolution action.
  ///
  /// In en, this message translates to:
  /// **'Find and preview the current device location'**
  String get locationCurrentActionSemantics;

  /// Explains that current location is previewed before application.
  ///
  /// In en, this message translates to:
  /// **'Find your current location, review the candidate, then apply it.'**
  String get locationCurrentActionHelp;

  /// Title before requesting a current-location candidate.
  ///
  /// In en, this message translates to:
  /// **'Find current location?'**
  String get locationCurrentConfirmTitle;

  /// Explains permission timing and preview before application.
  ///
  /// In en, this message translates to:
  /// **'The app may request location permission, then show a candidate for review. Cancel to leave the current selection unchanged.'**
  String get locationCurrentConfirmBody;

  /// Confirms the current-location resolution request.
  ///
  /// In en, this message translates to:
  /// **'Find and preview'**
  String get locationCurrentConfirmAction;

  /// No description provided for @locationCurrentCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get locationCurrentCancel;

  /// No description provided for @locationPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Location access was denied. You can choose a city manually or try again.'**
  String get locationPermissionDenied;

  /// No description provided for @locationPermissionPermanentlyDenied.
  ///
  /// In en, this message translates to:
  /// **'Location access is blocked in system settings. You can choose a city manually or change the app permission.'**
  String get locationPermissionPermanentlyDenied;

  /// No description provided for @locationServicesDisabled.
  ///
  /// In en, this message translates to:
  /// **'Location services are turned off. You can choose a city manually or turn them on in settings.'**
  String get locationServicesDisabled;

  /// No description provided for @locationOpenAppSettings.
  ///
  /// In en, this message translates to:
  /// **'Open app settings'**
  String get locationOpenAppSettings;

  /// No description provided for @locationOpenServicesSettings.
  ///
  /// In en, this message translates to:
  /// **'Open location settings'**
  String get locationOpenServicesSettings;

  /// Cancels location selection without applying the selected candidate.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get locationCancel;

  /// Accessible label for leaving the applied location unchanged.
  ///
  /// In en, this message translates to:
  /// **'Cancel location selection without applying'**
  String get locationCancelSemantics;

  /// Label of the manual location search field.
  ///
  /// In en, this message translates to:
  /// **'Search by city or address'**
  String get locationSearchLabel;

  /// Example shape for a specific manual location query.
  ///
  /// In en, this message translates to:
  /// **'City, country'**
  String get locationSearchHint;

  /// Helper text for the local manual-location query field.
  ///
  /// In en, this message translates to:
  /// **'Enter a city and country, then find locations. Choose a result before applying it.'**
  String get locationSearchHelper;

  /// Describes the platform geocoder's results and variable coverage.
  ///
  /// In en, this message translates to:
  /// **'Choose from locations returned by your device\'s geocoder. Coverage may vary.'**
  String get locationProviderCoverageNotice;

  /// Label for the local query preview, which is not an applied location.
  ///
  /// In en, this message translates to:
  /// **'Search draft'**
  String get locationDraftLabel;

  /// Initial state for the local search query preview.
  ///
  /// In en, this message translates to:
  /// **'Your query will appear here. It is not applied yet.'**
  String get locationDraftEmpty;

  /// Displays the user's local query draft without presenting it as a resolved candidate.
  ///
  /// In en, this message translates to:
  /// **'Draft query: {query}'**
  String locationDraftQuery(String query);

  /// Accessible label for the un-applied query preview.
  ///
  /// In en, this message translates to:
  /// **'Unapplied location search query: {query}'**
  String locationDraftQuerySemantics(String query);

  /// Applies the currently selected, previewed location candidate.
  ///
  /// In en, this message translates to:
  /// **'Apply selected location'**
  String get locationConfirmApply;

  /// Accessible label for applying the selected location candidate.
  ///
  /// In en, this message translates to:
  /// **'Apply the selected location'**
  String get locationConfirmApplySemantics;

  /// Progress label while resolving search candidates.
  ///
  /// In en, this message translates to:
  /// **'Finding locations…'**
  String get locationSearchApplying;

  /// Progress label while resolving a current-location candidate.
  ///
  /// In en, this message translates to:
  /// **'Finding current location…'**
  String get locationCurrentApplying;

  /// Progress label while preparing and applying a selected candidate.
  ///
  /// In en, this message translates to:
  /// **'Applying selected location…'**
  String get locationApplying;

  /// Validation error for an empty location query.
  ///
  /// In en, this message translates to:
  /// **'Enter a city or address.'**
  String get locationQueryRequired;

  /// Validation error matching the existing service's minimum query length.
  ///
  /// In en, this message translates to:
  /// **'Enter at least two characters.'**
  String get locationQueryTooShort;

  /// Generic failure shown when the platform candidate lookup fails.
  ///
  /// In en, this message translates to:
  /// **'Could not search locations. Try adding a country or region.'**
  String get locationSearchFailure;

  /// Generic failure for permission denial, unavailable location service, or current-location resolution failure.
  ///
  /// In en, this message translates to:
  /// **'Could not complete current-location lookup. Check location permission and service availability.'**
  String get locationCurrentFailure;

  /// Accessible label for clearing the manual location query.
  ///
  /// In en, this message translates to:
  /// **'Clear location search'**
  String get locationClearSearch;

  /// Accessible live-region label for a location operation error.
  ///
  /// In en, this message translates to:
  /// **'Location operation failed: {message}'**
  String locationErrorSemantics(String message);

  /// Starts a read-only search for location candidates.
  ///
  /// In en, this message translates to:
  /// **'Find locations'**
  String get locationFindCandidates;

  /// Heading for genuine location candidates returned by the platform geocoder.
  ///
  /// In en, this message translates to:
  /// **'Search results'**
  String get locationResultsLabel;

  /// Heading for the candidate preview before it is applied.
  ///
  /// In en, this message translates to:
  /// **'Selected location'**
  String get locationSelectedCandidate;

  /// Empty result state for candidate resolution.
  ///
  /// In en, this message translates to:
  /// **'No matching locations were found. Try adding a country or region.'**
  String get locationNoCandidates;

  /// Warning when location and prayer data are applied but notification scheduling fails.
  ///
  /// In en, this message translates to:
  /// **'Location applied, but prayer reminders could not be refreshed.'**
  String get locationAppliedNotificationWarning;

  /// Failure before application commitment; existing live location and prayer data remain active.
  ///
  /// In en, this message translates to:
  /// **'Could not apply this candidate. Your current in-app location and prayer data remain active.'**
  String get locationApplyFailure;

  /// No description provided for @locationChooseCityTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a city'**
  String get locationChooseCityTitle;

  /// No description provided for @locationChooseDifferentCity.
  ///
  /// In en, this message translates to:
  /// **'Choose a different city'**
  String get locationChooseDifferentCity;

  /// No description provided for @locationModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Location source'**
  String get locationModeLabel;

  /// No description provided for @locationModeManual.
  ///
  /// In en, this message translates to:
  /// **'Manual selection'**
  String get locationModeManual;

  /// No description provided for @locationModeAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic detection'**
  String get locationModeAutomatic;

  /// No description provided for @locationSearchFieldSemantics.
  ///
  /// In en, this message translates to:
  /// **'Search for a city or address'**
  String get locationSearchFieldSemantics;

  /// No description provided for @locationContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue to review'**
  String get locationContinue;

  /// No description provided for @locationPreparingReview.
  ///
  /// In en, this message translates to:
  /// **'Preparing the prayer-time comparison…'**
  String get locationPreparingReview;

  /// No description provided for @locationPreparationFailure.
  ///
  /// In en, this message translates to:
  /// **'A reliable comparison could not be prepared. Your current location is unchanged.'**
  String get locationPreparationFailure;

  /// No description provided for @locationFirstReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Review first location'**
  String get locationFirstReviewTitle;

  /// No description provided for @locationFirstTimetableHeading.
  ///
  /// In en, this message translates to:
  /// **'Prayer times for this location'**
  String get locationFirstTimetableHeading;

  /// No description provided for @locationReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Review location change'**
  String get locationReviewTitle;

  /// No description provided for @locationReviewCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current location'**
  String get locationReviewCurrent;

  /// No description provided for @locationReviewProposed.
  ///
  /// In en, this message translates to:
  /// **'New location'**
  String get locationReviewProposed;

  /// No description provided for @locationMethodWillChange.
  ///
  /// In en, this message translates to:
  /// **'The automatic calculation method will change'**
  String get locationMethodWillChange;

  /// No description provided for @locationMethodManualRemains.
  ///
  /// In en, this message translates to:
  /// **'Your manual method will remain active'**
  String get locationMethodManualRemains;

  /// No description provided for @locationMethodUnchanged.
  ///
  /// In en, this message translates to:
  /// **'The calculation method will remain the same'**
  String get locationMethodUnchanged;

  /// No description provided for @locationComparisonHeading.
  ///
  /// In en, this message translates to:
  /// **'Prayer-time comparison'**
  String get locationComparisonHeading;

  /// No description provided for @locationCompareCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get locationCompareCurrent;

  /// No description provided for @locationCompareProposed.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get locationCompareProposed;

  /// No description provided for @locationCompareDifference.
  ///
  /// In en, this message translates to:
  /// **'Difference'**
  String get locationCompareDifference;

  /// The same civil calendar date used for both prayer-time calculations.
  ///
  /// In en, this message translates to:
  /// **'Civil date: {date}'**
  String locationComparisonDate(String date);

  /// No description provided for @locationComparisonTimezoneNote.
  ///
  /// In en, this message translates to:
  /// **'Times use each city\'s local clock on the same civil date; this is not a comparison of absolute instants.'**
  String get locationComparisonTimezoneNote;

  /// No description provided for @locationComparisonDifferentDates.
  ///
  /// In en, this message translates to:
  /// **'The locations currently have different local dates. The table compares the same civil date in both.'**
  String get locationComparisonDifferentDates;

  /// No description provided for @locationReviewNoChangeUntilConfirm.
  ///
  /// In en, this message translates to:
  /// **'Your location and prayer times will not change before you confirm.'**
  String get locationReviewNoChangeUntilConfirm;

  /// No description provided for @locationPreviewUpdatedReviewAgain.
  ///
  /// In en, this message translates to:
  /// **'The preview changed. Review the updated comparison, then confirm again.'**
  String get locationPreviewUpdatedReviewAgain;

  /// No description provided for @locationConfirmNew.
  ///
  /// In en, this message translates to:
  /// **'Confirm new location'**
  String get locationConfirmNew;

  /// No description provided for @locationDifferenceUnchanged.
  ///
  /// In en, this message translates to:
  /// **'Unchanged'**
  String get locationDifferenceUnchanged;

  /// Proposed local clock time is earlier by a signed clock-time difference.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min earlier'**
  String locationDifferenceEarlier(String minutes);

  /// Proposed local clock time is later by a signed clock-time difference.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min later'**
  String locationDifferenceLater(String minutes);

  /// Civil day offset for an event that falls outside the comparison date.
  ///
  /// In en, this message translates to:
  /// **'({offset} day)'**
  String locationComparisonDayOffset(String offset);

  /// Accessible summary of one prayer-time comparison row.
  ///
  /// In en, this message translates to:
  /// **'{event}, current {current}, new {proposed}, {difference}'**
  String locationComparisonRowSemantics(
      String event, String current, String proposed, String difference);

  /// No description provided for @prayerMethodTurkey.
  ///
  /// In en, this message translates to:
  /// **'Presidency of Religious Affairs, Türkiye'**
  String get prayerMethodTurkey;

  /// No description provided for @prayerMethodMwl.
  ///
  /// In en, this message translates to:
  /// **'Muslim World League'**
  String get prayerMethodMwl;

  /// No description provided for @prayerMethodUmmAlQura.
  ///
  /// In en, this message translates to:
  /// **'Umm al-Qura University'**
  String get prayerMethodUmmAlQura;

  /// No description provided for @prayerMethodEgyptian.
  ///
  /// In en, this message translates to:
  /// **'Egyptian General Authority of Survey'**
  String get prayerMethodEgyptian;

  /// No description provided for @prayerMethodKarachi.
  ///
  /// In en, this message translates to:
  /// **'University of Islamic Sciences, Karachi'**
  String get prayerMethodKarachi;

  /// No description provided for @methodSelectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Calculation method'**
  String get methodSelectionTitle;

  /// No description provided for @methodSelectionChoicesHeading.
  ///
  /// In en, this message translates to:
  /// **'Choose a calculation method'**
  String get methodSelectionChoicesHeading;

  /// No description provided for @methodSelectionAppliedLocation.
  ///
  /// In en, this message translates to:
  /// **'Applied location'**
  String get methodSelectionAppliedLocation;

  /// No description provided for @methodSelectionCurrent.
  ///
  /// In en, this message translates to:
  /// **'Currently applied method'**
  String get methodSelectionCurrent;

  /// No description provided for @methodSelectionMode.
  ///
  /// In en, this message translates to:
  /// **'Selection mode'**
  String get methodSelectionMode;

  /// No description provided for @methodSelectionAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic by region'**
  String get methodSelectionAutomatic;

  /// No description provided for @methodSelectionAutomaticDescription.
  ///
  /// In en, this message translates to:
  /// **'The existing regional policy chooses a method for the applied location.'**
  String get methodSelectionAutomaticDescription;

  /// No description provided for @methodSelectionAutomaticEffective.
  ///
  /// In en, this message translates to:
  /// **'Currently resolves to {method}'**
  String methodSelectionAutomaticEffective(String method);

  /// No description provided for @methodSelectionManualDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose one of the calculation methods supported by this app.'**
  String get methodSelectionManualDescription;

  /// No description provided for @methodSelectionDraftNote.
  ///
  /// In en, this message translates to:
  /// **'Your selection is only a draft until you review and confirm its impact.'**
  String get methodSelectionDraftNote;

  /// No description provided for @methodSelectionContinue.
  ///
  /// In en, this message translates to:
  /// **'Review change'**
  String get methodSelectionContinue;

  /// No description provided for @methodSelectionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get methodSelectionCancel;

  /// No description provided for @methodSelectionLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading current calculation settings…'**
  String get methodSelectionLoading;

  /// No description provided for @methodSelectionPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing the prayer-time comparison…'**
  String get methodSelectionPreparing;

  /// No description provided for @methodSelectionLoadFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not load the current calculation settings.'**
  String get methodSelectionLoadFailure;

  /// No description provided for @methodSelectionPrepareFailure.
  ///
  /// In en, this message translates to:
  /// **'A reliable comparison could not be prepared. Nothing was changed.'**
  String get methodSelectionPrepareFailure;

  /// No description provided for @methodReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Review calculation method'**
  String get methodReviewTitle;

  /// No description provided for @methodReviewCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current method'**
  String get methodReviewCurrent;

  /// No description provided for @methodReviewProposed.
  ///
  /// In en, this message translates to:
  /// **'Proposed method'**
  String get methodReviewProposed;

  /// No description provided for @methodReviewCurrentMode.
  ///
  /// In en, this message translates to:
  /// **'Current mode'**
  String get methodReviewCurrentMode;

  /// No description provided for @methodReviewProposedMode.
  ///
  /// In en, this message translates to:
  /// **'Proposed mode'**
  String get methodReviewProposedMode;

  /// No description provided for @methodReviewComparisonHeading.
  ///
  /// In en, this message translates to:
  /// **'Prayer-time impact for {date}'**
  String methodReviewComparisonHeading(String date);

  /// No description provided for @methodReviewTimesUnchanged.
  ///
  /// In en, this message translates to:
  /// **'Prayer times for this date are unchanged. The selection mode will still change.'**
  String get methodReviewTimesUnchanged;

  /// No description provided for @methodReviewAutomaticToManual.
  ///
  /// In en, this message translates to:
  /// **'After confirmation, this method stays selected when your location changes.'**
  String get methodReviewAutomaticToManual;

  /// No description provided for @methodReviewManualToAutomatic.
  ///
  /// In en, this message translates to:
  /// **'After confirmation, the existing regional policy will choose the method when your location changes.'**
  String get methodReviewManualToAutomatic;

  /// No description provided for @methodReviewNoChangeUntilConfirm.
  ///
  /// In en, this message translates to:
  /// **'Your method, prayer times, and reminders stay unchanged until you confirm.'**
  String get methodReviewNoChangeUntilConfirm;

  /// No description provided for @methodReviewUpdated.
  ///
  /// In en, this message translates to:
  /// **'The calculation context changed. Review this updated comparison before confirming.'**
  String get methodReviewUpdated;

  /// No description provided for @methodReviewConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm method'**
  String get methodReviewConfirm;

  /// No description provided for @methodReviewCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get methodReviewCancel;

  /// No description provided for @methodReviewApplying.
  ///
  /// In en, this message translates to:
  /// **'Applying the confirmed calculation method…'**
  String get methodReviewApplying;

  /// No description provided for @methodReviewApplyRejected.
  ///
  /// In en, this message translates to:
  /// **'The method could not be applied. Your current selection remains active.'**
  String get methodReviewApplyRejected;

  /// No description provided for @methodReviewPersistenceIndeterminate.
  ///
  /// In en, this message translates to:
  /// **'The storage result could not be verified. Check the selected method before trying again.'**
  String get methodReviewPersistenceIndeterminate;

  /// No description provided for @methodReviewNotificationWarning.
  ///
  /// In en, this message translates to:
  /// **'The method was applied, but prayer reminders could not be refreshed.'**
  String get methodReviewNotificationWarning;

  /// No description provided for @methodSelectionApplied.
  ///
  /// In en, this message translates to:
  /// **'Calculation method updated.'**
  String get methodSelectionApplied;

  /// No description provided for @settingsMethodEntryAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic selection'**
  String get settingsMethodEntryAutomatic;

  /// No description provided for @settingsMethodEntryManual.
  ///
  /// In en, this message translates to:
  /// **'Manual selection'**
  String get settingsMethodEntryManual;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Prayer settings'**
  String get settingsTitle;

  /// No description provided for @settingsLocationCalculation.
  ///
  /// In en, this message translates to:
  /// **'Location and prayer calculation'**
  String get settingsLocationCalculation;

  /// No description provided for @settingsLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get settingsLocation;

  /// No description provided for @settingsVoiceYasir.
  ///
  /// In en, this message translates to:
  /// **'Yasir Al-Dosari'**
  String get settingsVoiceYasir;

  /// No description provided for @settingsVoiceNasser.
  ///
  /// In en, this message translates to:
  /// **'Nasser Al-Qatami'**
  String get settingsVoiceNasser;

  /// No description provided for @settingsVoiceMishary.
  ///
  /// In en, this message translates to:
  /// **'Mishary Al-Afasy'**
  String get settingsVoiceMishary;

  /// No description provided for @settingsVoiceAbdulBasit.
  ///
  /// In en, this message translates to:
  /// **'Abdul Basit Abdus Samad'**
  String get settingsVoiceAbdulBasit;

  /// No description provided for @settingsVoiceHaram.
  ///
  /// In en, this message translates to:
  /// **'Adhan from Al-Haram'**
  String get settingsVoiceHaram;

  /// No description provided for @settingsPermissionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Permissions required'**
  String get settingsPermissionsTitle;

  /// No description provided for @settingsPermissionsBothBody.
  ///
  /// In en, this message translates to:
  /// **'Notifications and exact alarms are disabled.\nPlease enable them in device settings.'**
  String get settingsPermissionsBothBody;

  /// No description provided for @settingsPermissionsNotificationsBody.
  ///
  /// In en, this message translates to:
  /// **'You won’t receive prayer time alerts while notifications are off. You can turn them on in your device settings.'**
  String get settingsPermissionsNotificationsBody;

  /// No description provided for @settingsPermissionsExactBody.
  ///
  /// In en, this message translates to:
  /// **'Exact alarms are disabled.\nNotifications may be delayed.'**
  String get settingsPermissionsExactBody;

  /// No description provided for @settingsOkay.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get settingsOkay;

  /// No description provided for @settingsOffsetValidation.
  ///
  /// In en, this message translates to:
  /// **'Minute adjustments must be between −180 and 180.'**
  String get settingsOffsetValidation;

  /// No description provided for @settingsSavedNotificationWarning.
  ///
  /// In en, this message translates to:
  /// **'Settings were saved, but notifications could not be refreshed.'**
  String get settingsSavedNotificationWarning;

  /// No description provided for @settingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Changes saved successfully.'**
  String get settingsSaved;

  /// No description provided for @settingsDebugNotificationScheduled.
  ///
  /// In en, this message translates to:
  /// **'The test notification will arrive in 15 seconds.'**
  String get settingsDebugNotificationScheduled;

  /// No description provided for @settingsDebugNotificationFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not schedule the test notification.'**
  String get settingsDebugNotificationFailed;

  /// No description provided for @settingsDebugRefreshCompleted.
  ///
  /// In en, this message translates to:
  /// **'Background refresh diagnostic completed.'**
  String get settingsDebugRefreshCompleted;

  /// No description provided for @settingsDebugRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'Background refresh diagnostic failed.'**
  String get settingsDebugRefreshFailed;

  /// No description provided for @settingsDebugWorkerScheduled.
  ///
  /// In en, this message translates to:
  /// **'A one-time WorkManager diagnostic task was queued.'**
  String get settingsDebugWorkerScheduled;

  /// No description provided for @settingsDebugWorkerFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not queue the WorkManager diagnostic task.'**
  String get settingsDebugWorkerFailed;

  /// No description provided for @settingsNotificationsAndAlarmsDisabled.
  ///
  /// In en, this message translates to:
  /// **'Notifications and exact alarms are disabled'**
  String get settingsNotificationsAndAlarmsDisabled;

  /// No description provided for @settingsNotificationsDisabled.
  ///
  /// In en, this message translates to:
  /// **'Notifications are disabled'**
  String get settingsNotificationsDisabled;

  /// No description provided for @settingsExactAlarmsDisabled.
  ///
  /// In en, this message translates to:
  /// **'Exact alarms are disabled'**
  String get settingsExactAlarmsDisabled;

  /// No description provided for @settingsExactAlarmAccessAction.
  ///
  /// In en, this message translates to:
  /// **'Allow exact alarms'**
  String get settingsExactAlarmAccessAction;

  /// No description provided for @settingsPermissionActivate.
  ///
  /// In en, this message translates to:
  /// **'Enable permission'**
  String get settingsPermissionActivate;

  /// No description provided for @settingsPermissionLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get settingsPermissionLater;

  /// No description provided for @settingsNotificationAccessAction.
  ///
  /// In en, this message translates to:
  /// **'Enable notifications'**
  String get settingsNotificationAccessAction;

  /// No description provided for @settingsNotificationSettingsAction.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get settingsNotificationSettingsAction;

  /// No description provided for @settingsNotificationAccessSummary.
  ///
  /// In en, this message translates to:
  /// **'Allow prayer-time alerts and reminders.'**
  String get settingsNotificationAccessSummary;

  /// No description provided for @settingsAdvancedCalculation.
  ///
  /// In en, this message translates to:
  /// **'Advanced calculation settings'**
  String get settingsAdvancedCalculation;

  /// No description provided for @settingsCalculationHelp.
  ///
  /// In en, this message translates to:
  /// **'The method is selected automatically by country and can be changed.'**
  String get settingsCalculationHelp;

  /// No description provided for @settingsAsr.
  ///
  /// In en, this message translates to:
  /// **'Asr calculation'**
  String get settingsAsr;

  /// No description provided for @settingsAsrStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard (majority of schools)'**
  String get settingsAsrStandard;

  /// No description provided for @settingsAsrHanafi.
  ///
  /// In en, this message translates to:
  /// **'Hanafi'**
  String get settingsAsrHanafi;

  /// No description provided for @settingsAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get settingsAutomatic;

  /// No description provided for @settingsHighLatitude.
  ///
  /// In en, this message translates to:
  /// **'High-latitude rule'**
  String get settingsHighLatitude;

  /// No description provided for @settingsMiddleOfNight.
  ///
  /// In en, this message translates to:
  /// **'Middle of the night'**
  String get settingsMiddleOfNight;

  /// No description provided for @settingsSeventhOfNight.
  ///
  /// In en, this message translates to:
  /// **'One seventh of the night'**
  String get settingsSeventhOfNight;

  /// No description provided for @settingsTwilightAngle.
  ///
  /// In en, this message translates to:
  /// **'Twilight angle'**
  String get settingsTwilightAngle;

  /// No description provided for @settingsOffsets.
  ///
  /// In en, this message translates to:
  /// **'Prayer-time adjustments in minutes (optional)'**
  String get settingsOffsets;

  /// No description provided for @settingsAdhanVoice.
  ///
  /// In en, this message translates to:
  /// **'Adhan voice'**
  String get settingsAdhanVoice;

  /// No description provided for @settingsDebugNotification.
  ///
  /// In en, this message translates to:
  /// **'Test adhan notification (Debug only)'**
  String get settingsDebugNotification;

  /// No description provided for @settingsDebugRefresh.
  ///
  /// In en, this message translates to:
  /// **'Diagnose background refresh (Debug only)'**
  String get settingsDebugRefresh;

  /// No description provided for @settingsDebugWorker.
  ///
  /// In en, this message translates to:
  /// **'Test WorkManager worker (one time)'**
  String get settingsDebugWorker;

  /// No description provided for @settingsReminders.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get settingsReminders;

  /// No description provided for @settingsPreFajr.
  ///
  /// In en, this message translates to:
  /// **'Pre-Fajr reminder'**
  String get settingsPreFajr;

  /// No description provided for @settingsPreFajrDescription.
  ///
  /// In en, this message translates to:
  /// **'Send a reminder 10 minutes before the Fajr adhan'**
  String get settingsPreFajrDescription;

  /// No description provided for @settingsSunrise.
  ///
  /// In en, this message translates to:
  /// **'Sunrise alert'**
  String get settingsSunrise;

  /// No description provided for @settingsSunriseDescription.
  ///
  /// In en, this message translates to:
  /// **'Play a short notification sound at sunrise'**
  String get settingsSunriseDescription;

  /// No description provided for @settingsSave.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get settingsSave;

  /// No description provided for @settingsApplicationName.
  ///
  /// In en, this message translates to:
  /// **'Prayer Times'**
  String get settingsApplicationName;

  /// No description provided for @settingsLicenses.
  ///
  /// In en, this message translates to:
  /// **'Licenses and timezone data source'**
  String get settingsLicenses;

  /// Calculation method summary in Settings.
  ///
  /// In en, this message translates to:
  /// **'{mode}: {method}'**
  String settingsMethodSummary(String mode, String method);

  /// No description provided for @settingsAdjustmentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Prayer-time adjustments'**
  String get settingsAdjustmentsTitle;

  /// No description provided for @settingsAdjustmentsCount.
  ///
  /// In en, this message translates to:
  /// **'Adjusted times: {count}'**
  String settingsAdjustmentsCount(int count);

  /// No description provided for @settingsAdhanNotifications.
  ///
  /// In en, this message translates to:
  /// **'Adhan and notifications'**
  String get settingsAdhanNotifications;

  /// Approved Madinah adhan recording display name. Stable ID is adhan_madinah.
  ///
  /// In en, this message translates to:
  /// **'Madinah Adhan'**
  String get audioMadinah;

  /// Approved adhan recording by Ahmad Abdullah Basrawi.
  ///
  /// In en, this message translates to:
  /// **'Ahmad Abdullah Basrawi'**
  String get audioBasrawi;

  /// Approved adhan recording by Tawfiq Abdul Hafiz Khawaj.
  ///
  /// In en, this message translates to:
  /// **'Tawfiq Abdul Hafiz Khawaj'**
  String get audioKhawaj;

  /// Approved adhan recording by Abdulaziz Asad Rais.
  ///
  /// In en, this message translates to:
  /// **'Abdulaziz Asad Rais'**
  String get audioAbdulazizRais;

  /// Approved adhan recording by Abdullah Asad Rais.
  ///
  /// In en, this message translates to:
  /// **'Abdullah Asad Rais'**
  String get audioAbdullahRais;

  /// Functional short notification sound, not an adhan selection.
  ///
  /// In en, this message translates to:
  /// **'Short notification sound'**
  String get audioShortNotification;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @aboutDeveloper.
  ///
  /// In en, this message translates to:
  /// **'Developer'**
  String get aboutDeveloper;

  /// No description provided for @privacySupportGroup.
  ///
  /// In en, this message translates to:
  /// **'Privacy and support'**
  String get privacySupportGroup;

  /// No description provided for @privacyTitle.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get privacyTitle;

  /// No description provided for @privacyLocation.
  ///
  /// In en, this message translates to:
  /// **'Prayer times and Qibla direction are calculated on this device using your selected location. The app saves your selected location and preferences on this device and schedules prayer reminders locally. Platform location and place-name services are used when you choose current location or search for a place.'**
  String get privacyLocation;

  /// No description provided for @privacyAds.
  ///
  /// In en, this message translates to:
  /// **'If you allow ads through Google’s consent choices, the app requests non-personalized ads only. Google Mobile Ads may process device and request signals for ad delivery, frequency capping, and aggregated reporting. Ads are suppressed when consent or eligibility is unavailable.'**
  String get privacyAds;

  /// No description provided for @privacyDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'The app does not automatically collect or attach diagnostic data to support requests.'**
  String get privacyDiagnostics;

  /// No description provided for @privacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacyPolicy;

  /// No description provided for @privacyPolicyPending.
  ///
  /// In en, this message translates to:
  /// **'The full policy page is being prepared. Contact support for privacy questions.'**
  String get privacyPolicyPending;

  /// No description provided for @privacyOptions.
  ///
  /// In en, this message translates to:
  /// **'Privacy options'**
  String get privacyOptions;

  /// No description provided for @supportTitle.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get supportTitle;

  /// No description provided for @supportEmailFallback.
  ///
  /// In en, this message translates to:
  /// **'No email app could be opened. Copy this address and contact support:'**
  String get supportEmailFallback;

  /// No description provided for @supportCopyEmail.
  ///
  /// In en, this message translates to:
  /// **'Copy email'**
  String get supportCopyEmail;

  /// No description provided for @supportEmailCopied.
  ///
  /// In en, this message translates to:
  /// **'Support email copied'**
  String get supportEmailCopied;

  /// No description provided for @settingsDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get settingsDiagnostics;

  /// No description provided for @adhanPreviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not play the adhan preview.'**
  String get adhanPreviewFailed;

  /// No description provided for @settingsOffsetsDraftHelp.
  ///
  /// In en, this message translates to:
  /// **'Adjust by −180 to 180 minutes. Leave a field empty to remove its adjustment, then tap Save.'**
  String get settingsOffsetsDraftHelp;

  /// No description provided for @qiblaTitle.
  ///
  /// In en, this message translates to:
  /// **'Qibla direction'**
  String get qiblaTitle;

  /// No description provided for @qiblaPermissionRequired.
  ///
  /// In en, this message translates to:
  /// **'Allow location access to find the Qibla direction.'**
  String get qiblaPermissionRequired;

  /// No description provided for @qiblaPermissionFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not check location access. Try again.'**
  String get qiblaPermissionFailure;

  /// No description provided for @qiblaPermissionPermanentlyDenied.
  ///
  /// In en, this message translates to:
  /// **'Location access is blocked in system settings. Open app settings to allow Qibla direction.'**
  String get qiblaPermissionPermanentlyDenied;

  /// No description provided for @qiblaLocationServicesDisabled.
  ///
  /// In en, this message translates to:
  /// **'Turn on location services to calculate Qibla direction.'**
  String get qiblaLocationServicesDisabled;

  /// No description provided for @qiblaOpenAppSettings.
  ///
  /// In en, this message translates to:
  /// **'Open app settings'**
  String get qiblaOpenAppSettings;

  /// No description provided for @qiblaOpenLocationSettings.
  ///
  /// In en, this message translates to:
  /// **'Open location settings'**
  String get qiblaOpenLocationSettings;

  /// No description provided for @qiblaSensorUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This device does not support the required compass sensors.'**
  String get qiblaSensorUnsupported;

  /// No description provided for @qiblaSensorFailure.
  ///
  /// In en, this message translates to:
  /// **'Compass data could not be received. Try again.'**
  String get qiblaSensorFailure;

  /// No description provided for @qiblaLoading.
  ///
  /// In en, this message translates to:
  /// **'Preparing the compass'**
  String get qiblaLoading;

  /// No description provided for @qiblaRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get qiblaRetry;

  /// No description provided for @qiblaNorth.
  ///
  /// In en, this message translates to:
  /// **'N'**
  String get qiblaNorth;

  /// No description provided for @qiblaEast.
  ///
  /// In en, this message translates to:
  /// **'E'**
  String get qiblaEast;

  /// No description provided for @qiblaSouth.
  ///
  /// In en, this message translates to:
  /// **'S'**
  String get qiblaSouth;

  /// No description provided for @qiblaWest.
  ///
  /// In en, this message translates to:
  /// **'W'**
  String get qiblaWest;

  /// No description provided for @qiblaTurnRight.
  ///
  /// In en, this message translates to:
  /// **'{degrees}° right'**
  String qiblaTurnRight(int degrees);

  /// No description provided for @qiblaTurnLeft.
  ///
  /// In en, this message translates to:
  /// **'{degrees}° left'**
  String qiblaTurnLeft(int degrees);

  /// No description provided for @qiblaAligned.
  ///
  /// In en, this message translates to:
  /// **'Aligned — this is the Qibla direction'**
  String get qiblaAligned;

  /// No description provided for @qiblaPointTowardArrow.
  ///
  /// In en, this message translates to:
  /// **'Turn toward the arrow to face the Qibla'**
  String get qiblaPointTowardArrow;

  /// No description provided for @qiblaHoldSteady.
  ///
  /// In en, this message translates to:
  /// **'Hold the phone steady for a few seconds. Accuracy is excellent.'**
  String get qiblaHoldSteady;

  /// No description provided for @qiblaCalibrate.
  ///
  /// In en, this message translates to:
  /// **'Move the phone in a figure eight to improve compass accuracy.'**
  String get qiblaCalibrate;

  /// No description provided for @hisnSourceCredit.
  ///
  /// In en, this message translates to:
  /// **'Sources: Hisn al-Muslim min Adhkar al-Kitab wa-l-Sunnah (General Presidency for the Affairs of the Grand Mosque and the Prophet\'s Mosque), and the Quran (Tanzil.net text, © 2007-2026 Tanzil Project, CC BY 3.0)'**
  String get hisnSourceCredit;

  /// No description provided for @hisnTitle.
  ///
  /// In en, this message translates to:
  /// **'Adhkar'**
  String get hisnTitle;

  /// No description provided for @hisnLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading supplications'**
  String get hisnLoading;

  /// No description provided for @hisnLoadFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not load the supplications. Check that the data is available and try again.'**
  String get hisnLoadFailure;

  /// No description provided for @hisnEmpty.
  ///
  /// In en, this message translates to:
  /// **'There are no supplications to show right now.'**
  String get hisnEmpty;

  /// No description provided for @hisnRepeatCount.
  ///
  /// In en, this message translates to:
  /// **'Repeat count: {count}'**
  String hisnRepeatCount(int count);

  /// No description provided for @appearanceGroup.
  ///
  /// In en, this message translates to:
  /// **'App preferences'**
  String get appearanceGroup;

  /// No description provided for @appearanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearanceTitle;

  /// No description provided for @appearanceDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get appearanceDark;

  /// No description provided for @appearanceLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get appearanceLight;

  /// No description provided for @appearanceSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow system'**
  String get appearanceSystem;

  /// No description provided for @appearanceIndependent.
  ///
  /// In en, this message translates to:
  /// **'Appearance saves immediately, independently of other Settings edits.'**
  String get appearanceIndependent;

  /// No description provided for @appearanceSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving appearance…'**
  String get appearanceSaving;

  /// No description provided for @appearanceWriteFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not save appearance. Your displayed preference is unchanged. Select an option to try again.'**
  String get appearanceWriteFailure;

  /// No description provided for @appearanceReadFailure.
  ///
  /// In en, this message translates to:
  /// **'Could not restore appearance. You can select a preference to save it.'**
  String get appearanceReadFailure;

  /// No description provided for @storageRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get storageRetry;

  /// No description provided for @homeStorageReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Saved data could not be verified. Prayer times are hidden until you retry. Your saved location has not been replaced.'**
  String get homeStorageReadFailed;

  /// No description provided for @settingsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read your saved settings. Retry to load them before saving.'**
  String get settingsLoadFailed;

  /// No description provided for @settingsSaveNotStarted.
  ///
  /// In en, this message translates to:
  /// **'Could not read the saved settings. No changes were written. Please retry.'**
  String get settingsSaveNotStarted;

  /// No description provided for @settingsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Saving failed. The previous value is unchanged. Please retry.'**
  String get settingsSaveFailed;

  /// No description provided for @settingsSavePartial.
  ///
  /// In en, this message translates to:
  /// **'The save was not fully confirmed. Some or all values changed in storage. Your draft is kept; retry to finish saving.'**
  String get settingsSavePartial;

  /// No description provided for @settingsSaveIndeterminate.
  ///
  /// In en, this message translates to:
  /// **'Could not verify the saved value. Reload settings before trying again.'**
  String get settingsSaveIndeterminate;

  /// No description provided for @settingsPartialSyncWarning.
  ///
  /// In en, this message translates to:
  /// **'Stored settings could not be synchronized with prayer times or reminders. Retry after checking storage.'**
  String get settingsPartialSyncWarning;

  /// No description provided for @settingsSavedSyncWarning.
  ///
  /// In en, this message translates to:
  /// **'Settings were saved, but prayer times or reminders could not be refreshed. Retry synchronization.'**
  String get settingsSavedSyncWarning;

  /// No description provided for @audioCreditsTitle.
  ///
  /// In en, this message translates to:
  /// **'Audio credits'**
  String get audioCreditsTitle;

  /// No description provided for @audioCreditsIntro.
  ///
  /// In en, this message translates to:
  /// **'Sources, usage terms and the changes made to the recordings included in this app.'**
  String get audioCreditsIntro;

  /// No description provided for @audioCreditMadinahTitle.
  ///
  /// In en, this message translates to:
  /// **'Madinah Adhan — ejaz215'**
  String get audioCreditMadinahTitle;

  /// No description provided for @audioCreditMadinahDetails.
  ///
  /// In en, this message translates to:
  /// **'Call to prayer recording from the Prophet’s Mosque, Wikimedia Commons item 33937. Android uses the original Ogg file. The iOS notification excerpt is 0–20.60 seconds, converted to mono IMA4 CAF by Salat Time. Attribution: “Call to prayer from the Prophet’s Mosque (33937), by ejaz215.” No endorsement is implied.'**
  String get audioCreditMadinahDetails;

  /// No description provided for @audioCreditBasrawiTitle.
  ///
  /// In en, this message translates to:
  /// **'Ahmed Abdullah Basrawi — IslamHouse attachment 1'**
  String get audioCreditBasrawiTitle;

  /// No description provided for @audioCreditKhawajTitle.
  ///
  /// In en, this message translates to:
  /// **'Tawfiq Abdul Hafiz Khawaj — IslamHouse attachment 2'**
  String get audioCreditKhawajTitle;

  /// No description provided for @audioCreditAbdulazizTitle.
  ///
  /// In en, this message translates to:
  /// **'Abdulaziz Asaad Rais — IslamHouse attachment 5'**
  String get audioCreditAbdulazizTitle;

  /// No description provided for @audioCreditAbdullahTitle.
  ///
  /// In en, this message translates to:
  /// **'Abdullah Asaad Rais — IslamHouse attachment 6'**
  String get audioCreditAbdullahTitle;

  /// No description provided for @audioCreditBasrawiDetails.
  ///
  /// In en, this message translates to:
  /// **'IslamHouse multi-voice Adhan collection, attachment 1. Android: 132.885-second, 160 kbps MP3 encode with −2.758 dB static gain. iOS: 0–28.05-second mono IMA4 CAF excerpt with −1.828 dB gain. Excerpt independently prepared by Salat Time; not an IslamHouse-issued or endorsed edition.'**
  String get audioCreditBasrawiDetails;

  /// No description provided for @audioCreditKhawajDetails.
  ///
  /// In en, this message translates to:
  /// **'IslamHouse multi-voice Adhan collection, attachment 2. Android: 190.224-second, 160 kbps MP3 encode with −1.833 dB static gain. iOS: 0–22.50-second mono IMA4 CAF excerpt with −1.167 dB gain. Excerpt independently prepared by Salat Time; not an IslamHouse-issued or endorsed edition.'**
  String get audioCreditKhawajDetails;

  /// No description provided for @audioCreditAbdulazizDetails.
  ///
  /// In en, this message translates to:
  /// **'IslamHouse multi-voice Adhan collection, attachment 5. Android: 127.112-second, 160 kbps MP3 encode with −1.709 dB static gain. iOS: 0–16.80-second mono IMA4 CAF excerpt with −0.348 dB gain. Excerpt independently prepared by Salat Time; not an IslamHouse-issued or endorsed edition.'**
  String get audioCreditAbdulazizDetails;

  /// No description provided for @audioCreditAbdullahDetails.
  ///
  /// In en, this message translates to:
  /// **'IslamHouse multi-voice Adhan collection, attachment 6. Android: 131.135-second, 160 kbps MP3 encode with −1.759 dB static gain. iOS: 0–18.55-second mono IMA4 CAF excerpt with −1.108 dB gain. Excerpt independently prepared by Salat Time; not an IslamHouse-issued or endorsed edition.'**
  String get audioCreditAbdullahDetails;

  /// No description provided for @audioCreditNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Short notification — RibhavAgrawal via Pixabay, item 410276'**
  String get audioCreditNotificationTitle;

  /// No description provided for @audioCreditNotificationDetails.
  ///
  /// In en, this message translates to:
  /// **'By RibhavAgrawal, Pixabay item 410276. Android: 4.032-second, 160 kbps MP3 with −1.635 dB static gain. iOS: 4.032-second mono IMA4 CAF with −1.135 dB gain. Used only for functional notification playback; the app does not provide standalone download, export or redistribution of this sound. No endorsement is implied.'**
  String get audioCreditNotificationDetails;

  /// No description provided for @audioCreditRightsNote.
  ///
  /// In en, this message translates to:
  /// **'Use is subject to the linked terms and applicable rights. A source listing does not itself establish every performer or master-rights authorization.'**
  String get audioCreditRightsNote;

  /// No description provided for @audioCreditSource.
  ///
  /// In en, this message translates to:
  /// **'Recording source'**
  String get audioCreditSource;

  /// No description provided for @audioCreditCcBy.
  ///
  /// In en, this message translates to:
  /// **'Creative Commons Attribution 3.0 (CC BY 3.0)'**
  String get audioCreditCcBy;

  /// No description provided for @audioCreditIslamHousePolicy.
  ///
  /// In en, this message translates to:
  /// **'IslamHouse content usage policy'**
  String get audioCreditIslamHousePolicy;

  /// No description provided for @audioCreditPixabayTerms.
  ///
  /// In en, this message translates to:
  /// **'Pixabay Content License and terms'**
  String get audioCreditPixabayTerms;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
