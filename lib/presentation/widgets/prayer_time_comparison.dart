import 'package:flutter/material.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/models/prayer_time_comparison.dart';

class PrayerTimeComparison extends StatelessWidget {
  const PrayerTimeComparison({required this.data, super.key});

  final PrayerTimeComparisonDisplayData data;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final largeText = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
        final compact = constraints.maxWidth < 340 || largeText;
        final wide = constraints.maxWidth >= 340 && !largeText;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.locationComparisonDate(data.dateLabel),
                style: salatTextStyle(context, tokens.labelSmall)
                    .copyWith(color: palette.textSecondary)),
            if (data.timezoneNote case final note?) ...[
              SizedBox(height: tokens.space2),
              Text(note,
                  style: salatTextStyle(context, tokens.labelSmall)
                      .copyWith(color: palette.textSecondary)),
            ],
            SizedBox(height: tokens.space3),
            if (wide) _ComparisonHeader(),
            for (final row in data.rows) ...[
              _ComparisonRow(row: row, compact: compact, wide: wide),
              SizedBox(height: tokens.space2),
            ],
          ],
        );
      },
    );
  }
}

class _ComparisonHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final l10n = AppLocalizations.of(context);
    final style = salatTextStyle(context, tokens.labelSmall);
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: tokens.space2),
      child: Row(
        children: [
          Expanded(
              flex: 4, child: Text(l10n.prayerScheduleHeading, style: style)),
          Expanded(
              flex: 3, child: Text(l10n.locationCompareCurrent, style: style)),
          Expanded(
              flex: 3, child: Text(l10n.locationCompareProposed, style: style)),
          Expanded(
              flex: 4,
              child: Text(l10n.locationCompareDifference, style: style)),
        ],
      ),
    );
  }
}

class _ComparisonRow extends StatelessWidget {
  const _ComparisonRow({
    required this.row,
    required this.compact,
    required this.wide,
  });

  final PrayerTimeComparisonDisplayRow row;
  final bool compact;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    final event = Wrap(
      spacing: tokens.space2,
      runSpacing: tokens.space1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(row.eventLabel,
            style: salatTextStyle(context, tokens.actionLabel)),
        if (row.isSunrise)
          Text(l10n.sunriseNotPrayer,
              style: salatTextStyle(context, tokens.labelSmall)
                  .copyWith(color: palette.textSecondary)),
      ],
    );
    return Semantics(
      container: true,
      label: row.semanticsLabel,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.surface,
            border: Border.all(color: palette.line),
            borderRadius: BorderRadius.circular(tokens.radiusControl),
          ),
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.space3),
            child: compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      event,
                      SizedBox(height: tokens.space2),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _ValueCell(
                              label: l10n.locationCompareCurrent,
                              value: row.currentTime,
                            ),
                          ),
                          SizedBox(width: tokens.space2),
                          Expanded(
                            child: _ValueCell(
                              label: l10n.locationCompareProposed,
                              value: row.proposedTime,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.space2),
                      _ValueCell(
                        label: l10n.locationCompareDifference,
                        value: row.difference,
                        strong: true,
                      ),
                    ],
                  )
                : wide
                    ? Row(
                        children: [
                          Expanded(flex: 4, child: event),
                          Expanded(
                            flex: 3,
                            child: Text(row.currentTime,
                                style:
                                    salatTextStyle(context, tokens.bodySmall)),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(row.proposedTime,
                                style:
                                    salatTextStyle(context, tokens.bodySmall)),
                          ),
                          Expanded(
                            flex: 4,
                            child: Text(row.difference,
                                style: salatTextStyle(context, tokens.bodySmall)
                                    .copyWith(color: palette.accentText)),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: event),
                              SizedBox(width: tokens.space2),
                              Flexible(
                                child: Text(
                                  row.difference,
                                  textAlign: TextAlign.end,
                                  style: salatTextStyle(
                                    context,
                                    tokens.bodySmall,
                                  ).copyWith(color: palette.accentText),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: tokens.space2),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _ValueCell(
                                  label: l10n.locationCompareCurrent,
                                  value: row.currentTime,
                                ),
                              ),
                              SizedBox(width: tokens.space2),
                              Expanded(
                                child: _ValueCell(
                                  label: l10n.locationCompareProposed,
                                  value: row.proposedTime,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
          ),
        ),
      ),
    );
  }
}

class _ValueCell extends StatelessWidget {
  const _ValueCell({
    required this.label,
    required this.value,
    this.strong = false,
  });

  final String label;
  final String value;
  final bool strong;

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
        Text(
          value,
          style: salatTextStyle(
            context,
            strong ? tokens.actionLabel : tokens.bodySmall,
          ).copyWith(color: strong ? palette.accentText : palette.text),
        ),
      ],
    );
  }
}
