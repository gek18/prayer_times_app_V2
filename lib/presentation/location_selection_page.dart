import 'package:flutter/material.dart';

import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/repositories/location_repository.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_background.dart';

class LocationSelectionPage extends StatefulWidget {
  const LocationSelectionPage({required this.viewModel, super.key});

  final PrayerViewModel viewModel;

  @override
  State<LocationSelectionPage> createState() => _LocationSelectionPageState();
}

class _LocationSelectionPageState extends State<LocationSelectionPage> {
  final _queryController = TextEditingController();
  final _queryFocusNode = FocusNode();

  List<LocationData> _candidates = const [];
  LocationData? _selectedCandidate;
  String? _operationError;
  bool _hasSearched = false;
  bool _resolvingCurrent = false;
  bool _isResolving = false;
  bool _isApplying = false;
  bool _wasApplied = false;
  bool _appliedWithNotificationWarning = false;
  int _searchGeneration = 0;

  bool get _isBusy => _isResolving || _isApplying;

  @override
  void dispose() {
    _queryController.dispose();
    _queryFocusNode.dispose();
    super.dispose();
  }

  void _queryChanged(String value) {
    _searchGeneration++;
    setState(() {
      _candidates = const [];
      _selectedCandidate = null;
      _resolvingCurrent = false;
      _hasSearched = false;
      _operationError = null;
      _wasApplied = false;
      _appliedWithNotificationWarning = false;
    });
  }

  Future<void> _findLocations() async {
    if (_isBusy) return;
    final query = _queryController.text.trim();
    final l10n = AppLocalizations.of(context);
    if (query.length < 2) {
      setState(() => _operationError = query.isEmpty
          ? l10n.locationQueryRequired
          : l10n.locationQueryTooShort);
      return;
    }

    final generation = ++_searchGeneration;
    setState(() {
      _isResolving = true;
      _operationError = null;
      _candidates = const [];
      _selectedCandidate = null;
      _resolvingCurrent = false;
      _hasSearched = false;
      _wasApplied = false;
      _appliedWithNotificationWarning = false;
    });
    _queryFocusNode.unfocus();

    try {
      final candidates =
          await widget.viewModel.resolveManualLocationCandidates(query);
      if (!mounted) return;
      if (generation != _searchGeneration) {
        setState(() => _isResolving = false);
        return;
      }
      setState(() {
        _isResolving = false;
        _hasSearched = true;
        _candidates = candidates;
      });
    } catch (_) {
      if (!mounted) return;
      if (generation != _searchGeneration) {
        setState(() => _isResolving = false);
        return;
      }
      setState(() {
        _isResolving = false;
        _hasSearched = true;
        _operationError = l10n.locationSearchFailure;
      });
    }
  }

  Future<void> _findCurrentLocation() async {
    if (_isBusy) return;
    setState(() {
      _isResolving = true;
      _operationError = null;
      _candidates = const [];
      _selectedCandidate = null;
      _resolvingCurrent = true;
      _hasSearched = false;
      _wasApplied = false;
      _appliedWithNotificationWarning = false;
    });
    _queryFocusNode.unfocus();

    try {
      final candidate =
          await widget.viewModel.resolveCurrentLocationCandidate();
      if (!mounted) return;
      setState(() {
        _isResolving = false;
        _candidates = [candidate];
        _selectedCandidate = candidate;
        _resolvingCurrent = false;
        _hasSearched = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isResolving = false;
        _resolvingCurrent = false;
        _operationError = AppLocalizations.of(context).locationCurrentFailure;
      });
    }
  }

  Future<void> _applySelectedCandidate() async {
    final candidate = _selectedCandidate;
    if (_isBusy || candidate == null || _wasApplied) return;
    setState(() {
      _isApplying = true;
      _operationError = null;
    });

    final result = await widget.viewModel.applyLocationCandidate(candidate);
    if (!mounted) return;
    switch (result) {
      case LocationApplicationResult.applied:
        setState(() {
          _isApplying = false;
          _wasApplied = true;
        });
        await WidgetsBinding.instance.endOfFrame;
        if (mounted) await Navigator.of(context).maybePop();
      case LocationApplicationResult.appliedWithNotificationWarning:
        setState(() {
          _isApplying = false;
          _wasApplied = true;
          _appliedWithNotificationWarning = true;
        });
      case LocationApplicationResult.rejected:
        setState(() {
          _isApplying = false;
          _operationError = AppLocalizations.of(context).locationApplyFailure;
        });
    }
  }

