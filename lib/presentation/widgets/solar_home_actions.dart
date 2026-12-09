import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/presentation/widgets/salat_pressable.dart';

class SolarHomeActions extends StatelessWidget {
  const SolarHomeActions({
    required this.onQiblaPressed,
    required this.onHisnPressed,
    super.key,
  });

  final VoidCallback onQiblaPressed;
  final VoidCallback onHisnPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;

    return Row(
      children: [
        Expanded(
          child: _HomeActionButton(
            key: const ValueKey<String>('action-qibla'),
            label: 'القبلة',
            iconPath: 'assets/icons/qubla.svg',
            sortOrder: 8,
            onPressed: onQiblaPressed,
          ),
        ),
        SizedBox(width: tokens.space3),
        Expanded(
          child: _HomeActionButton(
            key: const ValueKey<String>('action-hisn'),
            label: 'ذِكْرٌ وَدُعَاءٌ',
            iconPath: 'assets/icons/book.svg',
            sortOrder: 9,
            onPressed: onHisnPressed,
          ),
        ),
      ],
    );
  }
}

class _HomeActionButton extends StatelessWidget {
  const _HomeActionButton({
    required this.label,
    required this.iconPath,
    required this.sortOrder,
    required this.onPressed,
    super.key,
  });

  final String label;
  final String iconPath;
  final double sortOrder;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;

    return SalatPressable(
      label: label,
      sortOrder: sortOrder,
      onPressed: onPressed,
      borderRadius: BorderRadius.circular(tokens.radiusControl),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(tokens.radiusControl),
          border: Border.all(color: palette.line),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: tokens.minimumHitTarget),
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.space3),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ExcludeSemantics(
                  child: SvgPicture.asset(
                    iconPath,
                    width: tokens.iconRegular,
                    height: tokens.iconRegular,
                    colorFilter: ColorFilter.mode(
                      palette.textSecondary,
                      BlendMode.srcIn,
                    ),
                  ),
                ),
                SizedBox(width: tokens.space2),
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    softWrap: true,
                    style: salatTextStyle(context, tokens.actionLabel),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
