import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/widgets/salat_pressable.dart';

enum SolarPrayerStatus { past, upcoming, future, unavailable }

@immutable
class SolarPrayerEntry {
  const SolarPrayerEntry({
    required this.name,
    required this.time,
    required this.status,
    required this.accessibilityLabel,
    this.isSunrise = false,
    this.isEstimated = false,
  });

  final String name;
  final String time;
  final SolarPrayerStatus status;
  final String accessibilityLabel;
  final bool isSunrise;
  final bool isEstimated;
}

class SolarPrayerTimeline extends StatelessWidget {
  const SolarPrayerTimeline({
    required this.entries,
    this.title,
    this.onOpenDetails,
    super.key,
  });

  final List<SolarPrayerEntry> entries;
  final String? title;
  final VoidCallback? onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final l10n = AppLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title ?? l10n.dailyPrayerTimes,
                style: salatTextStyle(context, tokens.sectionTitle),
              ),
            ),
            if (onOpenDetails != null)
              _DailyDetailsAction(onPressed: onOpenDetails!),
          ],
        ),
        SizedBox(height: tokens.space2),
        for (var index = 0; index < entries.length; index++)
          SolarPrayerTimelineRow(
            entry: entries[index],
            sortOrder: index.toDouble(),
            index: index,
            entryCount: entries.length,
            isFirst: index == 0,
            isLast: index == entries.length - 1,
            key: ValueKey<String>('prayer-entry-${entries[index].name}'),
          ),
      ],
    );
  }
}

