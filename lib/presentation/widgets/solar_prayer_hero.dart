import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';

class SolarPrayerHero extends StatelessWidget {
  const SolarPrayerHero({
    required this.eventName,
    required this.eventTime,
    required this.countdown,
    required this.isSunrise,
    required this.threadProgress,
    this.opaqueFallback = false,
    super.key,
  }) : assert(threadProgress >= 0 && threadProgress <= 1);

  final String eventName;
  final String eventTime;
  final String countdown;
  final bool isSunrise;
  final double threadProgress;
  final bool opaqueFallback;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final highContrast = MediaQuery.highContrastOf(context);
    final useOpaqueSurface = opaqueFallback || highContrast;

    final surface = ClipRRect(
      borderRadius: BorderRadius.circular(tokens.radiusHero),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: useOpaqueSurface ? palette.surface : palette.glassFill,
          borderRadius: BorderRadius.circular(tokens.radiusHero),
          border: Border.all(color: palette.glassBorder),
          boxShadow: [
            BoxShadow(
              color: palette.shadow,
              blurRadius: tokens.space6,
              offset: Offset(0, tokens.space2),
            ),
          ],
        ),
        child: DecoratedBox(
          decoration: useOpaqueSurface
              ? const BoxDecoration()
              : BoxDecoration(
                  borderRadius: BorderRadius.circular(tokens.radiusHero),
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.topStart,
                    end: AlignmentDirectional.bottomEnd,
                    colors: [
                      palette.dawn.withValues(alpha: 0.12),
                      palette.dusk.withValues(alpha: 0.08),
                    ],
                  ),
                ),
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.space5),
            child: _HeroContent(
              eventName: eventName,
              eventTime: eventTime,
              countdown: countdown,
              isSunrise: isSunrise,
              threadProgress: threadProgress,
            ),
          ),
        ),
      ),
    );

    if (useOpaqueSurface) return surface;

    return ClipRRect(
      borderRadius: BorderRadius.circular(tokens.radiusHero),
      child: BackdropFilter(
        filter:
            ImageFilter.blur(sigmaX: tokens.heroBlur, sigmaY: tokens.heroBlur),
        child: surface,
      ),
    );
  }
}

class _HeroContent extends StatelessWidget {
  const _HeroContent({
    required this.eventName,
    required this.eventTime,
    required this.countdown,
    required this.isSunrise,
    required this.threadProgress,
  });

