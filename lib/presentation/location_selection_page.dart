import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/core/services/native_dialog_coordinator.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/location_city_search_page.dart';
import 'package:prayer_times_app/presentation/location_impact_review_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/location_flow_widgets.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_background.dart';

class LocationSelectionPage extends StatefulWidget {
  const LocationSelectionPage({
    required this.viewModel,
    this.waitForNotificationPermissionFlow,
    this.dialogCoordinator,
    super.key,
  });

  final PrayerViewModel viewModel;
  final Future<void> Function()? waitForNotificationPermissionFlow;
  final NativeDialogCoordinator? dialogCoordinator;

  @override
  State<LocationSelectionPage> createState() => _LocationSelectionPageState();
}

class _LocationSelectionPageState extends State<LocationSelectionPage> {
  late final NativeDialogCoordinator _dialogCoordinator =
      widget.dialogCoordinator ?? NativeDialogCoordinator();
  bool _resolvingCurrent = false;
  String? _operationError;
  LocationAccessIssue? _locationAccessIssue;

  Future<bool> _confirmCurrentLocation() async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final l10n = AppLocalizations.of(dialogContext);
          return AlertDialog(
            title: Text(l10n.locationCurrentConfirmTitle),
            content: Text(l10n.locationCurrentConfirmBody),
            actions: [
              TextButton(
                key: const ValueKey<String>('location-current-cancel'),
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(l10n.locationCurrentCancel),
              ),
              FilledButton(
                key: const ValueKey<String>('location-current-confirm'),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(l10n.locationCurrentConfirmAction),
              ),
            ],
          );
        },
      ) ==
      true;

  Future<void> _openLocationRecoverySettings() async {
    final issue = _locationAccessIssue;
    if (issue == LocationAccessIssue.servicesDisabled) {
      await _dialogCoordinator.run(Geolocator.openLocationSettings);
    } else if (issue == LocationAccessIssue.permissionPermanentlyDenied) {
      await _dialogCoordinator.run(Geolocator.openAppSettings);
    }
  }

  Future<void> _openCitySearch() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => LocationCitySearchPage(viewModel: widget.viewModel),
      ),
    );
  }

  Future<void> _reviewCurrentLocation() async {
    if (_resolvingCurrent) return;
    await widget.waitForNotificationPermissionFlow?.call();
    if (!mounted) return;
    // A first location is applied directly; changing an existing one keeps
    // the confirmation and impact preview.
    final firstLocation = widget.viewModel.dayResult == null;
    if (!firstLocation &&
        (!await _dialogCoordinator.run(_confirmCurrentLocation) || !mounted)) {
      return;
    }
    setState(() {
      _resolvingCurrent = true;
      _operationError = null;
      _locationAccessIssue = null;
    });
    try {
      final candidate =
          await widget.viewModel.resolveCurrentLocationCandidate();
      if (!mounted) return;
      if (firstLocation) {
        final result = await widget.viewModel.applyLocationCandidate(candidate);
        if (!mounted) return;
        if (result == LocationApplicationResult.rejected) {
          setState(() => _operationError =
              AppLocalizations.of(context).locationApplyFailure);
        } else {
          Navigator.of(context).pop();
        }
        return;
      }
      LocationImpactPreview preview;
      try {
        preview = await widget.viewModel.prepareLocationImpact(candidate);
      } catch (_) {
        if (!mounted) return;
        setState(() => _operationError =
            AppLocalizations.of(context).locationPreparationFailure);
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => LocationImpactReviewPage(
            viewModel: widget.viewModel,
            preview: preview,
          ),
        ),
      );
    } on LocationAccessFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _locationAccessIssue = failure.issue;
        _operationError = switch (failure.issue) {
          LocationAccessIssue.permissionDenied =>
            AppLocalizations.of(context).locationPermissionDenied,
          LocationAccessIssue.permissionPermanentlyDenied =>
            AppLocalizations.of(context).locationPermissionPermanentlyDenied,
          LocationAccessIssue.servicesDisabled =>
            AppLocalizations.of(context).locationServicesDisabled,
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _operationError =
          AppLocalizations.of(context).locationCurrentFailure);
    } finally {
      if (mounted) setState(() => _resolvingCurrent = false);
    }
  }

  String _methodLabel(AppLocalizations l10n) {
    final method = widget.viewModel.dayResult?.profile.method;
    return switch (method) {
      PrayerMethod.turkey => l10n.prayerMethodTurkey,
      PrayerMethod.muslimWorldLeague => l10n.prayerMethodMwl,
      PrayerMethod.ummAlQura => l10n.prayerMethodUmmAlQura,
      PrayerMethod.egyptian => l10n.prayerMethodEgyptian,
      PrayerMethod.karachi => l10n.prayerMethodKarachi,
      null => l10n.prayerTimeUnavailable,
    };
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: widget.viewModel,
      builder: (context, _) {
        final tokens = context.salatTokens;
        final palette = tokens.palette;
        final l10n = AppLocalizations.of(context);
        final city = widget.viewModel.dayResult == null
            ? l10n.locationNotAvailable
            : widget.viewModel.city;
        final secondary =
            widget.viewModel.appliedRegion?.trim().isNotEmpty == true
                ? widget.viewModel.appliedRegion!.trim()
                : widget.viewModel.appliedCountryCode;
        final isLoading = widget.viewModel.isLoading &&
            widget.viewModel.dayResult == null &&
            !_resolvingCurrent;

        return Scaffold(
          backgroundColor: palette.background,
          body: Stack(
            children: [
              const SolarHomeBackground(),
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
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
                          constraints:
                              BoxConstraints(maxWidth: tokens.contentMaxWidth),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              LocationFlowHeader(
                                title: l10n.locationScreenTitle,
                                onBack: () => Navigator.of(context).maybePop(),
                              ),
                              SizedBox(height: tokens.space5),
                              _AppliedLocationSummary(
                                city: city,
                                secondary: secondary,
                                method: _methodLabel(l10n),
                                mode: widget.viewModel.isManualLocation
                                    ? l10n.locationModeManual
                                    : l10n.locationModeAutomatic,
                                isLoading: isLoading,
                              ),
                              if (widget.viewModel.notificationSyncPending) ...[
                                SizedBox(height: tokens.space3),
                                LocationFlowMessage(
                                  key: const ValueKey<String>(
                                    'location-notification-warning',
                                  ),
                                  message:
                                      l10n.locationAppliedNotificationWarning,
                                  isWarning: true,
                                ),
                              ],
                              if (_operationError case final error?) ...[
                                SizedBox(height: tokens.space3),
                                LocationFlowMessage(
                                  key: const ValueKey<String>(
                                    'location-operation-error',
                                  ),
                                  message: error,
                                  isError: true,
                                ),
                                if (_locationAccessIssue ==
                                        LocationAccessIssue
                                            .permissionPermanentlyDenied ||
                                    _locationAccessIssue ==
                                        LocationAccessIssue
                                            .servicesDisabled) ...[
                                  SizedBox(height: tokens.space2),
                                  LocationFlowAction(
                                    key: const ValueKey<String>(
                                        'location-open-system-settings'),
                                    label: _locationAccessIssue ==
                                            LocationAccessIssue.servicesDisabled
                                        ? l10n.locationOpenServicesSettings
                                        : l10n.locationOpenAppSettings,
                                    semanticsLabel: _locationAccessIssue ==
                                            LocationAccessIssue.servicesDisabled
                                        ? l10n.locationOpenServicesSettings
                                        : l10n.locationOpenAppSettings,
                                    icon: Icons.settings_outlined,
                                    onPressed: _openLocationRecoverySettings,
                                  ),
                                ],
                              ],
                              SizedBox(height: tokens.space6),
                              LocationFlowAction(
                                key: const ValueKey<String>(
                                    'location-use-current'),
                                label: l10n.locationCurrentAction,
                                semanticsLabel:
                                    l10n.locationCurrentActionSemantics,
                                helper: l10n.locationCurrentActionHelp,
                                icon: Icons.my_location_outlined,
                                onPressed: _resolvingCurrent
                                    ? null
                                    : _reviewCurrentLocation,
                              ),
                              if (_resolvingCurrent) ...[
                                SizedBox(height: tokens.space3),
                                LocationFlowProgress(
                                  message: l10n.locationCurrentApplying,
                                ),
                              ],
                              SizedBox(height: tokens.space3),
                              LocationFlowAction(
                                key: const ValueKey<String>(
                                    'location-choose-city'),
                                label: l10n.locationChooseDifferentCity,
                                semanticsLabel:
                                    l10n.locationChooseDifferentCity,
                                icon: Icons.search,
                                emphasized: true,
                                onPressed:
                                    _resolvingCurrent ? null : _openCitySearch,
                              ),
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
        );
      });
}

class _AppliedLocationSummary extends StatelessWidget {
  const _AppliedLocationSummary({
    required this.city,
    required this.secondary,
    required this.method,
    required this.mode,
    required this.isLoading,
  });

  final String city;
  final String? secondary;
  final String method;
  final String mode;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    return Semantics(
      container: true,
      label: l10n.locationAppliedLabel,
      value: city,
      child: ExcludeSemantics(
        child: DecoratedBox(
          key: const ValueKey<String>('location-applied-summary'),
          decoration: BoxDecoration(
            color: palette.surface,
            border: Border.all(color: palette.line),
            borderRadius: BorderRadius.circular(tokens.radiusHero),
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.locationAppliedLabel,
                    style: salatTextStyle(context, tokens.labelSmall)),
                SizedBox(height: tokens.space2),
                Text(isLoading ? l10n.selectedDayLoading : city,
                    style: salatTextStyle(context, tokens.pageTitle)),
                if (secondary?.isNotEmpty == true) ...[
                  SizedBox(height: tokens.space1),
                  Text(secondary!,
                      style: salatTextStyle(context, tokens.bodySmall)
                          .copyWith(color: palette.textSecondary)),
                ],
                SizedBox(height: tokens.space3),
                _SummaryDetail(label: l10n.calculationMethod, value: method),
                SizedBox(height: tokens.space2),
                _SummaryDetail(label: l10n.locationModeLabel, value: mode),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryDetail extends StatelessWidget {
  const _SummaryDetail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(label,
              style: salatTextStyle(context, tokens.labelSmall)
                  .copyWith(color: palette.textSecondary)),
        ),
        SizedBox(width: tokens.space3),
        Flexible(
          child: Text(value,
              textAlign: TextAlign.end,
              style: salatTextStyle(context, tokens.bodySmall)),
        ),
      ],
    );
  }
}
