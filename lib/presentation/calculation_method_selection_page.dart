import 'package:flutter/material.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/calculation_method_impact_review_page.dart';
import 'package:prayer_times_app/presentation/calculation_method_labels.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/location_flow_widgets.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_background.dart';

class CalculationMethodSelectionPage extends StatefulWidget {
  const CalculationMethodSelectionPage({required this.viewModel, super.key});

  final PrayerViewModel viewModel;

  @override
  State<CalculationMethodSelectionPage> createState() =>
      _CalculationMethodSelectionPageState();
}

class _CalculationMethodSelectionPageState
    extends State<CalculationMethodSelectionPage> {
  PrayerCalculationPreferences? _preferences;
  PrayerMethod? _draft;
  bool _loading = true;
  bool _preparing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    try {
      final preferences = await widget.viewModel.loadCalculationPreferences();
      if (!mounted) return;
      setState(() {
        _preferences = preferences;
        _draft = preferences.methodOverride;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context).methodSelectionLoadFailure;
      });
    }
  }

  Future<void> _continue() async {
    if (_loading ||
        _preparing ||
        _preferences == null ||
        _draft == _preferences!.methodOverride) {
      return;
    }
    setState(() {
      _preparing = true;
      _error = null;
    });
    try {
      final preview =
          await widget.viewModel.prepareCalculationMethodImpact(_draft);
      if (!mounted) return;
      final result =
          await Navigator.of(context).push<CalculationMethodFlowResult>(
        MaterialPageRoute<CalculationMethodFlowResult>(
          builder: (_) => CalculationMethodImpactReviewPage(
            viewModel: widget.viewModel,
            preview: preview,
          ),
        ),
      );
      if (!mounted || result == null) return;
      Navigator.of(context).pop(result);
    } catch (_) {
      if (!mounted) return;
      setState(() =>
          _error = AppLocalizations.of(context).methodSelectionPrepareFailure);
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: widget.viewModel,
        builder: (context, _) {
          final tokens = context.salatTokens;
          final palette = tokens.palette;
          final l10n = AppLocalizations.of(context);
          final day = widget.viewModel.dayResult;
          final location = widget.viewModel.currentLocationData;
          final currentMethod = day == null
              ? l10n.prayerTimeUnavailable
              : calculationMethodLabel(l10n, day.profile.method);
          final currentMode = day?.profile.isAutomaticMethod == true
              ? l10n.locationModeAutomatic
              : l10n.locationModeManual;
          final effectiveAutomaticMethod =
              l10n.methodSelectionAutomaticEffective(
            currentMethod,
          );
          final hasDraftChange =
              _preferences != null && _draft != _preferences!.methodOverride;

          return PopScope<void>(
            canPop: !_preparing,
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
                                    title: l10n.methodSelectionTitle,
                                    onBack: _preparing
                                        ? null
                                        : () =>
                                            Navigator.of(context).maybePop(),
                                  ),
                                  SizedBox(height: tokens.space4),
                                  _AppliedMethodSummary(
                                    location: location?.city ??
                                        l10n.locationNotAvailable,
                                    effectiveMethod: currentMethod,
                                    mode: currentMode,
                                  ),
                                  SizedBox(height: tokens.space5),
                                  Text(
                                    l10n.methodSelectionChoicesHeading,
                                    style: salatTextStyle(
                                      context,
                                      tokens.sectionTitle,
                                    ),
                                  ),
                                  SizedBox(height: tokens.space2),
                                  _MethodOptionTile(
                                    key: const ValueKey<String>(
                                      'method-option-automatic',
                                    ),
                                    title: l10n.methodSelectionAutomatic,
                                    helper: '$effectiveAutomaticMethod\n'
                                        '${l10n.methodSelectionAutomaticDescription}',
                                    selected: _draft == null,
                                    enabled: !_loading && !_preparing,
                                    onTap: () => setState(() => _draft = null),
                                  ),
                                  SizedBox(height: tokens.space2),
                                  for (final method in PrayerMethod.values) ...[
                                    _MethodOptionTile(
                                      key: ValueKey<String>(
                                        'method-option-${method.name}',
                                      ),
                                      title:
                                          calculationMethodLabel(l10n, method),
                                      selected: _draft == method,
                                      enabled: !_loading && !_preparing,
                                      onTap: () =>
                                          setState(() => _draft = method),
                                    ),
                                    SizedBox(height: tokens.space2),
                                  ],
                                  LocationFlowMessage(
                                    message: l10n.methodSelectionDraftNote,
                                  ),
                                  if (_loading) ...[
                                    SizedBox(height: tokens.space3),
                                    LocationFlowProgress(
                                      message: l10n.methodSelectionLoading,
                                    ),
                                  ],
                                  if (_error case final error?) ...[
                                    SizedBox(height: tokens.space3),
                                    LocationFlowMessage(
                                      message: error,
                                      isError: true,
                                    ),
                                  ],
                                  if (_preparing) ...[
                                    SizedBox(height: tokens.space3),
                                    LocationFlowProgress(
                                      message: l10n.methodSelectionPreparing,
                                    ),
                                  ],
                                  SizedBox(height: tokens.space4),
                                  LocationFlowAction(
                                    key: const ValueKey<String>(
                                      'method-continue-review',
                                    ),
                                    label: l10n.methodSelectionContinue,
                                    semanticsLabel:
                                        l10n.methodSelectionContinue,
                                    icon: Icons.arrow_forward,
                                    emphasized: true,
                                    onPressed: hasDraftChange &&
                                            !_loading &&
                                            !_preparing
                                        ? _continue
                                        : null,
                                  ),
                                  SizedBox(height: tokens.space2),
                                  LocationFlowAction(
                                    key: const ValueKey<String>(
                                      'method-selection-cancel',
                                    ),
                                    label: l10n.methodSelectionCancel,
                                    semanticsLabel: l10n.methodSelectionCancel,
                                    icon: Icons.close,
                                    onPressed: _preparing
                                        ? null
                                        : () =>
                                            Navigator.of(context).maybePop(),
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
        },
      );
}

class _AppliedMethodSummary extends StatelessWidget {
  const _AppliedMethodSummary({
    required this.location,
    required this.effectiveMethod,
    required this.mode,
  });

  final String location;
  final String effectiveMethod;
  final String mode;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    return Semantics(
      container: true,
      label: l10n.methodSelectionCurrent,
      value: '$location, $effectiveMethod, $mode',
      child: ExcludeSemantics(
        child: DecoratedBox(
          key: const ValueKey<String>('method-applied-summary'),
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
                Text(l10n.methodSelectionAppliedLocation,
                    style: salatTextStyle(context, tokens.labelSmall)
                        .copyWith(color: palette.textSecondary)),
                SizedBox(height: tokens.space1),
                Text(location,
                    style: salatTextStyle(context, tokens.pageTitle)),
                SizedBox(height: tokens.space3),
                _MethodSummaryLine(
                  label: l10n.methodSelectionCurrent,
                  value: effectiveMethod,
                ),
                SizedBox(height: tokens.space2),
                _MethodSummaryLine(
                  label: l10n.methodSelectionMode,
                  value: mode,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MethodSummaryLine extends StatelessWidget {
  const _MethodSummaryLine({required this.label, required this.value});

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
          child: Text(
            label,
            style: salatTextStyle(context, tokens.labelSmall)
                .copyWith(color: palette.textSecondary),
          ),
        ),
        SizedBox(width: tokens.space3),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: salatTextStyle(context, tokens.bodySmall),
          ),
        ),
      ],
    );
  }
}

class _MethodOptionTile extends StatelessWidget {
  const _MethodOptionTile({
    required this.title,
    this.helper,
    required this.selected,
    required this.enabled,
    required this.onTap,
    super.key,
  });

  final String title;
  final String? helper;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: selected,
      label: title,
      value: helper ?? '',
      onTap: enabled ? onTap : null,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(tokens.radiusControl),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.surface,
                border: Border.all(
                  color: selected ? palette.accentText : palette.line,
                  width: selected ? 1.5 : 1,
                ),
                borderRadius: BorderRadius.circular(tokens.radiusControl),
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.all(tokens.space3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: selected ? palette.accentText : palette.textMuted,
                      size: tokens.iconRegular,
                    ),
                    SizedBox(width: tokens.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style:
                                  salatTextStyle(context, tokens.actionLabel)),
                          if (helper case final helper?) ...[
                            SizedBox(height: tokens.space1),
                            Text(
                              helper,
                              style: salatTextStyle(context, tokens.labelSmall)
                                  .copyWith(color: palette.textSecondary),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
