import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prayer_times_app/core/theme/appearance_controller.dart';
import 'package:prayer_times_app/core/theme/appearance_preference.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';
import 'package:prayer_times_app/presentation/widgets/salat_pressable.dart';

import 'settings_widgets.dart';

String appearanceLabel(AppLocalizations l, AppearancePreference preference) =>
    switch (preference) {
      AppearancePreference.dark => l.appearanceDark,
      AppearancePreference.light => l.appearanceLight,
      AppearancePreference.system => l.appearanceSystem,
    };

class AppearanceSettings extends ConsumerWidget {
  const AppearanceSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appearanceControllerProvider);
    final l = AppLocalizations.of(context);
    return SettingsGroup(title: l.appearanceGroup, children: [
      SettingsRow(
        key: const ValueKey('settings-appearance'),
        title: l.appearanceTitle,
        summary: appearanceLabel(l, controller.preference),
        icon: Icons.contrast,
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const AppearanceSettingsPage(),
          ),
        ),
      ),
    ]);
  }
}

class AppearanceSettingsPage extends ConsumerWidget {
  const AppearanceSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appearanceControllerProvider);
    final l = AppLocalizations.of(context);
    final tokens = context.salatTokens;
    return LayoutBuilder(
      builder: (context, viewportConstraints) {
        final media = MediaQuery.of(context);
        final viewportHeight = viewportConstraints.hasBoundedHeight
            ? viewportConstraints.maxHeight
            : media.size.height;
        final safeViewportHeight = math.max(
          0.0,
          viewportHeight - media.padding.vertical,
        );
        final safeViewportWidth = math.max(
          0.0,
          viewportConstraints.maxWidth - media.padding.horizontal,
        );
        final scaffoldContentWidth = math.max(
          0.0,
          safeViewportWidth - tokens.space5 * 2,
        );
        final scaffoldMaxWidth = safeViewportWidth - tokens.space5 * 2 >= 700
            ? 760.0
            : tokens.contentMaxWidth;
        final headerContentWidth =
            math.min(scaffoldContentWidth, scaffoldMaxWidth) -
                tokens.minimumHitTarget * 2;
        final titlePainter = TextPainter(
          text: TextSpan(
            text: l.appearanceTitle,
            style: salatTextStyle(context, tokens.pageTitle),
          ),
          textDirection: Directionality.of(context),
          textScaler: media.textScaler,
        )..layout(maxWidth: math.max(0.0, headerContentWidth));
        final headerHeight = math.max(
          tokens.minimumHitTarget,
          titlePainter.height,
        );
        titlePainter.dispose();
        final availableContentHeight = math.max(
          0.0,
          safeViewportHeight -
              tokens.space4 -
              headerHeight -
              tokens.space5 -
              tokens.space8,
        );

        return SettingsScaffold(
          title: l.appearanceTitle,
          children: [
            ConstrainedBox(
              key: const ValueKey('appearance-content-area'),
              constraints: BoxConstraints(minHeight: availableContentHeight),
              child: Center(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final gap = tokens.space2;
                    final minTileWidth =
                        88 * MediaQuery.textScalerOf(context).scale(1);
                    final columnCount =
                        ((constraints.maxWidth + gap) / (minTileWidth + gap))
                            .floor()
                            .clamp(1, 3)
                            .toInt();
                    final tileWidth =
                        (constraints.maxWidth - gap * (columnCount - 1)) /
                            columnCount;
                    final previewHeight =
                        constraints.maxWidth >= 700 ? 104.0 : 96.0;
                    final choices = AppearancePreference.values;
                    final rows = <List<AppearancePreference>>[
                      for (var start = 0;
                          start < choices.length;
                          start += columnCount)
                        choices.skip(start).take(columnCount).toList(),
                    ];

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var rowIndex = 0;
                            rowIndex < rows.length;
                            rowIndex++) ...[
                          _AppearanceChoiceRow(
                            preferences: rows[rowIndex],
                            tileWidth: tileWidth,
                            gap: gap,
                            previewHeight: previewHeight,
                            controller: controller,
                          ),
                          if (rowIndex < rows.length - 1) SizedBox(height: gap),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
            if (controller.isBusy)
              Padding(
                padding: EdgeInsets.only(top: tokens.space3),
                child: Semantics(
                    liveRegion: true, child: Text(l.appearanceSaving)),
              ),
            if (controller.failure != null)
              Padding(
                padding: EdgeInsets.only(top: tokens.space3),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    controller.failure == AppearanceFailure.read
                        ? l.appearanceReadFailure
                        : l.appearanceWriteFailure,
                    key: const ValueKey('appearance-failure'),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AppearanceChoiceRow extends StatelessWidget {
  const _AppearanceChoiceRow({
    required this.preferences,
    required this.tileWidth,
    required this.gap,
    required this.previewHeight,
    required this.controller,
  });

  final List<AppearancePreference> preferences;
  final double tileWidth;
  final double gap;
  final double previewHeight;
  final AppearanceController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final l = AppLocalizations.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final labelWidth = tileWidth - tokens.space2 * 2;
    var labelHeight = tokens.space8 + tokens.space1 / 2;

    for (final preference in preferences) {
      final palette = _appearancePalette(context, preference);
      final selected = controller.preference == preference;
      final painter = TextPainter(
        text: TextSpan(
          text: appearanceLabel(l, preference),
          style: salatTextStyle(
            context,
            tokens.bodySmall.copyWith(
              color: palette.text,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        textDirection: Directionality.of(context),
        textScaler: textScaler,
      )..layout(maxWidth: math.max(0.0, labelWidth));
      labelHeight = math.max(labelHeight, painter.height);
      painter.dispose();
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var index = 0; index < preferences.length; index++) ...[
          if (index > 0) SizedBox(width: gap),
          SizedBox(
            width: tileWidth,
            child: _AppearancePreview(
              preference: preferences[index],
              selected: controller.preference == preferences[index],
              enabled: !controller.isBusy,
              previewHeight: previewHeight,
              labelHeight: labelHeight,
              onTap: () {
                final preference = preferences[index];
                if (controller.lastConfirmedPreference != preference ||
                    controller.failure != null) {
                  controller.select(preference);
                }
              },
            ),
          ),
        ],
      ],
    );
  }
}

SalatPalette _appearancePalette(
  BuildContext context,
  AppearancePreference preference,
) {
  final useLightPalette = preference == AppearancePreference.light ||
      (preference == AppearancePreference.system &&
          MediaQuery.platformBrightnessOf(context) == Brightness.light);
  return useLightPalette ? SalatPalette.light : SalatPalette.dark;
}

class _AppearancePreview extends StatelessWidget {
  const _AppearancePreview({
    required this.preference,
    required this.selected,
    required this.enabled,
    required this.previewHeight,
    required this.labelHeight,
    required this.onTap,
  });

  final AppearancePreference preference;
  final bool selected;
  final bool enabled;
  final double previewHeight;
  final double labelHeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final l = AppLocalizations.of(context);
    final palette = _appearancePalette(context, preference);
    final borderWidth = selected ? 2.0 : 1.0;
    final contentInset = tokens.space2;

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: enabled,
      child: SalatPressable(
        key: ValueKey('appearance-${preference.storageValue}'),
        label: appearanceLabel(l, preference),
        onPressed: enabled ? onTap : null,
        sortOrder: AppearancePreference.values.indexOf(preference).toDouble(),
        borderRadius: BorderRadius.circular(tokens.radiusControl),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(tokens.radiusControl),
            border: Border.all(
              color: selected ? tokens.palette.accent : palette.line,
              width: borderWidth,
            ),
          ),
          child: Padding(
            padding: EdgeInsets.all(contentInset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: DecoratedBox(
                    key: ValueKey(
                      'appearance-preview-${preference.storageValue}',
                    ),
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(tokens.radiusControl),
                      border: Border.all(color: palette.line),
                    ),
                    child: SizedBox(
                      height: previewHeight,
                      child: Stack(
                        children: [
                          Padding(
                            padding: EdgeInsetsDirectional.fromSTEB(
                              tokens.space2,
                              tokens.space8,
                              tokens.space2,
                              tokens.space2,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: palette.textMuted,
                                      borderRadius: BorderRadius.circular(
                                        tokens.space1,
                                      ),
                                    ),
                                    child: SizedBox(
                                      width: tokens.space6,
                                      height: tokens.space1,
                                    ),
                                  ),
                                ),
                                SizedBox(height: tokens.space2),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: palette.surfaceRaised,
                                    borderRadius: BorderRadius.circular(
                                      tokens.space2,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.all(tokens.space1),
                                    child: Row(
                                      children: [
                                        Icon(Icons.menu_book_outlined,
                                            size: tokens.iconSmall -
                                                tokens.space1,
                                            color: palette.accent),
                                        SizedBox(width: tokens.space1),
                                        Expanded(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: palette.textMuted,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                tokens.space1,
                                              ),
                                            ),
                                            child: SizedBox(
                                              height: tokens.space1,
                                            ),
                                          ),
                                        ),
                                        SizedBox(width: tokens.space1),
                                        Icon(Icons.wb_twilight,
                                            size: tokens.iconSmall -
                                                tokens.space1,
                                            color: palette.accent),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PositionedDirectional(
                            top: tokens.space1,
                            start: tokens.space1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: palette.surface,
                                shape: BoxShape.circle,
                                border: Border.all(color: palette.line),
                              ),
                              child: SizedBox(
                                width: tokens.space6 + tokens.space1,
                                height: tokens.space6 + tokens.space1,
                                child: Icon(
                                  selected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_unchecked,
                                  size: tokens.iconSmall,
                                  color: selected
                                      ? tokens.palette.accentText
                                      : palette.outline,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(height: tokens.space2),
                SizedBox(
                  height: labelHeight,
                  child: Center(
                    child: Text(
                      appearanceLabel(l, preference),
                      textAlign: TextAlign.center,
                      style: salatTextStyle(
                        context,
                        tokens.bodySmall.copyWith(
                          color: palette.text,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                    ),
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

class AppearanceDialog extends ConsumerWidget {
  const AppearanceDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appearanceControllerProvider);
    final l = AppLocalizations.of(context);
    final tokens = context.salatTokens;
    return AlertDialog(
      title: Text(l.appearanceTitle),
      content: SizedBox(
        width: tokens.contentMaxWidth,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(l.appearanceIndependent),
            for (final choice in AppearancePreference.values)
              ListTile(
                selected: controller.preference == choice,
                key: ValueKey('appearance-${choice.storageValue}'),
                title: Text(appearanceLabel(l, choice)),
                leading: Icon(controller.preference == choice
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked),
                enabled: !controller.isBusy,
                onTap: controller.isBusy
                    ? null
                    : () {
                        if (controller.lastConfirmedPreference != choice ||
                            controller.failure != null) {
                          controller.select(choice);
                        }
                      },
              ),
            if (controller.isBusy)
              Semantics(liveRegion: true, child: Text(l.appearanceSaving)),
            if (controller.failure != null)
              Semantics(
                  liveRegion: true,
                  child: Text(
                    controller.failure == AppearanceFailure.read
                        ? l.appearanceReadFailure
                        : l.appearanceWriteFailure,
                    key: const ValueKey('appearance-failure'),
                  )),
          ]),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('appearance-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.settingsOkay),
        )
      ],
    );
  }
}
