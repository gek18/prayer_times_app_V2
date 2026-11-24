import 'package:flutter/material.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';

class LocationFlowHeader extends StatelessWidget {
  const LocationFlowHeader({
    required this.title,
    required this.onBack,
    super.key,
  });

  final String title;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        SizedBox(
          width: tokens.minimumHitTarget,
          height: tokens.minimumHitTarget,
          child: IconButton(
            key: const ValueKey<String>('location-back'),
            tooltip: l10n.back,
            onPressed: onBack,
            icon: const BackButtonIcon(),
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

class LocationFlowAction extends StatelessWidget {
  const LocationFlowAction({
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
                color: emphasized ? palette.accent : palette.surface,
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
                          Text(label,
                              style: salatTextStyle(context, tokens.actionLabel)
                                  .copyWith(color: foreground)),
                          if (helper != null) ...[
                            SizedBox(height: tokens.space1),
                            Text(helper!,
                                style: salatTextStyle(
                                  context,
                                  tokens.labelSmall,
                                ).copyWith(color: palette.textSecondary)),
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

class LocationFlowMessage extends StatelessWidget {
  const LocationFlowMessage({
    required this.message,
    this.isError = false,
    this.isWarning = false,
    super.key,
  });

  final String message;
  final bool isError;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final palette = tokens.palette;
    return Semantics(
      container: true,
      liveRegion: isError || isWarning,
      label: message,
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
              message,
              style: salatTextStyle(context, tokens.bodySmall).copyWith(
                color: isError || isWarning
                    ? palette.accentText
                    : palette.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LocationFlowProgress extends StatelessWidget {
  const LocationFlowProgress({required this.message, super.key});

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
    );
  }
}
