import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:prayer_times_app/core/layout/adaptive_layout.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/salat_pressable.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_actions.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_background.dart';
import 'package:prayer_times_app/presentation/widgets/solar_prayer_hero.dart';
import 'package:prayer_times_app/presentation/widgets/solar_prayer_timeline.dart';
import 'package:prayer_times_app/presentation/widgets/location_flow_widgets.dart';

class SolarHomeScreen extends StatelessWidget {
  const SolarHomeScreen({
    required this.state,
    required this.viewModel,
    required this.bannerAdBuilder,
    required this.onSelectLocation,
    required this.onUseCurrentLocation,
    required this.onOpenSettings,
    required this.onOpenQibla,
    required this.onOpenHisn,
    required this.onOpenDailyDetails,
    this.onOpenLocationSettings,
    this.opaqueHeroFallback = false,
    super.key,
  });

  final PrayerViewModel state;
  final PrayerViewModel viewModel;
  final WidgetBuilder? bannerAdBuilder;
  final VoidCallback onSelectLocation;
  final VoidCallback onUseCurrentLocation;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenQibla;
  final VoidCallback onOpenHisn;
  final VoidCallback onOpenDailyDetails;
  final VoidCallback? onOpenLocationSettings;
  final bool opaqueHeroFallback;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final displayedDay = state.storageReadFailed ? null : state.dayResult;
    final l10n = AppLocalizations.of(context);