  void _selectCandidate(LocationData candidate) {
    if (_isBusy || _wasApplied) return;
    setState(() {
      _selectedCandidate = candidate;
      _operationError = null;
    });
  }

  void _cancel() {
    if (_isBusy) return;
    Navigator.of(context).maybePop();
  }

  String _candidateDescription(LocationData candidate) {
    final details = <String>[
      if (candidate.region?.trim().isNotEmpty == true) candidate.region!.trim(),
      if (candidate.countryCode?.trim().isNotEmpty == true)
        candidate.countryCode!.trim(),
      '${candidate.latitude.toStringAsFixed(4)}, '
          '${candidate.longitude.toStringAsFixed(4)}',
    ];
    return details.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final l10n = AppLocalizations.of(context);
    final palette = tokens.palette;
    final appliedCity = widget.viewModel.dayResult == null
        ? l10n.locationNotAvailable
        : widget.viewModel.city;
    final selectedCandidate = _selectedCandidate;

    return PopScope<void>(
      canPop: !_isBusy,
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
                            _PageHeader(
                              title: l10n.locationScreenTitle,
                              onBack: _isBusy ? null : _cancel,
                            ),
                            SizedBox(height: tokens.space4),
                            _AppliedLocationPanel(
                              city: appliedCity,
                              isLoading: widget.viewModel.isLoading &&
                                  widget.viewModel.dayResult == null,
                            ),
                            SizedBox(height: tokens.space3),
                            _LocationButton(
                              key: const ValueKey<String>(
                                'location-use-current',
                              ),
                              label: l10n.locationCurrentAction,
                              semanticsLabel:
                                  l10n.locationCurrentActionSemantics,
                              helper: l10n.locationCurrentActionHelp,
                              icon: Icons.my_location_outlined,
                              onPressed: _isBusy || _wasApplied
                                  ? null
                                  : _findCurrentLocation,
                            ),
                            SizedBox(height: tokens.space6),
                            Text(
                              l10n.locationSearchLabel,
                              style: salatTextStyle(
                                context,
                                tokens.sectionTitle,
                              ),
                            ),
                            SizedBox(height: tokens.space2),
                            _SearchField(
                              controller: _queryController,
                              focusNode: _queryFocusNode,
                              isBusy: _isApplying || _resolvingCurrent,
                              onChanged: _queryChanged,
                              onSubmitted: (_) => _findLocations(),
                            ),
                            SizedBox(height: tokens.space2),
                            Text(
                              l10n.locationSearchHelper,
                              style: salatTextStyle(
                                context,
                                tokens.labelSmall,
                              ),
                            ),
                            SizedBox(height: tokens.space2),
                            Text(
                              l10n.locationProviderCoverageNotice,
                              style: salatTextStyle(
                                context,
                                tokens.bodySmall,
                              ).copyWith(color: palette.textSecondary),
                            ),
                            SizedBox(height: tokens.space3),
                            _LocationButton(
                              key: const ValueKey<String>(
                                'location-find-candidates',
                              ),
                              label: l10n.locationFindCandidates,
                              semanticsLabel: l10n.locationFindCandidates,
                              icon: Icons.search,
                              emphasized: true,
                              onPressed: _isBusy || _wasApplied
                                  ? null
                                  : _findLocations,
                            ),
                            if (_isResolving) ...[
                              SizedBox(height: tokens.space3),
                              _ProgressPanel(
                                message: _resolvingCurrent
                                    ? l10n.locationCurrentApplying
                                    : l10n.locationSearchApplying,
                              ),
                            ],
                            if (_hasSearched &&
                                _candidates.isEmpty &&
                                _operationError == null) ...[
                              SizedBox(height: tokens.space3),
                              const _MessagePanel(
                                key: ValueKey<String>('location-empty-results'),
                                message: null,
                                messageKey: 'empty',
                              ),
                            ],
                            if (_candidates.isNotEmpty) ...[
                              SizedBox(height: tokens.space4),
                              Text(
                                l10n.locationResultsLabel,
                                style: salatTextStyle(
                                  context,
                                  tokens.sectionTitle,
                                ),
                              ),
                              SizedBox(height: tokens.space2),
                              for (final candidate in _candidates) ...[
                                _CandidateTile(
                                  candidate: candidate,
                                  description: _candidateDescription(candidate),
                                  selected:
                                      identical(candidate, selectedCandidate),
                                  enabled: !_isBusy && !_wasApplied,
                                  onTap: () => _selectCandidate(candidate),
                                ),
                                SizedBox(height: tokens.space2),
                              ],
                            ],
                            if (selectedCandidate != null) ...[
                              SizedBox(height: tokens.space2),
                              _SelectedCandidatePanel(
                                key: const ValueKey<String>(
                                  'location-selected-preview',
                                ),
                                heading: l10n.locationSelectedCandidate,
                                candidate: selectedCandidate,
                                description:
                                    _candidateDescription(selectedCandidate),
                              ),
                            ],
                            if (_operationError case final error?) ...[
                              SizedBox(height: tokens.space3),
                              _MessagePanel(
                                key: const ValueKey<String>(
                                  'location-operation-error',
                                ),
                                message: error,
                                isError: true,
                              ),
                            ],
                            if (_appliedWithNotificationWarning) ...[
                              SizedBox(height: tokens.space3),
                              _MessagePanel(
                                key: const ValueKey<String>(
                                  'location-notification-warning',
                                ),
                                message:
                                    l10n.locationAppliedNotificationWarning,
                              ),
                            ],
                            if (_isApplying) ...[
                              SizedBox(height: tokens.space3),
                              _ProgressPanel(
                                key: const ValueKey<String>(
                                  'location-operation-progress',
                                ),
                                message: l10n.locationApplying,
                              ),
                            ],
                            SizedBox(height: tokens.space5),
                            _LocationButton(
                              key: const ValueKey<String>(
                                'location-confirm-apply',
                              ),
                              label: l10n.locationConfirmApply,
                              semanticsLabel:
                                  l10n.locationConfirmApplySemantics,
                              icon: Icons.check,
                              emphasized: true,
                              onPressed: selectedCandidate == null ||
                                      _isBusy ||
                                      _wasApplied
                                  ? null
                                  : _applySelectedCandidate,
                            ),
                            SizedBox(height: tokens.space2),
                            _LocationButton(
                              key: const ValueKey<String>('location-cancel'),
                              label: l10n.locationCancel,
                              semanticsLabel: l10n.locationCancelSemantics,
                              icon: Icons.close,
                              onPressed: _isBusy ? null : _cancel,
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

class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.title, required this.onBack});

  final String title;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        _IconAction(
          key: const ValueKey<String>('location-back'),
          label: l10n.back,
          onPressed: onBack,
          icon: const BackButtonIcon(),
        ),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: salatTextStyle(context, tokens.pageTitle),
          ),
        ),
        SizedBox(width: tokens.minimumHitTarget),
      ],
    );
  }
}

