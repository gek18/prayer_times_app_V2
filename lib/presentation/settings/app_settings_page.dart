import 'dart:async';
import 'dart:io' show Platform;
import 'package:prayer_times_app/data/audio/adhan_preview.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode, mapEquals;
import 'settings_widgets.dart';
import 'appearance_settings.dart';
import 'package:prayer_times_app/presentation/widgets/location_flow_widgets.dart';
import 'package:prayer_times_app/presentation/widgets/notification_denied_dialog.dart';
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
  static const muezzins = AudioCatalog.entries;

  AppLocalizations get _l10n => AppLocalizations.of(context);

  List<String> get muezzinNames => [
        for (final entry in muezzins) entry.displayName(_l10n),
      ];

  String _selectedMuezzin = AudioCatalog.defaultAdhanId;
  bool _preFajrReminder = true;
  bool _sunriseReminder = true;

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
  bool _prayerRefreshFailed = false;
  bool _retryNotificationsOnly = false;

  String get _synchronizationMessage => _prayerRefreshFailed
      ? _l10n.settingsSavedSyncWarning
      : _l10n.settingsSavedNotificationWarning;
  PrayerMethod? _methodOverride;
  AsrSchool _asrSchool = AsrSchool.standard;
  LatitudeRule? _latitudeRuleOverride;
  Map<PrayerEvent, int> _offsets = const {};

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
      final attempted = await ref
          .read(notificationPermissionCoordinatorProvider)
          .wasPermissionAttempted();
      if (!mounted) return;
      setState(() => _notificationPermissionAttempted = attempted);
    } catch (error) {
      developer.log('Notification permission history unavailable: $error');
    }
  }

  Future<void> _activateNotificationAccess() async {
    if (_notificationActionPending) return;
    setState(() => _notificationActionPending = true);
    try {
      final permissions = ref.read(notificationPermissionCoordinatorProvider);
      await permissions.waitUntilLaunchRequestSettles();
      if (!mounted) return;
      await _loadNotificationPermissionHistory();
      if (!mounted) return;
      final service = ref.read(notificationServiceProvider);
      if (_notificationPermissionAttempted && !_notificationRequestNeeded) {
        await ref
            .read(nativeDialogCoordinatorProvider)
            .run(service.openNotificationSettings);
        return;
      }

      final enabled = await ref.read(nativeDialogCoordinatorProvider).run(() async {
        final granted = await service.requestPermissions();
        await permissions.recordPermissionAttempt();
        if (granted || await service.areNotificationsEnabled()) return true;
        if (mounted) {
          await showNotificationDeniedDialog(
            context,
            service.openNotificationSettings,
          );
        }
        return false;
      });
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
        _selectedMuezzin =
            AudioPreferenceMigration.migrateSelection(stored.voice);
        _preFajrReminder = stored.preFajrReminder;
        _sunriseReminder = stored.sunriseReminder;
        _asrSchool = stored.calculation.asrSchool;
        _latitudeRuleOverride = stored.calculation.latitudeRuleOverride;
        _offsets = stored.calculation.minuteOffsets;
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

  Future<bool> _commit(
    Future<void> Function(PrayerCalculationSettingsRepository) write,
    VoidCallback publish, {
    bool notificationsOnly = false,
  }) async {
    if (_loadError && !_loading && !_isSaving) await _loadSettings();
    if (!mounted || _isSaving || _loading || _loadError || !_hasLoaded) {
      return false;
    }
    final repository = ref.read(prayerCalculationSettingsRepositoryProvider);
    final vm = widget.viewModel;
    final changed = widget.onSettingsChanged;
    var persisted = false;
    setState(() => _isSaving = true);
    Future<void> persist() async {
      await write(repository);
      persisted = true;
      if (mounted) setState(publish);
    }

    try {
      if (vm != null) {
        await vm.runSettingsUpdate(persist,
            notificationsOnly: notificationsOnly);
      } else {
        await persist();
        await changed?.call();
      }
      if (mounted && (!notificationsOnly || !_prayerRefreshFailed)) {
        setState(() {
          _synchronizationWarning = false;
          _prayerRefreshFailed = false;
        });
      }
    } catch (error) {
      if (!mounted) return persisted;
      if (persisted) {
        setState(() {
          _synchronizationWarning = true;
          _retryNotificationsOnly = notificationsOnly;
          _loadError = vm?.storageReadFailed == true;
          _prayerRefreshFailed = !notificationsOnly &&
              (error is PrayerCalculationFailure ||
                  _loadError ||
                  (vm != null && vm.dayResult == null));
        });
        _message(_synchronizationMessage);
      } else {
        final failure = error is SettingsPersistenceFailure
            ? error.outcome
            : SettingsPersistenceOutcome.notStarted;
        if (failure != SettingsPersistenceOutcome.failed) {
          setState(() {
            _saveFailure = failure;
            _loadError = true;
          });
        }
        _message(switch (failure) {
          SettingsPersistenceOutcome.failed => _l10n.settingsSaveFailed,
          SettingsPersistenceOutcome.indeterminate =>
            _l10n.settingsSaveIndeterminate,
          _ => _l10n.settingsSaveNotStarted,
        });
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    return persisted;
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _retrySync() async {
    await _commit((_) async {}, () {},
        notificationsOnly: _retryNotificationsOnly);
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

  Future<void> _chooseAdhan(int selected) async {
    final player = ref.read(adhanPreviewProvider);
    final labels = muezzinNames;
    final l = _l10n;
    var generation = 0;
    void stop() {
      generation++;
      unawaited(player.stop());
    }

    await Navigator.of(context).push<int>(MaterialPageRoute<int>(
      builder: (page) => SettingsChoicePage(
        title: l.settingsAdhanVoice,
        options: labels,
        selectedIndex: selected,
        saveLabel: l.settingsSave,
        cancelLabel: l.locationCancel,
        onPreview: (index) async {
          final request = ++generation;
          final played = await player.play(muezzins[index]);
          if (!played && request == generation && page.mounted) {
            ScaffoldMessenger.of(page).showSnackBar(
              SnackBar(content: Text(l.adhanPreviewFailed)),
            );
          }
        },
        stopPreview: stop,
        onConfirm: (index) => _saveAdhan(muezzins[index].id),
      ),
    ));
  }

  Future<bool> _saveAdhan(String id) {
    final service = ref.read(notificationServiceProvider);
    return _commit((repository) async {
      if (Platform.isAndroid || Platform.isIOS) {
        await service.prepareAudioCatalog();
      }
      await repository.saveAdhan(id);
    }, () => _selectedMuezzin = id, notificationsOnly: true);
  }

  Future<void> _choose(
    String title,
    List<String> labels,
    int selected,
    Future<bool> Function(int) save,
  ) async {
    await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(
        builder: (_) => SettingsChoicePage(
          title: title,
          options: labels,
          selectedIndex: selected,
          saveLabel: _l10n.settingsSave,
          cancelLabel: _l10n.locationCancel,
          onConfirm: (index) =>
              index == selected ? Future.value(true) : save(index),
        ),
      ),
    );
  }

  Future<void> _openOffsets() async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => SettingsOffsetsPage(
              initial: _offsets,
              onSave: (values) => mapEquals(values, _offsets)
                  ? Future.value(true)
                  : _commit((repo) => repo.saveOffsets(values),
                      () => _offsets = values),
            )));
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
    final voiceIndex =
        muezzins.indexWhere((entry) => entry.id == _selectedMuezzin);
    final offsetsCount = _offsets.length;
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
          onPressed: _loading || _isSaving ? null : _loadSettings,
        ),
      ],
      if (_synchronizationWarning && !_loadError) ...[
        if (vm?.notificationSyncPending != true)
          LocationFlowMessage(
              message: _synchronizationMessage, isWarning: true),
        LocationFlowAction(
          key: const ValueKey('settings-sync-retry'),
          label: l.storageRetry,
          semanticsLabel: l.storageRetry,
          icon: Icons.refresh,
          onPressed: busy ? null : _retrySync,
        ),
      ],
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
                  : () => _choose(
                      l.settingsAsr,
                      asrLabels,
                      _asrSchool.index,
                      (i) => _commit(
                          (repo) => repo.saveAsr(AsrSchool.values[i]),
                          () => _asrSchool = AsrSchool.values[i]))),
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
                      (i) => _commit(
                          (repo) => repo.saveLatitude(latitudeValues[i]),
                          () => _latitudeRuleOverride = latitudeValues[i]))),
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
              onTap: busy ? null : () => _chooseAdhan(voiceIndex)),
          SettingsReminder(
              switchKey: const ValueKey('settings-reminder'),
              title: l.settingsPreFajr,
              description: l.settingsPreFajrDescription,
              value: _preFajrReminder,
              onChanged: busy
                  ? null
                  : (value) => _commit((repo) => repo.savePreFajr(value),
                      () => _preFajrReminder = value,
                      notificationsOnly: true)),
          SettingsReminder(
              switchKey: const ValueKey('settings-sunrise'),
              title: l.settingsSunrise,
              description: l.settingsSunriseDescription,
              value: _sunriseReminder,
              onChanged: busy
                  ? null
                  : (value) => _commit((repo) => repo.saveSunrise(value),
                      () => _sunriseReminder = value,
                      notificationsOnly: true)),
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