    return Theme(
      data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
      child: Scaffold(
        backgroundColor: tokens.palette.background,
        body: Stack(
          children: [
            const SolarHomeBackground(),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (state.isLoading) return const _HomeLoading();

                  final wide =
                      constraints.maxWidth >= SalatHomeLayout.splitWidth;
                  final horizontalPadding = constraints.maxWidth < 360
                      ? tokens.space4
                      : tokens.space5;

                  return SingleChildScrollView(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      horizontalPadding,
                      tokens.space4,
                      horizontalPadding,
                      tokens.space8,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: wide
                              ? tokens.homeMaxWidth
                              : tokens.contentMaxWidth,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (bannerAdBuilder != null) ...[
                              Center(child: bannerAdBuilder!(context)),
                              SizedBox(height: tokens.space4),
                            ],
                            _HomeHeader(
                              city: displayedDay == null
                                  ? l10n.locationNotAvailable
                                  : state.city,
                              onSelectLocation: onSelectLocation,
                              onOpenSettings: onOpenSettings,
                            ),
                            SizedBox(height: tokens.space3),
                            _HomeDates(
                              gregorianDate: displayedDay == null
                                  ? ''
                                  : MaterialLocalizations.of(context)
                                      .formatFullDate(
                                      DateTime(
                                        displayedDay.date.year,
                                        displayedDay.date.month,
                                        displayedDay.date.day,
                                      ),
                                    ),
                              hijriDate:
                                  displayedDay == null ? '' : state.hijriDate,
                            ),
                            if (state.errorMessage.isNotEmpty) ...[
                              SizedBox(height: tokens.space3),
                              _HomeNotice(
                                  message: state.storageReadFailed
                                      ? l10n.homeStorageReadFailed
                                      : state.errorMessage),
                              if (state.storageReadFailed)
                                LocationFlowAction(
                                  key: const ValueKey('home-storage-retry'),
                                  label: l10n.storageRetry,
                                  semanticsLabel: l10n.storageRetry,
                                  icon: Icons.refresh,
                                  onPressed: viewModel.retryStorageRead,
                                ),
                              if (displayedDay == null &&
                                  onOpenLocationSettings != null &&
                                  (state.locationAccessIssue ==
                                          LocationAccessIssue
                                              .permissionPermanentlyDenied ||
                                      state.locationAccessIssue ==
                                          LocationAccessIssue
                                              .servicesDisabled)) ...[
                                SizedBox(height: tokens.space2),
                                LocationFlowAction(
                                  key: const ValueKey(
                                      'home-location-open-settings'),
                                  label: state.locationAccessIssue ==
                                          LocationAccessIssue.servicesDisabled
                                      ? l10n.locationOpenServicesSettings
                                      : l10n.locationOpenAppSettings,
                                  semanticsLabel: state.locationAccessIssue ==
                                          LocationAccessIssue.servicesDisabled
                                      ? l10n.locationOpenServicesSettings
                                      : l10n.locationOpenAppSettings,
                                  icon: Icons.settings_outlined,
                                  onPressed: onOpenLocationSettings,
                                ),
                              ],
                            ],
                            SizedBox(height: tokens.space5),
                            if (displayedDay == null)
                              _HomeUnavailable(
                                onSelectLocation: onSelectLocation,
                                onUseCurrentLocation: onUseCurrentLocation,
                              )
                            else ...[
                              _HomePrayerContent(
                                state: state,
                                viewModel: viewModel,
                                wide: wide,
                                opaqueHeroFallback: opaqueHeroFallback,
                                onOpenDailyDetails: onOpenDailyDetails,
                              ),
                              SizedBox(height: tokens.space4),
                              _CalculationMethodSummary(
                                methodName: state.calculationMethodName,
                                onPressed: onOpenSettings,
                              ),
                              SizedBox(height: tokens.space4),
                              SolarHomeActions(
                                onQiblaPressed: onOpenQibla,
                                onHisnPressed: onOpenHisn,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.city,
    required this.onSelectLocation,
    required this.onOpenSettings,
  });

  final String city;
  final VoidCallback onSelectLocation;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;

    return Row(
      children: [
        Expanded(
          child: SalatPressable(
            key: const ValueKey<String>('action-select-location'),
            label: '$city، اختيار الموقع',
            sortOrder: 1,
            onPressed: onSelectLocation,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: tokens.minimumHitTarget),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.location_on_outlined,
                      color: palette.textSecondary,
                      size: tokens.iconRegular,
                    ),
                  ),
                  SizedBox(width: tokens.space2),
                  Flexible(
                    child: Text(
                      city,
                      softWrap: true,
                      style: salatTextStyle(context, tokens.cityName),
                    ),
                  ),
                  SizedBox(width: tokens.space1),
                  ExcludeSemantics(
                    child: Icon(
                      Icons.expand_more,
                      color: palette.textSecondary,
                      size: tokens.iconRegular,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(width: tokens.space2),
        SalatPressable(
          key: const ValueKey<String>('action-open-settings'),
          label: 'الإعدادات',
          sortOrder: 0,
          onPressed: onOpenSettings,
          borderRadius: BorderRadius.circular(tokens.radiusControl),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: tokens.minimumHitTarget,
              minHeight: tokens.minimumHitTarget,
            ),
            child: Center(
              child: SvgPicture.asset(
                'assets/icons/settings.svg',
                width: tokens.iconRegular,
                height: tokens.iconRegular,
                colorFilter: ColorFilter.mode(
                  palette.text,
                  BlendMode.srcIn,
                ),
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeDates extends StatelessWidget {
  const _HomeDates({required this.gregorianDate, required this.hijriDate});

  final String gregorianDate;
  final String hijriDate;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: tokens.space2,
      runSpacing: tokens.space1,
      children: [
        Text(
          gregorianDate,
          key: const ValueKey<String>('home-gregorian-date'),
          textAlign: TextAlign.center,
          style: salatTextStyle(context, tokens.bodySmall),
        ),
        ExcludeSemantics(
          child: Container(
            width: tokens.space1,
            height: tokens.space1,
            decoration: BoxDecoration(
              color: tokens.palette.dusk,
              shape: BoxShape.circle,
            ),
          ),
        ),
        Text(
          hijriDate,
          key: const ValueKey<String>('home-hijri-date'),
          textAlign: TextAlign.center,
          style: salatTextStyle(context, tokens.bodySmall),
        ),
      ],
    );
  }
}

class _HomePrayerContent extends StatelessWidget {
  const _HomePrayerContent({
    required this.state,
    required this.viewModel,
    required this.wide,
    required this.opaqueHeroFallback,
    required this.onOpenDailyDetails,
  });

  final PrayerViewModel state;
  final PrayerViewModel viewModel;
  final bool wide;
  final bool opaqueHeroFallback;
  final VoidCallback onOpenDailyDetails;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final l10n = AppLocalizations.of(context);
    final day = state.dayResult;
    if (day == null) return const SizedBox.shrink();
    final nextEvent = state.nextPrayer ?? PrayerEvent.fajr;
    final nextEventIndex = PrayerEvent.values.indexOf(nextEvent);
    final threadProgress = (nextEventIndex + 1) / PrayerEvent.values.length;

    final hero = ListenableBuilder(
      listenable: state,
      builder: (_, __) => SolarPrayerHero(
        eventName: state.nextPrayerName,
        eventTime: viewModel.formatTime(viewModel.nextPrayerTime),
        countdown: viewModel.formatDuration(state.timeUntilNextPrayer),
        isSunrise: state.nextPrayer == PrayerEvent.sunrise,
        threadProgress: threadProgress,
        opaqueFallback: opaqueHeroFallback,
      ),
    );
    final timeline = SolarPrayerTimeline(
      entries: [
        for (final event in PrayerEvent.values)
          _entryForEvent(
            event,
            day: day,
            state: state,
            viewModel: viewModel,
            l10n: l10n,
          ),
      ],
      onOpenDetails: onOpenDailyDetails,
    );

    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          hero,
          SizedBox(height: tokens.space6),
          timeline,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          flex: 10,
          child: Align(
            alignment: AlignmentDirectional.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: tokens.heroMaxWidth),
              child: hero,
            ),
          ),
        ),
        SizedBox(width: tokens.space6),
        Expanded(flex: 11, child: timeline),
      ],
    );
  }
}

SolarPrayerEntry _entryForEvent(
  PrayerEvent event, {
  required PrayerDayResult day,
  required PrayerViewModel state,
  required PrayerViewModel viewModel,
  required AppLocalizations l10n,
}) {
  final instant = day.timeFor(event);
  final name = switch (event) {
    PrayerEvent.fajr => l10n.prayerNameFajr,
    PrayerEvent.sunrise => l10n.prayerNameSunrise,
    PrayerEvent.dhuhr => l10n.prayerNameDhuhr,
    PrayerEvent.asr => l10n.prayerNameAsr,
    PrayerEvent.maghrib => l10n.prayerNameMaghrib,
    PrayerEvent.isha => l10n.prayerNameIsha,
  };
  final status = switch (instant) {
    null => SolarPrayerStatus.unavailable,
    _ when state.isNextEventOnDisplayedDate(event) =>
      SolarPrayerStatus.upcoming,
    _ when state.isEventPastOnDisplayedDate(event) => SolarPrayerStatus.past,
    _ => SolarPrayerStatus.future,
  };
  final time = viewModel.formatTime(instant);
  final statusDescription = switch (status) {
    SolarPrayerStatus.past => l10n.prayerStatePast,
    SolarPrayerStatus.upcoming => l10n.prayerStateUpcoming,
    SolarPrayerStatus.future => l10n.prayerStateFuture,
    SolarPrayerStatus.unavailable => l10n.prayerStateUnavailable,
  };
  final accessibilityLabel = switch (event) {
    PrayerEvent.sunrise =>
      l10n.sunriseEntrySemantics(name, time, statusDescription),
    _ when day.isEstimated(event) => l10n.estimatedEntrySemantics(
        name,
        time,
        statusDescription,
      ),
    _ => l10n.prayerEntrySemantics(
        name,
        time,
        statusDescription,
      ),
  };

  return SolarPrayerEntry(
    name: name,
    time: time,
    status: status,
    accessibilityLabel: accessibilityLabel,
    isSunrise: event == PrayerEvent.sunrise,
    isEstimated: day.isEstimated(event),
  );
}

class _CalculationMethodSummary extends StatelessWidget {
  const _CalculationMethodSummary({
    required this.methodName,
    required this.onPressed,
  });

  final String methodName;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;

    return SalatPressable(
      key: const ValueKey<String>('action-calculation-method'),
      label: 'طريقة الحساب: $methodName، فتح الإعدادات',
      sortOrder: 2,
      onPressed: onPressed,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(tokens.radiusControl),
          border: Border.all(color: palette.line),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.all(tokens.space4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.calculate_outlined,
                  color: palette.textSecondary,
                  size: tokens.iconRegular,
                ),
              ),
              SizedBox(width: tokens.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'طريقة الحساب',
                      style: salatTextStyle(context, tokens.bodySmall),
                    ),
                    Text(
                      methodName,
                      softWrap: true,
                      style: salatTextStyle(context, tokens.body),
                    ),
                  ],
                ),
              ),
              SizedBox(width: tokens.space2),
              ExcludeSemantics(
                child: Icon(
                  Icons.chevron_right,
                  color: palette.textMuted,
                  size: tokens.iconRegular,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeNotice extends StatelessWidget {
  const _HomeNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;

    return Semantics(
      liveRegion: true,
      label: message,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.surfaceRaised,
          borderRadius: BorderRadius.circular(tokens.radiusControl),
          border: Border.all(color: palette.outline),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.all(tokens.space3),
          child: Text(
            message,
            style: salatTextStyle(context, tokens.body),
          ),
        ),
      ),
    );
  }
}