class _AppliedLocationPanel extends StatelessWidget {
  const _AppliedLocationPanel({required this.city, required this.isLoading});

  final String city;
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
          key: const ValueKey<String>('location-applied-panel'),
          decoration: BoxDecoration(
            color: palette.surface,
            border: Border.all(color: palette.line),
            borderRadius: BorderRadius.circular(tokens.radiusHero),
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.space4),
            child: Row(
              children: [
                Icon(Icons.location_on_outlined,
                    color: palette.accentText, size: tokens.iconRegular),
                SizedBox(width: tokens.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.locationAppliedLabel,
                          style: salatTextStyle(context, tokens.labelSmall)),
                      SizedBox(height: tokens.space1),
                      Text(
                        isLoading ? l10n.selectedDayLoading : city,
                        key: const ValueKey<String>('location-applied-city'),
                        style: salatTextStyle(context, tokens.actionLabel),
                      ),
                      SizedBox(height: tokens.space1),
                      Text(l10n.locationAppliedHelp,
                          style: salatTextStyle(context, tokens.labelSmall)),
                    ],
                  ),
                ),
                Icon(Icons.check_circle_outline,
                    color: palette.timelinePast, size: tokens.iconRegular),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.isBusy,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isBusy;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    return DecoratedBox(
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
          enabled: !isBusy,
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
            labelStyle: salatTextStyle(context, tokens.labelSmall).copyWith(
              color: palette.textSecondary,
            ),
            floatingLabelStyle:
                salatTextStyle(context, tokens.labelSmall).copyWith(
              color: palette.accentText,
            ),
            hintStyle: salatTextStyle(context, tokens.bodySmall).copyWith(
              color: palette.textMuted,
            ),
            border: InputBorder.none,
            suffixIcon: controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: l10n.locationClearSearch,
                    onPressed: isBusy ? null : controller.clear,
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
      ),
    );
  }
}

