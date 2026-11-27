import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'settings_widgets.dart';
import 'appearance_settings.dart';
import 'package:prayer_times_app/presentation/widgets/location_flow_widgets.dart';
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
import 'package:prayer_times_app/presentation/location_selection_page.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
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

  AppLocalizations get _l10n => AppLocalizations.of(context);

  List<String> get muezzinNames => [
        _l10n.settingsVoiceYasir,
        _l10n.settingsVoiceNasser,
        _l10n.settingsVoiceMishary,
        _l10n.settingsVoiceAbdulBasit,
        _l10n.settingsVoiceHaram,
      ];

  String _selectedMuezzin = 'mishary.mp3';
  bool _preFajrReminder = true;

  bool _notificationsEnabled = true;
  bool _exactAlarmsAllowed = true;
  bool _isSaving = false;
  bool _loading = true;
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
    widget.viewModel?.removeListener(_appliedStateChanged);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    widget.viewModel?.addListener(_appliedStateChanged);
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

  void _appliedStateChanged() {
    if (mounted) setState(() {});
  }

  void _showPermissionDialog(
      {required bool notifEnabled, required bool exactAllowed}) {
    final tokens = context.salatTokens;
    showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
              backgroundColor: tokens.palette.surface,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusHero)),
              title:
                  Text(_l10n.settingsPermissionsTitle, style: tokens.pageTitle),
              content: Text(
                  !notifEnabled && !exactAllowed
                      ? _l10n.settingsPermissionsBothBody
                      : !notifEnabled
                          ? _l10n.settingsPermissionsNotificationsBody
                          : _l10n.settingsPermissionsExactBody,
                  style: tokens.body),
              actions: [
                LocationFlowAction(
                    label: _l10n.settingsOkay,
                    semanticsLabel: _l10n.settingsOkay,
                    icon: Icons.check,
                    onPressed: () => Navigator.pop(dialogContext))
              ],
            ));
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final calculation = PrayerCalculationSettingsRepository().loadFrom(prefs);

    if (!mounted) return;
    setState(() {
      _loading = false;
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
    if (_isSaving || _loading) return;
    final offsets = <PrayerEvent, int>{};
    for (final event in PrayerEvent.values) {
      final text = _offsets[event]!.text.trim();
      if (text.isEmpty) continue;
      final value = int.tryParse(text);
      if (value == null || value.abs() > 180) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_l10n.settingsOffsetValidation)),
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
          SnackBar(content: Text(_l10n.settingsSavedNotificationWarning)),
        );
        return;
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_l10n.settingsSaved)),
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

  Future<void> _openLocationSelection() async {
    final viewModel = widget.viewModel;
    if (viewModel == null) return;
    await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
      builder: (_) => LocationSelectionPage(viewModel: viewModel),
    ));
    if (mounted) setState(() {});
  }

  Future<void> _scheduleDebugTestNotification() async {
    try {
      await ref.read(notificationServiceProvider).scheduleDebugTestNotification(
            soundFileName: _selectedMuezzin,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_l10n.settingsDebugNotificationScheduled)),
      );
    } catch (error) {
      developer.log('Debug notification test failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_l10n.settingsDebugNotificationFailed)),
      );
    }
  }

  Future<void> _runDebugBackgroundRefresh() async {
    final succeeded = await PrayerBackgroundRefresh(trigger: 'debug_ui').run();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          succeeded
              ? _l10n.settingsDebugRefreshCompleted
              : _l10n.settingsDebugRefreshFailed,
        ),
      ),
    );
  }

  Future<void> _enqueueDebugBackgroundWorker() async {
    try {
      await PrayerBackgroundWorkRegistrar().enqueueDebugWorkerOnce();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_l10n.settingsDebugWorkerScheduled),
        ),
      );
    } catch (error) {
      developer.log('Debug background worker enqueue failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_l10n.settingsDebugWorkerFailed)),
      );
    }
  }

  Future<void> _choose(String title, List<String> labels, int selected,
      void Function(int) apply) async {
    final choice = await showModalBottomSheet<int>(
        context: context,
        isScrollControlled: true,
        backgroundColor: context.salatTokens.palette.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
                top: Radius.circular(context.salatTokens.radiusHero))),
        builder: (sheetContext) => SafeArea(
            child: SingleChildScrollView(
                child: Padding(
                    padding: EdgeInsets.all(context.salatTokens.space5),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(title, style: context.salatTokens.pageTitle),
                          SizedBox(height: context.salatTokens.space3),
                          for (var i = 0; i < labels.length; i++)
                            SettingsRow(
                                key: ValueKey('settings-choice-$i'),
                                title: labels[i],
                                icon: selected == i
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                                selected: selected == i,
                                onTap: () => Navigator.pop(sheetContext, i)),
                          SettingsRow(
                              title: _l10n.locationCancel,
                              icon: Icons.close,
                              onTap: () => Navigator.pop(sheetContext)),
                        ])))));
    if (mounted && choice != null) setState(() => apply(choice));
  }

  Future<void> _openOffsets() async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => SettingsOffsetsPage(controllers: _offsets)));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = context.salatTokens;
    final l = _l10n;
    final vm = widget.viewModel;
    final day = vm?.dayResult;
    final automatic =
        day?.profile.isAutomaticMethod ?? (_methodOverride == null);
    final method = day?.profile.method ?? _methodOverride;
    final methodSummary = method == null
        ? l.settingsMethodEntryAutomatic
        : l.settingsMethodSummary(
            automatic
                ? l.settingsMethodEntryAutomatic
                : l.settingsMethodEntryManual,
            calculationMethodLabel(l, method));
    final busy = _loading || _isSaving;
    final asrLabels = [l.settingsAsrStandard, l.settingsAsrHanafi];
    final latitudeLabels = [
      l.settingsAutomatic,
      l.settingsMiddleOfNight,
      l.settingsSeventhOfNight,
      l.settingsTwilightAngle
    ];
    final latitudeValues = <LatitudeRule?>[null, ...LatitudeRule.values];
    final voiceIndex = muezzins.indexOf(_selectedMuezzin);
    final offsetsCount =
        _offsets.values.where((c) => c.text.trim().isNotEmpty).length;
    return SettingsScaffold(title: l.settingsTitle, children: [
      const AppearanceSettings(),
      SizedBox(height: t.space6),
      SettingsGroup(title: l.settingsLocationCalculation, children: [
        SettingsRow(
            key: const ValueKey('settings-location-entry'),
            title: l.settingsLocation,
            summary: vm?.currentLocationData?.city ?? l.locationNotAvailable,
            icon: Icons.location_on_outlined,
            onTap: busy || vm == null ? null : _openLocationSelection),
        SettingsRow(
            key: const ValueKey('settings-method-entry'),
            title: l.calculationMethod,
            summary: methodSummary,
            icon: Icons.calculate_outlined,
            onTap: busy || vm == null ? null : _openCalculationMethodSelection),
        SettingsRow(
            key: const ValueKey('settings-asr'),
            title: l.settingsAsr,
            summary: asrLabels[_asrSchool.index],
            icon: Icons.wb_sunny_outlined,
            onTap: busy
                ? null
                : () => _choose(l.settingsAsr, asrLabels, _asrSchool.index,
                    (i) => _asrSchool = AsrSchool.values[i])),
        SettingsRow(
            key: const ValueKey('settings-latitude'),
            title: l.settingsHighLatitude,
            summary:
                latitudeLabels[latitudeValues.indexOf(_latitudeRuleOverride)],
            icon: Icons.public,
            onTap: busy
                ? null
                : () => _choose(
                    l.settingsHighLatitude,
                    latitudeLabels,
                    latitudeValues.indexOf(_latitudeRuleOverride),
                    (i) => _latitudeRuleOverride = latitudeValues[i])),
        SettingsRow(
            key: const ValueKey('settings-offsets'),
            title: l.settingsAdjustmentsTitle,
            summary: l.settingsAdjustmentsCount(offsetsCount),
            icon: Icons.tune,
            onTap: busy ? null : _openOffsets),
      ]),
      SizedBox(height: t.space6),
      SettingsGroup(title: l.settingsAdhanNotifications, children: [
        SettingsRow(
            key: const ValueKey('settings-voice'),
            title: l.settingsAdhanVoice,
            summary:
                voiceIndex < 0 ? _selectedMuezzin : muezzinNames[voiceIndex],
            icon: Icons.record_voice_over_outlined,
            onTap: busy
                ? null
                : () => _choose(l.settingsAdhanVoice, muezzinNames, voiceIndex,
                    (i) => _selectedMuezzin = muezzins[i])),
        SettingsReminder(
            value: _preFajrReminder,
            onChanged: busy
                ? null
                : (value) => setState(() => _preFajrReminder = value)),
      ]),
      if (!_notificationsEnabled || !_exactAlarmsAllowed) ...[
        SizedBox(height: t.space3),
        LocationFlowMessage(
            message: !_notificationsEnabled && !_exactAlarmsAllowed
                ? l.settingsNotificationsAndAlarmsDisabled
                : !_notificationsEnabled
                    ? l.settingsNotificationsDisabled
                    : l.settingsExactAlarmsDisabled,
            isWarning: true),
      ],
      if (vm?.notificationSyncPending == true) ...[
        SizedBox(height: t.space3),
        LocationFlowMessage(
            message: l.settingsSavedNotificationWarning, isWarning: true),
      ],
      SizedBox(height: t.space6),
      SettingsGroup(title: l.settingsAbout, children: [
        SettingsRow(
            title: l.settingsLicenses,
            icon: Icons.info_outline,
            onTap: () => showLicensePage(
                context: context, applicationName: l.settingsApplicationName)),
      ]),
      if (kDebugMode && prayerDebugNotificationTestEnabled) ...[
        SizedBox(height: t.space6),
        SettingsGroup(title: l.settingsDiagnostics, children: [
          SettingsRow(
              title: l.settingsDebugNotification,
              icon: Icons.notifications_active_outlined,
              onTap: busy ? null : _scheduleDebugTestNotification),
          SettingsRow(
              title: l.settingsDebugRefresh,
              icon: Icons.sync,
              onTap: busy ? null : _runDebugBackgroundRefresh),
          SettingsRow(
              title: l.settingsDebugWorker,
              icon: Icons.work_history_outlined,
              onTap: busy ? null : _enqueueDebugBackgroundWorker),
        ]),
      ],
      SizedBox(height: t.space6),
      LocationFlowMessage(message: l.settingsDraftHelp),
      SizedBox(height: t.space3),
      ConstrainedBox(
          constraints: BoxConstraints(minHeight: t.minimumHitTarget),
          child: LocationFlowAction(
              key: const ValueKey('settings-save'),
              label: l.settingsSave,
              semanticsLabel: l.settingsSave,
              icon: Icons.check,
              emphasized: true,
              onPressed: busy ? null : _saveSettings)),
    ]);
  }
}