class _HomeLoading extends StatelessWidget {
  const _HomeLoading();

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;

    return Center(
      child: Semantics(
        label: 'جارٍ تحميل مواقيت الصلاة',
        liveRegion: true,
        child: CircularProgressIndicator(color: tokens.palette.accent),
      ),
    );
  }
}

class _HomeUnavailable extends StatelessWidget {
  const _HomeUnavailable({
    required this.onSelectLocation,
    required this.onUseCurrentLocation,
  });

  final VoidCallback onSelectLocation;
  final VoidCallback onUseCurrentLocation;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SalatPressable(
          key: const ValueKey<String>('action-select-location-error'),
          label: 'اختيار الموقع يدويًا',
          sortOrder: 3,
          onPressed: onSelectLocation,
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.space3),
            child: Text(
              'اختيار الموقع يدويًا',
              textAlign: TextAlign.center,
              style: salatTextStyle(context, tokens.body),
            ),
          ),
        ),
        SizedBox(height: tokens.space2),
        SalatPressable(
          key: const ValueKey<String>('action-current-location'),
          label: 'استخدام موقعي الحالي',
          sortOrder: 4,
          onPressed: onUseCurrentLocation,
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.space3),
            child: Text(
              'استخدام موقعي الحالي',
              textAlign: TextAlign.center,
              style: salatTextStyle(context, tokens.body),
            ),
          ),
        ),
      ],
    );
  }
}