class _LocationButton extends StatelessWidget {
  const _LocationButton({
    required this.label,
    required this.semanticsLabel,
    required this.icon,
    required this.onPressed,
    this.helper,
    this.emphasized = false,
    super.key,
  });

  final String label;
  final String semanticsLabel;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? helper;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final foreground = emphasized ? palette.accentContent : palette.text;
    final background = emphasized ? palette.accent : palette.surface;
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      label: semanticsLabel,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(tokens.radiusControl),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: background,
                border: Border.all(color: palette.line),
                borderRadius: BorderRadius.circular(tokens.radiusControl),
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.all(tokens.space3),
                child: Row(
                  children: [
                    Icon(icon, color: foreground, size: tokens.iconRegular),
                    SizedBox(width: tokens.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: salatTextStyle(context, tokens.actionLabel)
                                .copyWith(color: foreground),
                          ),
                          if (helper != null) ...[
                            SizedBox(height: tokens.space1),
                            Text(
                              helper!,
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

class _CandidateTile extends StatelessWidget {
  const _CandidateTile({
    required this.candidate,
    required this.description,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final LocationData candidate;
  final String description;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final label = '${candidate.city}, $description';
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      onTap: enabled ? onTap : null,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(tokens.radiusControl),
            child: DecoratedBox(
              key: ValueKey<String>(
                'location-candidate-${candidate.latitude}-${candidate.longitude}',
              ),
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
                          Text(candidate.city,
                              style:
                                  salatTextStyle(context, tokens.actionLabel)),
                          SizedBox(height: tokens.space1),
                          Text(description,
                              style: salatTextStyle(context, tokens.bodySmall)),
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

class _SelectedCandidatePanel extends StatelessWidget {
  const _SelectedCandidatePanel({
    required this.heading,
    required this.candidate,
    required this.description,
    super.key,
  });

  final String heading;
  final LocationData candidate;
  final String description;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return Semantics(
      container: true,
      label: heading,
      value: '${candidate.city}, $description',
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.surfaceRaised,
            border: Border.all(color: palette.accentText),
            borderRadius: BorderRadius.circular(tokens.radiusHero),
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(heading,
                    style: salatTextStyle(context, tokens.labelSmall)),
                SizedBox(height: tokens.space1),
                Text(candidate.city,
                    style: salatTextStyle(context, tokens.actionLabel)),
                SizedBox(height: tokens.space1),
                Text(description,
                    style: salatTextStyle(context, tokens.bodySmall)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MessagePanel extends StatelessWidget {
  const _MessagePanel({
    required this.message,
    this.isError = false,
    this.messageKey,
    super.key,
  });

  final String? message;
  final bool isError;
  final String? messageKey;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    final text =
        message ?? (messageKey == 'empty' ? l10n.locationNoCandidates : '');
    return Semantics(
      container: true,
      liveRegion: isError,
      label: isError ? l10n.locationErrorSemantics(text) : text,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.surface,
            border:
                Border.all(color: isError ? palette.accentText : palette.line),
            borderRadius: BorderRadius.circular(tokens.radiusControl),
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.space3),
            child: Text(
              text,
              style: salatTextStyle(context, tokens.bodySmall).copyWith(
                color: isError ? palette.accentText : palette.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressPanel extends StatelessWidget {
  const _ProgressPanel({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return Semantics(
      container: true,
      liveRegion: true,
      label: message,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(tokens.radiusControl),
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.space3),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: tokens.iconRegular,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: palette.accentText,
                  ),
                ),
                SizedBox(width: tokens.space3),
                Expanded(
                  child: Text(message,
                      style: salatTextStyle(context, tokens.bodySmall)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    super.key,
    required this.label,
    required this.onPressed,
    required this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      label: label,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: SizedBox(
          width: tokens.minimumHitTarget,
          height: tokens.minimumHitTarget,
          child: IconButton(
            tooltip: label,
            onPressed: onPressed,
            icon: icon,
            color: palette.text,
          ),
        ),
      ),
    );
  }
}
