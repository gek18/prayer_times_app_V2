import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:prayer_times_app/core/config/ad_config.dart';
import 'package:prayer_times_app/core/services/interstitial_ad_manager.dart';
import 'package:prayer_times_app/core/services/native_dialog_coordinator.dart';
import 'package:prayer_times_app/core/services/notification_permission_coordinator.dart';
import 'package:prayer_times_app/data/services/notification_service.dart';
import 'package:prayer_times_app/presentation/hisn_page.dart';
import 'package:prayer_times_app/presentation/qubla_finder.dart';
import 'package:prayer_times_app/presentation/location_selection_page.dart';
import 'package:prayer_times_app/presentation/settings/app_settings_page.dart';
import 'package:prayer_times_app/presentation/daily_prayer_details_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/prayer_banner_ad.dart';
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
    // Queue the core permission flow before advertising can present a UMP
    // form. Ads startup continues independently behind the shared dialog gate.
    unawaited(_requestInitialNotificationAuthorization());
    unawaited(ref.read(interstitialAdManagerProvider).start());
  }

  Future<void> _requestInitialNotificationAuthorization() async {
    final service = ref.read(notificationServiceProvider);
    await ref
        .read(notificationPermissionCoordinatorProvider)
        .requestAtFirstLaunch(
          waitUntilReady: () async {
            await WidgetsBinding.instance.endOfFrame;
          },
          notificationsEnabled: service.areNotificationsEnabled,
          requestPermissions: service.requestPermissions,
          requestNeeded: service.notificationRequestNeeded,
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
    final state = ref.watch(prayerViewModelProvider);
    final viewModel = ref.read(prayerViewModelProvider.notifier);

    return SolarHomeScreen(
      state: state,
      viewModel: viewModel,
      bannerAdBuilder: (_) => PrayerBannerAd(
        adUnitId: AdConfig.bannerUnitIdFor(AdPlacement.home),
      ),
      onSelectLocation: () => _openLocationSelection(viewModel),
      onUseCurrentLocation: () => _openLocationSelection(viewModel),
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
