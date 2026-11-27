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
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => const AppearanceDialog(),
        ),
      ),
    ]);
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
