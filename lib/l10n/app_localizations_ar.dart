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
}
