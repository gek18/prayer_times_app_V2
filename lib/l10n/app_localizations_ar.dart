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
  String get locationScreenTitle => 'اختيار الموقع';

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
}
