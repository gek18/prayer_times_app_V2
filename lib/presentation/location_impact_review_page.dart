import 'package:flutter/material.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/models/prayer_time_comparison.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/location_flow_widgets.dart';
import 'package:prayer_times_app/presentation/widgets/prayer_time_comparison.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_background.dart';

class LocationImpactReviewPage extends StatefulWidget {
  const LocationImpactReviewPage({
    required this.viewModel,
    required this.preview,
    super.key,
  });

  final PrayerViewModel viewModel;
  final LocationImpactPreview preview;

  @override
  State<LocationImpactReviewPage> createState() =>
      _LocationImpactReviewPageState();
}

class _LocationImpactReviewPageState extends State<LocationImpactReviewPage> {
  late LocationImpactPreview _preview = widget.preview;
  PrayerTimeComparisonDisplayData? _comparison;
  bool _applying = false;
  String? _error;
  bool _changedSinceReview = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _buildComparison();
  }

  @override
  void didUpdateWidget(covariant LocationImpactReviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.preview != widget.preview) {
      _preview = widget.preview;
      _buildComparison();
    }
  }

  void _buildComparison() {
    final localeName = Localizations.localeOf(context).toString();
    final raw = PrayerTimeComparisonData.fromDays(
      current: _preview.currentDay,
      proposed: _preview.proposedDay,
      comparisonDate: _preview.comparisonDate,
      localeName: localeName,
    );
    _comparison = raw.localized(AppLocalizations.of(context));
  }

  Future<void> _confirm() async {
    if (_applying) return;
    setState(() {
      _applying = true;
      _error = null;
    });
    final result = await widget.viewModel.applyLocationImpact(_preview);
    if (!mounted) return;
    switch (result.status) {
      case LocationImpactApplyStatus.applied:
      case LocationImpactApplyStatus.appliedWithNotificationWarning:
        Navigator.of(context).pop(true);
      case LocationImpactApplyStatus.reviewRequired:
        final updated = result.updatedPreview;
        if (updated == null) {
          setState(() =>
              _error = AppLocalizations.of(context).locationPreparationFailure);
        } else {
          setState(() {
            _preview = updated;
            _changedSinceReview = true;
          });
          _buildComparison();
        }
      case LocationImpactApplyStatus.rejected:
        setState(
            () => _error = AppLocalizations.of(context).locationApplyFailure);
    }
    if (mounted) setState(() => _applying = false);
  }

  String _methodLabel(PrayerMethod method, AppLocalizations l10n) =>
      switch (method) {
        PrayerMethod.turkey => l10n.prayerMethodTurkey,
        PrayerMethod.muslimWorldLeague => l10n.prayerMethodMwl,
        PrayerMethod.ummAlQura => l10n.prayerMethodUmmAlQura,
        PrayerMethod.egyptian => l10n.prayerMethodEgyptian,
        PrayerMethod.karachi => l10n.prayerMethodKarachi,
      };

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    final currentMethod =
        _methodLabel(_preview.currentDay.profile.method, l10n);
    final proposedMethod =
        _methodLabel(_preview.proposedDay.profile.method, l10n);
    final methodChanged = currentMethod != proposedMethod;
    final methodStatus = methodChanged
        ? (_preview.isAutomaticMethod
            ? l10n.locationMethodWillChange
            : l10n.locationMethodManualRemains)
        : l10n.locationMethodUnchanged;

    return PopScope<void>(
      canPop: !_applying,
      child: Scaffold(
        backgroundColor: palette.background,
        body: Stack(
          children: [
            const SolarHomeBackground(),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final padding = constraints.maxWidth < 360
                      ? tokens.space4
                      : tokens.space5;
                  return SingleChildScrollView(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      padding,
                      tokens.space4,
                      padding,
                      tokens.space8,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth >= 700
                              ? 760
                              : tokens.contentMaxWidth,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            LocationFlowHeader(
                              title: l10n.locationReviewTitle,
                              onBack: _applying
                                  ? null
                                  : () => Navigator.of(context).maybePop(),
                            ),
                            SizedBox(height: tokens.space4),
                            if (widget.viewModel.notificationSyncPending) ...[
                              LocationFlowMessage(
                                message:
                                    l10n.locationAppliedNotificationWarning,
                                isWarning: true,
                              ),
                              SizedBox(height: tokens.space3),
                            ],
                            _LocationChangeSummary(
                              currentLabel: l10n.locationReviewCurrent,
                              proposedLabel: l10n.locationReviewProposed,
                              currentLocation: _locationText(
                                _preview.currentLocation,
                                l10n,
                              ),
                              proposedLocation: _locationText(
                                _preview.candidate,
                                l10n,
                              ),
                            ),
                            SizedBox(height: tokens.space3),
                            _MethodSummary(
                              heading: l10n.calculationMethod,
                              currentLabel: l10n.locationCompareCurrent,
                              proposedLabel: l10n.locationCompareProposed,
                              currentMethod: currentMethod,
                              proposedMethod: proposedMethod,
                              status: methodStatus,
                              mode: _preview.isAutomaticMethod
                                  ? l10n.locationModeAutomatic
                                  : l10n.locationModeManual,
                            ),
                            SizedBox(height: tokens.space4),
                            Text(l10n.locationComparisonHeading,
                                style: salatTextStyle(
                                  context,
                                  tokens.sectionTitle,
                                )),
                            SizedBox(height: tokens.space2),
                            if (_preview.isDayBoundary) ...[
                              LocationFlowMessage(
                                message: l10n.locationComparisonDifferentDates,
                              ),
                              SizedBox(height: tokens.space2),
                            ],
                            if (_comparison case final comparison?)
                              PrayerTimeComparison(
                                key: const ValueKey<String>(
                                  'location-prayer-comparison',
                                ),
                                data: comparison,
                              ),
                            SizedBox(height: tokens.space4),
                            LocationFlowMessage(
                              message: l10n.locationReviewNoChangeUntilConfirm,
                            ),
                            if (_changedSinceReview) ...[
                              SizedBox(height: tokens.space3),
                              LocationFlowMessage(
                                message: l10n.locationPreviewUpdatedReviewAgain,
                                isWarning: true,
                              ),
                            ],
                            if (_error case final error?) ...[
                              SizedBox(height: tokens.space3),
                              LocationFlowMessage(
                                  message: error, isError: true),
                            ],
                            if (_applying) ...[
                              SizedBox(height: tokens.space3),
                              LocationFlowProgress(
                                message: l10n.locationApplying,
                              ),
                            ],
                            SizedBox(height: tokens.space4),
                            LocationFlowAction(
                              key: const ValueKey<String>(
                                'location-confirm-apply',
                              ),
                              label: l10n.locationConfirmNew,
                              semanticsLabel:
                                  l10n.locationConfirmApplySemantics,
                              icon: Icons.check,
                              emphasized: true,
                              onPressed: _applying ? null : _confirm,
                            ),
                            SizedBox(height: tokens.space2),
                            LocationFlowAction(
                              key: const ValueKey<String>('location-cancel'),
                              label: l10n.locationCancel,
                              semanticsLabel: l10n.locationCancelSemantics,
                              icon: Icons.close,
                              onPressed: _applying
                                  ? null
                                  : () => Navigator.of(context).maybePop(),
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
      ),
    );
  }

  String _locationText(LocationData location, AppLocalizations l10n) {
    final details = <String>[
      if (location.region?.trim().isNotEmpty == true) location.region!.trim(),
      if (location.countryCode?.trim().isNotEmpty == true)
        location.countryCode!.trim(),
    ];
    return details.isEmpty
        ? location.city
        : '${location.city} · ${details.join(' · ')}';
  }
}

class _LocationChangeSummary extends StatelessWidget {
  const _LocationChangeSummary({
    required this.currentLabel,
    required this.proposedLabel,
    required this.currentLocation,
    required this.proposedLocation,
  });

  final String currentLabel;
  final String proposedLabel;
  final String currentLocation;
  final String proposedLocation;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return DecoratedBox(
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
            _LocationLine(label: currentLabel, value: currentLocation),
            SizedBox(height: tokens.space3),
            _LocationLine(label: proposedLabel, value: proposedLocation),
          ],
        ),
      ),
    );
  }
}

