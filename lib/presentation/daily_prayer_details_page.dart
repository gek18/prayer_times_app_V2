import 'package:flutter/material.dart';

import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/data/services/prayer_calculation.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/calculation_method_labels.dart';
import 'package:prayer_times_app/presentation/calculation_method_selection_page.dart';
import 'package:prayer_times_app/presentation/viewmodels/prayer_viewmodel.dart';
import 'package:prayer_times_app/presentation/widgets/salat_pressable.dart';
import 'package:prayer_times_app/presentation/widgets/solar_home_background.dart';
import 'package:prayer_times_app/presentation/widgets/solar_prayer_hero.dart';
import 'package:prayer_times_app/presentation/widgets/solar_prayer_timeline.dart';

class DailyPrayerDetailsPage extends StatefulWidget {
  const DailyPrayerDetailsPage({
    required this.viewModel,
    required this.initialDay,
    super.key,
  });

  final PrayerViewModel viewModel;
  final PrayerDayResult initialDay;

  @override
  State<DailyPrayerDetailsPage> createState() => _DailyPrayerDetailsPageState();
}

class _DailyPrayerDetailsPageState extends State<DailyPrayerDetailsPage> {
  late DateTime _selectedDate;
  late PrayerDayResult? _selectedDay;
  PrayerDayResult? _observedLiveDay;
  bool _calculationFailed = false;

  @override
  void initState() {
    super.initState();
    _selectedDate = _civilDate(widget.initialDay.date);
    _selectedDay = widget.initialDay;
    _observedLiveDay = widget.viewModel.dayResult;
    widget.viewModel.addListener(_handleViewModelChanged);
  }

