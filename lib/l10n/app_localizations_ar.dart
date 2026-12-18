// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get dailyPrayerTimes => 'مواقيت اليوم';

  @override
  String get openDailyDetails => 'التفاصيل';

  @override
  String get openDailyDetailsSemantics => 'عرض تفاصيل مواقيت اليوم';

  @override
  String get dailyDetailsTitle => 'مواقيت اليوم';

  @override
  String get back => 'رجوع';

  @override
  String get previousDay => 'اليوم السابق';

  @override
  String get nextDay => 'اليوم التالي';

  @override
  String get today => 'اليوم';

  @override
  String selectedDateLabel(String gregorian, String hijri) {
    return '$gregorian • $hijri';
  }

  @override
  String selectedDateSemantics(String gregorian, String hijri) {
    return '$gregorian، $hijri، التاريخ المعروض';
  }

  @override
  String get noLiveCountdownForSelectedDay =>
      'العد التنازلي والحالة المباشرة متاحان لليوم الحالي فقط.';

  @override
  String get noRemainingEventsToday => 'لا توجد مواقيت متبقية لهذا اليوم.';

  @override
  String get prayerScheduleHeading => 'أوقات الصلاة';

  @override
  String get calculationMethod => 'طريقة الحساب';

  @override
  String get notificationSettingsNote =>
      'تُدار تنبيهات الصلاة من الإعدادات؛ لا تتوفر إعدادات مستقلة لكل صلاة.';

  @override
  String get prayerNameFajr => 'الفجر';

  @override
  String get prayerNameSunrise => 'الشروق';

  @override
  String get prayerNameDhuhr => 'الظهر';

  @override
  String get prayerNameAsr => 'العصر';

  @override
  String get prayerNameMaghrib => 'المغرب';

  @override
  String get prayerNameIsha => 'العشاء';

  @override
  String get prayerStatePast => 'مضى';

  @override
  String get prayerStateUpcoming => 'القادم';

  @override
  String get prayerStateFuture => 'لاحقًا';

  @override
  String get prayerStateUnavailable => 'غير متاح';

  @override
  String get sunriseMarker => 'مؤشر شمسي';

  @override
  String get sunriseNotPrayer => 'الشروق مؤشر شمسي، وليس صلاة';

  @override
  String get estimatedTime => 'تقديري';

  @override
  String get prayerTimeUnavailable => '—';

  @override
  String prayerEntrySemantics(String prayer, String time, String state) {
    return '$prayer، $time، $state';
  }

  @override
  String sunriseEntrySemantics(String prayer, String time, String state) {
    return '$prayer، $time، $state، مؤشر شمسي وليس صلاة';
  }

  @override
  String estimatedEntrySemantics(String prayer, String time, String state) {
    return '$prayer، $time، $state، وقت تقديري';
  }

  @override
  String get selectedDayUnavailable => 'مواقيت الصلاة غير متاحة لهذا التاريخ.';

  @override
  String get selectedDayLoading => 'جارٍ تحميل مواقيت الصلاة…';

  @override
  String get nextPrayer => 'الصلاة القادمة';

  @override
  String get nextSolarEvent => 'الحدث الشمسي القادم';

  @override
  String get remaining => 'متبقي';

  @override
  String get locationScreenTitle => 'الموقع';

  @override
  String get locationAppliedLabel => 'الموقع المطبق';

  @override
  String get locationAppliedHelp => 'تُحسب المواقيت حاليًا لهذا الموقع.';

  @override
  String get locationNotAvailable => 'لا يوجد موقع مطبق حتى الآن.';

  @override
  String get locationCurrentAction => 'استخدام موقعي الحالي';

  @override
  String get locationCurrentActionSemantics =>
      'تحديد موقع الجهاز الحالي ومعاينته';

  @override
  String get locationCurrentActionHelp => 'حدد موقعك الحالي وراجعه قبل تطبيقه.';

  @override
  String get locationCurrentConfirmTitle => 'تحديد الموقع الحالي؟';

  @override
  String get locationCurrentConfirmBody =>
      'قد يطلب التطبيق إذن الموقع، ثم يعرض الموقع لمراجعته. ألغِ للعودة دون تغيير الاختيار الحالي.';

  @override
  String get locationCurrentConfirmAction => 'تحديد الموقع ومعاينته';

  @override
  String get locationCurrentCancel => 'إلغاء';

  @override
  String get locationPermissionDenied =>
      'تم رفض الوصول إلى الموقع. يمكنك اختيار مدينة يدويًا أو المحاولة مرة أخرى.';

  @override
  String get locationPermissionPermanentlyDenied =>
      'الوصول إلى الموقع محظور في إعدادات النظام. يمكنك اختيار مدينة يدويًا أو تغيير إذن التطبيق.';

  @override
  String get locationServicesDisabled =>
      'خدمات الموقع متوقفة. يمكنك اختيار مدينة يدويًا أو تشغيلها من الإعدادات.';

  @override
  String get locationOpenAppSettings => 'فتح إعدادات التطبيق';

  @override
  String get locationOpenServicesSettings => 'فتح إعدادات الموقع';

  @override
  String get locationCancel => 'إلغاء';

  @override
  String get locationCancelSemantics => 'إلغاء اختيار الموقع دون تطبيقه';

  @override
  String get locationSearchLabel => 'البحث بالمدينة أو العنوان';

  @override
  String get locationSearchHint => 'المدينة، الدولة';

  @override
  String get locationSearchHelper =>
      'اكتب مدينة ودولة ثم ابحث. اختر نتيجة لمعاينتها قبل التطبيق.';

  @override
  String get locationProviderCoverageNotice =>
      'اختر من المواقع التي تعرضها خدمة الجهاز. قد يختلف نطاق النتائج.';

  @override
  String get locationDraftLabel => 'مسودة البحث';

  @override
  String get locationDraftEmpty => 'سيظهر استعلامك هنا. لم يُطبق بعد.';

  @override
  String locationDraftQuery(String query) {
    return 'استعلام غير مطبق: $query';
  }

  @override
  String locationDraftQuerySemantics(String query) {
    return 'استعلام بحث عن موقع لم يطبق: $query';
  }

  @override
  String get locationConfirmApply => 'تطبيق الموقع المحدد';

  @override
  String get locationConfirmApplySemantics => 'تطبيق الموقع الذي تمت معاينته';

  @override
  String get locationSearchApplying => 'جارٍ البحث عن المواقع…';

  @override
  String get locationCurrentApplying => 'جارٍ تحديد الموقع الحالي…';

  @override
  String get locationApplying => 'جارٍ تطبيق الموقع المحدد…';

  @override
  String get locationQueryRequired => 'أدخل مدينة أو عنوانًا.';

  @override
  String get locationQueryTooShort => 'أدخل حرفين على الأقل.';

  @override
  String get locationSearchFailure =>
      'تعذر البحث عن المواقع. جرّب مدينة أو دولة أخرى.';

  @override
  String get locationCurrentFailure =>
      'تعذر تحديد الموقع الحالي. تحقق من إذن الموقع وتوفر الخدمة.';

  @override
  String get locationClearSearch => 'مسح بحث الموقع';

  @override
  String locationErrorSemantics(String message) {
    return 'تعذر إجراء الموقع: $message';
  }

  @override
  String get locationFindCandidates => 'البحث عن المواقع';

  @override
  String get locationResultsLabel => 'نتائج البحث';

  @override
  String get locationSelectedCandidate => 'الموقع المحدد';

  @override
  String get locationNoCandidates =>
      'لم يتم العثور على مواقع مطابقة. أضف الدولة أو المنطقة إلى البحث.';

  @override
  String get locationAppliedNotificationWarning =>
      'تم تطبيق الموقع، لكن تعذر تحديث تذكيرات الصلاة.';

  @override
  String get locationApplyFailure =>
      'تعذر تطبيق هذا الموقع. بقي الموقع الحالي ومواقيت الصلاة قيد الاستخدام.';

  @override
  String get locationChooseCityTitle => 'اختر مدينة';

  @override
  String get locationChooseDifferentCity => 'اختر مدينة مختلفة';

  @override
  String get locationModeLabel => 'مصدر الموقع';

  @override
  String get locationModeManual => 'اختيار يدوي';

  @override
  String get locationModeAutomatic => 'تحديد تلقائي';

  @override
  String get locationSearchFieldSemantics => 'ابحث عن مدينة أو عنوان';

  @override
  String get locationContinue => 'متابعة إلى المراجعة';

  @override
  String get locationPreparingReview => 'جارٍ إعداد مقارنة المواقيت…';

  @override
  String get locationPreparationFailure =>
      'تعذر إعداد مقارنة موثوقة لهذا الموقع. لم يتغير موقعك الحالي.';

  @override
  String get locationFirstReviewTitle => 'مراجعة الموقع الأول';

  @override
  String get locationFirstTimetableHeading => 'مواقيت الصلاة لهذا الموقع';

  @override
  String get locationReviewTitle => 'مراجعة تغيير الموقع';

  @override
  String get locationReviewCurrent => 'الموقع الحالي';

  @override
  String get locationReviewProposed => 'الموقع الجديد';

  @override
  String get locationMethodWillChange => 'ستتغير طريقة الحساب تلقائيًا';

  @override
  String get locationMethodManualRemains => 'سيبقى اختيارك اليدوي فعالًا';

  @override
  String get locationMethodUnchanged => 'لن تتغير طريقة الحساب';

  @override
  String get locationComparisonHeading => 'مقارنة المواقيت';

  @override
  String get locationCompareCurrent => 'الحالي';

  @override
  String get locationCompareProposed => 'الجديد';

  @override
  String get locationCompareDifference => 'الفرق';

  @override
  String locationComparisonDate(String date) {
    return 'التاريخ المدني: $date';
  }

  @override
  String get locationComparisonTimezoneNote =>
      'تعرض المقارنة الساعة المحلية لكل مدينة في التاريخ المدني نفسه؛ ولا تعبّر عن فرق بين اللحظات الفعلية.';

  @override
  String get locationComparisonDifferentDates =>
      'يختلف التاريخ المحلي اليوم بين الموقعين. يعرض الجدول التاريخ المدني نفسه في كليهما.';

  @override
  String get locationReviewNoChangeUntilConfirm =>
      'لن يتغير موقعك أو مواقيتك قبل التأكيد.';

  @override
  String get locationPreviewUpdatedReviewAgain =>
      'تغيرت بيانات المعاينة. راجع المقارنة المحدثة ثم أكد مرة أخرى.';

  @override
  String get locationConfirmNew => 'تأكيد الموقع الجديد';

  @override
  String get locationDifferenceUnchanged => 'دون تغيير';

  @override
  String locationDifferenceEarlier(String minutes) {
    return 'أبكر بـ $minutes د';
  }

  @override
  String locationDifferenceLater(String minutes) {
    return 'متأخر بـ $minutes د';
  }

  @override
  String locationComparisonDayOffset(String offset) {
    return '($offset يوم)';
  }

  @override
  String locationComparisonRowSemantics(
      String event, String current, String proposed, String difference) {
    return '$event، الحالي $current، الجديد $proposed، $difference';
  }

  @override
  String get prayerMethodTurkey => 'رئاسة الشؤون الدينية التركية';

  @override
  String get prayerMethodMwl => 'رابطة العالم الإسلامي';

  @override
  String get prayerMethodUmmAlQura => 'أم القرى';

  @override
  String get prayerMethodEgyptian => 'الهيئة المصرية العامة للمساحة';

  @override
  String get prayerMethodKarachi => 'جامعة العلوم الإسلامية بكراتشي';

  @override
  String get methodSelectionTitle => 'طريقة الحساب';

  @override
  String get methodSelectionChoicesHeading => 'اختر طريقة الحساب';

  @override
  String get methodSelectionAppliedLocation => 'الموقع المطبق';

  @override
  String get methodSelectionCurrent => 'طريقة الحساب المطبقة حاليًا';

  @override
  String get methodSelectionMode => 'نمط الاختيار';

  @override
  String get methodSelectionAutomatic => 'تلقائي حسب المنطقة';

  @override
  String get methodSelectionAutomaticDescription =>
      'تختار السياسة الإقليمية الحالية طريقة الحساب لهذا الموقع.';

  @override
  String methodSelectionAutomaticEffective(String method) {
    return 'الطريقة الحالية: $method';
  }

  @override
  String get methodSelectionManualDescription =>
      'اختر إحدى طرق الحساب التي يدعمها التطبيق.';

  @override
  String get methodSelectionDraftNote =>
      'اختيارك مسودة فقط حتى تراجع أثره وتؤكده.';

  @override
  String get methodSelectionContinue => 'مراجعة التغيير';

  @override
  String get methodSelectionCancel => 'إلغاء';

  @override
  String get methodSelectionLoading => 'جارٍ تحميل إعدادات الحساب الحالية…';

  @override
  String get methodSelectionPreparing => 'جارٍ إعداد مقارنة مواقيت الصلاة…';

  @override
  String get methodSelectionLoadFailure => 'تعذر تحميل إعدادات الحساب الحالية.';

  @override
  String get methodSelectionPrepareFailure =>
      'تعذر إعداد مقارنة موثوقة. لم يتغير شيء.';

  @override
  String get methodReviewTitle => 'مراجعة طريقة الحساب';

  @override
  String get methodReviewCurrent => 'الطريقة الحالية';

  @override
  String get methodReviewProposed => 'الطريقة المقترحة';

  @override
  String get methodReviewCurrentMode => 'النمط الحالي';

  @override
  String get methodReviewProposedMode => 'النمط المقترح';

  @override
  String methodReviewComparisonHeading(String date) {
    return 'أثر مواقيت الصلاة في $date';
  }

  @override
  String get methodReviewTimesUnchanged =>
      'لن تتغير مواقيت هذا التاريخ، لكن نمط الاختيار سيتغير.';

  @override
  String get methodReviewAutomaticToManual =>
      'بعد التأكيد، ستبقى هذه الطريقة محددة عند تغيير موقعك.';

  @override
  String get methodReviewManualToAutomatic =>
      'بعد التأكيد، ستختار السياسة الإقليمية الحالية الطريقة عند تغيير موقعك.';

  @override
  String get methodReviewNoChangeUntilConfirm =>
      'لن تتغير الطريقة أو المواقيت أو التذكيرات قبل التأكيد.';

  @override
  String get methodReviewUpdated =>
      'تغير سياق الحساب. راجع هذه المقارنة المحدثة قبل التأكيد.';

  @override
  String get methodReviewConfirm => 'تأكيد الطريقة';

  @override
  String get methodReviewCancel => 'إلغاء';

  @override
  String get methodReviewApplying => 'جارٍ تطبيق طريقة الحساب المؤكدة…';

  @override
  String get methodReviewApplyRejected =>
      'تعذر تطبيق الطريقة. بقي الاختيار الحالي فعالًا.';

  @override
  String get methodReviewPersistenceIndeterminate =>
      'تعذر التحقق من نتيجة الحفظ. تحقق من الطريقة المحددة قبل المحاولة مرة أخرى.';

  @override
  String get methodReviewNotificationWarning =>
      'تم تطبيق الطريقة، لكن تعذر تحديث تذكيرات الصلاة.';

  @override
  String get methodSelectionApplied => 'تم تحديث طريقة الحساب.';

  @override
  String get settingsMethodEntryAutomatic => 'اختيار تلقائي';

  @override
  String get settingsMethodEntryManual => 'اختيار يدوي';

  @override
  String get settingsTitle => 'إعدادات الصلاة';

  @override
  String get settingsLocationCalculation => 'الموقع وحساب الصلاة';

  @override
  String get settingsLocation => 'الموقع';

  @override
  String get settingsVoiceYasir => 'ياسر الدوسري';

  @override
  String get settingsVoiceNasser => 'ناصر القطامي';

  @override
  String get settingsVoiceMishary => 'مشاري العفاسي';

  @override
  String get settingsVoiceAbdulBasit => 'عبد الباسط عبد الصمد';

  @override
  String get settingsVoiceHaram => 'أذان الحرم';

  @override
  String get settingsPermissionsTitle => 'الصلاحيات مطلوبة';

  @override
  String get settingsPermissionsBothBody =>
      'الإشعارات والجدولة الدقيقة معطلتان.\nيرجى تفعيلهما من إعدادات الجهاز.';

  @override
  String get settingsPermissionsNotificationsBody =>
      'لن تصلك تنبيهات مواقيت الصلاة ما دامت الإشعارات معطّلة. يمكنك تفعيلها من إعدادات الجهاز.';

  @override
  String get settingsPermissionsExactBody =>
      'الجدولة الدقيقة (Exact Alarm) غير مفعلة.\nقد تتأخر الإشعارات.';

  @override
  String get settingsOkay => 'حسناً';

  @override
  String get settingsOffsetValidation =>
      'تعديل الدقائق يجب أن يكون بين −180 و180';

  @override
  String get settingsSavedNotificationWarning =>
      'تم حفظ الإعدادات، لكن تعذّر تحديث الإشعارات.';

  @override
  String get settingsSaved => 'تم حفظ التعديلات بنجاح';

  @override
  String get settingsDebugNotificationScheduled =>
      'سيصل إشعار الاختبار خلال 15 ثانية';

  @override
  String get settingsDebugNotificationFailed => 'تعذّر جدولة إشعار الاختبار';

  @override
  String get settingsDebugRefreshCompleted => 'اكتمل تشخيص تحديث الخلفية';

  @override
  String get settingsDebugRefreshFailed => 'تعذّر تشخيص تحديث الخلفية';

  @override
  String get settingsDebugWorkerScheduled =>
      'تمت إضافة مهمة WorkManager التشخيصية مرة واحدة';

  @override
  String get settingsDebugWorkerFailed =>
      'تعذّر إضافة مهمة WorkManager التشخيصية';

  @override
  String get settingsNotificationsAndAlarmsDisabled =>
      'الإشعارات والجدولة الدقيقة معطلتان';

  @override
  String get settingsNotificationsDisabled => 'الإشعارات معطلة';

  @override
  String get settingsExactAlarmsDisabled => 'الجدولة الدقيقة غير مفعلة';

  @override
  String get settingsExactAlarmAccessAction => 'السماح بالجدولة الدقيقة';

  @override
  String get settingsPermissionActivate => 'تفعيل الصلاحية';

  @override
  String get settingsPermissionLater => 'لاحقًا';

  @override
  String get settingsNotificationAccessAction => 'تفعيل الإشعارات';

  @override
  String get settingsNotificationSettingsAction => 'فتح الإعدادات';

  @override
  String get settingsNotificationAccessSummary =>
      'للسماح بتنبيهات مواقيت الصلاة والتذكيرات.';

  @override
  String get settingsAdvancedCalculation => 'إعدادات الحساب المتقدمة';

  @override
  String get settingsCalculationHelp =>
      'الطريقة تلقائية حسب الدولة ويمكن تغييرها';

  @override
  String get settingsAsr => 'حساب العصر';

  @override
  String get settingsAsrStandard => 'الجمهور';

  @override
  String get settingsAsrHanafi => 'الحنفي';

  @override
  String get settingsAutomatic => 'تلقائي';

  @override
  String get settingsHighLatitude => 'قاعدة خطوط العرض المرتفعة';

  @override
  String get settingsMiddleOfNight => 'منتصف الليل';

  @override
  String get settingsSeventhOfNight => 'سُبع الليل';

  @override
  String get settingsTwilightAngle => 'زاوية الشفق';

  @override
  String get settingsOffsets => 'تعديل دقائق كل صلاة (اختياري)';

  @override
  String get settingsAdhanVoice => 'اختيار المؤذن';

  @override
  String get settingsDebugNotification => 'اختبار إشعار الأذان (Debug فقط)';

  @override
  String get settingsDebugRefresh => 'تشخيص تحديث الخلفية (Debug فقط)';

  @override
  String get settingsDebugWorker => 'اختبار عامل WorkManager (مرة واحدة)';

  @override
  String get settingsReminders => 'التذكيرات';

  @override
  String get settingsPreFajr => 'تذكير قبل الفجر';

  @override
  String get settingsPreFajrDescription =>
      'إرسال تذكير قبل أذان الفجر بـ 10 دقائق';

  @override
  String get settingsSunrise => 'تنبيه الشروق';

  @override
  String get settingsSunriseDescription =>
      'إرسال تنبيه بصوت قصير عند شروق الشمس';

  @override
  String get settingsSave => 'حفظ التعديلات';

  @override
  String get settingsApplicationName => 'أوقات الصلاة';

  @override
  String get settingsLicenses => 'التراخيص ومصدر المناطق الزمنية';

  @override
  String settingsMethodSummary(String mode, String method) {
    return '$mode: $method';
  }

  @override
  String get settingsAdjustmentsTitle => 'تعديلات المواقيت';

  @override
  String settingsAdjustmentsCount(int count) {
    return 'مواقيت معدّلة: $count';
  }

  @override
  String get settingsAdhanNotifications => 'الأذان والإشعارات';

  @override
  String get audioMadinah => 'أذان المدينة المنورة';

  @override
  String get audioBasrawi => 'أحمد عبد الله بصراوي';

  @override
  String get audioKhawaj => 'توفيق عبد الحفيظ خوج';

  @override
  String get audioAbdulazizRais => 'عبد العزيز أسعد ريس';

  @override
  String get audioAbdullahRais => 'عبد الله أسعد ريس';

  @override
  String get audioShortNotification => 'صوت إشعار قصير';

  @override
  String get settingsAbout => 'حول التطبيق';

  @override
  String get aboutDeveloper => 'المطوّر';

  @override
  String get privacySupportGroup => 'الخصوصية والدعم';

  @override
  String get privacyTitle => 'الخصوصية';

  @override
  String get privacyLocation =>
      'تُحسب مواقيت الصلاة واتجاه القبلة على هذا الجهاز باستخدام موقعك المحدد. يحفظ التطبيق موقعك وتفضيلاتك على هذا الجهاز ويجدول تذكيرات الصلاة محليًا. تُستخدم خدمات النظام للموقع وأسماء الأماكن عند اختيار الموقع الحالي أو البحث عن مكان.';

  @override
  String get privacyAds =>
      'إذا سمحت بالإعلانات من خلال خيارات موافقة Google، يطلب التطبيق إعلانات غير مخصصة فقط. قد تعالج خدمات Google Mobile Ads إشارات الجهاز والطلب لعرض الإعلانات وتحديد تكرارها وإعداد تقارير مجمعة. تُوقف الإعلانات عند غياب الموافقة أو الأهلية.';

  @override
  String get privacyDiagnostics =>
      'لا يجمع التطبيق بيانات التشخيص تلقائيًا ولا يرفقها بطلبات الدعم.';

  @override
  String get privacyPolicy => 'سياسة الخصوصية';

  @override
  String get privacyPolicyPending =>
      'يجري إعداد صفحة السياسة الكاملة. تواصل مع الدعم لطرح أسئلة الخصوصية.';

  @override
  String get privacyOptions => 'خيارات الخصوصية';

  @override
  String get supportTitle => 'الدعم';

  @override
  String get supportEmailFallback =>
      'تعذّر فتح تطبيق البريد. انسخ هذا العنوان للتواصل مع الدعم:';

  @override
  String get supportCopyEmail => 'نسخ البريد الإلكتروني';

  @override
  String get supportEmailCopied => 'تم نسخ بريد الدعم';

  @override
  String get settingsDiagnostics => 'أدوات التشخيص';

  @override
  String get adhanPreviewFailed => 'تعذّر تشغيل معاينة الأذان.';

  @override
  String get settingsOffsetsDraftHelp =>
      'عدّل الدقائق من −180 إلى 180. اترك الحقل فارغًا لإزالة التعديل، ثم اضغط حفظ.';

  @override
  String get qiblaTitle => 'اتجاه القبلة';

  @override
  String get qiblaPermissionRequired =>
      'يرجى تفعيل صلاحية الموقع لتحديد اتجاه القبلة.';

  @override
  String get qiblaPermissionFailure =>
      'تعذّر التحقق من صلاحية الموقع. أعد المحاولة.';

  @override
  String get qiblaPermissionPermanentlyDenied =>
      'الوصول إلى الموقع محظور في إعدادات النظام. افتح إعدادات التطبيق للسماح بتحديد اتجاه القبلة.';

  @override
  String get qiblaLocationServicesDisabled =>
      'شغّل خدمات الموقع لحساب اتجاه القبلة.';

  @override
  String get qiblaOpenAppSettings => 'فتح إعدادات التطبيق';

  @override
  String get qiblaOpenLocationSettings => 'فتح إعدادات الموقع';

  @override
  String get qiblaSensorUnsupported =>
      'هذا الجهاز لا يدعم مستشعرات البوصلة المطلوبة.';

  @override
  String get qiblaSensorFailure =>
      'تعذّر استقبال بيانات البوصلة. أعد المحاولة.';

  @override
  String get qiblaLoading => 'جارٍ تهيئة البوصلة';

  @override
  String get qiblaRetry => 'إعادة المحاولة';

  @override
  String get qiblaNorth => 'شمال';

  @override
  String get qiblaEast => 'شرق';

  @override
  String get qiblaSouth => 'جنوب';

  @override
  String get qiblaWest => 'غرب';

  @override
  String qiblaTurnRight(int degrees) {
    return '$degrees° يمينًا';
  }

  @override
  String qiblaTurnLeft(int degrees) {
    return '$degrees° يسارًا';
  }

  @override
  String get qiblaAligned => 'تم الضبط بدقة — هذا هو اتجاه القبلة';

  @override
  String get qiblaPointTowardArrow => 'اتجه نحو السهم لتكون متجهًا إلى القبلة';

  @override
  String get qiblaHoldSteady => 'ثبّت الهاتف لثوانٍ... الدقة ممتازة';

  @override
  String get qiblaCalibrate => 'حرّك الهاتف على شكل 8 لتحسين دقة البوصلة';

  @override
  String get hisnSourceCredit =>
      'المصادر: حصن المسلم من أذكار الكتاب والسنة (الرئاسة العامة لشؤون المسجد الحرام والمسجد النبوي)، والقرآن الكريم (نص Tanzil.net، © 2007-2026 Tanzil Project، رخصة CC BY 3.0)';

  @override
  String get hisnTitle => 'الأذكار';

  @override
  String get hisnLoading => 'جارٍ تحميل الأذكار';

  @override
  String get hisnLoadFailure =>
      'تعذّر تحميل الأذكار. تحقق من توفر البيانات ثم أعد المحاولة.';

  @override
  String get hisnEmpty => 'لا توجد أذكار للعرض حاليًا.';

  @override
  String hisnRepeatCount(int count) {
    return 'عدد التكرارات: $count';
  }

  @override
  String get appearanceGroup => 'تفضيلات التطبيق';

  @override
  String get appearanceTitle => 'مظهر التطبيق';

  @override
  String get appearanceDark => 'داكن';

  @override
  String get appearanceLight => 'فاتح';

  @override
  String get appearanceSystem => 'حسب النظام';

  @override
  String get appearanceIndependent =>
      'يُحفظ المظهر فورًا وبشكل مستقل عن تعديلات الإعدادات الأخرى.';

  @override
  String get appearanceSaving => 'جارٍ حفظ المظهر…';

  @override
  String get appearanceWriteFailure =>
      'تعذّر حفظ المظهر. لم يتغير المظهر المعروض. اختر خيارًا لإعادة المحاولة.';

  @override
  String get appearanceReadFailure =>
      'تعذّرت استعادة المظهر. يمكنك اختيار مظهر لحفظه.';

  @override
  String get storageRetry => 'إعادة المحاولة';

  @override
  String get homeStorageReadFailed =>
      'تعذّر التحقق من البيانات المحفوظة. أُخفيت المواقيت إلى حين إعادة المحاولة، ولم يُستبدل موقعك المحفوظ.';

  @override
  String get settingsLoadFailed =>
      'تعذّر قراءة إعداداتك المحفوظة. أعد المحاولة لتحميلها قبل الحفظ.';

  @override
  String get settingsSaveNotStarted =>
      'تعذّر قراءة الإعدادات المحفوظة. لم يتغيّر شيء. أعد المحاولة.';

  @override
  String get settingsSaveFailed =>
      'تعذّر الحفظ. بقيت القيمة السابقة كما هي. أعد المحاولة.';

  @override
  String get settingsSavePartial =>
      'لم يتأكد اكتمال الحفظ. تغيّرت بعض القيم أو كلها في التخزين. مسودتك باقية؛ أعد المحاولة لإتمام الحفظ.';

  @override
  String get settingsSaveIndeterminate =>
      'تعذّر التحقق من القيمة المحفوظة. أعد تحميل الإعدادات قبل المحاولة مجددًا.';

  @override
  String get settingsPartialSyncWarning =>
      'تعذّرت مزامنة الإعدادات المخزنة مع المواقيت أو التذكيرات. أعد المحاولة بعد التحقق من التخزين.';

  @override
  String get settingsSavedSyncWarning =>
      'تم حفظ الإعدادات، لكن تعذّر تحديث المواقيت أو التذكيرات. أعد محاولة المزامنة.';

  @override
  String get audioCreditsTitle => 'مصادر المقاطع الصوتية';

  @override
  String get audioCreditsIntro =>
      'مصادر التسجيلات وشروط استخدامها والتعديلات التي أُجريت عليها في هذا التطبيق.';

  @override
  String get audioCreditMadinahTitle => 'أذان المدينة المنورة — ejaz215';

  @override
  String get audioCreditMadinahDetails =>
      'تسجيل الأذان من المسجد النبوي، عنصر ويكيميديا كومنز 33937. يستخدم أندرويد ملف Ogg الأصلي. أما مقتطف إشعارات iOS من 0 إلى 20.60 ثانية، فقد جهزه تطبيق Salat Time بصيغة IMA4 CAF أحادية القناة. النسبة: «الأذان من المسجد النبوي (33937)، بواسطة ejaz215». لا توجد دلالة على التأييد.';

  @override
  String get audioCreditBasrawiTitle =>
      'أحمد عبد الله بصراوي — إسلام هاوس، المرفق 1';

  @override
  String get audioCreditKhawajTitle =>
      'توفيق عبد الحفيظ خوج — إسلام هاوس، المرفق 2';

  @override
  String get audioCreditAbdulazizTitle =>
      'عبد العزيز أسعد ريس — إسلام هاوس، المرفق 5';

  @override
  String get audioCreditAbdullahTitle =>
      'عبد الله أسعد ريس — إسلام هاوس، المرفق 6';

  @override
  String get audioCreditBasrawiDetails =>
      'مجموعة إسلام هاوس متعددة الأصوات للأذان، المرفق 1. أندرويد: ترميز MP3 مدته 132.885 ثانية ومعدل 160 كيلوبت/ث مع كسب ثابت −2.758 ديسيبل. iOS: مقتطف IMA4 CAF أحادي القناة من 0 إلى 28.05 ثانية مع كسب −1.828 ديسيبل. جهز Salat Time المقتطف بشكل مستقل؛ وهذه النسخة ليست صادرة عن إسلام هاوس أو معتمدة منه.';

  @override
  String get audioCreditKhawajDetails =>
      'مجموعة إسلام هاوس متعددة الأصوات للأذان، المرفق 2. أندرويد: ترميز MP3 مدته 190.224 ثانية ومعدل 160 كيلوبت/ث مع كسب ثابت −1.833 ديسيبل. iOS: مقتطف IMA4 CAF أحادي القناة من 0 إلى 22.50 ثانية مع كسب −1.167 ديسيبل. جهز Salat Time المقتطف بشكل مستقل؛ وهذه النسخة ليست صادرة عن إسلام هاوس أو معتمدة منه.';

  @override
  String get audioCreditAbdulazizDetails =>
      'مجموعة إسلام هاوس متعددة الأصوات للأذان، المرفق 5. أندرويد: ترميز MP3 مدته 127.112 ثانية ومعدل 160 كيلوبت/ث مع كسب ثابت −1.709 ديسيبل. iOS: مقتطف IMA4 CAF أحادي القناة من 0 إلى 16.80 ثانية مع كسب −0.348 ديسيبل. جهز Salat Time المقتطف بشكل مستقل؛ وهذه النسخة ليست صادرة عن إسلام هاوس أو معتمدة منه.';

  @override
  String get audioCreditAbdullahDetails =>
      'مجموعة إسلام هاوس متعددة الأصوات للأذان، المرفق 6. أندرويد: ترميز MP3 مدته 131.135 ثانية ومعدل 160 كيلوبت/ث مع كسب ثابت −1.759 ديسيبل. iOS: مقتطف IMA4 CAF أحادي القناة من 0 إلى 18.55 ثانية مع كسب −1.108 ديسيبل. جهز Salat Time المقتطف بشكل مستقل؛ وهذه النسخة ليست صادرة عن إسلام هاوس أو معتمدة منه.';

  @override
  String get audioCreditNotificationTitle =>
      'إشعار قصير — RibhavAgrawal عبر Pixabay، العنصر 410276';

  @override
  String get audioCreditNotificationDetails =>
      'بواسطة RibhavAgrawal، عنصر Pixabay رقم 410276. أندرويد: ملف MP3 مدته 4.032 ثوانٍ ومعدل 160 كيلوبت/ث مع كسب ثابت −1.635 ديسيبل. iOS: ملف IMA4 CAF أحادي القناة بالمدة نفسها مع كسب −1.135 ديسيبل. يُستخدم فقط لتشغيل الإشعارات الوظيفية؛ ولا يتيح التطبيق تنزيل هذا الصوت منفصلًا أو تصديره أو إعادة توزيعه. لا توجد دلالة على التأييد.';

  @override
  String get audioCreditRightsNote =>
      'يخضع الاستخدام للشروط المرتبطة والحقوق المنطبقة. وجود التسجيل في مصدر ما لا يثبت وحده جميع تصاريح حقوق الأداء أو التسجيل الأصلي.';

  @override
  String get audioCreditSource => 'مصدر التسجيل';

  @override
  String get audioCreditCcBy => 'المشاع الإبداعي: النسب 3.0 (CC BY 3.0)';

  @override
  String get audioCreditIslamHousePolicy => 'سياسة استخدام محتوى إسلام هاوس';

  @override
  String get audioCreditPixabayTerms => 'رخصة وشروط محتوى Pixabay';
}
