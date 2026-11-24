import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:google_fonts/google_fonts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/data/services/prayer_background_work.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/calculation_method_labels.dart';
import 'package:prayer_times_app/presentation/calculation_method_selection_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'dart:developer' as developer;

class AppSettingsPage extends ConsumerStatefulWidget {
  final Future<void> Function()? onSettingsChanged;
  final PrayerViewModel? viewModel;

  const AppSettingsPage({
    super.key,
    this.onSettingsChanged,
    this.viewModel,
  });

  @override
  ConsumerState<AppSettingsPage> createState() => _AppSettingsPageState();
}

class _AppSettingsPageState extends ConsumerState<AppSettingsPage> {
  final List<String> muezzins = [
    'yasir.mp3',
    'naseer.mp3',
    'mishary.mp3',
    'abdulbasit.mp3',
    'mekkah.mp3',
  ];

  final List<String> muezzinNames = [
    'ياسر الدوسري',
    'ناصر القطامي',
    'مشاري العفاسي',
    'عبد الباسط عبد الصمد',
    'أذان الحرم',
  ];

  String _selectedMuezzin = 'mishary.mp3';
  bool _preFajrReminder = true;

  bool _notificationsEnabled = true;
  bool _exactAlarmsAllowed = true;
  bool _isSaving = false;
  PrayerMethod? _methodOverride;
  AsrSchool _asrSchool = AsrSchool.standard;
  LatitudeRule? _latitudeRuleOverride;
  final _offsets = <PrayerEvent, TextEditingController>{
    for (final event in PrayerEvent.values) event: TextEditingController(),
  };

  @override
  void dispose() {
    for (final controller in _offsets.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _checkPermissions();
  }

  Future<void> _checkPermissions() async {
    final notificationService = ref.read(notificationServiceProvider);

    try {
      final notif = await notificationService.areNotificationsEnabled();
      final exact = await notificationService.canScheduleExactAlarms();

      if (mounted) {
        setState(() {
          _notificationsEnabled = notif;
          _exactAlarmsAllowed = exact;
        });
      }

      if (mounted && (!notif || !exact)) {
        _showPermissionDialog(notifEnabled: notif, exactAllowed: exact);
      }
    } catch (e) {
      developer.log("⚠️ Permission check error: $e");
    }
  }

  void _showPermissionDialog({
    required bool notifEnabled,
    required bool exactAllowed,
  }) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF2C2C2E),
        title: Text(
          '⚠️ الصلاحيات مطلوبة',
          style: GoogleFonts.tajawal(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          !notifEnabled && !exactAllowed
              ? 'الإشعارات والجدولة الدقيقة معطلتان.\nيرجى تفعليهما من إعدادات الجهاز.'
              : !notifEnabled
                  ? 'الإشعارات معطلة.\nيرجى تفعيلها من إعدادات الجهاز.'
                  : 'الجدولة الدقيقة (Exact Alarm) غير مفعلة.\nقد تتأخر الإشعارات.',
          style: GoogleFonts.tajawal(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'حسناً',
              style: GoogleFonts.tajawal(
                color: Colors.deepPurpleAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final calculation = PrayerCalculationSettingsRepository().loadFrom(prefs);

    if (!mounted) return;
    setState(() {
      _selectedMuezzin = prefs.getString(kPrayerVoiceKey) ?? 'mishary.mp3';
      _preFajrReminder = prefs.getBool(kPreFajrReminderEnabled) ?? true;
      _methodOverride = calculation.methodOverride;
      _asrSchool = calculation.asrSchool;
      _latitudeRuleOverride = calculation.latitudeRuleOverride;
      for (final event in PrayerEvent.values) {
        _offsets[event]!.text =
            calculation.minuteOffsets[event]?.toString() ?? '';
      }
    });

    developer.log(
      "⚙️ Settings loaded: $_selectedMuezzin | reminder=$_preFajrReminder",
    );
  }

  Future<void> _saveSettings() async {
    if (_isSaving) return;
    final offsets = <PrayerEvent, int>{};
    for (final event in PrayerEvent.values) {
      final text = _offsets[event]!.text.trim();
      if (text.isEmpty) continue;
      final value = int.tryParse(text);
      if (value == null || value.abs() > 180) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('تعديل الدقائق يجب أن يكون بين −180 و180')),
        );
        return;
      }
      offsets[event] = value;
    }
    setState(() => _isSaving = true);
    try {
      var persisted = false;
      Future<void> persist() async {
        final current = await PrayerCalculationSettingsRepository().load();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(kPrayerVoiceKey, _selectedMuezzin);
        await prefs.setBool(kPreFajrReminderEnabled, _preFajrReminder);
        await PrayerCalculationSettingsRepository().save(
          PrayerCalculationPreferences(
            methodOverride: current.methodOverride,
            asrSchool: _asrSchool,
            latitudeRuleOverride: _latitudeRuleOverride,
            minuteOffsets: offsets,
          ),
        );

        persisted = true;
      }

      try {
        final viewModel = widget.viewModel;
        if (viewModel != null) {
          await viewModel.runSettingsUpdate(persist);
        } else {
          await persist();
          await widget.onSettingsChanged?.call();
        }
      } catch (error) {
        if (!persisted) rethrow;
        developer.log('Failed to refresh notifications after settings: $error');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('تم حفظ الإعدادات، لكن تعذّر تحديث الإشعارات.')),
        );
        return;
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم حفظ التعديلات بنجاح',
            style: GoogleFonts.tajawal(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          backgroundColor: Colors.white,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _openCalculationMethodSelection() async {
    final viewModel = widget.viewModel;
    if (viewModel == null) return;
    final result =
        await Navigator.of(context).push<CalculationMethodFlowResult>(
      MaterialPageRoute<CalculationMethodFlowResult>(
        builder: (_) => CalculationMethodSelectionPage(viewModel: viewModel),
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _methodOverride = result.methodOverride);
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.notificationWarning
            ? l10n.methodReviewNotificationWarning
            : l10n.methodSelectionApplied),
      ),
    );
  }

