import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prayer_times_app/core/theme/appearance_controller.dart';
import 'package:prayer_times_app/core/theme/appearance_preference.dart';
import 'package:prayer_times_app/core/theme/salat_design_tokens.dart';
import 'package:prayer_times_app/l10n/app_localizations.dart';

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
    return SettingsScaffold(
      title: l.appearanceTitle,
      children: [
        Text(l.appearanceIndependent, style: tokens.body),
        SizedBox(height: tokens.space4),
        for (final choice in AppearancePreference.values) ...[
          _AppearancePreview(
            preference: choice,
            selected: controller.preference == choice,
            enabled: !controller.isBusy,
            onTap: () {
              if (controller.lastConfirmedPreference != choice ||
                  controller.failure != null) {
                controller.select(choice);
              }
            },
          ),
          SizedBox(height: tokens.space3),
        ],
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            key: const ValueKey('appearance-close'),
            onPressed: () => Navigator.of(context).maybePop(),
            child: Text(l.settingsOkay),
          ),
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
            ),
          ),
      ],
    );
  }
}

class _AppearancePreview extends StatelessWidget {
  const _AppearancePreview({
    required this.preference,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final AppearancePreference preference;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.salatTokens;
    final l = AppLocalizations.of(context);
    final useLightPalette = preference == AppearancePreference.light ||
        (preference == AppearancePreference.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.light);
    final palette = useLightPalette ? SalatPalette.light : SalatPalette.dark;
    return Material(
      color: palette.background,
      borderRadius: BorderRadius.circular(tokens.radiusControl),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(tokens.radiusControl),
          border: Border.all(
            color: selected ? tokens.palette.accent : palette.line,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              key: ValueKey('appearance-${preference.storageValue}'),
              selected: selected,
              enabled: enabled,
              onTap: onTap,
              leading: Icon(selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked),
              title: Text(
                appearanceLabel(l, preference),
                style: tokens.actionLabel.copyWith(color: palette.text),
              ),
            ),
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                tokens.space4,
                0,
                tokens.space4,
                tokens.space4,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(tokens.radiusControl),
                ),
                child: Padding(
                  padding: EdgeInsets.all(tokens.space3),
                  child: Row(
                    children: [
                      Icon(Icons.menu_book_outlined, color: palette.accent),
                      SizedBox(width: tokens.space2),
                      Expanded(
                        child: Text(
                          l.appearanceTitle,
                          style: tokens.body.copyWith(color: palette.text),
                        ),
                      ),
                      Icon(Icons.wb_twilight, color: palette.accent),
                    ],
                  ),
                ),
              ),
            ),
          ],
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