class _LocationLine extends StatelessWidget {
  const _LocationLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: salatTextStyle(context, tokens.labelSmall)
                .copyWith(color: palette.textSecondary)),
        SizedBox(height: tokens.space1),
        Text(value, style: salatTextStyle(context, tokens.actionLabel)),
      ],
    );
  }
}

class _MethodSummary extends StatelessWidget {
  const _MethodSummary({
    required this.heading,
    required this.currentLabel,
    required this.proposedLabel,
    required this.currentMethod,
    required this.proposedMethod,
    required this.status,
    required this.mode,
  });

  final String heading;
  final String currentLabel;
  final String proposedLabel;
  final String currentMethod;
  final String proposedMethod;
  final String status;
  final String mode;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.all(color: palette.line),
        borderRadius: BorderRadius.circular(tokens.radiusControl),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(heading, style: salatTextStyle(context, tokens.sectionTitle)),
            SizedBox(height: tokens.space2),
            _LocationLine(label: currentLabel, value: currentMethod),
            SizedBox(height: tokens.space2),
            _LocationLine(label: proposedLabel, value: proposedMethod),
            SizedBox(height: tokens.space2),
            Text('$status · $mode',
                style: salatTextStyle(context, tokens.bodySmall)
                    .copyWith(color: palette.accentText)),
          ],
        ),
      ),
    );
  }
}
