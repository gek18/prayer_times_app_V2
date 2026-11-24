import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';

class SalatPressable extends StatefulWidget {
  const SalatPressable({
    required this.label,
    required this.onPressed,
    required this.sortOrder,
    required this.child,
    this.borderRadius,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final double sortOrder;
  final BorderRadius? borderRadius;
  final Widget child;

  @override
  State<SalatPressable> createState() => _SalatPressableState();
}

class _SalatPressableState extends State<SalatPressable> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (_pressed == pressed) return;
    setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final disabledAnimations = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      container: true,
      button: true,
      enabled: widget.onPressed != null,
      label: widget.label,
      sortKey: OrdinalSortKey(widget.sortOrder),
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onPressed,
          onHighlightChanged: _setPressed,
          excludeFromSemantics: true,
          splashFactory: NoSplash.splashFactory,
          focusColor: tokens.palette.focus.withValues(alpha: 0.18),
          borderRadius: widget.borderRadius ??
              BorderRadius.circular(tokens.radiusControl),
          child: AnimatedScale(
            scale: _pressed ? 0.985 : 1,
            duration: disabledAnimations ? Duration.zero : tokens.pressDuration,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
