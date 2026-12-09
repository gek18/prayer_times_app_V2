import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'settings_widgets.dart';
import 'appearance_settings.dart';
import 'package:prayer_times_app/presentation/widgets/location_flow_widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/core/services/notification_permission_coordinator.dart';
import 'package:prayer_times_app/core/services/native_dialog_coordinator.dart';
import 'package:prayer_times_app/data/services/prayer_background_work.dart';
import 'package:prayer_times_app/data/repositories/prayer_calculation_settings_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/calculation_method_labels.dart';
import 'package:prayer_times_app/presentation/calculation_method_selection_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/location_selection_page.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/core/config/external_links.dart';
import 'package:prayer_times_app/presentation/settings/privacy_page.dart';
import 'package:prayer_times_app/presentation/settings/audio_credits_page.dart';
import 'package:prayer_times_app/data/audio/audio_catalog.dart';
import 'package:prayer_times_app/data/audio/audio_preference_migration.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

class _AppSettingsPageState extends ConsumerState<AppSettingsPage>
    with WidgetsBindingObserver {
  final List<String> muezzins = [
    AudioCatalog.madinahId,
    AudioCatalog.basrawiId,
    AudioCatalog.khawajId,
    AudioCatalog.abdulazizRaisId,
    AudioCatalog.abdullahRaisId,
  ];

  AppLocalizations get _l10n => AppLocalizations.of(context);

  List<String> get muezzinNames => [
        _l10n.audioMadinah,
        _l10n.audioBasrawi,
        _l10n.audioKhawaj,
        _l10n.audioAbdulazizRais,
        _l10n.audioAbdullahRais,
      ];

  String _selectedMuezzin = AudioCatalog.defaultAdhanId;
  bool _preFajrReminder = true;

  bool _notificationsEnabled = true;
  bool _exactAlarmsAllowed = true;
  bool _notificationPermissionAttempted = false;
  bool _notificationRequestNeeded = false;
  bool _notificationActionPending = false;
  bool _permissionDialogVisible = false;
  bool _isSaving = false;
  bool _loading = true;
  bool _loadInFlight = false;
  bool _loadError = false;
  bool _hasLoaded = false;
  SettingsPersistenceOutcome? _saveFailure;
  bool _synchronizationWarning = false;
  bool _confirmedSave = true;
  bool _prayerRefreshFailed = false;

  String get _synchronizationMessage => !_confirmedSave
      ? _l10n.settingsPartialSyncWarning
      : _prayerRefreshFailed
          ? _l10n.settingsSavedSyncWarning
          : _l10n.settingsSavedNotificationWarning;
  PrayerMethod? _methodOverride;
  AsrSchool _asrSchool = AsrSchool.standard;
  LatitudeRule? _latitudeRuleOverride;
  final _offsets = <PrayerEvent, TextEditingController>{
    for (final event in PrayerEvent.values) event: TextEditingController(),
  };

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final controller in _offsets.values) {
      controller.dispose();
    }
    widget.viewModel?.removeListener(_appliedStateChanged);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.viewModel?.addListener(_appliedStateChanged);
    _loadSettings();
    _loadNotificationPermissionHistory();
    _checkPermissions();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermissions(showPrompt: false);
    }
  }

  Future<void> _checkPermissions({bool showPrompt = true}) async {
    if (showPrompt) {
      await ref
          .read(notificationPermissionCoordinatorProvider)
          .waitUntilLaunchRequestSettles();
      if (!mounted) return;
    }
    final notificationService = ref.read(notificationServiceProvider);

    try {
      final notif = await notificationService.areNotificationsEnabled();
      final exact = await notificationService.canScheduleExactAlarms();
      final requestNeeded =
          await notificationService.notificationRequestNeeded() == true;
      final grantedNow = notif && !_notificationsEnabled;

      if (mounted) {
        setState(() {
          _notificationsEnabled = notif;
          _exactAlarmsAllowed = exact;
          _notificationRequestNeeded = requestNeeded;
        });
      }
      // Permission turned on in system Settings: schedule right away.
      if (grantedNow && !showPrompt && mounted) {
        await widget.viewModel?.refreshAfterPermissionChange();
      }

      if (showPrompt && mounted && !exact && !_permissionDialogVisible) {
        await _showPermissionDialog();
      }
    } catch (e) {
      developer.log("⚠️ Permission check error: $e");
    }
  }

  Future<void> _openExactAlarmAccess({bool dialogGateOwned = false}) async {
    await ref
        .read(notificationPermissionCoordinatorProvider)
        .waitUntilLaunchRequestSettles();
    if (!mounted) return;
    final service = ref.read(notificationServiceProvider);
    try {
      if (!await service.canScheduleExactAlarms()) {
        if (dialogGateOwned) {
          await service.requestExactAlarmsPermission();
        } else {
          await ref
              .read(nativeDialogCoordinatorProvider)
              .run(service.requestExactAlarmsPermission);
        }
      }
    } catch (error) {
      developer.log('Exact alarm settings could not be opened: $error');
    }
    if (!mounted) return;
    await _checkPermissions(showPrompt: false);
    if (mounted && _exactAlarmsAllowed) {
      await widget.viewModel?.refreshAfterPermissionChange();
    }
  }

  Future<void> _loadNotificationPermissionHistory() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() => _notificationPermissionAttempted = preferences.getBool(
            NotificationPermissionCoordinator.permissionAttemptedKey,
          ) ??
          false);
    } catch (error) {
      developer.log('Notification permission history unavailable: $error');
    }
  }

  Future<void> _activateNotificationAccess() async {
    if (_notificationActionPending) return;
    setState(() => _notificationActionPending = true);
    try {
      await ref
          .read(notificationPermissionCoordinatorProvider)
          .waitUntilLaunchRequestSettles();
      await _loadNotificationPermissionHistory();
      if (!mounted) return;
      final service = ref.read(notificationServiceProvider);
      if (_notificationPermissionAttempted && !_notificationRequestNeeded) {
        await ref
            .read(nativeDialogCoordinatorProvider)
            .run(service.openNotificationSettings);
        return;
      }

      await ref
          .read(nativeDialogCoordinatorProvider)
          .run(service.requestPermissions);
      final enabled = await service.areNotificationsEnabled();
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(
        NotificationPermissionCoordinator.permissionAttemptedKey,
        true,
      );
      if (!mounted) return;
      setState(() => _notificationPermissionAttempted = true);
      await _checkPermissions(showPrompt: false);
      if (enabled) await widget.viewModel?.refreshAfterPermissionChange();
    } catch (error) {
      developer.log('Notification permission recovery failed: $error');
    } finally {
      if (mounted) setState(() => _notificationActionPending = false);
    }
  }

  void _appliedStateChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _showPermissionDialog() async {
    if (_permissionDialogVisible) return;
    _permissionDialogVisible = true;
    final tokens = context.salatTokens;
    try {
      await ref.read(nativeDialogCoordinatorProvider).run(() async {
        final activate = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: tokens.palette.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusHero),
            ),
            title: Text(
              _l10n.settingsPermissionsTitle,
              style: tokens.pageTitle,
            ),
            content: Text(
              _l10n.settingsPermissionsExactBody,
              style: tokens.body,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(_l10n.settingsPermissionLater),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(_l10n.settingsPermissionActivate),
              ),
            ],
          ),
        );
        if (activate == true && mounted) {
          await _openExactAlarmAccess(dialogGateOwned: true);
        }
      });
    } finally {
      _permissionDialogVisible = false;
    }
  }

  Future<void> _loadSettings() async {
    if (_loadInFlight) return;
    _loadInFlight = true;
    setState(() => _loading = true);
    try {
      final stored = await ref
          .read(prayerCalculationSettingsRepositoryProvider)
          .loadAppSettings();
      if (!mounted) return;
      if (widget.viewModel?.storageReadFailed == true) {
        await widget.viewModel!.retryStorageRead();
        if (!mounted) return;
        if (widget.viewModel!.storageReadFailed) {
          setState(() => _loadError = true);
          return;
        }
      } else if (widget.viewModel == null &&
          _saveFailure == SettingsPersistenceOutcome.indeterminate) {
        try {
          await widget.onSettingsChanged?.call();
        } catch (_) {
          if (mounted) setState(() => _synchronizationWarning = true);
        }
      }
      if (!mounted) return;
      setState(() {
        // A verification retry must not overwrite an existing unsaved draft.
        if (!_hasLoaded) {
          _selectedMuezzin =
              AudioPreferenceMigration.migrateSelection(stored.voice);
          _preFajrReminder = stored.preFajrReminder;
          _asrSchool = stored.calculation.asrSchool;
          _latitudeRuleOverride = stored.calculation.latitudeRuleOverride;
          for (final event in PrayerEvent.values) {
            _offsets[event]!.text =
                stored.calculation.minuteOffsets[event]?.toString() ?? '';
          }
        }
        _methodOverride = stored.calculation.methodOverride;
        _hasLoaded = true;
        _loadError = false;
        _saveFailure = null;
      });
    } catch (error) {
      developer.log('Settings read failed: $error');
      if (mounted) setState(() => _loadError = true);
    } finally {
      _loadInFlight = false;
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveSettings() async {
    if (_isSaving || _loading || _loadError || !_hasLoaded) return;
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
    setState(() {
      _isSaving = true;
      _saveFailure = null;
      _synchronizationWarning = false;
      _confirmedSave = false;
      _prayerRefreshFailed = false;
    });
    try {
      var persisted = false;
      Future<void> persist() async {
        if (Platform.isAndroid || Platform.isIOS) {
          await ref.read(notificationServiceProvider).prepareAudioCatalog();
        }
        await ref
            .read(prayerCalculationSettingsRepositoryProvider)
            .saveAppSettings(
              voice: _selectedMuezzin,
              preFajrReminder: _preFajrReminder,
              calculation: PrayerCalculationPreferences(
                asrSchool: _asrSchool,
                latitudeRuleOverride: _latitudeRuleOverride,
                minuteOffsets: offsets,
              ),
            );

        persisted = true;
        _confirmedSave = true;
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
        if (error is SettingsPersistenceFailure && !persisted) {
          var syncFailed = error.synchronizationFailed;
          if (widget.viewModel == null &&
              error.outcome == SettingsPersistenceOutcome.partial) {
            try {
              await widget.onSettingsChanged?.call();
            } catch (_) {
              syncFailed = true;
            }
          }
          if (!mounted) return;
          setState(() {
            _saveFailure = error.outcome;
            _loadError = widget.viewModel?.storageReadFailed == true ||
                error.outcome == SettingsPersistenceOutcome.indeterminate ||
                error.outcome == SettingsPersistenceOutcome.notStarted;
            _synchronizationWarning = syncFailed;
          });
          return;
        }
        if (!persisted) {
          if (mounted) {
            setState(() {
              _saveFailure = SettingsPersistenceOutcome.indeterminate;
              _loadError = true;
            });
          }
          return;
        }
        developer.log('Failed to refresh notifications after settings: $error');
        if (!mounted) return;
        setState(() {
          _synchronizationWarning = true;
          _loadError = widget.viewModel?.storageReadFailed == true;
          _prayerRefreshFailed = error is PrayerCalculationFailure ||
              _loadError ||
              (widget.viewModel != null && widget.viewModel!.dayResult == null);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_synchronizationMessage)),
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
      builder: (_) => LocationSelectionPage(
        viewModel: viewModel,
        dialogCoordinator: ref.read(nativeDialogCoordinatorProvider),
      ),
    ));
    if (mounted) setState(() {});
  }

  Future<void> _scheduleDebugTestNotification() async {
    try {
      await ref.read(notificationServiceProvider).scheduleDebugTestNotification(
            soundId: _selectedMuezzin,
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

  Future<void> _choose(
    String title,
    List<String> labels,
    int selected,
    void Function(int) apply,
  ) async {
    final choice = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (_) => SettingsChoicePage(
          title: title,
          options: labels,
          selectedIndex: selected,
          saveLabel: _l10n.settingsSave,
          cancelLabel: _l10n.locationCancel,
        ),
      ),
    );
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
    final busy = _loading || _isSaving || _loadError;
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
      if (_loading) const Center(child: CircularProgressIndicator()),
      if (_loadError || _saveFailure != null) ...[
        LocationFlowMessage(
          key: const ValueKey('settings-storage-error'),
          message: switch (_saveFailure) {
            SettingsPersistenceOutcome.partial => l.settingsSavePartial,
            SettingsPersistenceOutcome.indeterminate =>
              l.settingsSaveIndeterminate,
            SettingsPersistenceOutcome.notStarted => l.settingsSaveNotStarted,
            SettingsPersistenceOutcome.failed => l.settingsSaveFailed,
            _ => l.settingsLoadFailed,
          },
          isWarning: true,
        ),
        LocationFlowAction(
          key: const ValueKey('settings-storage-retry'),
          label: l.storageRetry,
          semanticsLabel: l.storageRetry,
          icon: Icons.refresh,
          onPressed: _loading || _isSaving
              ? null
              : _loadError
                  ? _loadSettings
                  : _saveSettings,
        ),
      ],
      if (_synchronizationWarning && vm?.notificationSyncPending != true)
        LocationFlowMessage(
          message: _synchronizationMessage,
          isWarning: true,
        ),
      if (_hasLoaded) ...[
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
              onTap:
                  busy || vm == null ? null : _openCalculationMethodSelection),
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
              summary: voiceIndex < 0 &&
                      _selectedMuezzin == AudioCatalog.shortNotificationId
                  ? _l10n.audioShortNotification
                  : voiceIndex < 0
                      ? _selectedMuezzin
                      : muezzinNames[voiceIndex],
              icon: Icons.record_voice_over_outlined,
              onTap: busy
                  ? null
                  : () => _choose(l.settingsAdhanVoice, muezzinNames,
                      voiceIndex, (i) => _selectedMuezzin = muezzins[i])),
          SettingsReminder(
              value: _preFajrReminder,
              onChanged: busy
                  ? null
                  : (value) => setState(() => _preFajrReminder = value)),
          if (!_notificationsEnabled)
            SettingsRow(
              key: const ValueKey('settings-notification-access'),
              title: _notificationPermissionAttempted &&
                      !_notificationRequestNeeded
                  ? l.settingsNotificationSettingsAction
                  : l.settingsNotificationAccessAction,
              summary: l.settingsNotificationAccessSummary,
              icon: Icons.notifications_active_outlined,
              onTap: _notificationActionPending
                  ? null
                  : _activateNotificationAccess,
            ),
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
          if (!_exactAlarmsAllowed)
            SettingsRow(
              key: const ValueKey('settings-exact-alarm-access'),
              title: l.settingsExactAlarmAccessAction,
              icon: Icons.alarm_on,
              onTap: _openExactAlarmAccess,
            ),
        ],
        if (vm?.notificationSyncPending == true) ...[
          SizedBox(height: t.space3),
          LocationFlowMessage(
              message: _synchronizationMessage, isWarning: true),
        ],
        SizedBox(height: t.space6),
        SettingsGroup(title: l.privacySupportGroup, children: [
          SettingsRow(
              key: const ValueKey('settings-audio-credits'),
              title: l.audioCreditsTitle,
              icon: Icons.library_music_outlined,
              onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const AudioCreditsPage(),
                    ),
                  )),
          SettingsRow(
              key: const ValueKey('settings-privacy'),
              title: l.privacyTitle,
              icon: Icons.privacy_tip_outlined,
              onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const PrivacyPage(),
                    ),
                  )),
          SettingsRow(
              key: const ValueKey('settings-support'),
              title: l.supportTitle,
              summary: ExternalLinks.supportEmail,
              icon: Icons.support_agent_outlined,
              onTap: () => _openSupport()),
        ]),
        SizedBox(height: t.space6),
        SettingsGroup(title: l.settingsAbout, children: [
          SettingsRow(
              title: l.aboutDeveloper,
              summary: 'StructaCode',
              icon: Icons.code,
              onTap: () => _openDeveloperWebsite()),
          SettingsRow(
              title: l.settingsLicenses,
              icon: Icons.info_outline,
              onTap: () => showLicensePage(
                  context: context,
                  applicationName: l.settingsApplicationName)),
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
              onPressed: busy || !_hasLoaded ? null : _saveSettings)),
    ]);
  }

  Future<void> _openDeveloperWebsite() async {
    try {
      final opened = await launchUrl(
        Uri.parse(ExternalLinks.developerWebsite),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) await showSupportEmailFallback(context);
    } catch (error) {
      developer.log('Could not open StructaCode website: $error');
    }
  }

  Future<void> _openSupport() async {
    if (await openSupportEmail()) return;
    if (mounted) await showSupportEmailFallback(context);
  }
}
