import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:prayer_times_app/core/config/ad_config.dart';
import 'package:prayer_times_app/core/services/first_launch_setup.dart';
import 'package:prayer_times_app/core/services/interstitial_ad_manager.dart';
import 'package:prayer_times_app/core/services/native_dialog_coordinator.dart';
import 'package:prayer_times_app/core/services/notification_permission_coordinator.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/hisn_page.dart';
import 'package:prayer_times_app/presentation/qubla_finder.dart';
import 'package:prayer_times_app/presentation/location_selection_page.dart';
import 'package:prayer_times_app/presentation/settings/app_settings_page.dart';
import 'package:prayer_times_app/presentation/daily_prayer_details_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/prayer_banner_ad.dart';
import 'package:prayer_times_app/presentation/widgets/notification_denied_dialog.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_screen.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  @override
  void initState() {
    super.initState();
    unawaited(_runLaunchSetup());
  }

  /// One prompt at a time: first location, notifications, then exact alarms.
  /// Prayer times appear as soon as the location is saved.
  Future<void> _runLaunchSetup() {
    final viewModel = ref.read(prayerViewModelProvider.notifier);
    final service = ref.read(notificationServiceProvider);
    final dialogs = ref.read(nativeDialogCoordinatorProvider);
    final ads = ref.read(interstitialAdManagerProvider);
    final permissions = ref.read(notificationPermissionCoordinatorProvider);
    return ref.read(firstLaunchSetupProvider).run(
          beforeLocation: permissions.captureInstallHistory,
          savedLocationMissing: viewModel.savedLocationMissing,
          detectLocation: ({required bool requestPermission}) async {
            await viewModel.detectCurrentLocation(
                requestPermission: requestPermission);
            // A fix can time out while Google's location-accuracy sheet is
            // open; try once more, silently, after the app is back in front.
            if (viewModel.dayResult == null &&
                viewModel.locationAccessIssue == null &&
                !viewModel.storageReadFailed) {
              await _untilForeground();
              await viewModel.detectCurrentLocation(requestPermission: false);
            }
          },
          afterLocation: () async {
            // Queue the core permission flow before advertising can present a
            // UMP form. Ads startup continues behind the shared dialog gate.
            final notifications = _requestInitialNotificationAuthorization();
            unawaited(ads.start());
            await notifications;
          },
          exactAlarmNeeded: () async =>
              await service.areNotificationsEnabled() &&
              !await service.canScheduleExactAlarms(),
          offerExactAlarm: () => dialogs.run(() async {
            await _untilForeground();
            if (!mounted || !await _explainExactAlarm()) return false;
            await service.requestExactAlarmsPermission();
            return service.canScheduleExactAlarms();
          }),
          onExactAlarmGranted: viewModel.refreshAfterPermissionChange,
        );
  }

  /// System sheets outside the dialog gate (such as the Google location
  /// accuracy prompt) pause the app; the next prompt waits until it returns.
  Future<void> _untilForeground() async {
    await WidgetsBinding.instance.endOfFrame;
    final state = WidgetsBinding.instance.lifecycleState;
    // Unknown (no platform report yet) is treated as foreground.
    if (state == null || state == AppLifecycleState.resumed) return;
    final resumed = Completer<void>();
    final listener = AppLifecycleListener(onResume: () {
      if (!resumed.isCompleted) resumed.complete();
    });
    try {
      await resumed.future;
    } finally {
      listener.dispose();
    }
  }

  Future<bool> _explainExactAlarm() async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final l10n = AppLocalizations.of(dialogContext);
          return AlertDialog(
            title: Text(l10n.settingsPermissionsTitle),
            content: Text(l10n.settingsPermissionsExactBody),
            actions: [
              TextButton(
                key: const ValueKey<String>('exact-alarm-later'),
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(l10n.settingsPermissionLater),
              ),
              FilledButton(
                key: const ValueKey<String>('exact-alarm-activate'),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(l10n.settingsPermissionActivate),
              ),
            ],
          );
        },
      ) ==
      true;

  Future<void> _openLocationAccessSettings(PrayerViewModel viewModel) async {
    final dialogs = ref.read(nativeDialogCoordinatorProvider);
    if (viewModel.locationAccessIssue == LocationAccessIssue.servicesDisabled) {
      await dialogs.run(Geolocator.openLocationSettings);
    } else {
      await dialogs.run(Geolocator.openAppSettings);
    }
  }

  Future<void> _requestInitialNotificationAuthorization() async {
    final service = ref.read(notificationServiceProvider);
    await ref
        .read(notificationPermissionCoordinatorProvider)
        .requestAtFirstLaunch(
          waitUntilReady: _untilForeground,
          notificationsEnabled: service.areNotificationsEnabled,
          requestPermissions: service.requestPermissions,
          requestNeeded: service.notificationRequestNeeded,
          onDenied: () async {
            await _untilForeground();
            if (!mounted) return;
            await showNotificationDeniedDialog(
              context,
              service.openNotificationSettings,
            );
          },
          onGranted: () async {
            if (!mounted) return;
            await ref
                .read(prayerViewModelProvider.notifier)
                .refreshAfterPermissionChange();
          },
        );
  }

  void _openLocationSelection(PrayerViewModel viewModel) {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => LocationSelectionPage(
            viewModel: viewModel,
            dialogCoordinator: ref.read(nativeDialogCoordinatorProvider),
            waitForNotificationPermissionFlow: () => ref
                .read(notificationPermissionCoordinatorProvider)
                .waitUntilLaunchRequestSettles(),
          ),
        ),
      ),
    );
  }

  void _navigateWithInterstitial(
    BuildContext context,
    Widget page, {
    required AdPlacement placement,
  }) {
    if (!AdConfig.interstitialPlacements.contains(placement)) {
      unawaited(Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => page),
      ));
      return;
    }
    final route = ModalRoute.of(context);
    unawaited(
      ref.read(interstitialAdManagerProvider).navigate(
        pushPage: () async {
          if (!mounted || !context.mounted || route?.isCurrent != true) {
            return;
          }
          await Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => page),
          );
        },
      ),
    );
  }

  void _openSettings(PrayerViewModel viewModel) {
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) => AppSettingsPage(
            onSettingsChanged: viewModel.refreshNotifications,
            viewModel: viewModel,
          ),
        ),
      ),
    );
  }

  void _openDailyPrayerDetails(PrayerViewModel viewModel) {
    final day = viewModel.dayResult;
    if (day == null) return;
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => DailyPrayerDetailsPage(
            viewModel: viewModel,
            initialDay: day,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = ref.watch(homePrayerSelection).model;

    return SolarHomeScreen(
      state: viewModel,
      viewModel: viewModel,
      bannerAdBuilder: (_) => AdaptivePrayerBanner(
        adUnitId: AdConfig.bannerUnitIdFor(AdPlacement.home),
      ),
      onSelectLocation: () => _openLocationSelection(viewModel),
      // Only offered while no location is set: detect and save directly.
      onUseCurrentLocation: () => unawaited(viewModel.detectCurrentLocation()),
      onOpenLocationSettings: () =>
          unawaited(_openLocationAccessSettings(viewModel)),
      onOpenSettings: () => _openSettings(viewModel),
      onOpenDailyDetails: () => _openDailyPrayerDetails(viewModel),
      onOpenQibla: () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => QiblaFinder(
            dialogCoordinator: ref.read(nativeDialogCoordinatorProvider),
            waitForNotificationPermissionFlow: () => ref
                .read(notificationPermissionCoordinatorProvider)
                .waitUntilLaunchRequestSettles(),
          ),
        ),
      ),
      onOpenHisn: () => _navigateWithInterstitial(
        context,
        const HisnPage(),
        placement: AdPlacement.hisnAlMuslim,
      ),
    );
  }
}