  Future<void> _scheduleDebugTestNotification() async {
    try {
      await ref.read(notificationServiceProvider).scheduleDebugTestNotification(
            soundFileName: _selectedMuezzin,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سيصل إشعار الاختبار خلال 15 ثانية')),
      );
    } catch (error) {
      developer.log('Debug notification test failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر جدولة إشعار الاختبار')),
      );
    }
  }

  Future<void> _runDebugBackgroundRefresh() async {
    final succeeded = await PrayerBackgroundRefresh(trigger: 'debug_ui').run();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          succeeded ? 'اكتمل تشخيص تحديث الخلفية' : 'تعذّر تشخيص تحديث الخلفية',
        ),
      ),
    );
  }

  Future<void> _enqueueDebugBackgroundWorker() async {
    try {
      await PrayerBackgroundWorkRegistrar().enqueueDebugWorkerOnce();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تمت إضافة مهمة WorkManager التشخيصية مرة واحدة'),
        ),
      );
    } catch (error) {
      developer.log('Debug background worker enqueue failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر إضافة مهمة WorkManager التشخيصية')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;

    return Scaffold(
      backgroundColor: const Color(0xFF1C1C1E),
      appBar: AppBar(
        title: Text(
          'إعدادات الصلاة والأذان',
          style: GoogleFonts.tajawal(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: const Color(0xFF2C2C2E),
        elevation: 0,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            SizedBox(height: h * 0.14),
            if (!_notificationsEnabled || !_exactAlarmsAllowed)
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.redAccent),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning, color: Colors.redAccent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        !_notificationsEnabled && !_exactAlarmsAllowed
                            ? "الإشعارات والجدولة الدقيقة معطلتان"
                            : !_notificationsEnabled
                                ? "الإشعارات معطلة"
                                : "الجدولة الدقيقة غير مفعلة",
                        style: GoogleFonts.tajawal(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 20),
            ExpansionTile(
              title: const Text('إعدادات الحساب المتقدمة',
                  style: TextStyle(color: Colors.white)),
              subtitle: const Text('الطريقة تلقائية حسب الدولة ويمكن تغييرها',
                  style: TextStyle(color: Colors.white70)),
              children: [
                Builder(
                  builder: (context) {
                    final l10n = AppLocalizations.of(context);
                    final automatic = _methodOverride == null;
                    final subtitle = automatic
                        ? l10n.settingsMethodEntryAutomatic
                        : '${l10n.settingsMethodEntryManual}: '
                            '${calculationMethodLabel(l10n, _methodOverride!)}';
                    return ListTile(
                      key: const ValueKey<String>('settings-method-entry'),
                      title: Text(l10n.calculationMethod),
                      subtitle: Text(subtitle),
                      trailing: const Icon(Icons.chevron_right),
                      enabled: widget.viewModel != null && !_isSaving,
                      onTap: widget.viewModel == null || _isSaving
                          ? null
                          : _openCalculationMethodSelection,
                    );
                  },
                ),
                DropdownButtonFormField<AsrSchool>(
                  key: ValueKey('asr:${_asrSchool.name}'),
                  initialValue: _asrSchool,
                  dropdownColor: const Color(0xFF2C2C2E),
                  decoration: const InputDecoration(labelText: 'حساب العصر'),
                  items: const [
                    DropdownMenuItem(
                        value: AsrSchool.standard, child: Text('الجمهور')),
                    DropdownMenuItem(
                        value: AsrSchool.hanafi, child: Text('الحنفي')),
                  ],
                  onChanged: (value) =>
                      setState(() => _asrSchool = value ?? AsrSchool.standard),
                ),
                DropdownButtonFormField<LatitudeRule?>(
                  key: ValueKey('latitude:${_latitudeRuleOverride?.name}'),
                  initialValue: _latitudeRuleOverride,
                  hint: const Text('تلقائي'),
                  dropdownColor: const Color(0xFF2C2C2E),
                  decoration: const InputDecoration(
                      labelText: 'قاعدة خطوط العرض المرتفعة'),
                  items: const [
                    DropdownMenuItem<LatitudeRule?>(
                        value: null, child: Text('تلقائي')),
                    DropdownMenuItem<LatitudeRule?>(
                        value: LatitudeRule.middleOfNight,
                        child: Text('منتصف الليل')),
                    DropdownMenuItem<LatitudeRule?>(
                        value: LatitudeRule.seventhOfNight,
                        child: Text('سُبع الليل')),
                    DropdownMenuItem<LatitudeRule?>(
                        value: LatitudeRule.twilightAngle,
                        child: Text('زاوية الشفق')),
                  ],
                  onChanged: (value) =>
                      setState(() => _latitudeRuleOverride = value),
                ),
                const SizedBox(height: 12),
                const Text('تعديل دقائق كل صلاة (اختياري)',
                    style: TextStyle(color: Colors.white70)),
                for (final event in PrayerEvent.values)
                  TextField(
                    controller: _offsets[event],
                    keyboardType:
                        const TextInputType.numberWithOptions(signed: true),
                    decoration: InputDecoration(
                        labelText: switch (event) {
                      PrayerEvent.fajr => 'الفجر',
                      PrayerEvent.sunrise => 'الشروق',
                      PrayerEvent.dhuhr => 'الظهر',
                      PrayerEvent.asr => 'العصر',
                      PrayerEvent.maghrib => 'المغرب',
                      PrayerEvent.isha => 'العشاء',
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'اختيار المؤذن',
              style: GoogleFonts.tajawal(
                fontSize: 22,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              dropdownColor: const Color(0xFF2C2C2E),
              value: _selectedMuezzin,
              decoration: InputDecoration(
                prefixIcon: const Icon(
                  Icons.record_voice_over,
                  color: Colors.deepPurpleAccent,
                ),
                filled: true,
                fillColor: const Color(0xFF2C2C2E),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              items: List.generate(
                muezzins.length,
                (i) => DropdownMenuItem(
                  value: muezzins[i],
                  child: Text(
                    muezzinNames[i],
                    style: GoogleFonts.tajawal(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              onChanged: (v) => setState(() => _selectedMuezzin = v!),
            ),
            if (kDebugMode && prayerDebugNotificationTestEnabled) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _scheduleDebugTestNotification,
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('اختبار إشعار الأذان (Debug فقط)'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _runDebugBackgroundRefresh,
                  icon: const Icon(Icons.sync_outlined),
                  label: const Text('تشخيص تحديث الخلفية (Debug فقط)'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _enqueueDebugBackgroundWorker,
                  icon: const Icon(Icons.work_history_outlined),
                  label: const Text('اختبار عامل WorkManager (مرة واحدة)'),
                ),
              ),
            ],
            const SizedBox(height: 40),
            const Divider(color: Colors.white24),
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "التذكيرات",
                style: GoogleFonts.tajawal(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              color: const Color(0xFF2C2C2E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: SwitchListTile(
                title: Text(
                  "تذكير قبل الفجر",
                  style: GoogleFonts.tajawal(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  "إرسال تذكير قبل أذان الفجر بـ 10 دقائق",
                  style: GoogleFonts.tajawal(
                    color: Colors.white70,
                    fontSize: 13,
                  ),
                ),
                value: _preFajrReminder,
                secondary: const Icon(
                  Icons.alarm,
                  color: Colors.deepPurpleAccent,
                ),
                onChanged: (v) => setState(() => _preFajrReminder = v),
              ),
            ),
            const SizedBox(height: 60),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _saveSettings,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurpleAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  "حفظ التعديلات",
                  style: GoogleFonts.tajawal(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: 'أوقات الصلاة',
              ),
              child: const Text('التراخيص ومصدر المناطق الزمنية'),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