  @override
  void didUpdateWidget(covariant DailyPrayerDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel == widget.viewModel) return;
    oldWidget.viewModel.removeListener(_handleViewModelChanged);
    _observedLiveDay = widget.viewModel.dayResult;
    widget.viewModel.addListener(_handleViewModelChanged);
    _recalculateSelection();
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_handleViewModelChanged);
    super.dispose();
  }

  void _handleViewModelChanged() {
    final liveDay = widget.viewModel.dayResult;
    if (identical(liveDay, _observedLiveDay)) return;
    _observedLiveDay = liveDay;
    _recalculateSelection();
  }

  void _recalculateSelection() {
    PrayerDayResult? selected;
    var failed = false;
    try {
      selected = widget.viewModel.dayResultForDate(_selectedDate);
      failed = selected == null;
    } on PrayerCalculationFailure {
      failed = true;
    } on RangeError {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _selectedDay = selected;
      _calculationFailed = failed;
    });
  }

  void _moveDay(int offset) {
    final date = DateTime.utc(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day + offset,
    );
    _selectDate(date);
  }

  void _selectDate(DateTime date) {
    final civilDate = _civilDate(date);
    PrayerDayResult? selected;
    var failed = false;
    try {
      selected = widget.viewModel.dayResultForDate(civilDate);
      failed = selected == null;
    } on PrayerCalculationFailure {
      failed = true;
    } on RangeError {
      failed = true;
    }
    setState(() {
      _selectedDate = civilDate;
      _selectedDay = selected;
      _calculationFailed = failed;
    });
  }

  void _returnToToday() {
    final current = widget.viewModel.dayResult;
    if (current == null) return;
    setState(() {
      _selectedDate = _civilDate(current.date);
      _selectedDay = current;
      _calculationFailed = false;
    });
  }

  Future<void> _openCalculationMethodSelection() async {
    final result =
        await Navigator.of(context).push<CalculationMethodFlowResult>(
      MaterialPageRoute<CalculationMethodFlowResult>(
        builder: (_) =>
            CalculationMethodSelectionPage(viewModel: widget.viewModel),
      ),
    );
    if (!mounted || result == null) return;
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.notificationWarning
            ? l10n.methodReviewNotificationWarning
            : l10n.methodSelectionApplied),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: widget.viewModel,
        builder: (context, _) {
          final tokens = context.salatTokens;
          final l10n = AppLocalizations.of(context);
          final liveDay = widget.viewModel.dayResult;
          final selectedDay = _selectedDay;
          final isCurrentDay =
              liveDay != null && _sameCivilDate(_selectedDate, liveDay.date);
          final nextEvent = widget.viewModel.nextPrayer;
          final heroEvent = isCurrentDay &&
                  nextEvent != null &&
                  widget.viewModel.isNextEventOnDisplayedDate(nextEvent)
              ? nextEvent
              : null;
          final gregorianDate =
              MaterialLocalizations.of(context).formatFullDate(
            DateTime(
              _selectedDate.year,
              _selectedDate.month,
              _selectedDate.day,
            ),
          );
          final hijriDate = widget.viewModel.hijriDateForDate(_selectedDate);
          final dateLabel = l10n.selectedDateLabel(gregorianDate, hijriDate);
          final entries = selectedDay == null
              ? const <SolarPrayerEntry>[]
              : _entriesForDay(
                  selectedDay,
                  liveDay: liveDay,
                  isCurrentDay: isCurrentDay,
                  viewModel: widget.viewModel,
                  l10n: l10n,
                );

          return Theme(
            data: Theme.of(context).copyWith(
              splashFactory: NoSplash.splashFactory,
            ),
            child: Scaffold(
              backgroundColor: tokens.palette.background,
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
                              constraints: BoxConstraints(
                                maxWidth: tokens.contentMaxWidth,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _DailyPageHeader(
                                    title: l10n.dailyDetailsTitle,
                                    onBack: () => Navigator.of(context).pop(),
                                  ),
                                  SizedBox(height: tokens.space3),
                                  _DailyDateSelector(
                                    dateLabel: dateLabel,
                                    semanticsLabel: l10n.selectedDateSemantics(
                                      gregorianDate,
                                      hijriDate,
                                    ),
                                    showToday: !isCurrentDay,
                                    canNavigate: liveDay != null,
                                    onPrevious: () => _moveDay(-1),
                                    onNext: () => _moveDay(1),
                                    onToday: _returnToToday,
                                  ),
                                  SizedBox(height: tokens.space4),
                                  if (heroEvent != null)
                                    SolarPrayerHero(
                                      eventName:
                                          widget.viewModel.nextPrayerName,
                                      eventTime: widget.viewModel.formatTime(
                                        widget.viewModel.nextPrayerTime,
                                      ),
                                      countdown:
                                          widget.viewModel.formatDuration(
                                        widget.viewModel.timeUntilNextPrayer,
                                      ),
                                      isSunrise:
                                          heroEvent == PrayerEvent.sunrise,
                                      threadProgress: (PrayerEvent.values
                                                  .indexOf(heroEvent) +
                                              1) /
                                          PrayerEvent.values.length,
                                    )
                                  else
                                    _DailyStatusCard(
                                      message: liveDay == null
                                          ? _unavailableMessage(
                                              context,
                                              isLoading:
                                                  widget.viewModel.isLoading,
                                            )
                                          : isCurrentDay
                                              ? l10n.noRemainingEventsToday
                                              : l10n
                                                  .noLiveCountdownForSelectedDay,
                                      icon: liveDay == null
                                          ? Icons.info_outline
                                          : Icons.wb_twilight_outlined,
                                    ),
                                  if (selectedDay != null) ...[
                                    SizedBox(height: tokens.space5),
                                    SolarPrayerTimeline(
                                      entries: entries,
                                      title: l10n.prayerScheduleHeading,
                                    ),
                                    SizedBox(height: tokens.space4),
                                    _DailyMethodCard(
                                      methodName: calculationMethodLabel(
                                        l10n,
                                        selectedDay.profile.method,
                                      ),
                                      mode:
                                          selectedDay.profile.isAutomaticMethod
                                              ? l10n.locationModeAutomatic
                                              : l10n.locationModeManual,
                                      onTap: _openCalculationMethodSelection,
                                    ),
                                    SizedBox(height: tokens.space3),
                                    _NotificationAvailabilityNote(
                                      message: l10n.notificationSettingsNote,
                                    ),
                                  ] else if (_calculationFailed) ...[
                                    SizedBox(height: tokens.space5),
                                    _DailyStatusCard(
                                      message: l10n.selectedDayUnavailable,
                                      icon: Icons.info_outline,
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
        },
      );
}

List<SolarPrayerEntry> _entriesForDay(
  PrayerDayResult day, {
  required PrayerDayResult? liveDay,
  required bool isCurrentDay,
  required PrayerViewModel viewModel,
  required AppLocalizations l10n,
}) =>
    [
      for (final event in PrayerEvent.values)
        _entryForEvent(
          event,
          day: day,
          liveDay: liveDay,
          isCurrentDay: isCurrentDay,
          viewModel: viewModel,
          l10n: l10n,
        ),
    ];

SolarPrayerEntry _entryForEvent(
  PrayerEvent event, {
  required PrayerDayResult day,
  required PrayerDayResult? liveDay,
  required bool isCurrentDay,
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
    _ when isCurrentDay && viewModel.isNextEventOnDisplayedDate(event) =>
      SolarPrayerStatus.upcoming,
    _ when isCurrentDay && viewModel.isEventPastOnDisplayedDate(event) =>
      SolarPrayerStatus.past,
    _ when isCurrentDay => SolarPrayerStatus.future,
    _ when liveDay != null && day.date.isBefore(liveDay.date) =>
      SolarPrayerStatus.past,
    _ => SolarPrayerStatus.future,
  };
  final statusLabel = switch (status) {
    SolarPrayerStatus.past => l10n.prayerStatePast,
    SolarPrayerStatus.upcoming => l10n.prayerStateUpcoming,
    SolarPrayerStatus.future => l10n.prayerStateFuture,
    SolarPrayerStatus.unavailable => l10n.prayerStateUnavailable,
  };
  final time = instant == null
      ? l10n.prayerTimeUnavailable
      : viewModel.formatTime(instant);
  final isSunrise = event == PrayerEvent.sunrise;
  final isEstimated = day.isEstimated(event);
  final accessibilityLabel = switch ((isSunrise, isEstimated)) {
    (true, _) => l10n.sunriseEntrySemantics(name, time, statusLabel),
    (false, true) => l10n.estimatedEntrySemantics(name, time, statusLabel),
    (false, false) => l10n.prayerEntrySemantics(name, time, statusLabel),
  };

  return SolarPrayerEntry(
    name: name,
    time: time,
    status: status,
    accessibilityLabel: accessibilityLabel,
    isSunrise: isSunrise,
    isEstimated: isEstimated,
  );
}

DateTime _civilDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

bool _sameCivilDate(DateTime first, DateTime second) =>
    first.year == second.year &&
    first.month == second.month &&
    first.day == second.day;

String _unavailableMessage(BuildContext context, {required bool isLoading}) {
  final l10n = AppLocalizations.of(context);
  return isLoading ? l10n.selectedDayLoading : l10n.selectedDayUnavailable;
}

class _DailyPageHeader extends StatelessWidget {
  const _DailyPageHeader({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        SalatPressable(
          key: const ValueKey<String>('daily-details-back'),
          label: l10n.back,
          sortOrder: 0,
          onPressed: onBack,
          child: SizedBox(
            width: tokens.minimumHitTarget,
            height: tokens.minimumHitTarget,
            child: const Center(child: BackButtonIcon()),
          ),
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

class _DailyDateSelector extends StatelessWidget {
  const _DailyDateSelector({
    required this.dateLabel,
    required this.semanticsLabel,
    required this.showToday,
    required this.canNavigate,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final String dateLabel;
  final String semanticsLabel;
  final bool showToday;
  final bool canNavigate;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final l10n = AppLocalizations.of(context);
    final direction = Directionality.of(context);
    final previousIcon = direction == TextDirection.rtl
        ? Icons.chevron_right
        : Icons.chevron_left;
    final nextIcon = direction == TextDirection.rtl
        ? Icons.chevron_left
        : Icons.chevron_right;

    return Column(
      children: [
        Row(
          children: [
            _DailyDateButton(
              keyName: 'daily-previous-day',
              label: l10n.previousDay,
              sortOrder: 1,
              icon: previousIcon,
              onPressed: canNavigate ? onPrevious : null,
            ),
            Expanded(
              child: Semantics(
                container: true,
                liveRegion: true,
                label: semanticsLabel,
                child: ExcludeSemantics(
                  child: Text(
                    dateLabel,
                    textAlign: TextAlign.center,
                    style: salatTextStyle(context, tokens.bodySmall),
                  ),
                ),
              ),
            ),
            _DailyDateButton(
              keyName: 'daily-next-day',
              label: l10n.nextDay,
              sortOrder: 2,
              icon: nextIcon,
              onPressed: canNavigate ? onNext : null,
            ),
          ],
        ),
        if (showToday) ...[
          SizedBox(height: tokens.space1),
          SalatPressable(
            key: const ValueKey<String>('daily-return-to-today'),
            label: l10n.today,
            sortOrder: 3,
            onPressed: canNavigate ? onToday : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: tokens.minimumHitTarget),
              child: Center(
                child: Padding(
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: tokens.space3,
                    vertical: tokens.space2,
                  ),
                  child: Text(
                    l10n.today,
                    style: salatTextStyle(context, tokens.labelSmall).copyWith(
                      color: tokens.palette.accentText,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _DailyDateButton extends StatelessWidget {
  const _DailyDateButton({
    required this.keyName,
    required this.label,
    required this.sortOrder,
    required this.icon,
    required this.onPressed,
  });

  final String keyName;
  final String label;
  final double sortOrder;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return SalatPressable(
      key: ValueKey<String>(keyName),
      label: label,
      sortOrder: sortOrder,
      onPressed: onPressed,
      borderRadius: BorderRadius.circular(tokens.radiusControl),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: palette.line),
          borderRadius: BorderRadius.circular(tokens.radiusControl),
          color: palette.surface,
        ),
        child: SizedBox(
          width: tokens.minimumHitTarget,
          height: tokens.minimumHitTarget,
          child: Center(
            child: ExcludeSemantics(
              child: Icon(
                icon,
                color: onPressed == null
                    ? palette.textMuted
                    : palette.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DailyStatusCard extends StatelessWidget {
  const _DailyStatusCard({required this.message, required this.icon});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surfaceRaised,
        border: Border.all(color: palette.line),
        borderRadius: BorderRadius.circular(tokens.radiusHero),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.all(tokens.space4),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Icon(icon, color: palette.textSecondary),
            ),
            SizedBox(width: tokens.space3),
            Expanded(
              child: Text(
                message,
                style: salatTextStyle(context, tokens.bodySmall),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyMethodCard extends StatelessWidget {
  const _DailyMethodCard({
    required this.methodName,
    required this.mode,
    required this.onTap,
  });

  final String methodName;
  final String mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    return Semantics(
      button: true,
      label: '${l10n.calculationMethod}: $methodName, $mode',
      onTap: onTap,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey<String>('daily-method-entry'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(tokens.radiusControl),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.surface,
                border: Border.all(color: palette.line),
                borderRadius: BorderRadius.circular(tokens.radiusControl),
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.all(tokens.space4),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: Icon(Icons.calculate_outlined,
                          color: palette.textSecondary),
                    ),
                    SizedBox(width: tokens.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.calculationMethod,
                            style: salatTextStyle(context, tokens.labelSmall)
                                .copyWith(color: palette.textSecondary),
                          ),
                          Text(
                            methodName,
                            style: salatTextStyle(context, tokens.body),
                          ),
                          Text(
                            mode,
                            style: salatTextStyle(context, tokens.labelSmall)
                                .copyWith(color: palette.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right,
                        color: palette.textSecondary, size: tokens.iconSmall),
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

class _NotificationAvailabilityNote extends StatelessWidget {
  const _NotificationAvailabilityNote({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return Semantics(
      container: true,
      label: message,
      child: ExcludeSemantics(
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(horizontal: tokens.space2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.notifications_none_outlined,
                size: tokens.iconSmall,
                color: palette.textMuted,
              ),
              SizedBox(width: tokens.space2),
              Expanded(
                child: Text(
                  message,
                  style: salatTextStyle(context, tokens.labelSmall).copyWith(
                    color: palette.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
