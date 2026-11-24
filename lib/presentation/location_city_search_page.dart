import 'package:flutter/material.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/location_impact_review_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/location_flow_widgets.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_background.dart';

class LocationCitySearchPage extends StatefulWidget {
  const LocationCitySearchPage({required this.viewModel, super.key});

  final PrayerViewModel viewModel;

  @override
  State<LocationCitySearchPage> createState() => _LocationCitySearchPageState();
}

class _LocationCitySearchPageState extends State<LocationCitySearchPage> {
  final _queryController = TextEditingController();
  final _queryFocusNode = FocusNode();
  List<LocationData> _candidates = const [];
  LocationData? _selected;
  String? _error;
  bool _hasSearched = false;
  bool _searching = false;
  bool _preparing = false;
  int _generation = 0;

  bool get _busy => _searching || _preparing;

  @override
  void dispose() {
    _queryController.dispose();
    _queryFocusNode.dispose();
    super.dispose();
  }

  void _queryChanged(String _) {
    _generation++;
    setState(() {
      _candidates = const [];
      _selected = null;
      _hasSearched = false;
      _error = null;
    });
  }

  Future<void> _search([String? submitted]) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final query = (submitted ?? _queryController.text).trim();
    if (query.length < 2) {
      setState(() => _error = query.isEmpty
          ? l10n.locationQueryRequired
          : l10n.locationQueryTooShort);
      return;
    }
    final generation = ++_generation;
    setState(() {
      _searching = true;
      _error = null;
      _candidates = const [];
      _selected = null;
      _hasSearched = false;
    });
    _queryFocusNode.unfocus();
    try {
      final results =
          await widget.viewModel.resolveManualLocationCandidates(query);
      if (!mounted || generation != _generation) return;
      setState(() {
        _candidates = results;
        _hasSearched = true;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _hasSearched = true;
        _error = l10n.locationSearchFailure;
      });
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _searching = false);
      }
    }
  }

  Future<void> _continueToReview() async {
    final candidate = _selected;
    if (_busy || candidate == null) return;
    setState(() {
      _preparing = true;
      _error = null;
    });
    try {
      final preview = await widget.viewModel.prepareLocationImpact(candidate);
      if (!mounted) return;
      final applied = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => LocationImpactReviewPage(
            viewModel: widget.viewModel,
            preview: preview,
          ),
        ),
      );
      if (applied == true && mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = AppLocalizations.of(context).locationPreparationFailure);
      }
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  String _description(LocationData candidate) {
    final region = candidate.region?.trim();
    final country = candidate.countryCode?.trim();
    final parts = <String>[
      if (region?.isNotEmpty == true) region!,
      if (country?.isNotEmpty == true) country!,
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    return PopScope<void>(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: palette.background,
        resizeToAvoidBottomInset: true,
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
                              title: l10n.locationChooseCityTitle,
                              onBack: _busy
                                  ? null
                                  : () => Navigator.of(context).maybePop(),
                            ),
                            SizedBox(height: tokens.space4),
                            _CitySearchField(
                              controller: _queryController,
                              focusNode: _queryFocusNode,
                              enabled: !_busy,
                              onChanged: _queryChanged,
                              onSubmitted: _search,
                            ),
                            SizedBox(height: tokens.space2),
                            LocationFlowAction(
                              key: const ValueKey<String>(
                                'location-find-candidates',
                              ),
                              label: l10n.locationFindCandidates,
                              semanticsLabel: l10n.locationFindCandidates,
                              icon: Icons.search,
                              emphasized: true,
                              onPressed: _busy ? null : _search,
                            ),
                            if (_searching || _preparing) ...[
                              SizedBox(height: tokens.space3),
                              LocationFlowProgress(
                                message: _preparing
                                    ? l10n.locationPreparingReview
                                    : l10n.locationSearchApplying,
                              ),
                            ],
                            if (_error case final error?) ...[
                              SizedBox(height: tokens.space3),
                              LocationFlowMessage(
                                key: const ValueKey<String>(
                                  'location-operation-error',
                                ),
                                message: error,
                                isError: true,
                              ),
                            ],
                            if (_hasSearched &&
                                _candidates.isEmpty &&
                                _error == null) ...[
                              SizedBox(height: tokens.space3),
                              LocationFlowMessage(
                                key: const ValueKey<String>(
                                  'location-empty-results',
                                ),
                                message: l10n.locationNoCandidates,
                              ),
                            ],
                            if (_candidates.isNotEmpty) ...[
                              SizedBox(height: tokens.space5),
                              Text(l10n.locationResultsLabel,
                                  style: salatTextStyle(
                                    context,
                                    tokens.sectionTitle,
                                  )),
                              SizedBox(height: tokens.space2),
                              for (final candidate in _candidates) ...[
                                _CandidateOption(
                                  key: ValueKey<String>(
                                    'location-candidate-${candidate.latitude}-${candidate.longitude}',
                                  ),
                                  candidate: candidate,
                                  description: _description(candidate),
                                  selected: identical(candidate, _selected),
                                  enabled: !_busy,
                                  onSelected: () => setState(() {
                                    _selected = candidate;
                                    _error = null;
                                  }),
                                ),
                                SizedBox(height: tokens.space2),
                              ],
                            ],
                            SizedBox(height: tokens.space4),
                            LocationFlowAction(
                              key: const ValueKey<String>(
                                'location-continue-review',
                              ),
                              label: l10n.locationContinue,
                              semanticsLabel: l10n.locationContinue,
                              icon: Icons.arrow_forward,
                              emphasized: true,
                              onPressed: _selected == null || _busy
                                  ? null
                                  : _continueToReview,
                            ),
                            SizedBox(height: tokens.space2),
                            LocationFlowAction(
                              key: const ValueKey<String>('location-cancel'),
                              label: l10n.locationCancel,
                              semanticsLabel: l10n.locationCancelSemantics,
                              icon: Icons.close,
                              onPressed: _busy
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

class _CitySearchField extends StatelessWidget {
  const _CitySearchField({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    return Semantics(
      container: true,
      label: l10n.locationSearchFieldSemantics,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.surface,
          border: Border.all(color: palette.line),
          borderRadius: BorderRadius.circular(tokens.radiusControl),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(horizontal: tokens.space3),
          child: TextField(
            key: const ValueKey<String>('location-search-field'),
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            textInputAction: TextInputAction.search,
            keyboardType: TextInputType.streetAddress,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.addressCity],
            scrollPadding: EdgeInsets.only(bottom: tokens.space8),
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            maxLines: 1,
            style: salatTextStyle(context, tokens.body),
            decoration: InputDecoration(
              labelText: l10n.locationSearchLabel,
              hintText: l10n.locationSearchHint,
              labelStyle: salatTextStyle(context, tokens.labelSmall)
                  .copyWith(color: palette.textSecondary),
              floatingLabelStyle: salatTextStyle(context, tokens.labelSmall)
                  .copyWith(color: palette.accentText),
              hintStyle: salatTextStyle(context, tokens.bodySmall)
                  .copyWith(color: palette.textMuted),
              border: InputBorder.none,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: controller.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: l10n.locationClearSearch,
                      onPressed: enabled
                          ? () {
                              controller.clear();
                              onChanged('');
                            }
                          : null,
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CandidateOption extends StatelessWidget {
  const _CandidateOption({
    required this.candidate,
    required this.description,
    required this.selected,
    required this.enabled,
    required this.onSelected,
    super.key,
  });

  final LocationData candidate;
  final String description;
  final bool selected;
  final bool enabled;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      enabled: enabled,
      label: '${candidate.city}, $description',
      onTap: enabled ? onSelected : null,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onSelected : null,
            borderRadius: BorderRadius.circular(tokens.radiusControl),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: selected ? palette.surfaceRaised : palette.surface,
                border: Border.all(
                  color: selected ? palette.accentText : palette.line,
                ),
                borderRadius: BorderRadius.circular(tokens.radiusControl),
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.all(tokens.space3),
                child: Row(
                  children: [
                    Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: selected ? palette.accentText : palette.textMuted,
                    ),
                    SizedBox(width: tokens.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(candidate.city,
                              style:
                                  salatTextStyle(context, tokens.actionLabel)),
                          SizedBox(height: tokens.space1),
                          if (description.isNotEmpty)
                            Text(description,
                                style: salatTextStyle(context, tokens.bodySmall)
                                    .copyWith(color: palette.textSecondary)),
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
