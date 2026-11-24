import 'package:flutter/material.dart';

import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';

class SolarHomeBackground extends StatelessWidget {
  const SolarHomeBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.salatTokens.palette;

    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: palette.background),
          Align(
            alignment: AlignmentDirectional.topEnd,
            child: FractionallySizedBox(
              widthFactor: 0.9,
              heightFactor: 0.56,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: AlignmentDirectional.topEnd,
                    colors: [
                      palette.dawn.withValues(alpha: 0.2),
                      palette.dawn.withValues(alpha: 0.06),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.bottomStart,
            child: FractionallySizedBox(
              widthFactor: 0.84,
              heightFactor: 0.48,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: AlignmentDirectional.bottomStart,
                    colors: [
                      palette.dusk.withValues(alpha: 0.16),
                      palette.dusk.withValues(alpha: 0.04),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