  final String eventName;
  final String eventTime;
  final String countdown;
  final bool isSunrise;
  final double threadProgress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    final l10n = AppLocalizations.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final compact = constraints.maxWidth < 300 || textScale >= 1.3;
        final heading = isSunrise ? l10n.nextSolarEvent : l10n.nextPrayer;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              heading,
              key: const ValueKey<String>('next-event-kind'),
              style: salatTextStyle(context, tokens.heroKicker),
            ),
            SizedBox(height: tokens.space2),
            _HeroEventLine(
              eventName: eventName,
              eventTime: eventTime,
              compact: compact,
              maxWidth: constraints.maxWidth,
            ),
            if (isSunrise) ...[
              SizedBox(height: tokens.space1),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.wb_sunny_outlined,
                      size: tokens.iconSmall,
                      color: palette.accent,
                    ),
                  ),
                  SizedBox(width: tokens.space1),
                  Text(
                    l10n.sunriseNotPrayer,
                    style: salatTextStyle(context, tokens.bodySmall),
                  ),
                ],
              ),
            ],
            SizedBox(height: tokens.space4),
            _SolarThreadLine(progress: threadProgress),
            SizedBox(height: tokens.space4),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: tokens.space3,
              runSpacing: tokens.space1,
              children: [
                Text(l10n.remaining,
                    style: salatTextStyle(context, tokens.bodySmall)),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    countdown,
                    key: const ValueKey<String>('next-event-countdown'),
                    style: salatTextStyle(
                      context,
                      compact
                          ? tokens.countdownCompact
                          : tokens.countdownRegular,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _HeroEventLine extends StatelessWidget {
  const _HeroEventLine({
    required this.eventName,
    required this.eventTime,
    required this.compact,
    required this.maxWidth,
  });

  final String eventName;
  final String eventTime;
  final bool compact;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final eventStyle = salatTextStyle(
      context,
      compact ? tokens.heroEventCompact : tokens.heroEvent,
    );
    final timeStyle = salatTextStyle(
      context,
      compact ? tokens.heroTimeCompact : tokens.heroTime,
    );
    final name = Text(
      eventName,
      key: const ValueKey<String>('next-event-name'),
      style: eventStyle,
    );

    if (eventTime.isEmpty) return name;

    final time = Directionality(
      textDirection: TextDirection.ltr,
      child: Text(
        eventTime,
        key: const ValueKey<String>('next-event-time'),
        softWrap: false,
        style: timeStyle,
      ),
    );

    if (!compact) {
      return Row(
        children: [
          Flexible(child: name),
          SizedBox(width: tokens.space3),
          time,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        name,
        SizedBox(height: tokens.space1),
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: maxWidth,
            child: FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Text(
                eventTime,
                key: const ValueKey<String>('next-event-time'),
                softWrap: false,
                style: timeStyle,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SolarThreadLine extends StatelessWidget {
  const _SolarThreadLine({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    return SizedBox(
      height: tokens.timelineCurrentMarker,
      width: double.infinity,
      child: CustomPaint(
        key: ValueKey<String>(
          'solar-thread-progress-${progress.toStringAsFixed(3)}',
        ),
        painter: _SolarThreadPainter(
          progress: progress,
          textDirection: Directionality.of(context),
          trackColor: tokens.palette.line,
          activeStart: tokens.palette.dawn,
          activeEnd: tokens.palette.dusk,
          nodeColor: tokens.palette.accent,
          trackHeight: tokens.heroThreadHeight,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _SolarThreadPainter extends CustomPainter {
  const _SolarThreadPainter({
    required this.progress,
    required this.textDirection,
    required this.trackColor,
    required this.activeStart,
    required this.activeEnd,
    required this.nodeColor,
    required this.trackHeight,
  });

  final double progress;
  final TextDirection textDirection;
  final Color trackColor;
  final Color activeStart;
  final Color activeEnd;
  final Color nodeColor;
  final double trackHeight;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final safeProgress = progress.clamp(0.0, 1.0).toDouble();
    final nodeInset = (size.height - trackHeight) / 2;
    final startX =
        textDirection == TextDirection.rtl ? size.width - nodeInset : nodeInset;
    final endX =
        textDirection == TextDirection.rtl ? nodeInset : size.width - nodeInset;
    final nodeX = startX + ((endX - startX) * safeProgress);
    final centerY = size.height / 2;
    final trackRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, centerY - trackHeight / 2, size.width, trackHeight),
      Radius.circular(trackHeight / 2),
    );

    canvas.drawRRect(trackRect, Paint()..color = trackColor);

    final activeRect = textDirection == TextDirection.rtl
        ? Rect.fromLTRB(nodeX, centerY - trackHeight / 2, size.width,
            centerY + trackHeight / 2)
        : Rect.fromLTRB(
            0, centerY - trackHeight / 2, nodeX, centerY + trackHeight / 2);
    final activeRRect = RRect.fromRectAndRadius(
      activeRect,
      Radius.circular(trackHeight / 2),
    );
    final activeGradient = LinearGradient(
      begin: AlignmentDirectional.centerStart,
      end: AlignmentDirectional.centerEnd,
      colors: [activeStart, activeEnd],
    );
    canvas.drawRRect(
      activeRRect,
      Paint()
        ..shader = activeGradient.createShader(
          activeRect,
          textDirection: textDirection,
        ),
    );

    final node = Offset(nodeX, centerY);
    canvas.drawCircle(
      node,
      9,
      Paint()..color = nodeColor.withValues(alpha: 0.25),
    );
    canvas.drawCircle(node, 5, Paint()..color = nodeColor);
  }

  @override
  bool shouldRepaint(covariant _SolarThreadPainter oldDelegate) =>
      progress != oldDelegate.progress ||
      textDirection != oldDelegate.textDirection ||
      trackColor != oldDelegate.trackColor ||
      activeStart != oldDelegate.activeStart ||
      activeEnd != oldDelegate.activeEnd ||
      nodeColor != oldDelegate.nodeColor ||
      trackHeight != oldDelegate.trackHeight;
}