class _DailyDetailsAction extends StatelessWidget {
  const _DailyDetailsAction({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);

    return SalatPressable(
      key: const ValueKey<String>('action-open-daily-details'),
      label: l10n.openDailyDetailsSemantics,
      sortOrder: -1,
      onPressed: onPressed,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: tokens.minimumHitTarget),
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(horizontal: tokens.space2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.openDailyDetails,
                style: salatTextStyle(context, tokens.labelSmall).copyWith(
                  color: palette.accentText,
                ),
              ),
              SizedBox(width: tokens.space1),
              ExcludeSemantics(
                child: Icon(
                  Icons.adaptive.arrow_forward,
                  size: tokens.iconSmall,
                  color: palette.accentText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SolarPrayerTimelineRow extends StatelessWidget {
  const SolarPrayerTimelineRow({
    required this.entry,
    required this.sortOrder,
    required this.index,
    required this.entryCount,
    required this.isFirst,
    required this.isLast,
    super.key,
  });

  final SolarPrayerEntry entry;
  final double sortOrder;
  final int index;
  final int entryCount;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final separatorHeight = isLast ? 0.0 : tokens.timelineTrackWidth / 2;

    return SizedBox(
      width: double.infinity,
      child: Semantics(
        container: true,
        label: entry.accessibilityLabel,
        sortKey: OrdinalSortKey(sortOrder),
        excludeSemantics: true,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                key: ValueKey<String>(
                  'solar-thread-segment-${entry.name}-${entry.status.name}',
                ),
                painter: _SolarTimelineSegmentPainter(
                  index: index,
                  entryCount: entryCount,
                  isFirst: isFirst,
                  isLast: isLast,
                  verticalInset: tokens.space3,
                  trailingGap: separatorHeight,
                  strokeWidth: tokens.timelineTrackWidth,
                  markerExtent: tokens.timelineMarkerExtent,
                  textDirection: Directionality.of(context),
                  dawn: palette.dawn,
                  dusk: palette.dusk,
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: EdgeInsetsDirectional.symmetric(
                    vertical: tokens.space3,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: tokens.timelineMarkerExtent,
                        height: tokens.timelineMarkerExtent,
                        child: DecoratedBox(
                          key: ValueKey<String>(
                            'prayer-marker-${entry.name}-${entry.status.name}',
                          ),
                          decoration: BoxDecoration(
                            color: palette.background,
                            shape: BoxShape.circle,
                          ),
                          child: Center(child: _PrayerMarker(entry: entry)),
                        ),
                      ),
                      SizedBox(width: tokens.space3),
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(
                              child: _PrayerDescription(entry: entry),
                            ),
                            SizedBox(width: tokens.space2),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                entry.time,
                                key: ValueKey<String>(
                                  'prayer-time-${entry.name}',
                                ),
                                textAlign: TextAlign.end,
                                style: salatTextStyle(
                                  context,
                                  tokens.prayerTime,
                                ).copyWith(
                                    color: _timeColor(context, entry.status)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isLast)
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: tokens.timelineMarkerExtent + tokens.space3,
                    ),
                    child: ColoredBox(
                      color: palette.line,
                      child: SizedBox(
                        height: separatorHeight,
                        width: double.infinity,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _timeColor(BuildContext context, SolarPrayerStatus status) {
    final palette = context.salatTokens.palette;
    return switch (status) {
      SolarPrayerStatus.past => palette.timelinePast,
      SolarPrayerStatus.upcoming => palette.accentText,
      SolarPrayerStatus.future => palette.text,
      SolarPrayerStatus.unavailable => palette.textMuted,
    };
  }
}

class _SolarTimelineSegmentPainter extends CustomPainter {
  const _SolarTimelineSegmentPainter({
    required this.index,
    required this.entryCount,
    required this.isFirst,
    required this.isLast,
    required this.verticalInset,
    required this.trailingGap,
    required this.strokeWidth,
    required this.markerExtent,
    required this.textDirection,
    required this.dawn,
    required this.dusk,
  });

  final int index;
  final int entryCount;
  final bool isFirst;
  final bool isLast;
  final double verticalInset;
  final double trailingGap;
  final double strokeWidth;
  final double markerExtent;
  final TextDirection textDirection;
  final Color dawn;
  final Color dusk;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || entryCount < 2) return;

    final markerCenterInset = markerExtent / 2;
    final centerX = textDirection == TextDirection.rtl
        ? size.width - markerCenterInset
        : markerCenterInset;
    final curveOffset = strokeWidth * 2;
    final alternatingOffset = index.isEven ? curveOffset : -curveOffset;
    final startX = centerX + alternatingOffset;
    final endX = centerX - alternatingOffset;
    final rowHeight = (size.height - (verticalInset * 2) - trailingGap)
        .clamp(0.0, size.height)
        .toDouble();
    final nodeY = verticalInset + rowHeight / 2;
    final path = Path();

    if (isFirst) {
      path.moveTo(centerX, nodeY);
    } else {
      path.moveTo(startX, 0);
      path.cubicTo(
        startX,
        nodeY * 0.45,
        centerX,
        nodeY * 0.7,
        centerX,
        nodeY,
      );
    }

    if (!isLast) {
      final lowerSpan = size.height - nodeY;
      path.cubicTo(
        centerX,
        nodeY + lowerSpan * 0.3,
        endX,
        nodeY + lowerSpan * 0.7,
        endX,
        size.height,
      );
    }

    final startColor = Color.lerp(dawn, dusk, index / entryCount)!;
    final endColor = Color.lerp(dawn, dusk, (index + 1) / entryCount)!;
    final shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [startColor, endColor],
    ).createShader(Offset.zero & size);

    canvas.drawPath(
      path,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SolarTimelineSegmentPainter oldDelegate) =>
      index != oldDelegate.index ||
      entryCount != oldDelegate.entryCount ||
      isFirst != oldDelegate.isFirst ||
      isLast != oldDelegate.isLast ||
      verticalInset != oldDelegate.verticalInset ||
      trailingGap != oldDelegate.trailingGap ||
      strokeWidth != oldDelegate.strokeWidth ||
      markerExtent != oldDelegate.markerExtent ||
      textDirection != oldDelegate.textDirection ||
      dawn != oldDelegate.dawn ||
      dusk != oldDelegate.dusk;
}

class _PrayerDescription extends StatelessWidget {
  const _PrayerDescription({required this.entry});

  final SolarPrayerEntry entry;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);
    final statusLabel = switch (entry.status) {
      SolarPrayerStatus.past => l10n.prayerStatePast,
      SolarPrayerStatus.upcoming => l10n.prayerStateUpcoming,
      SolarPrayerStatus.future => l10n.prayerStateFuture,
      SolarPrayerStatus.unavailable => l10n.prayerStateUnavailable,
    };

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: tokens.space2,
      runSpacing: tokens.space1,
      children: [
        Text(entry.name, style: salatTextStyle(context, tokens.body)),
        if (entry.isSunrise)
          Text(
            l10n.sunriseMarker,
            style: salatTextStyle(context, tokens.labelSmall).copyWith(
              color: palette.dusk,
            ),
          ),
        if (entry.isEstimated)
          Text(
            l10n.estimatedTime,
            style: salatTextStyle(context, tokens.labelSmall),
          ),
        if (entry.status != SolarPrayerStatus.future)
          _PrayerStatusTag(
            key: ValueKey<String>(
              'prayer-status-${entry.name}-${entry.status.name}',
            ),
            label: statusLabel,
            status: entry.status,
          ),
      ],
    );
  }
}

class _PrayerStatusTag extends StatelessWidget {
  const _PrayerStatusTag({
    required this.label,
    required this.status,
    super.key,
  });

  final String label;
  final SolarPrayerStatus status;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final foreground = switch (status) {
      SolarPrayerStatus.past => palette.timelinePast,
      SolarPrayerStatus.upcoming => palette.accentContent,
      SolarPrayerStatus.future => palette.timelineFuture,
      SolarPrayerStatus.unavailable => palette.textMuted,
    };
    final background = switch (status) {
      SolarPrayerStatus.past => palette.timelinePast.withValues(alpha: 0.12),
      SolarPrayerStatus.upcoming => palette.accent,
      SolarPrayerStatus.future =>
        palette.timelineFuture.withValues(alpha: 0.12),
      SolarPrayerStatus.unavailable => palette.surfaceRaised,
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(tokens.radiusControl),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: tokens.space2,
          vertical: tokens.space1 / 2,
        ),
        child: Text(
          label,
          style: salatTextStyle(context, tokens.labelSmall).copyWith(
            color: foreground,
          ),
        ),
      ),
    );
  }
}

