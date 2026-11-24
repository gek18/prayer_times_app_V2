import 'package:flutter/material.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/calculation_method_labels.dart';
import 'package:prayer_times_app/presentation/models/prayer_time_comparison.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/location_flow_widgets.dart';
import 'package:prayer_times_app/presentation/widgets/prayer_time_comparison.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_background.dart';

class CalculationMethodImpactReviewPage extends StatefulWidget {
  const CalculationMethodImpactReviewPage({
    required this.viewModel,
    required this.preview,
    super.key,
  });

  final PrayerViewModel viewModel;
  final CalculationMethodImpactPreview preview;

  @override
  State<CalculationMethodImpactReviewPage> createState() =>
      _CalculationMethodImpactReviewPageState();
}

class _CalculationMethodImpactReviewPageState
    extends State<CalculationMethodImpactReviewPage> {
  late CalculationMethodImpactPreview _preview = widget.preview;
  PrayerTimeComparisonDisplayData? _comparison;
  bool _applying = false;
  bool _changedSinceReview = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _buildComparison();
  }

  void _buildComparison() {
    final raw = PrayerTimeComparisonData.fromDays(
      current: _preview.currentDay,
      proposed: _preview.proposedDay,
      comparisonDate: _preview.comparisonDate,
      localeName: Localizations.localeOf(context).toString(),
    );
    _comparison = raw.localized(AppLocalizations.of(context));
  }

  Future<void> _confirm() async {
    if (_applying) return;
    setState(() {
      _applying = true;
      _error = null;
    });
    final result =
        await widget.viewModel.applyCalculationMethodImpact(_preview);
    if (!mounted) return;
    switch (result.status) {
      case CalculationMethodApplyStatus.applied:
      case CalculationMethodApplyStatus.appliedWithNotificationWarning:
        Navigator.of(context).pop(CalculationMethodFlowResult(
          methodOverride: result.methodOverride,
          notificationWarning: result.status ==
              CalculationMethodApplyStatus.appliedWithNotificationWarning,
        ));
      case CalculationMethodApplyStatus.reviewRequired:
        final updated = result.updatedPreview;
        if (updated == null) {
          setState(
            () => _error =
                AppLocalizations.of(context).methodSelectionPrepareFailure,
          );
        } else {
          setState(() {
            _preview = updated;
            _changedSinceReview = true;
          });
          _buildComparison();
        }
      case CalculationMethodApplyStatus.rejected:
        setState(() =>
            _error = AppLocalizations.of(context).methodReviewApplyRejected);
      case CalculationMethodApplyStatus.persistenceIndeterminate:
        setState(() => _error =
            AppLocalizations.of(context).methodReviewPersistenceIndeterminate);
    }
    if (mounted) setState(() => _applying = false);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    final currentMethod =
        calculationMethodLabel(l10n, _preview.currentDay.profile.method);
    final proposedMethod =
        calculationMethodLabel(l10n, _preview.proposedDay.profile.method);
    final currentMode = _preview.currentIsAutomatic
        ? l10n.locationModeAutomatic
        : l10n.locationModeManual;
    final proposedMode = _preview.proposedIsAutomatic
        ? l10n.locationModeAutomatic
        : l10n.locationModeManual;
    final modeChanged =
        _preview.currentIsAutomatic != _preview.proposedIsAutomatic;

    return PopScope<CalculationMethodFlowResult>(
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
                              title: l10n.methodReviewTitle,
                              onBack: _applying
                                  ? null
                                  : () => Navigator.of(context).maybePop(),
                            ),
                            SizedBox(height: tokens.space4),
                            _MethodChangeSummary(
                              currentMethod: currentMethod,
                              proposedMethod: proposedMethod,
                              currentMode: currentMode,
                              proposedMode: proposedMode,
                            ),
                            SizedBox(height: tokens.space4),
                            Text(
                              l10n.methodReviewComparisonHeading(
                                _comparison?.dateLabel ?? '',
                              ),
                              style:
                                  salatTextStyle(context, tokens.sectionTitle),
                            ),
                            SizedBox(height: tokens.space2),
                            if (_comparison case final comparison?)
                              PrayerTimeComparison(
                                key: const ValueKey<String>(
                                  'method-prayer-comparison',
                                ),
                                data: comparison,
                              ),
                            if (_preview.timesUnchanged) ...[
                              SizedBox(height: tokens.space2),
                              LocationFlowMessage(
                                message: l10n.methodReviewTimesUnchanged,
                                isWarning: modeChanged,
                              ),
                            ],
                            if (modeChanged) ...[
                              SizedBox(height: tokens.space2),
                              LocationFlowMessage(
                                message: _preview.currentIsAutomatic
                                    ? l10n.methodReviewAutomaticToManual
                                    : l10n.methodReviewManualToAutomatic,
                              ),
                            ],
                            SizedBox(height: tokens.space3),
                            LocationFlowMessage(
                              message: l10n.methodReviewNoChangeUntilConfirm,
                            ),
                            if (_changedSinceReview) ...[
                              SizedBox(height: tokens.space3),
                              LocationFlowMessage(
                                message: l10n.methodReviewUpdated,
                                isWarning: true,
                              ),
                            ],
                            if (widget.viewModel.notificationSyncPending) ...[
                              SizedBox(height: tokens.space3),
                              LocationFlowMessage(
                                message: l10n.methodReviewNotificationWarning,
                                isWarning: true,
                              ),
                            ],
                            if (_error case final error?) ...[
                              SizedBox(height: tokens.space3),
                              LocationFlowMessage(
                                message: error,
                                isError: true,
                              ),
                            ],
                            if (_applying) ...[
                              SizedBox(height: tokens.space3),
                              LocationFlowProgress(
                                message: l10n.methodReviewApplying,
                              ),
                            ],
                            SizedBox(height: tokens.space4),
                            LocationFlowAction(
                              key: const ValueKey<String>(
                                'method-confirm-apply',
                              ),
                              label: l10n.methodReviewConfirm,
                              semanticsLabel: l10n.methodReviewConfirm,
                              icon: Icons.check,
                              emphasized: true,
                              onPressed: _applying ? null : _confirm,
                            ),
                            SizedBox(height: tokens.space2),
                            LocationFlowAction(
                              key: const ValueKey<String>(
                                'method-review-cancel',
                              ),
                              label: l10n.methodReviewCancel,
                              semanticsLabel: l10n.methodReviewCancel,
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
}

class _MethodChangeSummary extends StatelessWidget {
  const _MethodChangeSummary({
    required this.currentMethod,
    required this.proposedMethod,
    required this.currentMode,
    required this.proposedMode,
  });

  final String currentMethod;
  final String proposedMethod;
  final String currentMode;
  final String proposedMode;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    return DecoratedBox(
      key: const ValueKey<String>('method-review-summary'),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.all(color: palette.line),
        borderRadius: BorderRadius.circular(tokens.radiusHero),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ReviewSummaryLine(
              label: l10n.methodReviewCurrent,
              method: currentMethod,
              modeLabel: l10n.methodReviewCurrentMode,
              mode: currentMode,
            ),
            SizedBox(height: tokens.space3),
            Divider(height: 1, color: palette.line),
            SizedBox(height: tokens.space3),
            _ReviewSummaryLine(
              label: l10n.methodReviewProposed,
              method: proposedMethod,
              modeLabel: l10n.methodReviewProposedMode,
              mode: proposedMode,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewSummaryLine extends StatelessWidget {
  const _ReviewSummaryLine({
    required this.label,
    required this.method,
    required this.modeLabel,
    required this.mode,
  });

  final String label;
  final String method;
  final String modeLabel;
  final String mode;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: salatTextStyle(context, tokens.labelSmall)
                      .copyWith(color: palette.textSecondary)),
              SizedBox(height: tokens.space1),
              Text(method, style: salatTextStyle(context, tokens.body)),
            ],
          ),
        ),
        SizedBox(width: tokens.space3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(modeLabel,
                  style: salatTextStyle(context, tokens.labelSmall)
                      .copyWith(color: palette.textSecondary)),
              SizedBox(height: tokens.space1),
              Text(mode, style: salatTextStyle(context, tokens.bodySmall)),
            ],
          ),
        ),
      ],
    );
  }
}
