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