class _PrayerMarker extends StatelessWidget {
  const _PrayerMarker({required this.entry});

  final SolarPrayerEntry entry;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;

    if (entry.isSunrise) {
      final iconColor = switch (entry.status) {
        SolarPrayerStatus.past => palette.timelinePast,
        SolarPrayerStatus.upcoming => palette.accent,
        SolarPrayerStatus.future => palette.timelineFuture,
        SolarPrayerStatus.unavailable => palette.textMuted,
      };
      return Icon(
        Icons.wb_sunny_outlined,
        size: tokens.iconSmall,
        color: iconColor,
        semanticLabel: null,
      );
    }

    return switch (entry.status) {
      SolarPrayerStatus.past => _CircleMarker(
          size: tokens.timelinePastMarker,
          fill: palette.timelinePast,
        ),
      SolarPrayerStatus.upcoming => _CircleMarker(
          size: tokens.timelineCurrentMarker,
          fill: palette.accent,
          ring: palette.accent.withValues(alpha: 0.28),
        ),
      SolarPrayerStatus.future => _CircleMarker(
          size: tokens.timelineFutureMarker,
          border: palette.timelineFuture,
        ),
      SolarPrayerStatus.unavailable => _CircleMarker(
          size: tokens.timelineFutureMarker,
          border: palette.outline,
        ),
    };
  }
}

class _CircleMarker extends StatelessWidget {
  const _CircleMarker({
    required this.size,
    this.fill,
    this.border,
    this.ring,
  });

  final double size;
  final Color? fill;
  final Color? border;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: border == null ? null : Border.all(color: border!, width: 2),
        boxShadow: ring == null
            ? null
            : [
                BoxShadow(
                  color: ring!,
                  blurRadius: context.salatTokens.space2,
                  spreadRadius: context.salatTokens.space1 / 2,
                ),
              ],
      ),
    );
  }
}
